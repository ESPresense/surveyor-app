// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "SurveyorCore", platforms: [.macOS(.v12), .iOS(.v17)],
  products: [.library(name: "SurveyorCore", targets: ["SurveyorCore"])],
  targets: [.target(name: "SurveyorCore"),
            .testTarget(name: "SurveyorCoreTests", dependencies: ["SurveyorCore"])])
