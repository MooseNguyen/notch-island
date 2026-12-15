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
    @State private var dropZone: DropZone = .tray
    @State private var dropWidth: CGFloat = 0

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
                IslandEyes(model: model, activity: activities.current)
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
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { dropWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, width in dropWidth = width }
            }
        }
        .overlay {
            if dropTargeted {
                DropZonesOverlay(highlighted: dropZone)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], delegate: NotchDropDelegate(
            targeted: $dropTargeted,
            zone: $dropZone,
            width: dropWidth,
            onDrop: acceptDrop
        ))
    }

    /// The left half keeps the files in the Tray; the right half sends them with AirDrop.
    private func acceptDrop(_ providers: [NSItemProvider], zone: DropZone) {
        let group = DispatchGroup()
        var urls: [URL] = []
        let lock = NSLock()
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url {
                    lock.lock()
                    urls.append(url)
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            guard !urls.isEmpty else { return }
            switch zone {
            case .tray:
                environment.tray.add(urls)
                model.select(.tray)
            case .airDrop:
                environment.airDrop.send(urls)
            }
        }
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
