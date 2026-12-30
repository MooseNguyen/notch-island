import SwiftUI

/// Where things sit in the tab bar, measured from its left end.
enum TabBarLayout {
    static let itemWidth: CGFloat = 24
    static let spacing: CGFloat = 10
    /// Room beside the outer tabs, for the hump to run out into the rounded end.
    static let sidePadding: CGFloat = 16
    /// How far the hump rises above the bar; the bar itself gets the rest of the height.
    static let humpHeight: CGFloat = 12

    static func leftEdge(of index: Int) -> CGFloat {
        sidePadding + CGFloat(index) * (itemWidth + spacing)
    }

    static func width(count: Int) -> CGFloat {
        leftEdge(of: count) - spacing + sidePadding
    }
}

/// The swelling in the bar's top edge. Its two sides move separately, so it can stretch.
struct TabHump: Equatable {
    var left: CGFloat
    var right: CGFloat

    /// How far each slope reaches outside `left` and `right`.
    private static let skirt: CGFloat = 12

    /// How far the top edge rises at `x`. A stretched hump is lower, as if it kept its volume.
    func rise(at x: CGFloat) -> CGFloat {
        let slope = Self.skirt + TabBarLayout.itemWidth / 2
        let up = Self.ease((x - (left - Self.skirt)) / slope)
        let down = Self.ease(((right + Self.skirt) - x) / slope)
        let stretch = max(1, (right - left) / TabBarLayout.itemWidth)
        return TabBarLayout.humpHeight * pow(stretch, -0.4) * up * down
    }

    /// 0 to 1, level at both ends. The power keeps it high for longer near 1, which rounds the
    /// top like a drop; a plain smoothstep comes to a point there.
    private static func ease(_ t: CGFloat) -> CGFloat {
        let t = min(1, max(0, t))
        return 1 - pow(1 - t * t * (3 - 2 * t), 1.6)
    }
}

/// The bar and its hump as one outline. Nil leaves the bar flat.
struct TabBarShape: Shape {
    let hump: TabHump?

    func path(in rect: CGRect) -> Path {
        let bar = CGRect(x: rect.minX, y: rect.minY + TabBarLayout.humpHeight,
                         width: rect.width, height: rect.height - TabBarLayout.humpHeight)
        let radius = min(bar.height, bar.width) / 2
        func top(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x, y: y - (hump?.rise(at: x - rect.minX) ?? 0))
        }

        // The top edge from left to right, both rounded ends included, lifted by the hump.
        let arcSteps = 16
        let quarter = (0...arcSteps).map { CGFloat($0) / CGFloat(arcSteps) * .pi / 2 }
        var path = Path()
        path.move(to: top(bar.minX, bar.maxY - radius))
        for angle in quarter {
            path.addLine(to: top(bar.minX + radius * (1 - cos(angle)), bar.minY + radius * (1 - sin(angle))))
        }
        for x in stride(from: bar.minX + radius, to: bar.maxX - radius, by: 1.5) {
            path.addLine(to: top(x, bar.minY))
        }
        for angle in quarter.reversed() {
            path.addLine(to: top(bar.maxX - radius * (1 - cos(angle)), bar.minY + radius * (1 - sin(angle))))
        }
        path.addArc(center: CGPoint(x: bar.maxX - radius, y: bar.maxY - radius), radius: radius,
                    startAngle: .zero, endAngle: .degrees(90), clockwise: false)
        path.addArc(center: CGPoint(x: bar.minX + radius, y: bar.maxY - radius), radius: radius,
                    startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// The row of tab icons, in a bar that swells up around the selected one like a liquid.
struct TabBar: View {
    let tabs: [DockTab]
    let selected: DockTab
    let onSelect: (DockTab) -> Void

    /// Where the hump is and how it got there; one value, so both change in the same update.
    private struct Target: Equatable {
        var tab: DockTab
        var movesRight = true
    }

    @State private var target: Target
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The side in front arrives before the one behind, which is what stretches the hump.
    private static let front = Animation.spring(response: 0.32, dampingFraction: 0.78)
    private static let back = Animation.spring(response: 0.55, dampingFraction: 0.78)

    init(tabs: [DockTab], selected: DockTab, onSelect: @escaping (DockTab) -> Void) {
        self.tabs = tabs
        self.selected = selected
        self.onSelect = onSelect
        _target = State(initialValue: Target(tab: selected))
    }

    var body: some View {
        Group {
            if let index = tabs.firstIndex(of: target.tab) {
                SteppedValue(value: TabBarLayout.leftEdge(of: index)) { left in
                    SteppedValue(value: TabBarLayout.leftEdge(of: index) + TabBarLayout.itemWidth) { right in
                        bar(hump: TabHump(left: left, right: right))
                    }
                    .animation(reduceMotion ? nil : target.movesRight ? Self.front : Self.back, value: target)
                }
                .animation(reduceMotion ? nil : target.movesRight ? Self.back : Self.front, value: target)
            } else {
                bar(hump: nil)
            }
        }
        .frame(width: TabBarLayout.width(count: tabs.count))
        .onChange(of: selected) { old, new in
            let from = tabs.firstIndex(of: old) ?? 0, to = tabs.firstIndex(of: new) ?? 0
            target = Target(tab: new, movesRight: to >= from)
        }
    }

    private func bar(hump: TabHump?) -> some View {
        ZStack(alignment: .bottomLeading) {
            TabBarShape(hump: hump).fill(Theme.cardFill)
            HStack(spacing: TabBarLayout.spacing) {
                ForEach(Array(tabs.enumerated()), id: \.element) { index, tab in
                    let middle = TabBarLayout.leftEdge(of: index) + TabBarLayout.itemWidth / 2
                    button(for: tab)
                        // Half the hump's rise keeps the icon in the middle of the taller bar.
                        .offset(y: -(hump?.rise(at: middle) ?? 0) / 2)
                }
            }
            .padding(.horizontal, TabBarLayout.sidePadding)
            .padding(.top, TabBarLayout.humpHeight)
        }
    }

    private func button(for tab: DockTab) -> some View {
        let isSelected = tab == selected
        return Button {
            onSelect(tab)
        } label: {
            Image(systemName: tab.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isSelected ? .white : .white.opacity(0.6))
                .frame(width: TabBarLayout.itemWidth)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tab.title)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
