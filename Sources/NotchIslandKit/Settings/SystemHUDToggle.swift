import SwiftUI

/// The switch that hides the macOS overlay, with a hint while the permission is missing.
struct SystemHUDToggle: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var mediaKeys: MediaKeyInterceptor

    var body: some View {
        Toggle("Hide the macOS volume and brightness overlay", isOn: Binding(
            get: { settings.hidesSystemHUD },
            set: { hides in
                settings.hidesSystemHUD = hides
                if hides { mediaKeys.requestPermission() }
            }
        ))
        .disabled(!settings.hudEnabled)
        if mediaKeys.state == .needsPermission {
            HStack {
                Text("Allow NotchIsland in System Settings → Privacy & Security → Accessibility.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Open Accessibility") { mediaKeys.openSystemSettings() }
                    .controlSize(.small)
            }
        }
    }
}
