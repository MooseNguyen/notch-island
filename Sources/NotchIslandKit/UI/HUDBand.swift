import SwiftUI

/// The strip that takes the face's place to show a volume or brightness change for a moment.
struct HUDBand: View {
    let hud: HUDService
    let width: CGFloat

    var body: some View {
        if let kind = hud.visible {
            LevelStrip(kind: kind, pulse: hud.pulse)
                // Clear of the notch's rounded bottom corners.
                .padding(.horizontal, 12)
                .frame(width: width, height: NotchMetrics.hudBandHeight)
                .transition(.opacity)
        }
    }
}

/// The icon, the level bars and the level in percent.
struct LevelStrip: View {
    let kind: HUDKind
    let pulse: Int

    private var symbol: String {
        switch kind {
        case .volume:
            if kind.level == 0 { return "speaker.slash.fill" }
            return kind.level < 0.34 ? "speaker.wave.1.fill" : kind.level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        case .brightness:
            return kind.level < 0.5 ? "sun.min.fill" : "sun.max.fill"
        }
    }

    private var tint: NSColor {
        switch kind {
        case .volume: return .white
        case .brightness: return .systemYellow
        }
    }

    private var label: String {
        switch kind {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        }
    }

    private var percent: Int { Int((kind.level * 100).rounded()) }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color(nsColor: tint))
                .contentTransition(.symbolEffect(.replace))
                // As wide as the widest symbol, so the bars don't shift between levels.
                .frame(width: 18)
            LevelWaveBars(level: kind.level, tint: tint, pulse: pulse)
                .frame(height: LevelWave.height)
            Text(verbatim: String(percent))
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .monospacedDigit()
                .rollingNumber(Double(percent))
                .foregroundStyle(Color(nsColor: tint))
                // Room for "100", so the bars keep their width.
                .frame(width: 26, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(percent) percent")
    }
}
