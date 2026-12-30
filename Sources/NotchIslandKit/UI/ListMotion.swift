import SwiftUI

extension View {
    /// Animates a list when entries come, go or change places: the others close the gap.
    /// - Parameter ids: the stored entries, not the filtered ones, so typing in a search field
    ///   doesn't set everything moving.
    func listMotion(ids: [UUID]) -> some View {
        modifier(ListMotion(ids: ids))
    }

    /// How a card in such a list comes and goes.
    func cardTransition() -> some View {
        transition(.scale(scale: 0.8).combined(with: .opacity))
    }

    /// Rolls the digits of a number to the next value.
    func rollingNumber(_ value: Double) -> some View {
        modifier(RollingNumber(value: value))
    }
}

private struct ListMotion: ViewModifier {
    let ids: [UUID]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: ids)
    }
}

private struct RollingNumber: ViewModifier {
    let value: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentTransition(reduceMotion ? .identity : .numericText(value: value))
            // Short, so it keeps up with a held volume key.
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: value)
    }
}
