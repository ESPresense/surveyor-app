import XCTest
@testable import SurveyorCore

final class LocalizationTests: XCTestCase {
    func testRequiresFreshAcceptedMatchAndPausesFillBeforeHidingXYZ() {
        var gate = Localization(mapping: false)
        XCTAssertEqual(gate.update(time: 1, matchedAt: nil), .searching)
        XCTAssertEqual(gate.update(time: 1.1, matchedAt: 1.05), .localized)
        for index in 12...111 {
            let time = Double(index) / 10
            let quality = gate.update(time: time, matchedAt: nil)
            XCTAssertEqual(quality.canExtendPlan, time < 3.05)
            XCTAssertEqual(quality.canLocate, time < 11.05)
        }
        XCTAssertEqual(gate.update(time: 11.2, matchedAt: 11.15), .localized)
        XCTAssertEqual(gate.quality(at: 11.9), .unavailable)
        XCTAssertEqual(gate.update(time: 11.9, matchedAt: 11.4), .searching)
        gate.lost()
        XCTAssertEqual(gate.update(time: 12, matchedAt: 11.99), .searching)
    }

    func testRouteDoesNotBridgeCorrectionsOrTrackingLoss() {
        var trail = WalkTrail()
        for (time, coordinate) in [(0.0, 0.0), (0.1, 0.02), (0.2, 0.15), (0.3, 3.0), (1.2, 3.1)] {
            trail.record(SurveyPose(SIMD3(coordinate, 0, 0), heading: 0)!, at: time)
        }
        trail.breakLine()
        trail.record(SurveyPose(SIMD3(3.2, 0, 0.1), heading: 0)!, at: 1.3)
        XCTAssertEqual(trail.segments.map(\.count), [2, 1, 1, 1])
        XCTAssertEqual(trail.segments.last?.last?.z, 0.1)
    }

    func testLateObservationsCannotFillAfterLossOrRejoinSavedTrail() {
        var gate = Localization(mapping: false)
        _ = gate.update(time: 2, matchedAt: 2)
        XCTAssertTrue(gate.acceptsDepth(at: 2))
        gate.lost()
        _ = gate.update(time: 2.05, matchedAt: 2.01)
        XCTAssertFalse(gate.acceptsDepth(at: 2.01))
        XCTAssertEqual(gate.quality(at: 2.05), .searching)
        var frames = MapKeyframes()
        frames.add(id: 1, pose: SurveyPose(.zero, heading: 0)!, offsets: [])
        frames.add(id: 2, pose: SurveyPose(SIMD3(0.3, 0, 0), heading: 0)!, offsets: [], segment: 1)
        XCTAssertEqual(frames.snapshot(databaseDigest: "map").mapPath.map(\.count), [1, 1])
    }
}
