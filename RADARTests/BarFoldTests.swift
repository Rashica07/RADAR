import XCTest
@testable import RADAR

final class BarFoldTests: XCTestCase {
    private func up(_ y: CGFloat) -> CGSize { CGSize(width: 0, height: -y) }

    /// Feeds one drag, point by point, and returns the bar's state after each.
    private func drag(_ heights: [CGFloat], from folded: Bool, offset: CGFloat = 300) -> [Bool] {
        var tracker = BarFoldTracker()
        var state = folded
        return heights.map { y in
            state = tracker.move(translation: CGSize(width: 0, height: y), folded: state, offsetFromTop: offset)
            return state
        }
    }

    func testScrollingDownFoldsOnlyPastTheThreshold() {
        XCTAssertEqual(drag([-10, -28, -29, -80], from: false), [false, false, true, true])
    }

    func testScrollingBackUpUnfolds() {
        XCTAssertEqual(drag([10, 28, 29], from: true), [true, true, false])
    }

    func testTurningBackInTheSameDragIsMeasuredFromTheFurthestPoint() {
        // Down the list 100 pt, then back 20 (not enough), then 30 more.
        XCTAssertEqual(drag([-50, -100, -80, -50], from: false), [true, true, true, false])
        // And the other way round.
        XCTAssertEqual(drag([50, 100, 80, 60], from: true), [false, false, false, true])
    }

    func testSmallWobblesNeverFlipTheBar() {
        XCTAssertEqual(drag([-15, 5, -15, 5, -15], from: false), [false, false, false, false, false])
    }

    func testTheTopOfTheListAlwaysUnfolds() {
        var tracker = BarFoldTracker()
        XCTAssertFalse(tracker.move(translation: up(60), folded: true, offsetFromTop: 0))
        XCTAssertFalse(tracker.move(translation: up(60), folded: true, offsetFromTop: -90))
    }

    func testItDoesNotFoldWhileStillNearTheTop() {
        var tracker = BarFoldTracker()
        XCTAssertFalse(tracker.move(translation: up(60), folded: false, offsetFromTop: 30))
        XCTAssertTrue(tracker.move(translation: up(70), folded: false, offsetFromTop: 80))
    }

    func testLeavingTheTopStartsMeasuringFromThere() {
        var tracker = BarFoldTracker()
        _ = tracker.move(translation: up(100), folded: false, offsetFromTop: 4)
        XCTAssertFalse(tracker.move(translation: up(120), folded: false, offsetFromTop: 50))
        XCTAssertTrue(tracker.move(translation: up(130), folded: false, offsetFromTop: 60))
    }

    func testSidewaysDragsAreIgnored() {
        var tracker = BarFoldTracker()
        XCTAssertFalse(tracker.move(translation: CGSize(width: -200, height: -60), folded: false, offsetFromTop: 300))
        XCTAssertTrue(tracker.move(translation: CGSize(width: 200, height: 60), folded: true, offsetFromTop: 300))
    }

    func testANewDragStartsFresh() {
        var tracker = BarFoldTracker()
        _ = tracker.move(translation: CGSize(width: 0, height: 80), folded: false, offsetFromTop: 300)
        tracker.begin()
        XCTAssertEqual(tracker.anchor, 0)
        XCTAssertFalse(tracker.move(translation: up(10), folded: false, offsetFromTop: 300))
    }

    func testFoldedMiniPlayerLinesUpWithTheCircles() {
        // Distances measured up from the bottom of the bar area.
        let openCentre = DockLayout.bottomPadding + DockLayout.barViewHeight + DockLayout.miniGap + DockLayout.miniSlot / 2
        let circleCentre = DockLayout.bottomPadding + DockLayout.barViewHeight - DockLayout.rowTop - DockLayout.foldedSize / 2
        XCTAssertEqual(openCentre - DockLayout.miniFoldOffset, circleCentre)
        XCTAssertGreaterThan(DockLayout.miniFoldOffset, 0)
    }

    func testFoldedRowRestsOnTheSameLineAsTheOpenBar() {
        XCTAssertEqual(DockLayout.rowTop + DockLayout.foldedSize, DockLayout.barTop + DockLayout.barHeight)
    }

    func testFoldedMiniPlayerFitsBetweenTheCircles() {
        let circleEnd = DockLayout.outer + DockLayout.margin + DockLayout.foldedSize
        let both = DockLayout.miniSides(folded: true, split: true)
        XCTAssertGreaterThan(both.leading, circleEnd)
        XCTAssertEqual(both.leading, both.trailing)
        // Room left for art, a title and the play button on the narrowest phone.
        XCTAssertGreaterThanOrEqual(375 - both.leading - both.trailing, 150)
    }

    func testWithoutTheSearchCircleTheMiniPlayerRunsToTheEdge() {
        let sides = DockLayout.miniSides(folded: true, split: false)
        XCTAssertEqual(sides.trailing, DockLayout.outer + DockLayout.margin)
        XCTAssertGreaterThan(sides.leading, sides.trailing)
    }

    func testOpenMiniPlayerKeepsItsOldMargins() {
        let sides = DockLayout.miniSides(folded: false, split: true)
        XCTAssertEqual(sides.leading, 26)
        XCTAssertEqual(sides.trailing, 26)
    }
}
