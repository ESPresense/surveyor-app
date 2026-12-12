import Foundation

struct SurveyPose: Equatable, Sendable {
    let position: SIMD3<Double>
    let heading: Double

    var xy: SIMD2<Double> { SIMD2(position.x, position.y) }

    init?(_ position: SIMD3<Double>, heading: Double) {
        guard position.x.isFinite, position.y.isFinite, position.z.isFinite,
              heading.isFinite, abs(position.x) < 500, abs(position.y) < 500,
              abs(position.z) < 500 else { return nil }
        self.position = position
        self.heading = heading
    }

    init?(deviceToMap matrix: [Float]) {
        guard matrix.count == 12, matrix.allSatisfy(\.isFinite) else { return nil }
        self.init(SIMD3(Double(matrix[3]), Double(matrix[7]), Double(matrix[11])),
                  heading: atan2(Double(matrix[4]), Double(matrix[0])))
    }

    func project(_ offset: SIMD2<Double>) -> SIMD2<Double> {
        let cosine = cos(heading), sine = sin(heading)
        return xy + SIMD2(cosine * offset.x - sine * offset.y, sine * offset.x + cosine * offset.y)
    }
}

struct WallSlice {
    struct Intrinsics {
        let fx, fy, cx, cy: Double
    }

    private struct Column {
        var low = Double.infinity
        var high = -Double.infinity
        var sum = SIMD2<Double>.zero
        var count = 0

        mutating func add(_ point: SIMD2<Double>, height: Double) {
            low = min(low, height)
            high = max(high, height)
            sum += point
            count += 1
        }
    }

    static func extract(width: Int, height: Int, intrinsics: Intrinsics,
                        opticalToMap matrix: [Float], anchor: SurveyPose,
                        depth: (Int, Int) -> Double?) -> [SIMD2<Double>] {
        guard width > 0, height > 0, intrinsics.fx > 0, intrinsics.fy > 0,
              matrix.count == 12, matrix.allSatisfy(\.isFinite) else { return [] }
        let transform = matrix.map(Double.init)
        let cosine = cos(anchor.heading), sine = sin(anchor.heading)
        var columns = [Int: Column]()
        let step = max(1, min(width, height) / 96)
        for row in stride(from: 0, to: height, by: step) {
            let vertical = (Double(row) - intrinsics.cy) / intrinsics.fy
            for column in stride(from: 0, to: width, by: step) {
                guard let distance = depth(column, row), distance >= 0.25, distance <= 5 else { continue }
                let right = distance * (Double(column) - intrinsics.cx) / intrinsics.fx
                let down = distance * vertical
                let up = transform[8] * right + transform[9] * down + transform[10] * distance
                guard abs(up) < 0.65 else { continue }
                let deltaX = transform[0] * right + transform[1] * down + transform[2] * distance + transform[3] - anchor.position.x
                let deltaY = transform[4] * right + transform[5] * down + transform[6] * distance + transform[7] - anchor.position.y
                let range = hypot(deltaX, deltaY)
                guard range >= 0.25, range <= 5 else { continue }
                let point = SIMD2(cosine * deltaX + sine * deltaY, -sine * deltaX + cosine * deltaY)
                let bearing = Int((atan2(point.y, point.x) + .pi) * 60)
                let key = bearing * 64 + Int(range / 0.12)
                columns[key, default: Column()].add(point, height: up)
            }
        }
        var nearest = [Int: (key: Int, point: SIMD2<Double>)]()
        for (key, column) in columns where column.count >= 4 && column.high - column.low >= 0.35 {
            let bearing = key / 64
            if key < nearest[bearing]?.key ?? Int.max {
                nearest[bearing] = (key, column.sum / Double(column.count))
            }
        }
        return nearest.values.map(\.point)
    }
}
