import XCTest
@testable import SurveyorCore

final class MapFilesTests: XCTestCase {
    func testReplacingDatabaseAtSamePathRejectsGeometryAndTransform() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("sample.db")
        try Data("first".utf8).write(to: url)
        let original = try MapFiles(database: url)
        try original.save(FloorPlan(databaseDigest: original.digest))
        let transform = HouseAlignment(databaseSHA256: original.digest, inputFrame: FloorPlan.frame,
            outputUnits: "m", mapToHouse: [1,0,0,0, 0,1,0,0, 0,0,1,0, 10,0,0,1])
        try JSONEncoder().encode(transform).write(to: url.appendingPathExtension("alignment.json"))
        XCTAssertNotNil(original.readPlan())
        XCTAssertNotNil(try original.alignment())
        try Data("replacement".utf8).write(to: url)
        let replacement = try MapFiles(database: url)
        XCTAssertNil(replacement.readPlan())
        XCTAssertThrowsError(try replacement.alignment())
        XCTAssertThrowsError(try replacement.save(FloorPlan(databaseDigest: original.digest)))
    }
}
