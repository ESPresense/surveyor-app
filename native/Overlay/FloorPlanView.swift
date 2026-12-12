import SwiftUI

struct PlanDrawing {
    let walls: Path
    let coverage: Path
    let mapPath: [[SIMD3<Double>]]
    let lastWalk: [[SIMD3<Double>]]
    let extent: CGRect
    let hasWalls: Bool

    init(_ plan: FloorPlan) {
        func layer(_ cells: Set<FloorCell>) -> Path {
            let unit = FloorPlan.resolution
            var path = Path()
            for cell in cells {
                path.addRect(CGRect(x: Double(cell.x) * unit, y: Double(cell.y) * unit,
                                    width: unit * 1.025, height: unit * 1.025))
            }
            return path
        }
        walls = layer(plan.walls)
        coverage = layer(plan.observed)
        mapPath = plan.mapPath
        lastWalk = plan.lastWalk
        hasWalls = !plan.walls.isEmpty
        var bounds = CGRect.null
        for path in [walls, coverage] where !path.isEmpty { bounds = bounds.union(path.boundingRect) }
        for segment in mapPath + lastWalk {
            for point in segment { bounds = bounds.union(CGRect(x: point.x, y: point.y, width: 0.01, height: 0.01)) }
        }
        extent = bounds.isNull ? CGRect(x: -2, y: -2, width: 4, height: 4) : bounds
    }

    static let empty = PlanDrawing(FloorPlan(databaseDigest: ""))
}

struct FloorPlanView: View {
    let drawing: PlanDrawing
    let route: [[SIMD3<Double>]]
    let pose: SurveyPose?
    let quality: FixQuality
    var walking = false
    @State private var following = false
    @State private var zoom = 1.0
    @State private var offset = CGSize.zero
    @GestureState private var pinch = 1.0
    @GestureState private var dragging = CGSize.zero
    private let ink = Color(red: 0.11, green: 0.19, blue: 0.24)
    private let blue = Color(red: 0.08, green: 0.36, blue: 0.96)
    private var hasContent: Bool {
        pose != nil || !route.isEmpty || !drawing.mapPath.isEmpty || !drawing.lastWalk.isEmpty ||
            drawing.hasWalls || !drawing.coverage.isEmpty
    }

    var body: some View {
        Canvas { context, size in draw(&context, size) }
            .background(Color(red: 0.955, green: 0.962, blue: 0.95))
            .contentShape(Rectangle())
            .gesture(DragGesture().updating($dragging) { value, state, _ in state = value.translation }
                .onEnded { value in
                    offset.width += value.translation.width
                    offset.height += value.translation.height
                })
            .simultaneousGesture(MagnifyGesture().updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { zoom = min(12, max(0.5, zoom * $0.magnification)) })
            .overlay(alignment: .bottomTrailing) {
                VStack(spacing: 10) {
                    if pose != nil {
                        Button {
                            following.toggle()
                            reset()
                        } label: {
                            Image(systemName: following ? "location.fill" : "location")
                                .frame(width: 44, height: 44)
                        }.accessibilityLabel(following ? "Stop following" : "Follow phone")
                            .foregroundStyle(following ? blue : ink)
                            .background(.white, in: Circle())
                    }
                    Button {
                        following = false
                        reset()
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel("Fit floor plan").foregroundStyle(ink)
                        .background(.white, in: Circle())
                }.font(.body.weight(.semibold)).shadow(color: ink.opacity(0.14), radius: 5, y: 2).padding(14)
                    .opacity(hasContent ? 1 : 0)
            }
            .allowsHitTesting(hasContent)
            .accessibilityHidden(!hasContent)
            .clipped()
            .accessibilityLabel("Overhead floor plan and walking path")
            .accessibilityIdentifier("surveyor-floor-plan")
    }

    private func reset() {
        zoom = 1
        offset = .zero
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        guard size.width > 50, size.height > 50 else { return }
        var bounds = drawing.extent
        if let pose { bounds = bounds.union(CGRect(x: pose.xy.x, y: pose.xy.y, width: 0.1, height: 0.1)) }
        let focus = following ? pose?.xy : nil
        let width = focus == nil ? max(4, bounds.width) : 6
        let height = focus == nil ? max(4, bounds.height) : 6
        let scale = min((size.width - 52) / width, (size.height - 64) / height) * min(12, max(0.5, zoom * pinch))
        guard scale > 0 else { return }
        let center = focus ?? SIMD2(bounds.midX, bounds.midY)
        let originX = size.width / 2 - center.x * scale + offset.width + dragging.width
        let originY = size.height / 2 + center.y * scale + offset.height + dragging.height
        let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale, tx: originX, ty: originY)
        func point(_ position: SIMD3<Double>) -> CGPoint {
            CGPoint(x: position.x, y: position.y).applying(transform)
        }
        let step = pow(2.0, ceil(log2(32 / scale)))
        let spacing = scale * step
        var grid = Path()
        for column in stride(from: originX.truncatingRemainder(dividingBy: spacing), through: size.width, by: spacing) {
            grid.move(to: CGPoint(x: column, y: 0))
            grid.addLine(to: CGPoint(x: column, y: size.height))
        }
        for row in stride(from: originY.truncatingRemainder(dividingBy: spacing), through: size.height, by: spacing) {
            grid.move(to: CGPoint(x: 0, y: row))
            grid.addLine(to: CGPoint(x: size.width, y: row))
        }
        context.stroke(grid, with: .color(ink.opacity(0.08)), lineWidth: 0.7)
        guard hasContent else { return }
        // Apply the viewport once instead of copying every cell path on each pose update.
        var map = context
        map.concatenate(transform)
        map.fill(drawing.coverage, with: .color(Color(red: 0.79, green: 0.89, blue: 0.86)),
                 style: FillStyle(antialiased: false))
        map.fill(drawing.walls, with: .color(ink))
        map.stroke(drawing.walls, with: .color(ink), lineWidth: 1.3 / scale)

        func path(_ segments: [[SIMD3<Double>]]) -> Path {
            var result = Path()
            for segment in segments {
                if let first = segment.first { result.move(to: point(first)) }
                for position in segment.dropFirst() { result.addLine(to: point(position)) }
            }
            return result
        }
        let walk = walking ? route : drawing.lastWalk
        let hasWalk = walking || !walk.isEmpty
        if hasWalk {
            context.stroke(path(drawing.mapPath), with: .color(ink.opacity(0.38)),
                           style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))
        }
        var active = path(hasWalk ? walk : drawing.mapPath)
        if !hasWalk && drawing.mapPath.isEmpty {
            active = path(route)
        } else if !hasWalk, let pose, let last = drawing.mapPath.last?.last,
                  hypot(pose.xy.x - last.x, pose.xy.y - last.y) < 1.5 {
            active.move(to: point(last))
            active.addLine(to: point(pose.position))
        }
        context.stroke(active, with: .color(.white.opacity(0.92)),
                       style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
        context.stroke(active, with: .color(blue),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        if let pose {
            let position = point(pose.position)
            let marker: Color = quality == .coasting ? .orange : blue
            var cone = Path()
            cone.move(to: position)
            cone.addArc(center: position, radius: 36, startAngle: .radians(-pose.heading - 0.48),
                        endAngle: .radians(-pose.heading + 0.48), clockwise: false)
            cone.closeSubpath()
            context.fill(cone, with: .color(marker.opacity(0.28)))
            let dot = Path(ellipseIn: CGRect(x: position.x - 8, y: position.y - 8, width: 16, height: 16))
            context.fill(dot, with: .color(marker))
            context.stroke(dot, with: .color(.white), lineWidth: 3)
        }
        let baseline = size.height - 20
        var ruler = Path()
        ruler.addLines([CGPoint(x: 18, y: baseline - 5), CGPoint(x: 18, y: baseline),
                        CGPoint(x: 18 + spacing, y: baseline), CGPoint(x: 18 + spacing, y: baseline - 5)])
        let scaleText = step < 1 ? String(format: "%.1f cm", step * 100) : String(format: "%.0f m", step)
        let label = Text(scaleText).font(.caption2.weight(.semibold)).foregroundStyle(ink)
        let backing = Path(roundedRect: CGRect(x: 9, y: baseline - 30, width: spacing + 18, height: 38), cornerRadius: 7)
        context.fill(backing, with: .color(.white.opacity(0.88)))
        context.stroke(ruler, with: .color(ink), lineWidth: 1.5)
        context.draw(label, at: CGPoint(x: 18 + spacing / 2, y: baseline - 18))
    }
}
