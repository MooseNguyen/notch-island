import Foundation

enum HUDKind: Equatable {
    case volume(Float, muted: Bool)
    case brightness(Float)
}

/// Shows volume and brightness changes on the notch for a moment.
final class HUDService: ObservableObject {
    @Published private(set) var visible: HUDKind?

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
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.visible = nil }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.visibleSeconds, execute: work)
    }
}
