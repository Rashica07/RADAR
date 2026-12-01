import SwiftUI
import UIKit

/// Scrolling down folds the bottom bar into one row (current tab, mini player, search); scrolling
/// back up, or reaching the top, unfolds it. Kept pure so it can be tested.
struct BarFoldTracker: Equatable {
    /// How far the finger has to travel before the bar reacts.
    static let threshold: CGFloat = 28
    /// The furthest point the finger reached in the direction the bar already agrees with.
    private(set) var anchor: CGFloat = 0

    mutating func begin() { anchor = 0 }

    /// `translation` is the finger's movement since the drag began; `offsetFromTop` how far the list is scrolled.
    mutating func move(translation: CGSize, folded: Bool, offsetFromTop: CGFloat) -> Bool {
        guard abs(translation.height) > abs(translation.width) else { return folded }
        let y = translation.height
        if offsetFromTop <= 8 { anchor = y; return false }
        // Still heading the way the bar already is: measure any turn-back from here.
        if folded ? y < anchor : y > anchor { anchor = y; return folded }
        if !folded, y - anchor < -Self.threshold, offsetFromTop > 40 { anchor = y; return true }
        if folded, y - anchor > Self.threshold { anchor = y; return false }
        return folded
    }
}

/// Where the parts of the bottom bar sit, open and folded.
enum DockLayout {
    static let outer: CGFloat = 14
    static let margin: CGFloat = 14
    static let barTop: CGFloat = 36
    static let barHeight: CGFloat = 64
    static let bottomPadding: CGFloat = 4
    static let foldedSize: CGFloat = 56
    static let miniSlot: CGFloat = 62
    static let miniGap: CGFloat = 2

    static var barViewHeight: CGFloat { barTop + barHeight + margin }
    /// Top of the folded row inside the bar view: its bottom edge stays where the open bar's was.
    static var rowTop: CGFloat { barTop + barHeight - foldedSize }

    /// How far the mini player drops to line up with the two circles. An offset, so the space the
    /// bar reserves (and therefore every list) stays still while it folds.
    static var miniFoldOffset: CGFloat {
        let open = bottomPadding + barViewHeight + miniGap + miniSlot / 2
        let folded = bottomPadding + barViewHeight - rowTop - foldedSize / 2
        return open - folded
    }

    /// Side padding of the mini player. `split` is true when the search circle sits on the right.
    static func miniSides(folded: Bool, split: Bool) -> (leading: CGFloat, trailing: CGFloat) {
        guard folded else { return (26, 26) }
        let edge = outer + margin
        let besideCircle = edge + foldedSize + 8
        return (besideCircle, split ? besideCircle : edge)
    }
}

/// Watches drags on the screen's scrolling lists without taking them over.
struct ScrollFoldWatcher: UIViewRepresentable {
    let folded: Bool
    let enabled: Bool
    let onChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.coordinator = context.coordinator
        return probe
    }

    func updateUIView(_ view: Probe, context: Context) {
        context.coordinator.folded = folded
        context.coordinator.enabled = enabled
        context.coordinator.onChange = onChange
    }

    static func dismantleUIView(_ view: Probe, coordinator: Coordinator) { coordinator.detach() }

    /// Hands the window over once the view is in one.
    final class Probe: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { coordinator?.attach(to: window) }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var folded = false
        var enabled = true
        var onChange: (Bool) -> Void = { _ in }
        private var tracker = BarFoldTracker()
        private var recognizer: UIPanGestureRecognizer?
        private weak var scroll: UIScrollView?

        func attach(to window: UIWindow) {
            guard recognizer?.view !== window else { return }
            detach()
            let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
            pan.cancelsTouchesInView = false
            pan.delaysTouchesEnded = false
            pan.delegate = self
            window.addGestureRecognizer(pan)
            recognizer = pan
        }

        func detach() {
            if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
            recognizer = nil
        }

        @objc private func pan(_ g: UIPanGestureRecognizer) {
            guard let window = g.view as? UIWindow else { return }
            if g.state == .began {
                tracker.begin()
                scroll = Self.verticalScrollView(at: g.location(in: window), in: window)
            }
            // A sheet over the tabs scrolls its own content; VoiceOver users keep the full bar.
            guard enabled, g.state == .began || g.state == .changed, let scroll,
                  window.rootViewController?.presentedViewController == nil, !UIAccessibility.isVoiceOverRunning else { return }
            let t = g.translation(in: window)
            let next = tracker.move(translation: CGSize(width: t.x, height: t.y), folded: folded,
                                    offsetFromTop: scroll.contentOffset.y + scroll.adjustedContentInset.top)
            if next != folded { folded = next; onChange(next) }
        }

        /// The nearest list under the finger that can actually scroll up and down (a sideways shelf is skipped).
        private static func verticalScrollView(at point: CGPoint, in window: UIWindow) -> UIScrollView? {
            var node: UIView? = window.hitTest(point, with: nil)
            while let view = node {
                if let s = view as? UIScrollView,
                   s.contentSize.height > s.bounds.height - s.adjustedContentInset.top - s.adjustedContentInset.bottom + 1 { return s }
                node = view.superview
            }
            return nil
        }

        nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
