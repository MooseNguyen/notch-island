import SwiftUI
import UniformTypeIdentifiers

/// The open dashboard: a header level with the notch, the eyes, a centred tab bar, then the tab.
struct OpenNotchContent: View {
    let model: NotchViewModel
    let environment: AppEnvironment
    let onSettings: () -> Void
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var activities: LiveActivityCenter
    @State private var dropTargeted = false

    init(model: NotchViewModel, environment: AppEnvironment, onSettings: @escaping () -> Void) {
        self.model = model
        self.environment = environment
        self.onSettings = onSettings
        _settings = ObservedObject(wrappedValue: environment.settings)
        _activities = ObservedObject(wrappedValue: environment.activities)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: model.notchSize.height)
            if settings.eyesEnabled {
                IslandEyes(model: model, capturing: activities.current?.isCapture ?? false)
            } else {
                Color.clear.frame(height: NotchMetrics.eyeBandHeight)
            }
            Spacer().frame(height: NotchMetrics.eyeSpacing)
            tabBar
                .frame(height: NotchMetrics.tabBarHeight)
            Spacer().frame(height: NotchMetrics.tabBarSpacing)
            TabContentView(model: model, environment: environment, onSettings: onSettings)
                .frame(width: model.contentSize.width, height: model.contentSize.height, alignment: .top)
                .clipped()
        }
        .foregroundStyle(.white)
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Color.white.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [6]))
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted, perform: acceptDrop)
    }

    /// Files dropped anywhere on the open notch go to the Tray.
    private func acceptDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }
        for provider in fileProviders {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                DispatchQueue.main.async {
                    environment.tray.add([url])
                    model.select(.tray)
                }
            }
        }
        return true
    }

    /// Lock and tab title on the left, settings on the right; the notch itself stays empty.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    model.isLocked.toggle()
                } label: {
                    Image(systemName: model.isLocked ? "lock.fill" : "lock.open")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(model.isLocked ? Theme.accent : .white.opacity(0.8))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.isLocked ? "Unlock: close when the pointer leaves" : "Lock: keep the notch open")
                .accessibilityLabel(model.isLocked ? "Unlock notch" : "Lock notch open")

                Text(model.selectedTab.title)
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 18)
            .frame(maxWidth: .infinity)

            Color.clear.frame(width: model.notchSize.width)

            HStack {
                Spacer(minLength: 0)
                IconButton(symbol: "gearshape.fill", label: "Settings", size: 12, action: onSettings)
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.trailing, 18)
            .frame(maxWidth: .infinity)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(settings.enabledTabs) { tab in
                let selected = tab == model.selectedTab
                Button {
                    model.select(tab)
                } label: {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(selected ? Theme.accent : Color.clear))
                        .foregroundStyle(selected ? .white : .white.opacity(0.75))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(tab.title)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
