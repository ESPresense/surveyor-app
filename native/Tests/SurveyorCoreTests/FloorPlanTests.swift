import XCTest
@testable import SurveyorCore

final class FloorPlanTests: XCTestCase {
    private let origin = SurveyPose(.zero, heading: 0)!
    private let calibration = WallSlice.Intrinsics(fx: 120, fy: 120, cx: 80, cy: 60)
    private let forward: [Float] = [0, 0, 1, 0, -1, 0, 0, 0, 0, -1, 0, 0]

    func testFrontalWallAndDoorwayAcrossPhoneOrientations() {
        for matrix in [forward, [0, 0, 1, 0, 0, 1, 0, 0, -1, 0, 0, 0]] {
            let hits = WallSlice.extract(width: 160, height: 120, intrinsics: calibration,
                                         opticalToMap: matrix, anchor: origin) { column, row in
                let horizontal = matrix == self.forward ? abs(column - 80) : abs(row - 60)
                return horizontal < 20 ? nil : 2.5
            }
            XCTAssertGreaterThan(hits.count, 25)
            XCTAssertTrue(hits.allSatisfy { abs($0.x - 2.5) < 0.001 && abs($0.y) >= 0.4 })
            XCTAssertTrue(hits.contains { $0.y > 0.9 } && hits.contains { $0.y < -0.9 })
        }
    }

    func testFlatTableAndUnusableDepthAreRejected() {
        let hits = WallSlice.extract(width: 160, height: 120, intrinsics: calibration,
                                     opticalToMap: forward, anchor: origin) { column, row in
            if column < 30 { return .nan }
            if column < 60 { return .infinity }
            if row <= 60 { return -1 }
            return 0.3 * 120 / Double(row - 60)
        }
        XCTAssertTrue(hits.isEmpty)
    }

    func testLoopClosureMovesWallAndPathWithoutGhosts() throws {
        var map = MapKeyframes()
        let corrected = try XCTUnwrap(SurveyPose(SIMD3(1, -1, 0.3), heading: .pi / 2))
        let offsets = [SIMD2(2.04, 0.0)]
        map.add(id: 1, pose: origin, offsets: offsets)
        XCTAssertTrue(map.snapshot(databaseDigest: "a").walls.isEmpty)
        map.add(id: 2, pose: origin, offsets: offsets)
        let old = FloorPlan.cell(at: offsets[0])
        XCTAssertEqual(map.snapshot(databaseDigest: "a").walls, [old])
        map.correct(id: 1, pose: corrected)
        map.correct(id: 2, pose: corrected)
        let plan = map.snapshot(databaseDigest: "a")
        XCTAssertFalse(plan.walls.contains(old))
        XCTAssertEqual(plan.walls, [FloorPlan.cell(at: SIMD2(1.0, 1.04))])
        XCTAssertEqual(plan.mapPath, [[corrected.position, corrected.position]])
        XCTAssertFalse(plan.observed.isEmpty)
        map.keepOnly([1])
        XCTAssertTrue(map.snapshot(databaseDigest: "a").walls.isEmpty)
    }

    func testLiveObservationsMergeWithoutChangingTheSavedMapFrame() throws {
        var base = FloorPlan(databaseDigest: "map-a")
        base.walls.insert(FloorCell(10, 0))
        var fill = FloorGrid()
        for _ in 0..<3 {
            fill.add(pose: origin, offsets: [SIMD2(2.05, 0)])
        }
        let encoded = try JSONEncoder().encode(fill.merged(with: base))
        let reloaded = try JSONDecoder().decode(FloorPlan.self, from: encoded)
        XCTAssertEqual(reloaded.walls, [FloorCell(10, 0), FloorCell(25, 0)])
        XCTAssertTrue(reloaded.isValid(for: "map-a"))
        XCTAssertFalse(reloaded.isValid(for: "map-b"))
        XCTAssertFalse(reloaded.observed.contains(FloorCell(10, 0)))
        XCTAssertEqual(base.walls.count, 1)
    }

    func testTwoRoomFillPreservesDoorAndPerimeter() {
        let initial = TwoRoomScan.quickMap()
        let final = TwoRoomScan.fill(initial)
        func partition(_ plan: FloorPlan) -> Set<Int32> {
            Set(plan.walls.filter { (49...50).contains($0.x) && (2...60).contains($0.y) }.map(\.y))
        }
        XCTAssertTrue(partition(initial).isEmpty)
        let inner = partition(final)
        XCTAssertTrue(inner.isDisjoint(with: 26...36))
        XCTAssertGreaterThan(inner.count, 40)
        XCTAssertTrue(initial.walls.isSubset(of: final.walls))
        XCTAssertGreaterThan(Set(initial.walls.filter { abs($0.y) <= 1 }.map(\.x)).count, 80)
        XCTAssertGreaterThan(Set(initial.walls.filter { abs($0.y - 62) <= 1 }.map(\.x)).count, 80)
        XCTAssertGreaterThan(Set(initial.walls.filter { abs($0.x) <= 1 }.map(\.y)).count, 50)
        XCTAssertGreaterThan(Set(initial.walls.filter { abs($0.x - 100) <= 1 }.map(\.y)).count, 50)
        XCTAssertEqual(final.mapPath, initial.mapPath)
    }
}
