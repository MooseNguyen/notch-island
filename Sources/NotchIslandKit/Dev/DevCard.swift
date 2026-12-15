import SwiftUI

/// The Island's summary of the Dev tab: the first listening ports and the most recently
/// changed repository. The arrow opens the full Dev tab.
struct DevCard: View {
    @ObservedObject var service: DevService
    let onOpenDev: () -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    CardTitle(text: "Dev", symbol: "chevron.left.forwardslash.chevron.right")
                    Spacer()
                    Text(verbatim: String(service.ports.count) + (service.ports.count == 1 ? " port" : " ports"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                    IconButton(symbol: "arrow.up.right.square", label: "Open the Dev tab", action: onOpenDev)
                }
                HStack(alignment: .top, spacing: 10) {
                    ports
                        .frame(width: 200, alignment: .topLeading)
                    Divider().overlay(Color.white.opacity(0.15))
                    latestRepo
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .onAppear { service.setVisible(true) }
        .onDisappear { service.setVisible(false) }
    }

    @ViewBuilder private var ports: some View {
        if service.ports.isEmpty {
            Text("No listening ports")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(service.ports.prefix(IslandWidgetKind.devCardPortLimit)) { port in
                    let link = "Open localhost" + port.portLabel
                    Button { service.openInBrowser(port) } label: {
                        HStack(spacing: 6) {
                            Text(verbatim: port.portLabel)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .frame(width: 56, alignment: .leading)
                            Text(port.command)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.secondaryText)
                                .lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(link)
                    .accessibilityLabel(link + ", " + port.command)
                }
            }
        }
    }

    @ViewBuilder private var latestRepo: some View {
        if let repo = service.repos.first {
            VStack(alignment: .leading, spacing: 4) {
                Text(repo.name)
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    RepoBadges(repo: repo)
                }
                Text(repo.commitLine)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(2)
            }
        } else {
            Text(service.folderExists ? "No repositories" : "Dev folder not found")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
        }
    }
}
