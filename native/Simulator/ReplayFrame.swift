import Foundation
import ImageIO
import simd

struct ReplayFrame: Decodable {
    let time: Double
    let x, y, z: Double
    let rotation: [Double]
    let image, depth: String

    func observe(folder: URL) -> (pose: SurveyPose, hits: [SIMD2<Double>])? {
        guard rotation.count == 4,
              let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(depth) as CFURL, nil),
              let buffer = CGImageSourceCreateImageAtIndex(source, 0, nil),
              buffer.width == 640, buffer.height == 480,
              buffer.bitsPerPixel == 16, buffer.bitsPerComponent == 16,
              let data = buffer.dataProvider?.data else { return nil }
        let camera = simd_quatd(ix: rotation[0], iy: rotation[1], iz: rotation[2], r: rotation[3]).normalized
        let tumToMap = simd_double3x3(columns: (SIMD3(0, 1, 0), SIMD3(-1, 0, 0), SIMD3(0, 0, 1)))
        let basis = tumToMap * simd_double3x3(camera)
        let translation = tumToMap * SIMD3(x, y, z)
        guard let pose = SurveyPose(translation, heading: atan2(basis[2, 1], basis[2, 0])) else { return nil }
        var matrix = [Float]()
        for row in 0..<3 {
            for column in 0..<3 { matrix.append(Float(basis[column, row])) }
            matrix.append(Float(translation[row]))
        }
        let littleEndian = buffer.bitmapInfo.intersection(.byteOrderMask) == .byteOrder16Little
        let bytes = CFDataGetBytePtr(data)!
        let hits = WallSlice.extract(width: 640, height: 480,
            intrinsics: .init(fx: 517.3, fy: 516.5, cx: 318.6, cy: 255.3),
            opticalToMap: matrix, anchor: pose) { column, row in
                let index = row * buffer.bytesPerRow + column * 2
                let high = Int(bytes[index + (littleEndian ? 1 : 0)])
                let low = Int(bytes[index + (littleEndian ? 0 : 1)])
                return Double(high * 256 + low) / 5000
            }
        return (pose, hits)
    }
}
