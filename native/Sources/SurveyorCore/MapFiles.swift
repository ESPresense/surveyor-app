import CryptoKit
import Foundation

struct MapFiles: Sendable {
    let database: URL
    let digest: String

    var floorPlanURL: URL { database.appendingPathExtension("floorplan.json") }
    private var alignmentURL: URL { database.appendingPathExtension("alignment.json") }

    init(database: URL) throws {
        self.database = database
        let file = try FileHandle(forReadingFrom: database)
        defer { try? file.close() }
        var hasher = SHA256()
        while let bytes = try file.read(upToCount: 1_048_576), !bytes.isEmpty {
            hasher.update(data: bytes)
        }
        digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func readPlan() -> FloorPlan? {
        guard let data = try? Data(contentsOf: floorPlanURL, options: .mappedIfSafe),
              data.count <= 16_777_216,
              let plan = try? JSONDecoder().decode(FloorPlan.self, from: data),
              plan.isValid(for: digest) else { return nil }
        return plan
    }

    func alignment() throws -> HouseAlignment? {
        guard FileManager.default.fileExists(atPath: alignmentURL.path) else { return nil }
        let value = try JSONDecoder().decode(HouseAlignment.self, from: Data(contentsOf: alignmentURL))
        try value.validate(databaseDigest: digest)
        return value
    }

    func save(_ plan: FloorPlan) throws {
        guard plan.isValid(for: digest) else { throw HouseAlignment.AlignmentError.incompatible }
        let identity = ["databaseSHA256": digest, "inputFrame": FloorPlan.frame]
        let encoder = JSONEncoder()
        try encoder.encode(identity).write(to: database.appendingPathExtension("identity.json"), options: .atomic)
        try encoder.encode(plan).write(to: floorPlanURL, options: .atomic)
    }
}
