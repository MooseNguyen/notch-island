import AppKit
import SwiftUI

struct ToolsTabView: View {
    let model: NotchViewModel
    let clipboard: ClipboardService
    @ObservedObject var keepAwake: KeepAwake
    @ObservedObject var notes: QuickNoteService
    @ObservedObject var drafts: ToolDrafts
    let shortcuts: ShortcutsService
    @ObservedObject var microphone: MicrophoneService
    let onSettings: () -> Void

    @Environment(\.react) private var react
    @State private var pickedColor: String?

    var body: some View {
        if model.jsonExpanded {
            JSONEditor(drafts: drafts, clipboard: clipboard) { model.jsonExpanded = false }
        } else {
            launcher
        }
    }

    /// Tool buttons and pinned shortcuts above the note, both as wide as each other; Save and the file button on the side.
    private var launcher: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    toolButton(pickedColor ?? "Pick Color", symbol: "eyedropper", action: pickColor)
                        .help("Pick a colour on screen and copy its hex")
                    toolButton(keepAwake.isOn ? "Awake · On" : "Keep Awake", symbol: "cup.and.saucer.fill", isOn: keepAwake.isOn, action: keepAwake.toggle)
                        .help("Stop the Mac from sleeping")
                    toolButton(microphone.isMuted ? "Mic · Off" : "Mic", symbol: microphone.isMuted ? "mic.slash.fill" : "mic.fill",
                               isOn: microphone.isMuted, onColor: .red, action: microphone.toggle)
                        .help("Mute or unmute the microphone for every app (⌃⌥M)")
                    toolButton("JSON", symbol: "curlybraces") { model.jsonExpanded = true }
                        .help("Format, minify or compare JSON")
                    toolButton("Settings", symbol: "gearshape.fill", action: onSettings)
                }
                ShortcutsRow(shortcuts: shortcuts)
                PlaceholderEditor(text: $drafts.note, placeholder: "Quick note, saved to Apple Notes")
            }
            VStack(spacing: 8) {
                PillButton(title: notes.status == .saving ? "Saving…" : "Save", action: notes.save)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(notes.status == .saving || drafts.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .help("Save as a new note in the “\(AppleNotes.folder)” folder of Apple Notes (⌘↩)")
                CircleButton(symbol: "note.text", label: "Open Notes", action: AppleNotes.open)
                noteMessage
            }
            .frame(width: 80)
        }
        .onChange(of: notes.status) { _, status in
            switch status {
            case .saved: react(.saved)
            case .failed: react(.failed)
            case .idle, .saving: break
            }
        }
        .onDisappear(perform: notes.clearSaved)
    }

    @ViewBuilder private var noteMessage: some View {
        switch notes.status {
        case .idle, .saving: EmptyView()
        case .saved: message("Saved")
        case .failed(.denied): AutomationNotice().multilineTextAlignment(.center)
        case .failed(.timedOut): message("Notes didn’t answer. Look there before saving again.")
        case .failed(.notRunning): message("Couldn’t open Notes.")
        case .failed(.failed): message("Couldn’t save the note.")
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(Theme.secondaryText)
            .multilineTextAlignment(.center)
    }

    private func toolButton(_ title: String, symbol: String, isOn: Bool = false, onColor: Color = Theme.accent, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isOn ? onColor : Theme.controlFill)
                )
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func pickColor() {
        NSColorSampler().show { color in
            guard let rgb = color?.usingColorSpace(.sRGB) else { return }
            let hex = ColorHex.string(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
            clipboard.copy(text: hex)
            pickedColor = "\(hex) copied"
        }
    }
}

/// Full-size JSON editor. Pretty and Minify: input on the left, live output on the right.
/// Compare: two inputs, then their differences.
private struct JSONEditor: View {
    @ObservedObject var drafts: ToolDrafts
    let clipboard: ClipboardService
    let onBack: () -> Void
    @State private var status: String?

    private var result: Result<String, JSONToolError>? {
        guard !drafts.json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return JSONTool.format(drafts.json, mode: drafts.jsonMode == .minify ? .minify : .pretty)
    }

    private var output: String? {
        if case .success(let text) = result { return text }
        return nil
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                PillButton(title: "JSON", symbol: "chevron.left", action: onBack)
                    .help("Back to Tools")
                SegmentedPills(options: ToolDrafts.JSONMode.allCases, selection: $drafts.jsonMode, title: \.title)
                Spacer()
                if drafts.jsonMode != .compare {
                    if let status {
                        Text(status).font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
                    }
                    PillButton(title: "Paste", symbol: "doc.on.clipboard") {
                        drafts.json = NSPasteboard.general.string(forType: .string) ?? drafts.json
                        status = nil
                    }
                    PillButton(title: "Clear", symbol: "xmark.circle") {
                        drafts.json = ""
                        status = nil
                    }
                    PillButton(title: "Copy", symbol: "doc.on.doc") {
                        guard let output else { return }
                        clipboard.copy(text: output)
                        status = "Copied"
                    }
                    .disabled(output == nil)
                }
            }

            if drafts.jsonMode == .compare {
                JSONCompareView(drafts: drafts)
            } else {
                HStack(spacing: 10) {
                    PlaceholderEditor(text: $drafts.json, placeholder: "Paste or type JSON here", monospaced: true)
                    ScrollView {
                        outputText
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(10)
                    }
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cardFill))
                }
            }
        }
        .onChange(of: drafts.json) { _, _ in
            status = nil
            drafts.comparison = nil
        }
        .onChange(of: drafts.otherJSON) { _, _ in drafts.comparison = nil }
    }

    @ViewBuilder private var outputText: some View {
        switch result {
        case .none:
            Text("Formatted JSON appears here.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
        case .success(let text):
            Text(text)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
        case .failure(let error):
            Text(error.message)
                .font(.system(size: 12))
                .foregroundStyle(.red)
        }
    }
}

/// Unsaved text in the Tools tab. Lives on the environment so closing the notch keeps it.
final class ToolDrafts: ObservableObject {
    @Published var note = ""
    @Published var json = ""
    /// The second text to compare; `json` is the first.
    @Published var otherJSON = ""
    @Published var jsonMode = JSONMode.pretty
    @Published var comparison: JSONComparison?

    enum JSONMode: CaseIterable {
        case pretty, minify, compare

        var title: String {
            switch self {
            case .pretty: return "Pretty"
            case .minify: return "Minify"
            case .compare: return "Compare"
            }
        }
    }
}
