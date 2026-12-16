import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var launchAtLogin: LaunchAtLogin
    let hotKeyAvailable: Bool
    let micHotKeyAvailable: Bool
    let plainTextHotKeyAvailable: Bool
    @ObservedObject var updates: UpdateService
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
                Toggle("Add new screenshots to the Tray", isOn: $settings.screenshotsToTray)
                LabeledContent("Toggle the notch", value: HotKey.toggleLabel(available: hotKeyAvailable))
                LabeledContent("Mute or unmute the microphone", value: HotKey.label("⌃⌥M", available: micHotKeyAvailable))
                LabeledContent("Strip formatting from the copied text", value: HotKey.label("⌃⌥V", available: plainTextHotKeyAvailable))
            }

            UpdatesSection(updates: updates, settings: settings)

            Section("Tabs") {
                ForEach(DockTab.allCases) { tab in
                    Toggle(isOn: Binding(
                        get: { settings.enabledTabs.contains(tab) },
                        set: { _ in settings.enabledTabs = DockTab.toggling(tab, in: settings.enabledTabs) }
                    )) {
                        Label(tab.title, systemImage: tab.symbol)
                    }
                    .disabled(settings.enabledTabs == [tab])
                }
            }

            Section("Timer") {
                Stepper("Focus: \(settings.focusMinutes) min", value: $settings.focusMinutes, in: 5...90, step: 5)
                Stepper("Break: \(settings.breakMinutes) min", value: $settings.breakMinutes, in: 1...30)
                Toggle("Play a sound when a timer phase ends", isOn: $settings.timerSound)
            }

            Section("Battery") {
                Toggle("Warn when a battery runs low or the Mac is charged", isOn: $settings.batteryAlerts)
                Stepper("Low battery at \(settings.batteryAlertPercent)%", value: $settings.batteryAlertPercent, in: 10...50, step: 5)
                    .disabled(!settings.batteryAlerts)
            }

            Section("Dev") {
                LabeledContent("Repositories folder") {
                    HStack {
                        Text(settings.devFolder)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Choose…", action: chooseDevFolder)
                    }
                }
                Toggle("Watch CI in the background", isOn: $settings.ciWatchInBackground)
                Text("Shows running builds on the closed notch and warns when one fails. Needs the GitHub CLI (gh).")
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

    /// Picks the folder the Dev tab scans. Folders inside Desktop or Documents make macOS
    /// ask for access the first time.
    private func chooseDevFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: settings.devFolder)
        panel.prompt = "Use Folder"
        if panel.runModal() == .OK, let url = panel.url {
            settings.devFolder = url.path
        }
    }
}

/// Hosts the settings form in a regular window.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let settings: AppSettings
    private let launchAtLogin = LaunchAtLogin()
    private let hotKeyAvailable: () -> Bool
    private let micHotKeyAvailable: () -> Bool
    private let plainTextHotKeyAvailable: () -> Bool
    private let updates: UpdateService
    /// The app in front before Settings opened; it gets the focus back on close.
    private var previousApp: NSRunningApplication?

    init(settings: AppSettings, updates: UpdateService, hotKeyAvailable: @escaping () -> Bool, micHotKeyAvailable: @escaping () -> Bool,
         plainTextHotKeyAvailable: @escaping () -> Bool) {
        self.settings = settings
        self.updates = updates
        self.hotKeyAvailable = hotKeyAvailable
        self.micHotKeyAvailable = micHotKeyAvailable
        self.plainTextHotKeyAvailable = plainTextHotKeyAvailable
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: SettingsView(settings: settings, launchAtLogin: launchAtLogin, hotKeyAvailable: hotKeyAvailable(), micHotKeyAvailable: micHotKeyAvailable(),
                                     plainTextHotKeyAvailable: plainTextHotKeyAvailable(), updates: updates)
            ))
            window.title = "NotchIsland Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        // The switch may have changed in System Settings since the window was last shown.
        launchAtLogin.refresh()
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
    }
}
