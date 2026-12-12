import Foundation

struct MapKeyframes {
    private struct Keyframe {
        var pose: SurveyPose
        var offsets: [SIMD2<Double>]
        let segment: Int
    }

    private var frames = [Int: Keyframe]()
    private var grid = FloorGrid()
    private var needsRebuild = false
    var count: Int { frames.count }
    var full: Bool { grid.full || frames.count >= WalkTrail.maximumSamples }

    mutating func add(id: Int, pose: SurveyPose, offsets: [SIMD2<Double>], segment: Int = 0) {
        guard id > 0, frames.count < WalkTrail.maximumSamples else { return }
        if frames.updateValue(Keyframe(pose: pose, offsets: offsets, segment: segment), forKey: id) != nil {
            needsRebuild = true
        }
        if !needsRebuild { grid.add(pose: pose, offsets: offsets) }
    }

    mutating func correct(id: Int, pose: SurveyPose, final: Bool = false) {
        guard let previous = frames[id]?.pose else { return }
        let delta = previous.xy - pose.xy
        if final || hypot(delta.x, delta.y) >= 0.05 || abs(previous.heading - pose.heading) >= 0.02 {
            frames[id]?.pose = pose
            needsRebuild = true
        }
    }

    mutating func keepOnly(_ ids: Set<Int>) {
        frames = frames.filter { ids.contains($0.key) }
        needsRebuild = true
    }

    mutating func snapshot(databaseDigest: String) -> FloorPlan {
        if needsRebuild {
            grid = FloorGrid()
            for frame in frames.values { grid.add(pose: frame.pose, offsets: frame.offsets) }
            needsRebuild = false
        }
        var result = grid.merged(with: FloorPlan(databaseDigest: databaseDigest))
        var tail: Keyframe?
        for id in frames.keys.sorted() {
            guard let frame = frames[id] else { continue }
            let point = frame.pose.position
            if let tail, frame.segment == tail.segment,
               hypot(point.x - tail.pose.position.x, point.y - tail.pose.position.y) < 2.5 {
                result.mapPath[result.mapPath.count - 1].append(point)
            } else {
                result.mapPath.append([point])
            }
            tail = frame
        }
        return result
    }
}
