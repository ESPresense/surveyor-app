import Foundation

/// External matcher output. The input frame is the corrected SLAM camera frame
/// converted from OpenGL Y-up to (-z, -x, y), in meters. Matrix is column-major.
public struct HouseAlignment: Codable, Sendable {
    public let databaseSHA256: String
    public let inputFrame: String
    public let outputUnits: String
    public let mapToHouse: [Double]

    public func validate(databaseDigest: String) throws {
        guard databaseSHA256 == databaseDigest,
              inputFrame == "rtabmap_z_up_meters",
              !outputUnits.isEmpty, outputUnits.count <= 32,
              mapToHouse.count == 16, mapToHouse.allSatisfy(\.isFinite) else {
            throw AlignmentError.incompatible
        }
        let m = mapToHouse
        guard abs(m[3]) < 1e-8, abs(m[7]) < 1e-8,
              abs(m[11]) < 1e-8, abs(m[15] - 1) < 1e-8 else {
            throw AlignmentError.incompatible
        }
        let columns = [SIMD3(m[0], m[1], m[2]), SIMD3(m[4], m[5], m[6]), SIMD3(m[8], m[9], m[10])]
        func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { a.x*b.x + a.y*b.y + a.z*b.z }
        let scale2 = dot(columns[0], columns[0])
        guard scale2 > 1e-12,
              abs(dot(columns[1], columns[1]) - scale2) < scale2 * 1e-5,
              abs(dot(columns[2], columns[2]) - scale2) < scale2 * 1e-5,
              abs(dot(columns[0], columns[1])) < scale2 * 1e-5,
              abs(dot(columns[0], columns[2])) < scale2 * 1e-5,
              abs(dot(columns[1], columns[2])) < scale2 * 1e-5 else { throw AlignmentError.incompatible }
        let a = columns[0], b = columns[1], c = columns[2]
        let determinant = a.x*(b.y*c.z-b.z*c.y) - b.x*(a.y*c.z-a.z*c.y) + c.x*(a.y*b.z-a.z*b.y)
        guard determinant > 0 else { throw AlignmentError.incompatible }
    }

    /// Validate against the loaded database before calling this method.
    public func apply(to p: SIMD3<Double>) -> SIMD3<Double> {
        let m = mapToHouse
        return SIMD3(m[0]*p.x + m[4]*p.y + m[8]*p.z + m[12],
                     m[1]*p.x + m[5]*p.y + m[9]*p.z + m[13],
                     m[2]*p.x + m[6]*p.y + m[10]*p.z + m[14])
    }
    public enum AlignmentError: Error { case incompatible }
}
