import Foundation

/// Local metric odometry only. Global graph corrections must never enter this estimator.
public struct MotionEstimator {
    public struct Velocity: Equatable {
        public let x: Double
        public let y: Double
        public let z: Double
        /// The incoming ARKit frame is Y-up.
        public var planarSpeed: Double { hypot(x, z) }
    }
    private struct Sample {
        let time: Double
        let point: SIMD3<Double>
    }
    private var samples: [Sample] = []
    public init() {}
    public mutating func reset() { samples.removeAll(keepingCapacity: true) }

    /// Returns nil while warming up, across tracking loss, or after a discontinuity.
    public mutating func update(time: Double, position: SIMD3<Double>, tracking: Bool) -> Velocity? {
        guard tracking, time.isFinite, position.x.isFinite,
              position.y.isFinite, position.z.isFinite else {
            reset()
            return nil
        }
        if let last = samples.last {
            let dt = time - last.time
            let movement = position - last.point
            let distance = sqrt(movement.x * movement.x + movement.y * movement.y + movement.z * movement.z)
            // Walking POC: do not turn a reset/pose jump into reported physical speed.
            if dt <= 0 || dt > 0.25 || distance / dt > 4 {
                reset()
            }
        }
        samples.append(Sample(time: time, point: position))
        samples.removeAll { time - $0.time > 0.4 }
        guard samples.count >= 3, let first = samples.first,
              time - first.time >= 0.12 else { return nil }
        // Center timestamps locally to avoid precision loss with epoch-sized inputs.
        let n = Double(samples.count)
        let meanTime = samples.reduce(0.0) { $0 + ($1.time - first.time) } / n
        let meanPoint = samples.reduce(SIMD3<Double>.zero) { $0 + $1.point } / n
        var numerator = SIMD3<Double>.zero
        var denominator = 0.0
        for sample in samples {
            let t = (sample.time - first.time) - meanTime
            numerator += (sample.point - meanPoint) * t
            denominator += t * t
        }
        guard denominator > 0 else { return nil }
        let velocity = numerator / denominator
        return Velocity(x: velocity.x, y: velocity.y, z: velocity.z)
    }
}
