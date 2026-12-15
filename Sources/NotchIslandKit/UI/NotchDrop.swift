import SwiftUI
import UniformTypeIdentifiers

/// Tracks which half of the open notch a file drag is over.
struct NotchDropDelegate: DropDelegate {
    @Binding var targeted: Bool
    @Binding var zone: DropZone
    let width: CGFloat
    let onDrop: ([NSItemProvider], DropZone) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.fileURL])
    }

    func dropEntered(info: DropInfo) {
        targeted = true
        zone = DropZone.zone(x: info.location.x, width: width)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        zone = DropZone.zone(x: info.location.x, width: width)
        return DropProposal(operation: .copy)
    }

    func dropExited(info: DropInfo) {
        targeted = false
    }

    func performDrop(info: DropInfo) -> Bool {
        targeted = false
        let providers = info.itemProviders(for: [.fileURL])
        guard !providers.isEmpty else { return false }
        onDrop(providers, DropZone.zone(x: info.location.x, width: width))
        return true
    }
}

/// "Keep in Tray" on the left, "AirDrop" on the right, the half under the pointer lit.
struct DropZonesOverlay: View {
    let highlighted: DropZone

    var body: some View {
        HStack(spacing: 8) {
            zone(.tray, title: "Keep in Tray", symbol: "tray.and.arrow.down.fill")
            zone(.airDrop, title: "AirDrop", symbol: "paperplane.fill")
        }
        .padding(8)
    }

    private func zone(_ zone: DropZone, title: String, symbol: String) -> some View {
        let lit = zone == highlighted
        return VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 22, weight: .semibold))
            Text(title).font(.system(size: 13, weight: .bold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(lit ? Color.white : Color.white.opacity(0.5))
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(lit ? 0.75 : 0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(lit ? 0.8 : 0.3), style: StrokeStyle(lineWidth: 2, dash: [6]))
        )
        .animation(.easeOut(duration: 0.15), value: lit)
    }
}
