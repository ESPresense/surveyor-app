import Foundation

enum FixQuality: Equatable {
    case unavailable, mapping, searching, localized, coasting

    var canLocate: Bool { self == .mapping || self == .localized || self == .coasting }
    var canExtendPlan: Bool { self == .mapping || self == .localized }
}

struct Localization {
    let mapping: Bool
    private var lastFrame = -Double.infinity
    private var validSince = Double.infinity
    private var lastMatch = -Double.infinity

    init(mapping: Bool) { self.mapping = mapping }

    mutating func lost() {
        validSince = .infinity
        lastMatch = -.infinity
        lastFrame = -.infinity
    }

    mutating func update(time: Double, matchedAt: Double?) -> FixQuality {
        guard time.isFinite else { lost(); return .unavailable }
        if time <= lastFrame || time - lastFrame >= 0.5 { lost() }
        lastFrame = time
        validSince = min(time, validSince)
        if let stamp = matchedAt { match(at: stamp) }
        return quality(at: time)
    }

    mutating func match(at stamp: Double) {
        if stamp >= validSince, stamp <= lastFrame + 0.001 { lastMatch = max(stamp, lastMatch) }
    }

    func acceptsDepth(at stamp: Double) -> Bool {
        stamp >= validSince && stamp >= lastMatch && stamp <= lastFrame + 0.001 &&
            stamp - lastMatch < 2 && quality(at: lastFrame) == .localized
    }

    func quality(at time: Double) -> FixQuality {
        guard time.isFinite, time >= validSince, time - lastFrame < 0.5 else { return .unavailable }
        if mapping { return .mapping }
        if time - lastMatch < 2 { return .localized }
        if time - lastMatch < 10 { return .coasting }
        return .searching
    }
}
