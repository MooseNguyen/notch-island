import Foundation

enum HUDKind: Equatable {
    case volume(Float, muted: Bool)
    case brightness(Float)

    /// What the bars show: nothing while muted.
    var level: Float {
        switch self {
        case .volume(let level, let muted): return muted ? 0 : level
        case .brightness(let level): return level
        }
    }
}

/// Shows volume and brightness changes on the notch for a moment.
final class HUDService: ObservableObject {
    @Published private(set) var visible: HUDKind?
    /// Counts the changes shown, so each one sends a wave even when the level stays at its end.
    @Published private(set) var pulse = 0

    static let visibleSeconds: TimeInterval = 1.6
    static let brightnessPollInterval: TimeInterval = 0.3

    private let settings: AppSettings
    private let audio = SystemAudio()
    private var volumeFilter = ChangeFilter(threshold: 0.002)
    private var lastMuted: Bool?
    private var brightnessFilter = ChangeFilter(threshold: 0.03)
    private var brightnessTimer: Timer?
    private var hideWork: DispatchWorkItem?

    init(settings: AppSettings) {
        self.settings = settings
    }

    func start() {
        audio.start { [weak self] in self?.audioChanged() }
        _ = volumeFilter.feed(audio.volume ?? 0)
        lastMuted = audio.isMuted

        guard DisplayBrightness.isAvailable else { return }
        _ = brightnessFilter.feed(DisplayBrightness.builtInBrightness() ?? 0)
        brightnessTimer = Timer.scheduledTimer(withTimeInterval: Self.brightnessPollInterval, repeats: true) { [weak self] _ in
            self?.pollBrightness()
        }
        brightnessTimer?.tolerance = 0.1
    }

    deinit { brightnessTimer?.invalidate() }

    /// Applies a media key and shows the result.
    /// - Returns: false when the level can't be changed here, so macOS should get the key.
    func handle(_ event: MediaKeyEvent) -> Bool {
        switch event.key {
        case .volumeUp, .volumeDown:
            guard let current = audio.volume else { return false }
            let level = LevelStep.next(from: current, up: event.key == .volumeUp, fine: event.isFine)
            guard audio.setVolume(level) else { return false }
            if audio.isMuted { _ = audio.setMuted(false) }
            showHandledVolume(level, muted: audio.isMuted)
        case .mute:
            // Holding the key must not flicker between muted and not.
            if event.isRepeat { return true }
            let muted = !audio.isMuted
            guard audio.setMuted(muted) else { return false }
            showHandledVolume(audio.volume ?? 0, muted: muted)
        case .brightnessUp, .brightnessDown:
            guard let current = DisplayBrightness.builtInBrightness() else { return false }
            let level = LevelStep.next(from: current, up: event.key == .brightnessUp, fine: event.isFine)
            guard DisplayBrightness.setBuiltInBrightness(level) else { return false }
            _ = brightnessFilter.feed(level)
            show(.brightness(level))
        }
        return true
    }

    /// Records the level first, so the CoreAudio callback for our own change shows nothing new.
    private func showHandledVolume(_ level: Float, muted: Bool) {
        _ = volumeFilter.feed(level)
        lastMuted = muted
        show(.volume(level, muted: muted))
    }

    private func audioChanged() {
        guard let volume = audio.volume else { return }
        let muted = audio.isMuted
        let volumeChanged = volumeFilter.feed(volume)
        let muteChanged = muted != lastMuted
        lastMuted = muted
        if volumeChanged || muteChanged {
            show(.volume(volume, muted: muted))
        }
    }

    private func pollBrightness() {
        guard let level = DisplayBrightness.builtInBrightness(), brightnessFilter.feed(level) else { return }
        show(.brightness(level))
    }

    private func show(_ kind: HUDKind) {
        guard settings.hudEnabled else { return }
        visible = kind
        pulse += 1
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.visible = nil }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.visibleSeconds, execute: work)
    }
}
