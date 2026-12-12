import CryptoKit
import ARKit
import UIKit

/// All mutable state is consumed on the main queue; capture uses the upstream ARSession.
final class SurveyorHUD {
    private let label = UILabel()
    private var motion = MotionEstimator()
    private var speed: Double?
    private var healthy = false
    private var lastFrame = -Double.infinity
    private var lastMatch = -Double.infinity
    private var position: SIMD3<Double>?
    private var mode = "idle"
    private var database: URL?
    private var alignment: HouseAlignment?
    private var alignmentStatus = ""
    private var context = UUID()
    private var timer: Timer?
    private var lastPaint = -Double.infinity

    func install(on view: UIView) {
        label.translatesAutoresizingMaskIntoConstraints = false
        label.numberOfLines = 0
        label.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        label.layer.cornerRadius = 8
        label.clipsToBounds = true
        label.textAlignment = .center
        label.accessibilityIdentifier = "surveyor-localization-status"
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 54),
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -24),
            label.widthAnchor.constraint(greaterThanOrEqualToConstant: 280),
        ])
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.render() }
        render()
    }

    deinit { timer?.invalidate() }

    func setMode(_ value: String, database: URL?) {
        guard mode != value || self.database != database else { return }
        mode = value
        self.database = database
        alignment = nil
        alignmentStatus = ""
        context = UUID()
        if value == "localizing", let database {
            let generation = context
            alignmentStatus = "Checking house alignment…"
            DispatchQueue.global(qos: .utility).async { [weak self] in
                var result: HouseAlignment?
                var status = "No house alignment"
                do {
                    let data = try Data(contentsOf: database, options: .mappedIfSafe)
                    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    let identity = ["databaseSHA256": digest, "inputFrame": "rtabmap_z_up_meters"]
                    let json = try JSONEncoder().encode(identity)
                    try json.write(to: database.appendingPathExtension("identity.json"), options: .atomic)
                    let url = database.appendingPathExtension("alignment.json")
                    if FileManager.default.fileExists(atPath: url.path) {
                        let decoded = try JSONDecoder().decode(HouseAlignment.self, from: Data(contentsOf: url))
                        try decoded.validate(databaseDigest: digest)
                        result = decoded
                        status = "House alignment loaded"
                    }
                } catch { status = "House alignment unavailable or invalid" }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.context == generation else { return }
                    self.alignment = result
                    self.alignmentStatus = status
                    self.render()
                }
            }
        }
        motion.reset()
        speed = nil
        healthy = false
        lastMatch = -.infinity
        lastFrame = -.infinity
        position = nil
        render()
    }

    func consume(_ frame: ARFrame) {
        let p = frame.camera.transform.columns.3
        let time = frame.timestamp
        let received = ProcessInfo.processInfo.systemUptime
        let tracking: Bool
        if case .normal = frame.camera.trackingState { tracking = true } else { tracking = false }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if received - self.lastFrame > 0.5 { self.lastMatch = -.infinity; self.position = nil }
            self.lastFrame = received
            self.healthy = tracking && ProcessInfo.processInfo.systemUptime - received < 0.5
            if !self.healthy { self.lastMatch = -.infinity; self.position = nil }
            self.speed = self.motion.update(time: time,
                position: SIMD3(Double(p.x), Double(p.y), Double(p.z)), tracking: self.healthy)?.planarSpeed
            self.render()
        }
    }

    /// Upstream Scene.currentPose is the corrected physical camera, not its orbit-view camera.
    /// Convert with upstream's exact basis so coordinates match exported map geometry.
    func consumeMapPosition(x: Float, y: Float, z: Float, acceptedMatch: Bool) {
        guard x.isFinite, y.isFinite, z.isFinite else { position = nil; return }
        if acceptedMatch && healthy { lastMatch = ProcessInfo.processInfo.systemUptime }
        position = Coordinates.rtabmapFromOpenGL(SIMD3(Double(x), Double(y), Double(z)))
        render()
    }

    func clearMapPosition() {
        position = nil
        lastMatch = -.infinity
        render()
    }

    func invalidate() {
        healthy = false
        motion.reset()
        speed = nil
        position = nil
        lastMatch = -.infinity
        render()
    }

    private func render() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastPaint >= 0.1 else { return }
        lastPaint = now
        let fresh = now - lastFrame < 0.5 && healthy
        let matchAge = now - lastMatch
        let state: String
        if mode == "idle" { state = "Open a map or start mapping" }
        else if !fresh { state = "Tracking unavailable" }
        else if mode == "mapping" { state = "Mapping · local map coordinates" }
        else if mode == "localizing", matchAge < 2 { state = "Localized in saved map" }
        else if mode == "localizing", matchAge < 10 { state = "Odometry only · map match aging" }
        else { state = "Looking for a saved-map match" }
        let canShowPosition = fresh && (mode == "mapping" || (mode == "localizing" && matchAge < 10))
        let coordinates: String
        if canShowPosition, let p = position {
            coordinates = String(format: "Map XYZ: %.2f  %.2f  %.2f m", p.x, p.y, p.z)
        } else { coordinates = "Map XYZ: unavailable" }
        let speedText = fresh ? speed.map { String(format: "%.2f m/s", $0) } ?? "warming up" : "unavailable"
        let houseText: String
        if canShowPosition, let p = position, let alignment {
            let h = alignment.apply(to: p)
            houseText = String(format: "House XYZ: %.2f  %.2f  %.2f %@", h.x, h.y, h.z, alignment.outputUnits)
        } else { houseText = alignmentStatus }
        label.text = "\n  \(state)  \n\(coordinates)\nSpeed: \(speedText)\n\(houseText)\nCamera level · about 1 m above floor\n"
    }
}
