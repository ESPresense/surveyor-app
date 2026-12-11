import XCTest
@testable import SurveyorCore
final class MotionEstimatorTests: XCTestCase {
    func testMetricSpeedAtIrregularCaptureIntervals() throws {
        var estimator = MotionEstimator()
        var velocity: MotionEstimator.Velocity?
        for t in [0.0, 0.03, 0.08, 0.13, 0.22, 0.3] {
            velocity = estimator.update(time: 1_700_000_000 + t,
                position: SIMD3(t * 0.5, 1, 0), tracking: true)
        }
        XCTAssertEqual(try XCTUnwrap(velocity).planarSpeed, 0.5, accuracy: 0.00001)
    }
    func testVerticalMovementIsNotPlanarWalkingSpeed() throws {
        var estimator = MotionEstimator()
        var velocity: MotionEstimator.Velocity?
        for i in 0...10 {
            let t = Double(i) * 0.02
            velocity = estimator.update(time: t, position: SIMD3(0, 1 + t, 0), tracking: true)
        }
        XCTAssertEqual(try XCTUnwrap(velocity).planarSpeed, 0, accuracy: 1e-8)
        XCTAssertEqual(try XCTUnwrap(velocity).y, 1, accuracy: 1e-8)
    }
    func testStationaryAndTrackingLoss() throws {
        var estimator = MotionEstimator()
        var velocity: MotionEstimator.Velocity?
        for i in 0...10 {
            velocity = estimator.update(time: Double(i) * 0.02, position: SIMD3(1, 1, 1), tracking: true)
        }
        XCTAssertEqual(try XCTUnwrap(velocity).planarSpeed, 0)
        XCTAssertNil(estimator.update(time: 0.22, position: SIMD3(1, 1, 1), tracking: false))
        XCTAssertNil(estimator.update(time: 0.24, position: SIMD3(1, 1, 1), tracking: true))
    }
    func testPoseJumpGapAndClockResetRestartWarmup() {
        for discontinuity in [(0.22, 20.0), (2.0, 0.0), (0.0, 0.0)] {
            var estimator = MotionEstimator()
            for i in 0...10 {
                _ = estimator.update(time: Double(i) * 0.02, position: .zero, tracking: true)
            }
            XCTAssertNil(estimator.update(time: discontinuity.0,
                position: SIMD3(discontinuity.1, 0, 0), tracking: true))
        }
    }
    func testNonfiniteInputInvalidatesEstimate() {
        var estimator = MotionEstimator()
        XCTAssertNil(estimator.update(time: .nan, position: .zero, tracking: true))
        XCTAssertNil(estimator.update(time: 0, position: SIMD3(.infinity, 0, 0), tracking: true))
    }
}
