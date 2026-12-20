import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var launchAtLogin: LaunchAtLogin
    let hotKeyAvailable: Bool
    let micHotKeyAvailable: Bool
    let plainTextHotKeyAvailable: Bool
    @ObservedObject var updates: UpdateService
    let mediaKeys: MediaKeyInterceptor
    @State private var newZone = ""
    @State private var zoneError: String?

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { launchAtLogin.setEnabled($0) }
                ))
                if let problem = launchAtLogin.problem {
                    HStack {
                        Text(problem.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if problem == .needsApproval {
                            Button("Open Login Items") { launchAtLogin.openSystemSettings() }
                                .controlSize(.small)
                        }
                    }
                }
                Toggle("Open when the pointer hovers the notch", isOn: $settings.openOnHover)
                Toggle("Show the notch on every display", isOn: $settings.showOnAllDisplays)
                Toggle("Show the face under the notch", isOn: $settings.eyesEnabled)
                Toggle("Animate copies and screenshots", isOn: $settings.captureAnimationsEnabled)
                Toggle("Show volume and brightness on the notch", isOn: $settings.hudEnabled)
                SystemHUDToggle(settings: settings, mediaKeys: mediaKeys)
                Toggle("Add new screenshots to the Tray", isOn: $settings.screenshotsToTray)
                LabeledContent("Toggle the notch", value: HotKey.toggleLabel(available: hotKeyAvailable))
                LabeledContent("Mute or unmute the microphone", value: HotKey.label("⌃⌥M", available: micHotKeyAvailable))
                LabeledContent("Strip formatting from the copied text", value: HotKey.label("⌃⌥V", available: plainTextHotKeyAvailable))
            }

            UpdatesSection(updates: updates, settings: settings)

            Section("Tabs") {
                ForEach(settings.tabOrder) { tab in
                    HStack {
                        Label(tab.title, systemImage: tab.symbol)
                        Spacer()
                        moveButton(tab, by: -1, symbol: "chevron.up", direction: "up")
                        moveButton(tab, by: 1, symbol: "chevron.down", direction: "down")
                        Toggle("Show \(tab.title)", isOn: Binding(
                            get: { settings.enabledTabs.contains(tab) },
                            set: { _ in
                                settings.enabledTabs = DockTab.toggling(tab, in: settings.enabledTabs, order: settings.tabOrder)
                            }
                        ))
                        .labelsHidden()
                        .disabled(settings.enabledTabs == [tab])
                    }
                }
                if settings.tabOrder != DockTab.allCases {
                    Button("Reset Order") { settings.tabOrder = DockTab.allCases }
                }
            }

            Section("Timer") {
                Stepper("Focus: \(settings.focusMinutes) min", value: $settings.focusMinutes, in: 5...90, step: 5)
                Stepper("Break: \(settings.breakMinutes) min", value: $settings.breakMinutes, in: 1...30)
                Toggle("Play a sound when a timer phase ends", isOn: $settings.timerSound)
                Toggle("Keep news back while you focus", isOn: $settings.quietFocus)
                Text("Builds, reviews, finished sessions, commands, downloads and updates are summed up when the focus ends or is paused. Claude needing an answer, meetings and low batteries still show.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Battery") {
                Toggle("Warn when a battery runs low or the Mac is charged", isOn: $settings.batteryAlerts)
                Stepper("Low battery at \(settings.batteryAlertPercent)%", value: $settings.batteryAlertPercent, in: 10...50, step: 5)
                    .disabled(!settings.batteryAlerts)
                Toggle("Tell when an app keeps the processor busy", isOn: $settings.busyAppAlerts)
                Text("About a whole core or more for 3 minutes on battery, or 10 when plugged in. At most once an hour for each app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Dev") {
                ForEach(settings.devFolders, id: \.self) { folder in
                    HStack {
                        Text(folder)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button {
                            settings.devFolders = DevFolders.removing(folder, from: settings.devFolders)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .disabled(settings.devFolders.count == 1)
                        .help(settings.devFolders.count == 1 ? "The Dev tab needs at least one folder" : "Stop scanning this folder")
                        .accessibilityLabel("Remove \(folder)")
                    }
                }
                Button("Add Folder…", action: addDevFolder)
                Text("Repositories directly inside these folders are listed, the 8 most recently changed in all.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Watch CI in the background", isOn: $settings.ciWatchInBackground)
                Text("Shows running builds on the closed notch and warns when one fails. Needs the GitHub CLI (gh).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Tell when a terminal command finishes", isOn: $settings.commandAlerts)
                Text("For commands that ran 30 seconds or more, while their terminal isn't in front.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Agents") {
                Toggle("Show agents beside the eyes", isOn: $settings.agentsBesideEyes)
                Text("A turning star on the closed notch while a Claude Code session on this Mac is working, and a yellow mark while one needs your answer.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Play a sound when one needs your answer", isOn: $settings.agentSound)
                    .disabled(!settings.agentsBesideEyes)
                Text("Once when it asks, and once more if there is no answer after 2 minutes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("World Clock") {
                ForEach(settings.worldClocks, id: \.self) { zone in
                    HStack {
                        Text(WorldClock.cityName(zone))
                        Text(zone).foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            settings.worldClocks.removeAll { $0 == zone }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(WorldClock.cityName(zone))")
                    }
                }
                HStack {
                    TextField("Time zone, e.g. Asia/Tokyo", text: $newZone)
                        .onSubmit(addZone)
                    Button("Add", action: addZone)
                        .disabled(newZone.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let zoneError {
                    Text(zoneError).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 560)
    }

    private func moveButton(_ tab: DockTab, by step: Int, symbol: String, direction: String) -> some View {
        let moved = DockTab.moving(tab, by: step, in: settings.tabOrder)
        return Button {
            settings.tabOrder = moved
        } label: {
            Image(systemName: symbol)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(moved == settings.tabOrder)
        .help("Move \(direction)")
        .accessibilityLabel("Move \(tab.title) \(direction)")
    }

    private func addZone() {
        let identifier = newZone.trimmingCharacters(in: .whitespaces)
        guard let zone = TimeZone(identifier: identifier) else {
            zoneError = "Unknown time zone. Use a name like Europe/Paris."
            return
        }
        if !settings.worldClocks.contains(zone.identifier) {
            settings.worldClocks.append(zone.identifier)
        }
        newZone = ""
        zoneError = nil
    }

    /// Adds a folder for the Dev tab to scan. Folders inside Desktop or Documents make macOS
    /// ask for access the first time.
    private func addDevFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = settings.devFolders.last.map { URL(fileURLWithPath: $0).deletingLastPathComponent() }
        panel.prompt = "Add Folder"
        if panel.runModal() == .OK, let url = panel.url {
            settings.devFolders = DevFolders.adding(url.path, to: settings.devFolders)
        }
    }
}

/// Hosts the settings form in a regular window, built when it is shown and dropped when it
/// closes, so the form takes no memory the rest of the time.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    /// Where the window was when it closed; it opens there again.
    private var lastFrame: NSRect?
    private let settings: AppSettings
    private let launchAtLogin = LaunchAtLogin()
    private let hotKeyAvailable: () -> Bool
    private let micHotKeyAvailable: () -> Bool
    private let plainTextHotKeyAvailable: () -> Bool
    private let updates: UpdateService
    private let mediaKeys: MediaKeyInterceptor
    /// The app in front before Settings opened; it gets the focus back on close.
    private var previousApp: NSRunningApplication?

    init(settings: AppSettings, updates: UpdateService, mediaKeys: MediaKeyInterceptor, hotKeyAvailable: @escaping () -> Bool, micHotKeyAvailable: @escaping () -> Bool,
         plainTextHotKeyAvailable: @escaping () -> Bool) {
        self.settings = settings
        self.updates = updates
        self.mediaKeys = mediaKeys
        self.hotKeyAvailable = hotKeyAvailable
        self.micHotKeyAvailable = micHotKeyAvailable
        self.plainTextHotKeyAvailable = plainTextHotKeyAvailable
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: SettingsView(settings: settings, launchAtLogin: launchAtLogin, hotKeyAvailable: hotKeyAvailable(), micHotKeyAvailable: micHotKeyAvailable(),
                                     plainTextHotKeyAvailable: plainTextHotKeyAvailable(), updates: updates, mediaKeys: mediaKeys)
            ))
            window.title = "NotchIsland Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            // Unless the display it was on is gone.
            if let lastFrame, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(lastFrame) }) {
                window.setFrameOrigin(lastFrame.origin)
            }
            self.window = window
        }
        // The switch may have changed in System Settings since the window was last shown.
        launchAtLogin.refresh()
        mediaKeys.checkSoon()
        let frontmost = NSWorkspace.shared.frontmostApplication
        if frontmost?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = frontmost
        }
        // Accessory apps must activate explicitly for their window to come forward.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        previousApp?.activate()
        previousApp = nil
        lastFrame = window?.frame
        // AppKit still uses the window until this returns.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window?.isVisible == false else { return }
            // AppKit keeps a closed window until the next one opens; take the form out of it.
            self.window?.contentViewController = nil
            self.window = nil
        }
    }
}
