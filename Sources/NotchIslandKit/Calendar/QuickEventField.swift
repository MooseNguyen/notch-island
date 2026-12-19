import SwiftUI

/// Type an event in one English sentence ("Lunch tomorrow 12:30"); a preview shows how it was
/// read before it is added to the default calendar. "Added" offers Undo for a few seconds.
struct QuickEventField: View {
    @ObservedObject var service: CalendarService
    @Environment(\.react) private var react
    @State private var text = ""
    @State private var added: (id: String, title: String)?
    @State private var failed = false

    static let undoSeconds: TimeInterval = 5

    private var draft: QuickEventDraft? { QuickEvent.parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.plus").foregroundStyle(Theme.secondaryText)
                TextField("New event, e.g. Lunch tomorrow 12:30", text: $text)
                    .textFieldStyle(.plain)
                    .onSubmit(add)
                    .accessibilityLabel("New event")
                Button("Add", action: add)
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(draft == nil ? Theme.secondaryText : Theme.accent)
                    .disabled(draft == nil)
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(Theme.controlFill))

            status
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .onChange(of: text) { _, _ in failed = false }
    }

    @ViewBuilder private var status: some View {
        if let added {
            HStack(spacing: 6) {
                Text("Added “" + added.title + "”").foregroundStyle(.green)
                Button("Undo") { undo(added.id) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
        } else if failed {
            Text("Couldn't add the event").foregroundStyle(.orange)
        } else if let draft {
            Text(draft.preview()).foregroundStyle(Theme.secondaryText)
        } else if !text.trimmingCharacters(in: .whitespaces).isEmpty {
            Text("Add a day or time, e.g. “tomorrow 3pm”").foregroundStyle(Theme.secondaryText)
        }
    }

    private func add() {
        guard let draft else { return }
        guard let id = service.add(draft) else {
            failed = true
            react(.failed)
            return
        }
        react(.saved)
        text = ""
        added = (id, draft.title)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.undoSeconds) {
            if added?.id == id { added = nil }
        }
    }

    private func undo(_ id: String) {
        service.removeAdded(id)
        react(.removed)
        added = nil
    }
}
