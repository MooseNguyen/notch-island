import Combine
import Foundation
import Observation

/// Saves the Tools tab's quick note. Lives on the environment, so saving goes on when the notch
/// closes. The draft is emptied only once the note is saved.
@Observable
final class QuickNoteService {
    typealias Add = (String, @escaping (Result<Void, AutomationProblem>) -> Void) -> Void

    enum Status: Equatable {
        case idle, saving, saved
        case failed(AutomationProblem)
    }

    private(set) var status = Status.idle

    private let drafts: ToolDrafts
    private let add: Add

    /// - Parameter add: stores a note and calls back on the main thread.
    init(drafts: ToolDrafts, add: @escaping Add = AppleNotes.add) {
        self.drafts = drafts
        self.add = add
    }

    func save() {
        let text = drafts.note
        guard status != .saving, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        status = .saving
        add(text) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success:
                // Keep what was typed meanwhile.
                if self.drafts.note.hasPrefix(text) { self.drafts.note.removeFirst(text.count) }
                self.status = .saved
            case .failure(let problem):
                self.status = .failed(problem)
            }
        }
    }

    /// "Saved" has been seen; a failure stays, like its draft.
    func clearSaved() {
        if status == .saved { status = .idle }
    }
}
