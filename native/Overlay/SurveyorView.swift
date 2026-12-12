import SwiftUI

struct SurveyorView: View {
    @StateObject private var model = SurveyModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var naming = false
    @State private var title = ""
    @State private var library = false
    private var snapshot: SurveySnapshot { model.snapshot }
    private var active: Bool { model.mode != .idle }
    private var name: String {
        model.selected?.files.database.deletingPathExtension().lastPathComponent ?? "Surveyor"
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                header
                if geometry.size.width > geometry.size.height {
                    HStack(spacing: 0) {
                        floorPlan
                        controls.frame(width: min(350, geometry.size.width * 0.46))
                    }
                } else {
                    floorPlan
                    controls
                }
            }
            .onChange(of: geometry.size, initial: true) { _, size in model.updateLayout(size) }
        }
        .background(Color(uiColor: .systemBackground))
        .disabled(model.busy != nil)
        .overlay {
            if let busy = model.busy {
                ProgressView(busy).padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .sheet(isPresented: $library) { mapLibrary }
        .alert("Quick Map", isPresented: $naming) {
            TextField("Map name", text: $title)
            Button("Start mapping") { model.startMap(title) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Keep the camera level, about 1 m high. Walk through each room and return to where you started.")
        }
        .alert("Surveyor", isPresented: Binding(get: { model.message != nil },
            set: { if !$0 { model.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.message ?? "") }
        .onChange(of: scenePhase, initial: true) { _, phase in model.sceneChanged(phase) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            model.stop(reason: "iPhone memory is low.")
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "viewfinder.circle.fill").font(.title2).foregroundStyle(.blue)
            Text(model.mode == .mapping ? title : name).font(.headline).lineLimit(1)
            Spacer()
            if active {
                fix
            } else {
                if let map = model.selected {
                    ShareLink(item: map.files.floorPlanURL) {
                        Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
                    }.accessibilityLabel("Share floor plan")
                }
                Button { model.refresh(); library = true } label: {
                    Image(systemName: "folder").frame(width: 44, height: 44)
                }.accessibilityLabel("Saved maps").disabled(model.maps.isEmpty)
            }
        }.frame(minHeight: 50).padding(.horizontal, 16)
    }

    private var fix: some View {
        let label: String
        let color: Color
        switch snapshot.quality {
        case .unavailable: label = "Waiting"; color = .secondary
        case .searching: label = "Finding position"; color = .orange
        case .coasting: label = "Odometry only"; color = .orange
        case .localized: label = "Located"; color = .green
        case .mapping: label = "Mapping"; color = .blue
        }
        return HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.subheadline.weight(.semibold))
        }.fixedSize()
    }

    private var floorPlan: some View {
        FloorPlanView(drawing: snapshot.drawing, route: snapshot.route,
                      pose: snapshot.pose, quality: snapshot.quality, walking: model.mode == .walking)
            .id(model.mode == .mapping ? title : name)
            .overlay {
                if model.busy == nil && !active && model.selected == nil {
                    VStack(spacing: 12) {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                            .font(.system(size: 52)).foregroundStyle(.blue)
                        Text("Map your first floor").font(.title2.bold())
                        Text("Walk through each room once.\nThen use Live Walk to see your position.")
                            .multilineTextAlignment(.center).font(.subheadline).foregroundStyle(.secondary)
                    }.environment(\.colorScheme, .light).padding()
                }
            }
    }

    private var instruction: String {
        if let hint = snapshot.hint { return hint }
        switch snapshot.quality {
        case .mapping: return "Camera level · Walk back to your start to correct drift"
        case .localized: return "Live position · Filling gaps as you walk"
        case .coasting: return "Map updates paused · Look at a familiar doorway"
        case .searching: return "Face a doorway or a corner you already mapped"
        case .unavailable: return "Hold the phone level, about 1 m above the floor"
        }
    }

    private var controls: some View {
        VStack(spacing: 14) {
            if active {
                PositionStrip(position: snapshot.pose?.position, speed: snapshot.speed,
                              house: snapshot.house, houseUnits: snapshot.houseUnits)
                Text(instruction).font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                Button { model.stop() } label: {
                    Label(model.mode == .mapping ? "Save map" : "Finish walk", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent)
            } else {
                if model.selected != nil {
                    Text(snapshot.drawing.hasWalls ? "Start in a room you mapped." : "Path saved · Look at walls during Live Walk to fill gaps.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button { model.startWalk() } label: {
                        Label("Live Walk", systemImage: "location.fill").frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent)
                    newMap.buttonStyle(.bordered)
                } else {
                    newMap.buttonStyle(.borderedProminent)
                }
            }
        }
        .font(.headline).controlSize(.large).padding(.horizontal, 18).padding(.vertical, 16)
    }

    private var newMap: some View {
        Button {
            title = "Floor \(model.maps.count + 1)"
            naming = true
        } label: {
            Label("Quick Map", systemImage: "plus").frame(maxWidth: .infinity)
        }
    }

    private var mapLibrary: some View {
        NavigationStack {
            List(model.maps, id: \.self) { url in
                Button {
                    library = false
                    model.open(url)
                } label: {
                    HStack {
                        Image(systemName: "map")
                        VStack(alignment: .leading) {
                            Text(url.deletingPathExtension().lastPathComponent).foregroundStyle(.primary)
                            if let bytes = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                                Text(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if model.selected?.files.database == url { Image(systemName: "checkmark") }
                    }
                }
            }
            .navigationTitle("Saved maps")
            .toolbar { Button("Done") { library = false } }
        }
    }
}
