import XCTest
@testable import SurveyorCore
final class CoordinatesTests: XCTestCase {
    func testUpstreamDisplayBasisReturnsToExportedMapBasis() {
        let map = SIMD3<Double>(2, 3, 4)
        // opengl_world_T_rtabmap_world from pinned upstream util.h.
        let display = SIMD3(-map.y, map.z, -map.x)
        XCTAssertEqual(Coordinates.rtabmapFromOpenGL(display), map)
    }
}
