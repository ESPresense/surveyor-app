import Foundation
#if SWIFT_PACKAGE
@testable import SurveyorCore
#endif

enum TwoRoomScan {
    struct Observation {
        let pose: SurveyPose
        let offsets: [SIMD2<Double>]
    }

    static func turn(at location: SIMD2<Double>, includePartition: Bool) -> [Observation] {
        (0..<16).map { index in
            let heading = Double(index) * .pi / 8
            let cosine = cos(heading), sine = sin(heading)
            let pose = SurveyPose(SIMD3(location.x, location.y, 0), heading: heading)!
            let matrix: [Float] = [Float(sine), 0, Float(cosine), Float(location.x),
                                   -Float(cosine), 0, Float(sine), Float(location.y),
                                   0, -1, 0, 0]
            let intrinsics = WallSlice.Intrinsics(fx: 100, fy: 100, cx: 64, cy: 48)
            var distances = [Double?]()
            for column in 0..<128 {
                let right = (Double(column) - intrinsics.cx) / intrinsics.fx
                let dx = cosine + right * sine, dy = sine - right * cosine
                let wallX = dx > 0 ? 8.0 : 0.0
                let wallY = dy > 0 ? 5.0 : 0.0
                let outer = min(dx == 0 ? .infinity : (wallX - location.x) / dx,
                                dy == 0 ? .infinity : (wallY - location.y) / dy)
                let inner = (4 - location.x) / dx
                let crossing = location.y + dy * inner
                if inner > 0 && inner < outer && (crossing < 2 || crossing > 3) {
                    distances.append(includePartition ? inner : nil)
                } else {
                    distances.append(outer)
                }
            }
            let offsets = WallSlice.extract(width: 128, height: 96, intrinsics: intrinsics,
                                            opticalToMap: matrix, anchor: pose) { column, _ in
                distances[column]
            }
            return Observation(pose: pose, offsets: offsets)
        }
    }

    static func quickMap() -> FloorPlan {
        var frames = MapKeyframes()
        for location in [SIMD2(2.0, 2.5), SIMD2(3.4, 2.5), SIMD2(4.6, 2.5), SIMD2(6.0, 2.5)] {
            for scan in turn(at: location, includePartition: false) {
                frames.add(id: frames.count + 1, pose: scan.pose, offsets: scan.offsets)
            }
        }
        return frames.snapshot(databaseDigest: "synthetic-two-room-grid")
    }

    static func fill(_ base: FloorPlan) -> FloorPlan {
        var additions = FloorGrid()
        for location in [SIMD2(2.0, 2.4), SIMD2(6.0, 2.6)] {
            for scan in turn(at: location, includePartition: true) {
                additions.add(pose: scan.pose, offsets: scan.offsets)
            }
        }
        return additions.merged(with: base)
    }
}
