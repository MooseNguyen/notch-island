import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The Tray file being dragged. Passing over other cards moves it among them; the new order is
/// kept only when it is dropped in the Tray, so dragging a file out to an app changes nothing.
@Observable
final class TrayReorder {
    /// Marks a drag as a Tray card, so files from elsewhere still go to the notch's own drop.
    static let type = UTType(exportedAs: "dev.notchisland.tray-item")

    private(set) var draggedID: UUID?
    @ObservationIgnored private var orderBefore: [UUID] = []
    @ObservationIgnored private var watch: Task<Void, Never>?
    private let store: TrayStore

    init(store: TrayStore) {
        self.store = store
    }

    /// The file itself, for other apps, marked as a Tray card for this one.
    func begin(_ item: TrayItem) -> NSItemProvider {
        cancel()
        draggedID = item.id
        orderBefore = store.items.map(\.id)
        watch = Task { @MainActor [weak self] in
            // SwiftUI doesn't say when a drag ends outside the app, but the button does.
            while NSEvent.pressedMouseButtons & 1 != 0 {
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return }
            }
            // A drop in the Tray is reported just after the button is released.
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.cancel() }
        }
        let provider = NSItemProvider(contentsOf: item.url) ?? NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: Self.type.identifier, visibility: .ownProcess) { done in
            done(Data(item.id.uuidString.utf8), nil)
            return nil
        }
        return provider
    }

    func hover(over target: UUID) {
        guard let draggedID else { return }
        store.move(draggedID, to: target)
    }

    func drop() {
        guard draggedID != nil else { return }
        store.keepOrder()
        end()
    }

    /// Puts the files back in the order from before the drag.
    func cancel() {
        guard draggedID != nil else { return }
        store.restoreOrder(orderBefore)
        end()
    }

    private func end() {
        watch?.cancel()
        watch = nil
        draggedID = nil
        orderBefore = []
    }
}

/// Takes the dragged card: over each card, to move the dragged one there, and behind the whole
/// list, for a drop between cards. Only there during such a drag: a drop target that refuses a
/// file from Finder could keep it from the notch's own drop.
struct TrayReorderTarget: View {
    let reorder: TrayReorder
    var target: UUID?

    var body: some View {
        if reorder.draggedID != nil {
            Color.clear
                .contentShape(Rectangle())
                .onDrop(of: [TrayReorder.type], delegate: TrayReorderDelegate(reorder: reorder, target: target))
        }
    }
}

private struct TrayReorderDelegate: DropDelegate {
    let reorder: TrayReorder
    let target: UUID?

    func dropEntered(info: DropInfo) {
        if let target { reorder.hover(over: target) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        reorder.drop()
        return true
    }
}
