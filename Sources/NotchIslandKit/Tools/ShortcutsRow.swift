import SwiftUI

/// Pinned shortcuts as buttons (click to run) and an "All Shortcuts" menu to run, pin or
/// unpin any of them.
struct ShortcutsRow: View {
    @ObservedObject var shortcuts: ShortcutsService

    var body: some View {
        HStack(spacing: 8) {
            if let items = shortcuts.items {
                if items.isEmpty {
                    emptyState
                } else {
                    ForEach(shortcuts.pinned) { item in pinnedButton(item) }
                    if shortcuts.pinned.isEmpty {
                        hint("Pin shortcuts from the menu to run them in one click")
                    }
                    Spacer(minLength: 0)
                    if let failure = shortcuts.failure {
                        hint(failure).foregroundStyle(.orange)
                    }
                    allMenu(items)
                }
            } else {
                hint("Loading shortcuts…")
                Spacer(minLength: 0)
            }
        }
        .frame(height: 32)
        .onAppear(perform: shortcuts.reload)
    }

    private var emptyState: some View {
        HStack(spacing: 8) {
            hint("No shortcuts yet. Make one in the Shortcuts app and it shows up here.")
            Spacer(minLength: 0)
            PillButton(title: "Open Shortcuts", action: shortcuts.openShortcutsApp)
        }
    }

    private func pinnedButton(_ item: ShortcutItem) -> some View {
        let isRunning = shortcuts.running.contains(item.id)
        return Button { shortcuts.run(item) } label: {
            HStack(spacing: 6) {
                if isRunning {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 14, height: 14)
                } else {
                    Image(systemName: "square.2.layers.3d.fill").foregroundStyle(.pink)
                }
                Text(item.name).lineLimit(1).truncationMode(.tail)
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .frame(maxWidth: 170, minHeight: 32, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.controlFill))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(isRunning)
        .help(isRunning ? "Running…" : "Run “" + item.name + "”")
        .accessibilityLabel("Run " + item.name)
        .contextMenu {
            Button("Unpin") { shortcuts.togglePin(item) }
        }
    }

    private func allMenu(_ items: [ShortcutItem]) -> some View {
        Menu {
            ForEach(items) { item in
                Menu(item.name) {
                    Button("Run") { shortcuts.run(item) }
                        .disabled(shortcuts.running.contains(item.id))
                    if shortcuts.isPinned(item) {
                        Button("Unpin") { shortcuts.togglePin(item) }
                    } else {
                        Button("Pin") { shortcuts.togglePin(item) }
                            .disabled(!shortcuts.canPinMore)
                    }
                }
            }
            Divider()
            Button("Open Shortcuts…", action: shortcuts.openShortcutsApp)
        } label: {
            Label("All Shortcuts", systemImage: "square.2.layers.3d")
                .font(.system(size: 12, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Run, pin or unpin a shortcut (up to " + String(ShortcutPins.limit) + " pins)")
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(1)
            .truncationMode(.tail)
    }
}
