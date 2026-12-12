import Foundation

struct WalkTrail {
    static let maximumSamples = 32_000
    private(set) var segments = [[SIMD3<Double>]]()
    private var lastTime: Double?
    private(set) var count = 0

    mutating func breakLine() {
        lastTime = nil
    }

    mutating func record(_ pose: SurveyPose, at time: Double) {
        guard time.isFinite else { breakLine(); return }
        defer { lastTime = time }
        if let lastTime, time > lastTime, time - lastTime < 0.75,
           let previous = segments.last?.last {
            let delta = pose.position - previous
            let distance = hypot(hypot(delta.x, delta.y), delta.z)
            if distance < 0.05 { return }
            if distance < 0.9 {
                segments[segments.count - 1].append(pose.position)
                count += 1
                trim()
                return
            }
        }
        segments.append([pose.position])
        count += 1
        trim()
    }

    private mutating func trim() {
        if count > Self.maximumSamples {
            let amount = min(segments[0].count, 1_000)
            segments[0].removeFirst(amount)
            count -= amount
            if segments[0].isEmpty { segments.removeFirst() }
        }
    }
}
