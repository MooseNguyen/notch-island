# Handoff: liquid notch edge and tab bar

For whoever adds the same look to another SwiftUI notch app (a person or a coding agent).
It is self-contained: all the code is below. The reference implementation is
MooseNguyen/notch-island, commits `3097342` (notch edge) and `38fd3df` (tab bar).

Inspiration: "Liquid Bulge", the second animation in <https://www.instagram.com/p/DhegEoHAF4U/>.

## What to build

1. **Notch edge.** While the notch opens or closes, the middle of its bottom edge hangs down
   like a drop, up to 16 pt, and settles just after the notch has arrived.
2. **Wider top corners.** The concave corners along the screen edge flare out 22 pt when open,
   8 pt when closed.
3. **Liquid tab bar.** One dim grey bar inside the notch. Its top edge swells up around the
   selected icon. On a tab change the hump stretches, flattens and flows to the new tab, and
   lifts the icons it passes.
4. **Reduce Motion.** The edge stays flat; the hump stays but jumps to the new tab.

## Before you start

- Needs macOS 14 or later (two-parameter `onChange`, `@Observable` in the reference).
- Find these in the target app; the names below are the reference's:

| Reference | What it is |
|---|---|
| `NotchRootView` | Root view that draws the black shape and swaps closed/open content |
| `model.isOpen`, `model.shapeSize` | Open state, and the size of the shape including both corners |
| `DockTab` | Tab enum: `Identifiable`, `Hashable`, with `symbol` (SF Symbol) and `title` |
| `Theme.cardFill` | `Color.white.opacity(0.08)`, the fill of ordinary cards |
| `EdgeLight`, `CaptureFlash` | Optional effects that trace the outline; leave out if there are none |

If the target app already animates its shape, keep its own open/close spring and add only the
bulge.

## Step 1: `SteppedValue`

The piece everything else depends on. A `Shape` has a single `animatableData`, so all its parts
follow one spring. This view passes every step of a number to its content, so nesting two of
them gives two springs.

```swift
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
```

## Step 2: the notch shape

`bulge` is deliberately **not** in `animatableData`: it already arrives step by step.

```swift
import SwiftUI

/// The notch silhouette: flat top with small concave "ears" that blend into the
/// menu bar, straight sides, and rounded bottom corners.
struct NotchShape: Shape {
    var earRadius: CGFloat
    var bottomRadius: CGFloat
    /// False leaves out the top edge (along the screen edge), for drawing just the visible rim.
    var closed = true
    /// How far the bottom edge hangs below the shape, like a drop. Not in `animatableData`:
    /// `SteppedValue` moves it on a spring of its own.
    var bulge: CGFloat = 0

    /// Widest the bulge gets to each side of the middle; over the whole open notch it would be too shallow to see.
    static let maxBulgeHalfWidth: CGFloat = 180

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(earRadius, bottomRadius) }
        set {
            earRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let ear = min(earRadius, rect.width / 4)
        let bottom = min(bottomRadius, rect.height / 2, (rect.width - 2 * ear) / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
                          control: CGPoint(x: rect.minX + ear, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))
        path.addQuadCurve(to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
                          control: CGPoint(x: rect.minX + ear, y: rect.maxY))
        if bulge > 0 {
            let half = min(Self.maxBulgeHalfWidth, rect.width / 2 - ear - bottom)
            let lowest = CGPoint(x: rect.midX, y: rect.maxY + bulge)
            // Level at the lowest point and where it meets the edge, so there is no kink.
            path.addLine(to: CGPoint(x: rect.midX - half, y: rect.maxY))
            path.addCurve(to: lowest,
                          control1: CGPoint(x: rect.midX - half / 2, y: rect.maxY),
                          control2: CGPoint(x: rect.midX - half / 2, y: lowest.y))
            path.addCurve(to: CGPoint(x: rect.midX + half, y: rect.maxY),
                          control1: CGPoint(x: rect.midX + half / 2, y: lowest.y),
                          control2: CGPoint(x: rect.midX + half / 2, y: rect.maxY))
        }
        path.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
                          control: CGPoint(x: rect.maxX - ear, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                          control: CGPoint(x: rect.maxX - ear, y: rect.minY))
        if closed { path.closeSubpath() }
        return path
    }
}

enum NotchBulgeCurve {
    /// None closed (0) or open (1), most halfway, so it turns around with the notch when that is
    /// interrupted. Flat outside 0...1, where a spring overshoots, instead of denting the edge inward.
    static func bulge(openness: CGFloat, depth: CGFloat) -> CGFloat {
        max(0, depth * 4 * openness * (1 - openness))
    }
}
```

## Step 3: use it in the root view

```swift
/// Has to fit in the panel's room below the tallest tab.
private static let bulgeDepth: CGFloat = 16
private static let openClose = Animation.spring(response: 0.32, dampingFraction: 0.86)
private static let bulgeSettle = Animation.spring(response: 0.6, dampingFraction: 1)

@Environment(\.accessibilityReduceMotion) private var reduceMotion

// In body, behind the notch content:
SteppedValue(value: model.isOpen ? 1 : 0) { openness in
    silhouette(bulge: NotchBulgeCurve.bulge(openness: openness, depth: reduceMotion ? 0 : Self.bulgeDepth))
        .animation(Self.openClose, value: model.isOpen)
}
.animation(Self.bulgeSettle, value: model.isOpen)
```

Both `.animation` lines matter. The outer one drives the drop. The inner one keeps the shape's
size and corners on the normal, faster spring.

```swift
/// The black notch and the light effects on its edge, all with the same outline.
private func silhouette(bulge: CGFloat) -> some View {
    let shape = NotchShape(earRadius: ear, bottomRadius: bottomRadius, bulge: bulge)
    var rim = shape
    rim.closed = false
    return ZStack {
        // Behind the black shape, so the light only shines outward and never on the face.
        EdgeLight(activities: environment.activities, rim: rim)

        shape
            .fill(Color.black)
            .shadow(color: .black.opacity(model.isOpen ? 0.45 : 0), radius: 12, y: 4)

        // Over the open dashboard it would be a glare.
        if !model.isOpen {
            CaptureFlash(activities: environment.activities, shape: shape)
        }
    }
}
```

Everything that traces the notch must use this one shape, or it drifts off the edge.

## Step 4: sizes and window

| Constant | Value | Note |
|---|---|---|
| Closed / open corner radius | 8 / 22 | Stay under about 28: the header row is only 32 pt tall |
| Bottom radius, closed / open | 12 / 28 | |
| Eyes (or header) to tab bar | 4 | Small, because the hump's own room adds to it |
| Tab bar height | 38 | 26 pt bar + 12 pt hump |
| Tab bar to content | 12 | |
| Screen margin | 60 | Must exceed 2 x 22, or the widest tab runs off a small screen |

- Shape width = content width + 2 x the current corner radius. Pad the content by that radius.
- Size the window for the **open** corner radius, and leave at least 24 pt below the tallest
  content for the drop and the shadow.
- Use the same shape size for the hover and click area.

## Step 5: the tab bar

```swift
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
```

Place it with an explicit height; it sets its own width:

```swift
TabBar(tabs: enabledTabs, selected: model.selectedTab, onSelect: model.select)
    .frame(height: 38)
```

## Tuning

| To get | Change |
|---|---|
| A deeper drop under the notch | `bulgeDepth`, within the room below the tallest tab |
| A drop that lingers longer | `response` of `bulgeSettle` |
| A taller hump | `humpHeight`, and the tab bar height by the same amount |
| A rounder top | The `1.6` in `ease`; above about 2 it turns into a trapezoid |
| More stretch while moving | A bigger difference between `front` and `back` |
| A calmer bar | Lower the fill's opacity; don't shrink it, the click targets are already 24 x 26 pt |

If you change the hump's width, keep `skirt + itemWidth / 2` smaller than both
`itemWidth + spacing` (or it lifts the neighbour) and `sidePadding + itemWidth / 2` (or it is
cut off at the end of the bar).

## Tried and rejected

Don't repeat these:

| Attempt | Why it failed |
|---|---|
| Bulge on the same spring as the notch, 8 pt | Peaked while the edge moved fastest and ended with it, so nobody saw it |
| Two `.padding`s with their own `.animation` to stretch a pill | SwiftUI merges them into one frame on one spring: it slid without stretching, and all unit tests passed |
| A sliding blue pill | Too tame; the wish was a hump that spills upward |
| Blue fill and outline on the whole bar | Heavy, and competed with the content |
| Blue selected icon | Sank into the grey; white reads better |
| Plain smoothstep for the hump | Pointed top |
| Tab bar floating below the notch | Looked detached, and moved with the height of each tab |
| Blur plus alpha threshold | Not needed: one hump never splits into separate drops, and a path is cheaper and sharper |

## Checking it

Unit tests worth having:

- The bulge is 0 at openness 0 and 1 and beyond both (springs overshoot), and full at 0.5.
- At rest only the selected tab is lifted, for the first, a middle and the last tab, and the
  hump is 0 at both ends of the bar.
- A stretched hump is lower than one at rest, with a level top.
- Content plus both corners fits a small screen.

Tests can't see the motion. Also:

1. Capture frames about 30 ms apart during a tab change and look at them: put the view in an
   `NSHostingView`, change the tab, and call `cacheDisplay(in:to:)` in a loop.
2. Put a **light** window behind the notch; the black edge is invisible on a dark one.
3. Judge the opening from the second time on. The first one after launch stalled for about
   230 ms in the reference and can swallow the effect.
4. Open and close quickly, and jump between the first and last tab.
5. Turn Reduce Motion on (System Settings > Accessibility > Motion). This has not been checked
   in the running reference app yet.
6. Sample the idle app: no shape or tab bar code should be running.

## Done when

- [ ] The drop is visible after the notch has arrived, and reverses smoothly when interrupted
- [ ] The hump stretches in both directions and blends into both rounded ends
- [ ] Outline effects, if any, follow the bulging edge
- [ ] VoiceOver reads each tab's name and which one is selected
- [ ] Reduce Motion works as described above
- [ ] Nothing redraws while idle
