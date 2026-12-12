import Foundation

struct PlanUpdate: Sendable {
    let id: Int
    let pose: SurveyPose
    let offsets: [SIMD2<Double>]?
    var segment = 0
}

final class PlanWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.espresense.surveyor.plan", qos: .userInitiated)
    private let base: FloorPlan?
    private var frames = MapKeyframes()
    private var additions = FloorGrid()

    init(base: FloorPlan?) { self.base = base }

    private func apply(_ changes: [PlanUpdate], final: Bool) {
        for change in changes {
            if let offsets = change.offsets {
                if base == nil {
                    frames.add(id: change.id, pose: change.pose, offsets: offsets, segment: change.segment)
                } else {
                    additions.add(pose: change.pose, offsets: offsets)
                }
            } else {
                frames.correct(id: change.id, pose: change.pose, final: final)
            }
        }
    }

    func submit(_ changes: [PlanUpdate], completed: @escaping @Sendable (PlanDrawing, Bool) -> Void) {
        queue.async { [self] in
            apply(changes, final: false)
            let result = base.map { additions.merged(with: $0) } ?? frames.snapshot(databaseDigest: "")
            completed(PlanDrawing(result), frames.full || additions.full ||
                      result.walls.count + result.observed.count >= FloorPlan.maximumCells)
        }
    }

    func finish(_ changes: [PlanUpdate], ids: Set<Int>, digest: String) -> FloorPlan? {
        queue.sync {
            apply(changes, final: true)
            if let base { return additions.merged(with: base) }
            frames.keepOnly(ids)
            guard frames.count == ids.count else { return nil }
            return frames.snapshot(databaseDigest: digest)
        }
    }
}
