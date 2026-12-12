import Foundation

typealias FloorCell = SIMD2<Int32>

struct FloorPlan: Codable, Sendable {
    static let frame = "rtabmap_z_up_meters"
    static let resolution = 0.08
    static let maximumCells = 250_000

    let version: Int
    let databaseSHA256: String
    let inputFrame: String
    let cellSizeMeters: Double
    var walls: Set<FloorCell>
    var observed: Set<FloorCell>
    var mapPath: [[SIMD3<Double>]]
    var lastWalk: [[SIMD3<Double>]]

    init(databaseDigest: String) {
        version = 1
        databaseSHA256 = databaseDigest
        inputFrame = Self.frame
        cellSizeMeters = Self.resolution
        walls = []
        observed = []
        mapPath = []
        lastWalk = []
    }

    func isValid(for digest: String) -> Bool {
        guard version == 1, databaseSHA256 == digest, inputFrame == Self.frame,
              cellSizeMeters == Self.resolution,
              walls.count + observed.count <= Self.maximumCells, walls.isDisjoint(with: observed),
              walls.allSatisfy(Self.inBounds), observed.allSatisfy(Self.inBounds) else { return false }
        for route in [mapPath, lastWalk] {
            guard route.count <= WalkTrail.maximumSamples,
                  route.reduce(0, { $0 + $1.count }) <= WalkTrail.maximumSamples,
                  route.allSatisfy({ !$0.isEmpty && $0.allSatisfy { SurveyPose($0, heading: 0) != nil } })
            else { return false }
        }
        return true
    }

    static func cell(at point: SIMD2<Double>) -> FloorCell {
        FloorCell(Int32(floor(point.x / resolution)), Int32(floor(point.y / resolution)))
    }

    private static func inBounds(_ cell: FloorCell) -> Bool {
        (-6400...6400).contains(cell.x) && (-6400...6400).contains(cell.y)
    }
}

struct FloorGrid {
    private struct Evidence {
        var hits = 0
        var misses = 0
    }

    private var votes = [FloorCell: Evidence]()
    private(set) var full = false

    mutating func add(pose: SurveyPose, offsets: [SIMD2<Double>]) {
        let start = FloorPlan.cell(at: pose.xy)
        var endpoints = Set<FloorCell>()
        var clear: Set<FloorCell> = [start]
        for offset in offsets {
            let end = FloorPlan.cell(at: pose.project(offset))
            guard endpoints.insert(end).inserted else { continue }
            let dx = end.x - start.x, dy = end.y - start.y
            let steps = max(abs(dx), abs(dy))
            guard steps > 2 else { continue }
            for index in 1..<(steps - 1) {
                clear.insert(FloorCell(start.x + dx * index / steps, start.y + dy * index / steps))
            }
        }
        for cell in endpoints {
            guard votes.count < FloorPlan.maximumCells || votes[cell] != nil else { full = true; continue }
            votes[cell, default: Evidence()].hits += 1
        }
        for cell in clear where !endpoints.contains(cell) {
            guard votes.count < FloorPlan.maximumCells || votes[cell] != nil else { full = true; continue }
            votes[cell, default: Evidence()].misses += 1
        }
    }

    func merged(with base: FloorPlan) -> FloorPlan {
        var plan = base
        for (cell, evidence) in votes where !plan.walls.contains(cell) {
            let known = plan.observed.contains(cell)
            guard known || plan.walls.count + plan.observed.count < FloorPlan.maximumCells else { continue }
            if evidence.hits >= 2 && evidence.hits * 3 > evidence.misses {
                plan.observed.remove(cell)
                plan.walls.insert(cell)
            } else if evidence.misses > 0 {
                plan.observed.insert(cell)
            }
        }
        return plan
    }
}
