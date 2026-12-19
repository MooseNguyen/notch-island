import SwiftUI

/// Where the comparison of the two JSON drafts stands. nil means they are being edited.
enum JSONComparison: Equatable {
    case running
    case done(JSONDiff)
    case failed(String)
}

/// Two JSON editors, A and B, and their differences side by side.
struct JSONCompareView: View {
    @ObservedObject var drafts: ToolDrafts
    @Environment(\.react) private var react
    /// The difference last jumped to, as an index in `JSONDiff.differences`.
    @State private var current: Int?

    var body: some View {
        switch drafts.comparison {
        case .running:
            ProgressView("Comparing…")
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .done(let diff):
            result(diff)
        case .failed(let message):
            VStack(spacing: 8) {
                editors
                HStack(spacing: 10) {
                    Text(message)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.red)
                        .lineLimit(2)
                    Spacer()
                    compareButton
                }
            }
        case nil:
            VStack(spacing: 8) {
                editors
                HStack(spacing: 10) {
                    Text("Key order and spacing don't count as differences.")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                    Spacer()
                    compareButton
                }
            }
        }
    }

    private var compareButton: some View {
        let ready = !isBlank(drafts.json) && !isBlank(drafts.otherJSON)
        return PillButton(title: "Compare", symbol: "arrow.left.arrow.right", tint: ready ? Theme.action : nil, action: compare)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!ready)
            .help("Compare A and B (⌘↩)")
    }

    private func isBlank(_ text: String) -> Bool {
        text.allSatisfy(\.isWhitespace)
    }

    private var editors: some View {
        HStack(spacing: 10) {
            editor("A", text: $drafts.json)
            editor("B", text: $drafts.otherJSON)
        }
    }

    private func editor(_ side: String, text: Binding<String>) -> some View {
        PlaceholderEditor(text: text, placeholder: "Paste or type JSON \(side) here", monospaced: true)
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 6) {
                    if text.wrappedValue.isEmpty {
                        PillButton(title: "Paste \(side)", symbol: "doc.on.clipboard") {
                            text.wrappedValue = NSPasteboard.general.string(forType: .string) ?? ""
                        }
                    } else {
                        CircleButton(symbol: "xmark", label: "Clear \(side)") { text.wrappedValue = "" }
                    }
                }
                .padding(8)
            }
    }

    private func compare() {
        guard drafts.comparison != .running else { return }
        drafts.comparison = .running
        current = nil
        let left = drafts.json, right = drafts.otherJSON
        Task {
            let result = await Task.detached(priority: .userInitiated) { JSONDiff.compare(left, right) }.value
            // Edited meanwhile (in the Pretty or Minify view): the result no longer applies.
            guard drafts.comparison == .running, drafts.json == left, drafts.otherJSON == right else { return }
            switch result {
            case .success(let diff):
                drafts.comparison = .done(diff)
            case .failure(let error):
                drafts.comparison = .failed(error.message)
                react(.failed)
            }
        }
    }

    // MARK: Result

    private func result(_ diff: JSONDiff) -> some View {
        ScrollViewReader { proxy in
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if diff.differences.isEmpty {
                        Label("A and B are the same", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Text(verbatim: String(diff.differences.count) + (diff.differences.count == 1 ? " difference" : " differences"))
                            .foregroundStyle(.red)
                        if let current {
                            Text(verbatim: String(current + 1) + " of " + String(diff.differences.count))
                                .foregroundStyle(Theme.secondaryText)
                                .monospacedDigit()
                        }
                    }
                    Spacer()
                    CircleButton(symbol: "chevron.up", label: "Previous difference") { jump(by: -1, in: diff, proxy) }
                        .disabled(diff.differences.isEmpty)
                    CircleButton(symbol: "chevron.down", label: "Next difference") { jump(by: 1, in: diff, proxy) }
                        .disabled(diff.differences.isEmpty)
                    PillButton(title: "Edit", symbol: "pencil") { drafts.comparison = nil }
                }
                .font(.system(size: 12, weight: .semibold))

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(diff.rows.indices, id: \.self) { index in
                            JSONDiffRow(row: diff.rows[index], numberWidth: numberWidth(diff))
                        }
                    }
                    .padding(.vertical, 8)
                }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cardFill))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    /// Wraps around at both ends.
    private func jump(by step: Int, in diff: JSONDiff, _ proxy: ScrollViewProxy) {
        let count = diff.differences.count
        guard count > 0 else { return }
        let next = current.map { ($0 + step + count) % count } ?? (step > 0 ? 0 : count - 1)
        current = next
        withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(diff.differences[next], anchor: .center) }
    }

    private func numberWidth(_ diff: JSONDiff) -> CGFloat {
        let digits = String(diff.rows.count).count
        return CGFloat(max(digits, 2)) * 7 + 4
    }
}

private struct JSONDiffRow: View {
    let row: JSONDiff.Row
    let numberWidth: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 1) {
            side(row.left, sign: "−", name: "A")
            side(row.right, sign: "+", name: "B")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func side(_ line: JSONDiff.Line?, sign: String, name: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(verbatim: line.map { String($0.number) } ?? "")
                .foregroundStyle(row.differs ? Color.red : Theme.secondaryText)
                .frame(width: numberWidth, alignment: .trailing)
            Text(verbatim: row.differs && line != nil ? sign : " ")
                .foregroundStyle(.red)
            Text(verbatim: line?.text ?? "")
                .foregroundStyle(row.differs ? Color(red: 1, green: 0.6, blue: 0.6) : .white)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(.vertical, 1.5)
        .padding(.trailing, 8)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(background(hasLine: line != nil))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.map { "\(name) line \($0.number)\(row.differs ? ", different" : ""): \($0.text)" } ?? "")
        .accessibilityHidden(line == nil)
    }

    private func background(hasLine: Bool) -> Color {
        guard row.differs else { return .clear }
        return hasLine ? .red.opacity(0.22) : .white.opacity(0.04)
    }
}
