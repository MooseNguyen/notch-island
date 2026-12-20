import AppKit
import SwiftUI

/// Colours shared by the dashboard.
enum Theme {
    static let accent = Color(red: 0.25, green: 0.47, blue: 1.0)
    static let action = Color(red: 1.0, green: 0.78, blue: 0.2)
    static let cardFill = Color.white.opacity(0.08)
    static let controlFill = Color.white.opacity(0.12)
    static let secondaryText = Color.white.opacity(0.6)
}

/// Small borderless icon button with a tooltip and accessibility label.
struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 11
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .frame(width: size + 10, height: size + 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Centered placeholder for a tab with nothing to show.
struct EmptyTabMessage: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 20))
            Text(text).font(.system(size: 11)).multilineTextAlignment(.center)
        }
        .foregroundStyle(.white.opacity(0.5))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// "3 removed · Undo", for the few seconds a removal can be taken back.
struct UndoNotice: View {
    let count: Int
    let undo: () -> Void

    var body: some View {
        if count > 0 {
            HStack(spacing: 6) {
                Text("\(count) removed").foregroundStyle(Theme.secondaryText).monospacedDigit()
                Button("Undo", action: undo)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Undo removing \(count)")
            }
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
        }
    }
}

/// Rounded card used by tabs.
/// Opens a meeting link. Only shown for links `MeetingLink` accepted.
struct JoinButton: View {
    let url: URL

    var body: some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            Label("Join", systemImage: "video.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Capsule().fill(Color.green))
        }
        .buttonStyle(.plain)
        .help(url.host ?? "Join meeting")
        .accessibilityLabel("Join meeting")
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.cardFill))
    }
}

/// Bold card title with an icon.
struct CardTitle: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11, weight: .bold))
            .lineLimit(1)
    }
}

/// Capsule button. `tint` fills it (the primary action); otherwise it is a quiet grey pill.
struct PillButton: View {
    let title: String
    var symbol: String?
    var tint: Color?
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol) }
                Text(title).lineLimit(1)
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .foregroundStyle(tint == nil ? Color.white : Color.black)
            .background(Capsule().fill(tint ?? (isOn ? Theme.accent : Theme.controlFill)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Round grey icon button.
struct CircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.controlFill))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Two or more capsule options, one selected.
struct SegmentedPills<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .foregroundStyle(selected ? Color.black : Color.white)
                        .background(Capsule().fill(selected ? Color.white.opacity(0.9) : Color.clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Theme.controlFill))
    }
}

/// Thin capsule progress bar.
struct Meter: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.15))
                Capsule().fill(tint).frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 6)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
    }
}

/// Circular progress track.
struct ProgressRing: View {
    let progress: Double
    let tint: Color
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.3), value: progress)
        }
    }
}

/// A text editor with a grey placeholder, in a rounded box.
struct PlaceholderEditor: View {
    @Binding var text: String
    let placeholder: String
    var monospaced = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(.system(size: 12, design: monospaced ? .monospaced : .default))
                .scrollContentBackground(.hidden)
                .padding(8)
                .accessibilityLabel(placeholder)
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cardFill))
    }
}
