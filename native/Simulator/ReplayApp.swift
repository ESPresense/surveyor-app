import SwiftUI

struct ReplayFrame: Decodable {
    let time: Double
    let x: Double
    let y: Double
    let z: Double
    let image: String
}

@main
struct SurveyorReplayApp: App {
    var body: some Scene { WindowGroup { ReplayView() } }
}

struct ReplayView: View {
    private let folder = Bundle.main.bundleURL.appendingPathComponent("ReplayData")
    private let frames: [ReplayFrame]
    @State private var index = 0
    @State private var playing = false
    @State private var start = Date()
    @State private var offset = 0.0
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init() {
        let url = Bundle.main.bundleURL.appendingPathComponent("ReplayData/trajectory.json")
        frames = (try? JSONDecoder().decode([ReplayFrame].self, from: Data(contentsOf: url))) ?? []
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("SURVEYOR / REPLAY").font(.caption.monospaced()).foregroundStyle(.mint)
                Text("Recorded camera run").font(.largeTitle.bold())
                Text("TUM RGB-D · estimated by RTAB-Map on macOS").font(.subheadline).foregroundStyle(.secondary)
                if let frame = frames.indices.contains(index) ? frames[index] : nil {
                    if let image = UIImage(contentsOfFile: folder.appendingPathComponent(frame.image).path) {
                        Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    Text(String(format: "XYZ   %.3f   %.3f   %.3f m", frame.x, frame.y, frame.z))
                        .font(.system(.body, design: .monospaced)).accessibilityIdentifier("replay-position")
                    Canvas { context, size in
                        let xs = frames.map(\.x), ys = frames.map(\.y)
                        let minX = xs.min() ?? 0, maxX = xs.max() ?? 1
                        let minY = ys.min() ?? 0, maxY = ys.max() ?? 1
                        let scale = min((size.width-24)/max(maxX-minX,0.1), (size.height-24)/max(maxY-minY,0.1))
                        func point(_ f: ReplayFrame) -> CGPoint {
                            CGPoint(x: 12+(f.x-minX)*scale, y: size.height-12-(f.y-minY)*scale)
                        }
                        var path = Path()
                        for (i, f) in frames.prefix(index+1).enumerated() {
                            if i == 0 { path.move(to: point(f)) } else { path.addLine(to: point(f)) }
                        }
                        context.stroke(path, with: .color(.mint), lineWidth: 3)
                        let p = point(frame)
                        context.fill(Path(ellipseIn: CGRect(x:p.x-5,y:p.y-5,width:10,height:10)),with:.color(.white))
                    }.frame(height: 170).background(.white.opacity(0.04)).clipShape(RoundedRectangle(cornerRadius: 14))
                    Text("Estimated trajectory · X/Y projection").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button(playing ? "Pause" : "Play") {
                            if playing { offset += Date().timeIntervalSince(start) }
                            else { start = Date() }
                            playing.toggle()
                        }.buttonStyle(.borderedProminent).tint(.mint)
                        Button("Restart") { index=0; offset=0; start=Date(); playing=true }.buttonStyle(.bordered)
                        Spacer()
                        Text("\(index+1) / \(frames.count)").monospacedDigit()
                    }
                    Text(String(format: "Capture time %.2f s",frame.time-(frames.first?.time ?? 0))).font(.caption.monospaced())
                } else {
                    Text("No recorded trajectory bundled. Run scripts/replay/build_simulator.sh after the desktop replay.")
                }
                Text("Recorded results, not live SLAM. This view plays estimated poses and paired camera images. It does not simulate ARKit tracking or establish house-scale accuracy.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(24)
        }.background(Color(red:0.035,green:0.06,blue:0.07)).foregroundStyle(.white)
         .preferredColorScheme(.dark)
         .onReceive(timer) { _ in
            guard playing, let first=frames.first, let last=frames.last else { return }
            let elapsed=offset+Date().timeIntervalSince(start)
            while index+1 < frames.count && frames[index+1].time-first.time <= elapsed { index += 1 }
            if elapsed >= last.time-first.time { playing=false; offset=last.time-first.time }
         }
    }
}
