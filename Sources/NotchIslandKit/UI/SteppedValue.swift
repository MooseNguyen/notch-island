import SwiftUI

/// Hands its content every step of an animated number instead of only the final one. Lets parts
/// of one shape follow different springs, which `animatableData` can't: it has one for all.
struct SteppedValue<Content: View>: View, Animatable {
    var value: CGFloat
    @ViewBuilder let content: (CGFloat) -> Content

    var animatableData: CGFloat {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        content(value)
    }
}
