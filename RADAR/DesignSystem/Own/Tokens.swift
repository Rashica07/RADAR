import SwiftUI

/// RADAR's own small kit: custom controls built from SwiftUI primitives that still read as native
/// (system font and symbols, materials, hairline borders, springs). Same idea as Spindare's kit.
enum RadarUI {
    /// Depth comes from hairlines, not shadows.
    enum Hairline {
        static func color(_ scheme: ColorScheme, emphasis: Double = 1) -> Color {
            scheme == .dark ? Color.white.opacity(0.10 * emphasis) : Color.black.opacity(0.07 * emphasis)
        }
        static let width: CGFloat = 1
    }

    /// Two feels, used everywhere: `settle` for things that react to a finger, `layer` for screens.
    @MainActor
    enum Motion {
        static var settle: Animation { resolve(.spring(response: 0.35, dampingFraction: 0.85)) }
        static var page: Animation { resolve(.spring(response: 0.42, dampingFraction: 0.9)) }
        static var layer: Animation { resolve(.spring(response: 0.36, dampingFraction: 1.0)) }

        static func resolve(_ animation: Animation) -> Animation {
            UIAccessibility.isReduceMotionEnabled ? .easeOut(duration: 0.18) : animation
        }
    }
}

extension View {
    /// Material plate with a hairline edge.
    func radarGlass<S: InsettableShape>(_ shape: S, scheme: ColorScheme) -> some View {
        background(.bar, in: shape)
            .overlay(shape.strokeBorder(RadarUI.Hairline.color(scheme, emphasis: 1.2), lineWidth: RadarUI.Hairline.width))
    }
}

extension ArtPalette {
    /// A deep version of the palette's main colour: dark enough for white text on top of it.
    var tint: Color {
        let hex = self.hex[1]
        let r = Double((hex >> 16) & 0xFF) / 255, g = Double((hex >> 8) & 0xFF) / 255, b = Double(hex & 0xFF) / 255
        return Color(red: r * 0.45, green: g * 0.45, blue: b * 0.45)
    }
}

/// Fraction maths for the scrubber, kept pure so it can be tested.
enum ScrubBarMath {
    static func fraction(x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return 0 }
        return Double(min(max(x / width, 0), 1))
    }
}

/// Thin seek bar. A bare capsule at rest; it thickens and shows a knob while the finger is on it.
/// Pressing anywhere jumps there; the seek commits on release. VoiceOver can adjust it in steps.
struct ScrubBar: View {
    let fraction: Double
    var label = "Playback position"
    var onChange: (Double) -> Void = { _ in }
    var onCommit: (Double) -> Void

    @GestureState private var isDragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let f = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule().fill(.white).frame(width: max(w * f, 0))
            }
            .frame(height: isDragging ? 9 : 5)
            // An overlay, so the knob never makes the track itself taller.
            .overlay(alignment: .leading) {
                Circle().fill(.white).frame(width: 14, height: 14)
                    .offset(x: w * f - 7)
                    .opacity(isDragging ? 1 : 0)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isDragging) { _, state, _ in state = true }
                    .onChanged { onChange(ScrubBarMath.fraction(x: $0.location.x, width: w)) }
                    .onEnded { onCommit(ScrubBarMath.fraction(x: $0.location.x, width: w)) }
            )
            .animation(reduceMotion ? nil : RadarUI.Motion.settle, value: isDragging)
        }
        .frame(height: 28)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(fraction * 100)) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onCommit(min(1, fraction + 0.05))
            case .decrement: onCommit(max(0, fraction - 0.05))
            @unknown default: break
            }
        }
    }
}

/// The woosh: while the bubble travels it drags a stretching tail of liquid behind it, which shrinks
/// as it lands. `x` is the bubble's animated position, `to` where it ends.
enum Woosh {
    struct Tail: Equatable { var length: CGFloat; var direction: CGFloat }   // direction: +1 travelling right
    static func tail(x: CGFloat, to: CGFloat) -> Tail {
        let remaining = to - x
        return Tail(length: min(abs(remaining) * 0.75, 120), direction: remaining == 0 ? 0 : (remaining > 0 ? 1 : -1))
    }
}

/// A system font that follows the reader's text size. `Font.system(size:)` stays fixed, so text uses
/// this instead; icons keep fixed sizes inside their 44 pt touch targets.
private struct ScaledSystemFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let monospacedDigit: Bool

    init(size: CGFloat, weight: Font.Weight, style: Font.TextStyle, monospacedDigit: Bool) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
        self.monospacedDigit = monospacedDigit
    }

    func body(content: Content) -> some View {
        let font = Font.system(size: size, weight: weight)
        content.font(monospacedDigit ? font.monospacedDigit() : font)
    }
}

extension View {
    func scaledFont(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body,
                    monospacedDigit: Bool = false) -> some View {
        modifier(ScaledSystemFont(size: size, weight: weight, style: style, monospacedDigit: monospacedDigit))
    }
}

/// The bar and the bubble drawn as one liquid shape: both are blurred together and thresholded, so
/// where the circle meets the bar the two flow into each other with a smooth neck. `x` is the
/// bubble's centre and `fold` how far the bar has folded (0 open, 1 two drops); both are animatable,
/// so the bubble rolls, and on folding the bar pulls apart into a drop at each end.
private struct GooPlate: View, Animatable {
    var x: CGFloat
    var fold: CGFloat
    let to: CGFloat
    /// Whether a second drop (the search circle) separates on the right.
    let split: Bool
    let bubble: CGFloat
    let fill: Color

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(x, fold) }
        set { x = newValue.first; fold = newValue.second }
    }

    var body: some View {
        Canvas { context, size in
            context.addFilter(.alphaThreshold(min: 0.5, color: fill))
            context.addFilter(.blur(radius: 9))
            context.drawLayer { layer in
                let f = min(max(fold, 0), 1)
                let margin = DockLayout.margin, barTop = DockLayout.barTop, barHeight = DockLayout.barHeight
                let drop = DockLayout.foldedSize, rowTop = DockLayout.rowTop
                // 14 pt of margin all round so the blur has room and is not clipped.
                let barRect = CGRect(x: margin, y: barTop, width: size.width - 2 * margin, height: barHeight)
                let left = PlayerStage.lerp(barRect, CGRect(x: margin, y: rowTop, width: drop, height: drop), f)
                layer.fill(Path(roundedRect: left, cornerRadius: left.height / 2), with: .color(.black))
                if split, f > 0.01 {
                    let right = PlayerStage.lerp(CGRect(x: size.width - margin - barHeight, y: barTop, width: barHeight, height: barHeight),
                                                 CGRect(x: size.width - margin - drop, y: rowTop, width: drop, height: drop), f)
                    layer.fill(Path(ellipseIn: right), with: .color(.black))
                }
                // The bubble sinks into the left drop as the bar folds.
                let open = 1 - f
                let bx = (x + margin) + (margin + drop / 2 - (x + margin)) * f
                let by = (barTop + 2) + (rowTop + drop / 2 - (barTop + 2)) * f
                let r = bubble / 2 * open
                var tail = Woosh.tail(x: x, to: to)
                tail.length *= open
                // Tail: a stretched capsule trailing behind the bubble, thinner than the bubble so it reads as a smear.
                if tail.length > 1 {
                    let tailX = tail.direction > 0 ? bx - tail.length : bx
                    let h = bubble * 0.64 * open
                    layer.fill(Path(roundedRect: CGRect(x: tailX, y: by + 2 - h / 2, width: tail.length, height: h), cornerRadius: h / 2), with: .color(.black))
                }
                guard open > 0.02 else { return }
                // Hill: the bump on the bar's top edge that rides under the bubble, widening while it moves.
                let hillW = (64 + tail.length * 0.5) * open
                layer.fill(Path(ellipseIn: CGRect(x: bx - hillW / 2, y: barTop - 10 + 44 * f, width: hillW, height: 34 * open)), with: .color(.black))
                layer.fill(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2)), with: .color(.black))
            }
        }
    }
}

/// The app's tab bar: a rounded plate floating clear of the bottom and side edges. The active tab's
/// icon becomes a mint circle that rises out of the bar; bar and circle are one liquid shape, so the
/// bubble stretches out of the bar and flows across to the next tab on a bouncy spring. Folded, it
/// is the active tab in a circle on the left and `accessory` in a circle on the right.
///
/// `floating` is what rides above the bar (the mini player). The bar draws it between its plate and
/// its circle, so while folding it passes over the plate and under the bubble. The caller reserves
/// the room above the bar.
struct RadarTabBar<Tab: Hashable & CaseIterable, Floating: View>: View where Tab.AllCases: RandomAccessCollection {
    @Binding var selection: Tab
    let title: (Tab) -> String
    let symbol: (Tab) -> String
    var folded = false
    /// The tab that keeps its own circle when folded.
    var accessory: Tab?
    var onUnfold: () -> Void = {}
    var onReselect: (Tab) -> Void = { _ in }
    @ViewBuilder var floating: () -> Floating

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let bubble: CGFloat = 62

    private var tabs: [Tab] { Array(Tab.allCases) }
    private var index: Int { tabs.firstIndex(of: selection) ?? 0 }
    private var split: Bool { accessory != nil && accessory != selection }

    var body: some View {
        GeometryReader { geo in
            let margin = DockLayout.margin, barTop = DockLayout.barTop, barHeight = DockLayout.barHeight
            let drop = DockLayout.foldedSize, rowTop = DockLayout.rowTop
            let inner = geo.size.width - 2 * margin
            let slot = inner / CGFloat(max(tabs.count, 1))
            let cx = margin + slot * (CGFloat(index) + 0.5)
            let icon: CGFloat = folded ? 44 : 50
            let iconCentre = folded ? CGPoint(x: margin + drop / 2, y: rowTop + drop / 2) : CGPoint(x: cx, y: barTop + 2)
            ZStack(alignment: .topLeading) {
                GooPlate(x: cx - margin, fold: folded ? 1 : 0, to: cx - margin, split: split, bubble: bubble, fill: plate)
                    // An explicit width: the wider mini player next to it must not stretch the plate.
                    .frame(width: geo.size.width, height: DockLayout.barViewHeight)
                    .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.14), radius: 16, y: 6)
                    .allowsHitTesting(false)

                HStack(spacing: 0) {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { i, tab in
                        let on = i == index
                        Button {
                            if on { onReselect(tab) } else { withAnimation(bubbleSpring) { selection = tab } }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: symbol(tab)).font(.system(size: 19, weight: .semibold))
                                    .frame(height: 24).opacity(on ? 0 : 1)
                                Text(title(tab)).scaledFont(10.5, .semibold, relativeTo: .caption2)
                            }
                            .foregroundStyle(on ? Color.radarAccentText : Color.secondary)
                            .frame(width: slot, height: barHeight)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(title(tab))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                // The bar has a fixed height, so its labels stop growing at a large size.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.leading, margin).offset(y: barTop)
                .opacity(folded ? 0 : 1)
                // Labels leave before the bar pulls apart and return once it has closed up again.
                .animation(.easeOut(duration: folded ? 0.08 : 0.18).delay(folded ? 0 : 0.16), value: folded)
                .allowsHitTesting(!folded)
                .accessibilityHidden(folded)

                floating()
                    .frame(width: geo.size.width + 2 * DockLayout.outer,
                           height: DockLayout.miniSlot + DockLayout.miniGap, alignment: .bottom)
                    // Above the bar when open; between the two circles when folded.
                    .offset(x: -DockLayout.outer,
                            y: -(DockLayout.miniSlot + DockLayout.miniGap) + (folded ? DockLayout.miniFoldOffset : 0))

                Circle()
                    .fill(Color.radarAccent)
                    .overlay(
                        Image(systemName: symbol(selection))
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(Color.radarOnAccent)
                            .contentTransition(.symbolEffect(.replace))
                            // Scaled, not re-sized: a new font size would draw a second icon that stays behind.
                            .scaleEffect(folded ? 0.9 : 1)
                    )
                    .frame(width: icon, height: icon)
                    // Circle and icon travel as one.
                    .geometryGroup()
                    .offset(x: iconCentre.x - icon / 2, y: iconCentre.y - icon / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                if folded {
                    Button(action: onUnfold) { Color.clear.frame(width: drop, height: drop).contentShape(Circle()) }
                        .buttonStyle(.plain)
                        .offset(x: margin, y: rowTop)
                        .accessibilityLabel("Show tab bar, \(title(selection))")
                }
                if let accessory, split {
                    Button {
                        withAnimation(bubbleSpring) { selection = accessory }
                        onUnfold()
                    } label: {
                        Image(systemName: symbol(accessory)).font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Color.secondary)
                            .frame(width: drop, height: drop).contentShape(Circle())
                    }
                    .buttonStyle(PressScale())
                    .offset(x: geo.size.width - margin - drop, y: rowTop)
                    .opacity(folded ? 1 : 0)
                    .animation(.easeOut(duration: folded ? 0.18 : 0.08).delay(folded ? 0.12 : 0), value: folded)
                    .allowsHitTesting(folded)
                    .accessibilityLabel(title(accessory))
                    .accessibilityHidden(!folded)
                }
            }
        }
        .frame(height: DockLayout.barViewHeight)
        .padding(.horizontal, DockLayout.outer)
        .padding(.bottom, DockLayout.bottomPadding)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var plate: Color { scheme == .dark ? Color(white: 0.17) : Color(white: 0.99) }

    private var bubbleSpring: Animation {
        reduceMotion ? .easeOut(duration: 0.18) : .spring(response: 0.5, dampingFraction: 0.68)
    }
}
