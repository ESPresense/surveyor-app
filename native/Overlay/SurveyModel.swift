import AVFoundation
import SwiftUI

@MainActor
final class SurveyModel: ObservableObject {
    enum Mode { case idle, mapping, walking }
    @Published private(set) var mode: Mode = .idle
    @Published private(set) var snapshot = SurveySnapshot()
    @Published private(set) var maps = [URL]()
    @Published private(set) var selected: SavedSurvey?
    @Published private(set) var busy: String?
    @Published var message: String?
    private let capture = SurveyCapture()
    private let directory = URL.documentsDirectory
    private var background = UIBackgroundTaskIdentifier.invalid
    private var inBackground = false
    private var started = false

    init() {
        capture.onSnapshot = { [weak self] snapshot in
            DispatchQueue.main.async {
                guard let self, self.mode != .idle, self.busy == nil else { return }
                self.snapshot = snapshot
            }
        }
        capture.onStop = { [weak self] reason in
            DispatchQueue.main.async { self?.stop(reason: reason) }
        }
    }

    func updateLayout(_ size: CGSize) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        let orientation = scene.interfaceOrientation
        capture.queue.async { [capture] in capture.layout(orientation: orientation, viewport: size) }
    }

    func refresh() {
        let contents = (try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        maps = contents.filter { $0.pathExtension == "db" && $0.lastPathComponent != "rtabmap.tmp.recovery.db" }
            .sorted { $0.modified > $1.modified }
        if let selected, !maps.contains(selected.files.database) { self.selected = nil; snapshot = SurveySnapshot() }
        if !started {
            started = true
            if let url = maps.first { open(url) }
        }
    }

    func open(_ url: URL) {
        guard mode == .idle, busy == nil else { return }
        busy = "Opening floor plan…"
        selected = nil
        snapshot = SurveySnapshot()
        capture.queue.async { [capture, weak self] in
            let result = Result { try capture.load(url) }
            DispatchQueue.main.async { self?.show(result) }
        }
    }

    func sceneChanged(_ phase: ScenePhase) {
        inBackground = phase == .background
        if inBackground {
            stop(reason: "Capture stopped when Surveyor went into the background.")
        } else if phase == .active, mode == .idle {
            refresh()
        }
    }

    func startMap(_ name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !title.hasPrefix("."), !title.contains("/"), !title.contains(":"),
              title.utf8.count < 160 else { message = "Enter a short map name without / or :."; return }
        let url = directory.appendingPathComponent(title).appendingPathExtension("db")
        guard !FileManager.default.fileExists(atPath: url.path) else {
            message = "A map with this name already exists. Choose another name."
            return
        }
        start(url, base: nil)
    }

    func startWalk() {
        if let selected { start(selected.files.database, base: selected) }
    }

    private func start(_ url: URL, base: SavedSurvey?) {
        guard mode == .idle, busy == nil else { return }
        busy = base == nil ? "Starting Quick Map…" : "Loading saved map…"
        Task {
            guard await AVCaptureDevice.requestAccess(for: .video), !inBackground else {
                busy = nil
                message = CaptureError.camera.localizedDescription
                return
            }
            capture.queue.async { [capture, self] in
                let result = Result { try capture.begin(url: url, base: base) }
                DispatchQueue.main.async {
                    self.busy = nil
                    switch result {
                    case .success:
                        self.snapshot = SurveySnapshot()
                        if let base { self.snapshot.drawing = PlanDrawing(base.plan) }
                        self.mode = base == nil ? .mapping : .walking
                        UIApplication.shared.isIdleTimerDisabled = true
                        if self.inBackground { self.stop() }
                    case .failure(let error):
                        self.message = error.localizedDescription
                        if case CaptureError.changed = error { self.selected = nil; self.snapshot = SurveySnapshot() }
                    }
                }
            }
        }
    }

    func stop(reason: String? = nil) {
        guard mode != .idle, busy == nil else { return }
        busy = mode == .mapping ? "Saving map…" : "Saving walk…"
        UIApplication.shared.isIdleTimerDisabled = false
        background = UIApplication.shared.beginBackgroundTask(withName: "Save survey") { [weak self] in
            self?.endBackgroundTask()
        }
        let noMatch = mode == .walking && snapshot.route.isEmpty
        capture.queue.async { [capture, weak self] in
            let result = Result { try capture.finish() }
            DispatchQueue.main.async {
                guard let self else { return }
                self.show(result)
                self.refresh()
                self.endBackgroundTask()
                if case .success = result {
                    if noMatch {
                        self.message = "No position was confirmed. Start again facing a doorway you mapped."
                    } else if let reason {
                        self.message = "\(reason) Your progress was saved."
                    }
                } else if let reason {
                    self.message = reason + "\n" + (self.message ?? "Couldn’t save the floor plan.")
                }
            }
        }
    }

    private func endBackgroundTask() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }

    private func show(_ result: Result<SavedSurvey, Error>) {
        busy = nil
        mode = .idle
        snapshot = SurveySnapshot()
        switch result {
        case .success(let map):
            selected = map
            snapshot.drawing = PlanDrawing(map.plan)
            if map.alignmentInvalid { message = "House alignment is invalid for this map. Showing map coordinates." }
        case .failure(let error):
            selected = nil
            message = error.localizedDescription
        }
    }
}

private extension URL {
    var modified: Date {
        (try? resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
}
