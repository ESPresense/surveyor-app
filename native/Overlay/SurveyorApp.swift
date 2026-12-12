import ARKit
import SwiftUI

@main
struct SurveyorApp: App {
    var body: some Scene {
        WindowGroup {
            if ARWorldTrackingConfiguration.isSupported &&
                ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
                SurveyorView()
            } else {
                ContentUnavailableView("LiDAR required", systemImage: "sensor.fill",
                    description: Text("Use an iPhone Pro or Pro Max with a rear LiDAR scanner."))
            }
        }
    }
}
