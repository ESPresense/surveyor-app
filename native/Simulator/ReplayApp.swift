import Combine
import SwiftUI

@main
struct SurveyorReplayApp: App {
    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.arguments.contains("--two-rooms") {
                ProjectionCheck()
            } else {
                ReplayView()
            }
        }
    }
}

struct ProjectionCheck: View {
    private let before: PlanDrawing
    private let after: PlanDrawing
    @State private var showFill = !ProcessInfo.processInfo.arguments.contains("--before")

    init() {
        let initial = TwoRoomScan.quickMap()
        before = PlanDrawing(initial)
        after = PlanDrawing(TwoRoomScan.fill(initial))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "viewfinder.circle.fill").font(.title2).foregroundStyle(.blue)
                Text("Surveyor").font(.headline)
                Spacer()
                Text("SYNTHETIC TEST").font(.caption.bold()).foregroundStyle(.orange)
            }.padding()
            FloorPlanView(drawing: showFill ? after : before, route: [], pose: nil, quality: .unavailable)
            VStack(spacing: 14) {
                Picker("Pass", selection: $showFill) {
                    Text("Quick Map").tag(false)
                    Text("After fill").tag(true)
                }.pickerStyle(.segmented)
                Text("8 × 5 m  ·  Two rooms  ·  1 m doorway").font(.headline)
                Text("Synthetic depth projection with known camera positions. No live tracking or SLAM.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }.padding()
        }
    }
}

struct ReplayView: View {
    private let folder = Bundle.main.bundleURL.appendingPathComponent("ReplayData")
    private let frames: [ReplayFrame]
    @State private var processed = 0
    @State private var playing = true
    @State private var start = Date()
    @State private var offset = 0.0
    @State private var map = MapKeyframes()
    @State private var drawing = PlanDrawing.empty
    @State private var pose: SurveyPose?
    @State private var problem: String?
    @State private var wallCount = 0
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init() {
        let url = folder.appendingPathComponent("trajectory.json")
        frames = (try? JSONDecoder().decode([ReplayFrame].self, from: Data(contentsOf: url))) ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "viewfinder.circle.fill").font(.title2).foregroundStyle(.blue)
                Text("Surveyor").font(.headline)
                Spacer()
                Text("RECORDED REPLAY").font(.caption.bold()).foregroundStyle(.orange)
            }.padding()
            FloorPlanView(drawing: drawing, route: [], pose: pose, quality: .mapping)
                .overlay(alignment: .topLeading) {
                    if processed > 0, let image = UIImage(contentsOfFile: folder.appendingPathComponent(frames[processed-1].image).path) {
                        Image(uiImage: image).resizable().scaledToFit().frame(width: 108)
                            .clipShape(RoundedRectangle(cornerRadius: 10)).padding(14)
                    }
                }
            VStack(spacing: 14) {
                PositionStrip(position: pose?.position, speed: nil)
                if let problem {
                    Text(problem).foregroundStyle(.red)
                } else {
                    Text("TUM RGB-D  ·  \(processed) / \(frames.count) poses  ·  \(wallCount) wall cells")
                        .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }
                HStack {
                    Button(playing ? "Pause" : "Play") {
                        if playing { offset += Date().timeIntervalSince(start) } else { start = Date() }
                        playing.toggle()
                    }.buttonStyle(.borderedProminent).disabled(processed == frames.count)
                    Button("Restart") {
                        map = MapKeyframes()
                        processed = 0
                        start = Date()
                        offset = 0
                        playing = true
                    }.buttonStyle(.bordered)
                    Spacer()
                    Button("Show all") { advance(to: .infinity) }.buttonStyle(.bordered)
                }
                Text("Recorded depth with desktop SLAM estimates. No live tracking or ARKit speed.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }.padding()
        }
        .onReceive(timer) { _ in
            if playing { advance(to: offset + Date().timeIntervalSince(start)) }
        }
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("--show-all") { advance(to: .infinity) }
        }
    }

    private func advance(to elapsed: TimeInterval) {
        guard let first = frames.first else { problem = "No recorded sequence bundled."; return }
        let old = processed
        while processed < frames.count && frames[processed].time - first.time <= elapsed {
            guard let sample = frames[processed].observe(folder: folder) else {
                problem = "Couldn’t decode depth at frame \(processed + 1)."
                playing = false
                return
            }
            pose = sample.pose
            processed += 1
            map.add(id: processed, pose: sample.pose, offsets: sample.hits)
        }
        if processed != old {
            let plan = map.snapshot(databaseDigest: "")
            wallCount = plan.walls.count
            drawing = PlanDrawing(plan)
        }
        if processed == frames.count { playing = false }
    }
}
