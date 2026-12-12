import ARKit
import AVFoundation
import os
import UIKit

enum CaptureError: LocalizedError {
    case changed, empty, open, camera, storage, memory

    var errorDescription: String? {
        switch self {
        case .changed: return "This saved map changed. Reopen it before starting a walk."
        case .empty: return "No usable keyframes yet. Move slowly past a well-lit doorway, then try again."
        case .open: return "Couldn’t open this scan. Choose a saved Surveyor map with camera keyframes."
        case .camera: return "The rear camera couldn’t start. Check camera access in Settings."
        case .storage: return "Storage is low. Free up space on this iPhone before continuing."
        case .memory: return "Available memory is low. Close other apps before continuing."
        }
    }
}

struct SurveySnapshot {
    var drawing = PlanDrawing.empty
    var route = [[SIMD3<Double>]]()
    var quality = FixQuality.unavailable
    var pose: SurveyPose?
    var speed: Double?
    var house: SIMD3<Double>?
    var houseUnits: String?
    var hint: String?
}

struct SavedSurvey: Sendable {
    let files: MapFiles
    let plan: FloorPlan
    let alignment: HouseAlignment?
    let alignmentInvalid: Bool

    init(files: MapFiles, plan: FloorPlan) {
        self.files = files
        self.plan = plan
        do {
            alignment = try files.alignment()
            alignmentInvalid = false
        } catch {
            alignment = nil
            alignmentInvalid = true
        }
    }
}

private let receiveNode: SurveyorReceiver = { context, pointer in
    guard let context, let node = pointer?.pointee else { return }
    Unmanaged<SurveyCapture>.fromOpaque(context).takeUnretainedValue().receive(node)
}

final class SurveyCapture: NSObject, ARSessionDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "com.espresense.surveyor.capture", qos: .userInitiated)
    private let camera = ARSession()
    private let engine = RTABMap()
    private var context: UnsafeMutableRawPointer { Unmanaged.passUnretained(self).toOpaque() }
    private var database: URL?
    private var saved: SavedSurvey?
    private var motion = MotionEstimator()
    private var localization = Localization(mapping: true)
    private var imported = MapKeyframes()
    private var worker: PlanWorker?
    private var pending = [PlanUpdate]()
    private var drawing = false
    private var trail = WalkTrail()
    private var snapshot = SurveySnapshot()
    private var lastSent = -Double.infinity
    private var lastPosted = -Double.infinity
    private var lastResourceCheck = -Double.infinity
    private var lastGoodFrame = -Double.infinity
    private var segment = 0
    private var finalIDs = Set<Int>()
    private var finishing = false
    private var stopping = false
    private var orientation = UIInterfaceOrientation.portrait
    private var viewport = CGSize(width: 1, height: 1)
    private var timer: DispatchSourceTimer?
    var onSnapshot: ((SurveySnapshot) -> Void)?
    var onStop: ((String) -> Void)?

    override init() {
        super.init()
        engine.setupCallbacksWithCPP()
        camera.delegateQueue = queue
        camera.delegate = self
    }

    func layout(orientation: UIInterfaceOrientation, viewport: CGSize) {
        self.orientation = orientation
        self.viewport = viewport
        let rotation: Int32
        switch orientation {
        case .portrait: rotation = 3
        case .landscapeRight: rotation = 2
        case .portraitUpsideDown: rotation = 1
        default: rotation = 0
        }
        setScreenRotationNative(engine.native_rtabmap, rotation)
    }

    func load(_ url: URL) throws -> SavedSurvey {
        let files = try MapFiles(database: url)
        if let plan = files.readPlan() { return SavedSurvey(files: files, plan: plan) }
        imported = MapKeyframes()
        defer { imported = MapKeyframes() }
        try open(url, localizing: true, rebuild: true)
        surveyorClose(engine.native_rtabmap, false, context, receiveNode)
        guard imported.count > 0 else { throw CaptureError.empty }
        let plan = imported.snapshot(databaseDigest: files.digest)
        try files.save(plan)
        return SavedSurvey(files: files, plan: plan)
    }

    private func open(_ url: URL, localizing: Bool, rebuild: Bool = false) throws {
        guard surveyorOpen(engine.native_rtabmap, url.path, localizing, rebuild, context, receiveNode) else {
            surveyorClose(engine.native_rtabmap, false, context, receiveNode)
            throw CaptureError.open
        }
    }

    func begin(url: URL, base: SavedSurvey?) throws {
        guard database == nil else { throw CaptureError.open }
        try checkResources(at: url)
        if let base, try MapFiles(database: url).digest != base.files.digest { throw CaptureError.changed }
        try open(url, localizing: base != nil)
        guard engine.startCamera(imageOverlayInFirstPerson: false) else {
            surveyorClose(engine.native_rtabmap, false, context, receiveNode)
            throw CaptureError.camera
        }
        database = url
        saved = base.map { SavedSurvey(files: $0.files, plan: $0.plan) }
        localization = Localization(mapping: base == nil)
        worker = PlanWorker(base: base?.plan)
        pending = []
        trail = WalkTrail()
        snapshot = SurveySnapshot()
        if let base { snapshot.drawing = PlanDrawing(base.plan) }
        motion.reset()
        finalIDs = []
        stopping = false
        finishing = false
        drawing = false
        lastSent = -.infinity
        lastPosted = -.infinity
        lastGoodFrame = -.infinity
        segment = 0
        lastResourceCheck = -.infinity
        engine.setPausedMapping(paused: false)
        let configuration = ARWorldTrackingConfiguration()
        configuration.frameSemantics = .sceneDepth
        camera.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        let watchdog = DispatchSource.makeTimerSource(queue: queue)
        watchdog.schedule(deadline: .now() + 0.25, repeating: 0.25)
        watchdog.setEventHandler { [weak self] in self?.checkCapture() }
        watchdog.resume()
        timer = watchdog
    }

    func finish() throws -> SavedSurvey {
        guard let url = database else { throw CaptureError.open }
        timer?.cancel()
        timer = nil
        camera.pause()
        finishing = true
        defer {
            database = nil
            saved = nil
            worker = nil
            pending = []
            trail = WalkTrail()
            finalIDs = []
            snapshot = SurveySnapshot()
            finishing = false
        }
        let count = surveyorClose(engine.native_rtabmap, saved == nil, context, receiveNode)
        let files = try MapFiles(database: url)
        if saved == nil && count <= 0 { throw CaptureError.empty }
        guard var plan = worker?.finish(pending, ids: finalIDs, digest: files.digest) else {
            return try load(url)
        }
        if let saved {
            guard files.digest == saved.files.digest else { throw CaptureError.changed }
            guard trail.count > 0 else { return saved }
            plan.lastWalk = trail.segments
        }
        try files.save(plan)
        return SavedSurvey(files: files, plan: plan)
    }

    private func checkResources(at url: URL) throws {
        let directory = url.deletingLastPathComponent()
        let info = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let bytes = info?.volumeAvailableCapacityForImportantUsage, bytes < 300_000_000 {
            throw CaptureError.storage
        }
        if os_proc_available_memory() < 420_000_000 { throw CaptureError.memory }
    }

    private func checkCapture() {
        guard let database, !stopping else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastGoodFrame >= 0.5, snapshot.quality != .unavailable {
            unavailable("Tracking paused")
        }
        if now - lastResourceCheck > 2 {
            lastResourceCheck = now
            do { try checkResources(at: database) }
            catch { requestStop(error.localizedDescription) }
        }
    }

    private func requestStop(_ reason: String) {
        guard database != nil, !stopping else { return }
        stopping = true
        camera.pause()
        onStop?(reason)
    }

    fileprivate func receive(_ node: SurveyorNode) {
        guard let matrix = node.deviceToMap,
              let pose = SurveyPose(deviceToMap: Array(UnsafeBufferPointer(start: matrix, count: 12))) else { return }
        let id = Int(node.id)
        if node.poseOnly {
            if finishing { finalIDs.insert(id) }
            pending.append(PlanUpdate(id: id, pose: pose, offsets: nil))
            return
        }
        if saved != nil {
            if node.matched { localization.match(at: node.timestamp) }
            guard localization.acceptsDepth(at: node.timestamp) else { return }
        }
        var offsets: [SIMD2<Double>] = []
        if let optical = node.opticalToMap, let depth = node.depthMeters {
            let width = Int(node.width)
            offsets = WallSlice.extract(width: width, height: Int(node.height),
                intrinsics: .init(fx: node.fx, fy: node.fy, cx: node.cx, cy: node.cy),
                opticalToMap: Array(UnsafeBufferPointer(start: optical, count: 12)), anchor: pose) { column, row in
                    Double(depth[row * width + column])
                }
        }
        if node.timestamp == 0 {
            imported.add(id: id, pose: pose, offsets: offsets)
        } else if saved == nil || !offsets.isEmpty {
            pending.append(PlanUpdate(id: id, pose: pose, offsets: offsets, segment: segment))
        }
    }

    private func submitPlan() {
        guard let worker, !drawing, !pending.isEmpty else { return }
        drawing = true
        worker.submit(pending) { [weak self, weak worker] result, full in
            self?.queue.async { [weak self, weak worker] in
                guard let self, let worker, self.worker === worker else { return }
                self.drawing = false
                self.snapshot.drawing = result
                if full { self.requestStop("This floor plan reached its size limit.") }
            }
        }
        pending = []
    }

    private func unavailable(_ hint: String) {
        if lastGoodFrame.isFinite { segment += 1 }
        lastGoodFrame = -.infinity
        localization.lost()
        motion.reset()
        trail.breakLine()
        snapshot.quality = .unavailable
        snapshot.hint = hint
        snapshot.speed = nil
        snapshot.pose = nil
        snapshot.house = nil
        onSnapshot?(snapshot)
    }

    func sessionWasInterrupted(_ session: ARSession) {
        requestStop("The camera was interrupted.")
    }

    private func trackingHint(_ state: ARCamera.TrackingState) -> String {
        switch state {
        case .limited(.excessiveMotion): return "Move more slowly"
        case .limited(.insufficientFeatures): return "Point at a well-lit doorway"
        case .limited(.initializing): return "Starting the camera…"
        case .limited(.relocalizing): return "Return to a familiar spot"
        default: return "Waiting for tracking"
        }
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard database != nil, !stopping else { return }
        let time = frame.timestamp
        let now = ProcessInfo.processInfo.systemUptime
        guard case .normal = frame.camera.trackingState, now - time < 0.5 else {
            if lastGoodFrame.isFinite || now - lastSent >= 0.1 {
                lastSent = now
                unavailable(trackingHint(frame.camera.trackingState))
            }
            return
        }
        let translation = frame.camera.transform.columns.3
        let local = SIMD3(Double(translation.x), Double(translation.y), Double(translation.z))
        let speed = motion.update(time: time, position: local, tracking: true)?.planarSpeed
        guard time - lastPosted >= 0.06 else { return }
        lastPosted = time
        if lastGoodFrame.isFinite && now - lastGoodFrame >= 0.5 {
            segment += 1
            trail.breakLine()
            localization.lost()
        }
        _ = localization.update(time: time, matchedAt: nil)
        engine.postOdometryEvent(frame: frame, orientation: orientation, viewport: viewport)
        var matrix = [Float](repeating: 0, count: 12)
        guard surveyorStep(engine.native_rtabmap, time, &matrix, context, receiveNode),
              let pose = SurveyPose(deviceToMap: matrix) else {
            unavailable("Waiting for a camera pose")
            return
        }
        lastGoodFrame = now
        let quality = localization.quality(at: time)
        if quality.canLocate {
            trail.record(pose, at: time)
        } else {
            trail.breakLine()
        }
        submitPlan()
        guard now - lastSent >= 0.09 else { return }
        lastSent = now
        snapshot.quality = quality
        snapshot.pose = quality.canLocate ? pose : nil
        snapshot.route = trail.segments
        snapshot.speed = speed
        snapshot.hint = frame.sceneDepth == nil ? "Waiting for LiDAR" : nil
        if abs(frame.camera.transform.columns.2.y) > 0.35 { snapshot.hint = "Keep the camera level" }
        snapshot.house = snapshot.pose.flatMap { saved?.alignment?.apply(to: $0.position) }
        snapshot.houseUnits = saved?.alignment?.outputUnits
        onSnapshot?(snapshot)
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        requestStop(error.localizedDescription)
    }
}
