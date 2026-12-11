import XCTest
@testable import SurveyorCore
final class HouseAlignmentTests: XCTestCase {
    func testDirectionColumnLayoutScaleAndHeight() throws {
        let alignment = HouseAlignment(databaseSHA256: "map-a", inputFrame: "rtabmap_z_up_meters", outputUnits: "drawing-units",
            mapToHouse: [0,2,0,0, -2,0,0,0, 0,0,2,0, 10,20,3,1])
        try alignment.validate(databaseDigest: "map-a")
        XCTAssertEqual(alignment.apply(to: SIMD3(1,2,4)), SIMD3(6,22,11))
    }
    func testRejectsWrongMapAndMalformedMatrices() {
        let identity = [1.0,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]
        let good = HouseAlignment(databaseSHA256: "a", inputFrame: "rtabmap_z_up_meters", outputUnits: "m", mapToHouse: identity)
        XCTAssertThrowsError(try good.validate(databaseDigest: "b"))
        for matrix in [[], [Double](repeating: 0, count: 16), identity.enumerated().map { $0.offset == 0 ? Double.nan : $0.element },
                       [-1.0,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1],
                       [1.0,0,0,0, 1,1,0,0, 0,0,1,0, 0,0,0,1]] {
            XCTAssertThrowsError(try HouseAlignment(databaseSHA256: "a", inputFrame: "rtabmap_z_up_meters", outputUnits: "m", mapToHouse: matrix).validate(databaseDigest: "a"))
        }
    }
}
