import SwiftUI

/// Volume or brightness level beside the closed notch.
struct HUDWings: View {
    let kind: HUDKind
    let notchWidth: CGFloat
    let wingWidth: CGFloat

    private var symbol: String {
        switch kind {
        case .volume(let level, let muted):
            if muted || level == 0 { return "speaker.slash.fill" }
            return level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        case .brightness(let level):
            return level < 0.5 ? "sun.min.fill" : "sun.max.fill"
        }
    }

    private var level: Float {
        switch kind {
        case .volume(let level, let muted): return muted ? 0 : level
        case .brightness(let level): return level
        }
    }

    private var label: String {
        switch kind {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: wingWidth)
            Color.clear.frame(width: notchWidth)
            Capsule()
                .fill(Color.white.opacity(0.2))
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Color.white)
                            .frame(width: proxy.size.width * CGFloat(min(max(level, 0), 1)))
                    }
                }
                .frame(width: wingWidth - 14, height: 5)
                .frame(width: wingWidth)
        }
        .foregroundStyle(.white)
        .animation(.easeOut(duration: 0.15), value: level)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(Int(level * 100)) percent")
    }
}
