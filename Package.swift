// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "SurveyorRecording",
  platforms: [.macOS(.v12)],
  targets: [
    .target(name: "SurveyorRecording",
      path: "modules/surveyor-tracking/ios",
      exclude: ["SurveyorTrackingModule.swift", "SurveyorTracking.podspec"],
      sources: ["RecordingStore.swift", "StartRequestGate.swift"]),
    .testTarget(name: "SurveyorRecordingTests", dependencies: ["SurveyorRecording"],
      path: "native-tests")
  ]
)
