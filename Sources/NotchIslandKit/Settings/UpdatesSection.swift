import SwiftUI

/// Version, the automatic-check switch, "Check now" and a download link when a newer
/// release is out.
struct UpdatesSection: View {
    @ObservedObject var updates: UpdateService
    @ObservedObject var settings: AppSettings

    var body: some View {
        Section("Updates") {
            LabeledContent("Version", value: versionText)
            Toggle("Check for updates automatically", isOn: $settings.checkForUpdates)
                .disabled(!updates.build.isRelease)
                .onChange(of: settings.checkForUpdates) { _, _ in updates.checkIfDue() }
            HStack {
                status
                Spacer()
                Button("Check Now", action: updates.checkNow)
                    .disabled(updates.status == .checking)
            }
        }
    }

    private var versionText: String {
        let version = updates.build.version?.description ?? "Unknown"
        return updates.build.isRelease ? version : version + " (built from source)"
    }

    @ViewBuilder private var status: some View {
        switch updates.status {
        case .idle:
            Text(updates.build.isRelease ? "Checks once a day" : "Builds from source check only when asked")
                .foregroundStyle(.secondary)
        case .checking:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Checking…").foregroundStyle(.secondary)
            }
        case .upToDate:
            Text("NotchIsland is up to date").foregroundStyle(.secondary)
        case .failed:
            Text("Couldn't check for updates").foregroundStyle(.orange)
        case .available(let release):
            HStack(spacing: 6) {
                Text("\(release.version.description) is available")
                Button("Download", action: updates.openDownloadPage)
                    .buttonStyle(.link)
            }
        }
    }
}
