import SwiftUI

struct PositionStrip: View {
    let position: SIMD3<Double>?
    let speed: Double?
    var house: SIMD3<Double>?
    var houseUnits: String?

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                metric("X", value: position?.x)
                metric("Y", value: position?.y)
                metric("Z", value: position?.z)
                Divider().frame(height: 34)
                metric("Speed", value: speed, unit: "m/s")
            }
            if let house, let houseUnits {
                Text(String(format: "House XYZ   %.2f   %.2f   %.2f  %@", house.x, house.y, house.z, houseUnits))
                    .font(.subheadline.monospacedDigit().weight(.medium))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(.secondary)
            }
        }.accessibilityIdentifier("surveyor-position")
    }

    private func metric(_ label: String, value: Double?, unit: String = "m") -> some View {
        VStack(spacing: 4) {
            Text("\(label) · \(unit)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(value.map { String(format: "%.2f", $0) } ?? "—")
                .font(.title3.monospacedDigit().weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value.map { String(format: "%.2f %@", $0, unit) } ?? "Unavailable")
    }
}
