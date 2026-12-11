import ExpoModulesCore
import ARKit
import AVFoundation
import UIKit

public final class SurveyorTrackingModule: Module {
  private lazy var trackingDelegate = TrackingDelegate(owner: self)
  private var session: ARSession?
  private let starts = StartRequestGate()
  private lazy var recordings = RecordingStore(directory:
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("surveys", isDirectory: true))
  private var sessionId = ""
  private var sequence = 0
  private var lastTimestamp = -Double.infinity
  private var epochOffset = 0.0

  public func definition() -> ModuleDefinition {
    Name("SurveyorTracking")
    Events("onPose", "onState")

    Function("capabilities") { () -> [String: Any] in
      let supported = ARWorldTrackingConfiguration.isSupported &&
        ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) &&
        ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
      return ["supported": supported, "reason": supported
        ? "LiDAR and ARKit are available."
        : "Walking surveys require a LiDAR-equipped iPhone or iPad."]
    }

    AsyncFunction("start") { (beaconId: String, floorId: String, promise: Promise) in
      guard self.session == nil else {
        promise.reject("ALREADY_RUNNING", "Finish the current survey first.")
        return
      }
      guard !beaconId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !floorId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        promise.reject("MISSING_BINDING", "A BLE tag and floor are required.")
        return
      }
      let request: UUID
      do { request = try self.starts.request() }
      catch {
        promise.reject("START_PENDING", error.localizedDescription)
        return
      }
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async {
          defer { self.starts.complete(request) }
          do { try self.starts.validate(request) }
          catch {
            promise.reject("START_CANCELLED", error.localizedDescription)
            return
          }
          guard granted else {
            promise.reject("CAMERA_DENIED", "Allow camera access in Settings to survey.")
            return
          }
          guard UIApplication.shared.applicationState == .active else {
            promise.reject("NOT_FOREGROUND", "Open the app before starting a survey.")
            return
          }
          do {
            try self.begin(beaconId: beaconId, floorId: floorId, request: request)
            promise.resolve(nil)
          } catch {
            promise.reject("START_FAILED", error.localizedDescription)
          }
        }
      }
    }.runOnQueue(.main)

    AsyncFunction("stop") { () throws -> Void in
      if let error = self.finish(message: "Survey saved on this device.") { throw error }
    }
      .runOnQueue(.main)

    AsyncFunction("latestRecording") { () throws -> [String: String]? in
      guard let url = try self.recordings.latest() else { return nil }
      return ["uri": url.absoluteString, "name": url.lastPathComponent]
    }.runOnQueue(.main)

    OnAppEntersBackground { self.finish(message: "Survey stopped when the app left the foreground.") }
    OnDestroy { self.finish(message: "Survey stopped.") }
  }

  private func begin(beaconId: String, floorId: String, request: UUID) throws {
    try starts.validate(request)
    guard session == nil else { throw SurveyError.alreadyRunning }
    guard ARWorldTrackingConfiguration.isSupported,
          ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh),
          ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) else {
      throw SurveyError.unsupported
    }
    sessionId = UUID().uuidString
    sequence = 0
    lastTimestamp = -Double.infinity
    epochOffset = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
    try recordings.start(header: ["type": "session", "version": 1, "driver": "phone-arkit",
      "sessionId": sessionId, "frameId": sessionId, "beaconId": beaconId,
      "floorId": floorId, "startedAt": Date().timeIntervalSince1970,
      "units": "meters", "axes": "x-right,y-forward,z-up"])
    let configuration = ARWorldTrackingConfiguration()
    configuration.worldAlignment = .gravity
    configuration.sceneReconstruction = .mesh
    configuration.frameSemantics.insert(.sceneDepth)
    let arSession = ARSession()
    arSession.delegate = trackingDelegate
    arSession.delegateQueue = .main
    session = arSession
    arSession.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    sendEvent("onState", ["active": true, "message": "Walk slowly with the camera facing the room."])
  }

  public func session(_ session: ARSession, didUpdate frame: ARFrame) {
    guard self.session === session, frame.timestamp - lastTimestamp >= 0.2 else { return }
    lastTimestamp = frame.timestamp
    let tracking: String
    switch frame.camera.trackingState {
    case .normal: tracking = "normal"
    case .limited: tracking = "limited"
    case .notAvailable: tracking = "unavailable"
    @unknown default: tracking = "unavailable"
    }
    let transform = frame.camera.transform
    let p = transform.columns.3
    let record: [String: Any] = ["type": "pose", "version": 1,
      "sessionId": sessionId, "frameId": sessionId, "sequence": sequence,
      "observedAt": epochOffset + frame.timestamp, "monotonicTime": frame.timestamp,
      "position": ["x": Double(p.x), "y": Double(-p.z), "z": Double(p.y)],
      "heading": atan2(Double(transform.columns.2.z), Double(-transform.columns.2.x)),
      "tracking": tracking, "hasDepth": frame.sceneDepth != nil]
    do {
      try recordings.append(record)
      sequence += 1
      sendEvent("onPose", record)
    } catch {
      finish(message: "Recording stopped: unable to save survey data.")
    }
  }

  public func sessionWasInterrupted(_ session: ARSession) {
    finish(message: "Tracking was interrupted. Start a new survey and align it separately.")
  }

  public func session(_ session: ARSession, didFailWithError error: Error) {
    finish(message: "Tracking stopped: \(error.localizedDescription)")
  }

  @discardableResult
  private func finish(message: String) -> Error? {
    starts.cancel()
    guard session != nil || recordings.isRecording else { return nil }
    session?.pause()
    session?.delegate = nil
    session = nil
    do {
      try recordings.finish(end: ["type": "end", "version": 1, "sessionId": sessionId,
        "endedAt": Date().timeIntervalSince1970, "reason": message])
      sendEvent("onState", ["active": false, "message": message])
      return nil
    } catch {
      sendEvent("onState", ["active": false, "message": error.localizedDescription])
      return error
    }
  }
}

private enum SurveyError: LocalizedError {
  case unsupported, alreadyRunning
  var errorDescription: String? {
    switch self {
    case .unsupported: return "A LiDAR-equipped iPhone or iPad is required."
    case .alreadyRunning: return "Finish the current survey first."
    }
  }
}

private final class TrackingDelegate: NSObject, ARSessionDelegate {
  private weak var owner: SurveyorTrackingModule?

  init(owner: SurveyorTrackingModule) {
    self.owner = owner
    super.init()
  }

  func session(_ session: ARSession, didUpdate frame: ARFrame) {
    owner?.session(session, didUpdate: frame)
  }

  func sessionWasInterrupted(_ session: ARSession) {
    owner?.sessionWasInterrupted(session)
  }

  func session(_ session: ARSession, didFailWithError error: Error) {
    owner?.session(session, didFailWithError: error)
  }
}
