import XCTest
@testable import RADAR

final class PlayerStageTests: XCTestCase {
    private let phone = CGSize(width: 402, height: 874)
    private let landscape = CGSize(width: 874, height: 402)
    private let pad = CGSize(width: 1024, height: 1366)

    func testQueueButtonTogglesBothWays() {
        XCTAssertEqual(PlayerPanel.cover.toggled, .queue)
        XCTAssertEqual(PlayerPanel.queue.toggled, .cover)
    }

    func testOnlyPortraitPhonesRunTheCoverEdgeToEdge() {
        XCTAssertTrue(PlayerStage.isFullBleed(phone))
        XCTAssertFalse(PlayerStage.isFullBleed(landscape))
        XCTAssertFalse(PlayerStage.isFullBleed(pad))
    }

    func testFullBleedCoverFillsTheWidthFromTheTop() {
        let r = PlayerStage.coverFrame(size: phone, slot: .zero)
        XCTAssertEqual(r.origin, .zero)
        XCTAssertEqual(r.width, 402)
        XCTAssertEqual(r.height, (402 * 1.3 as CGFloat).rounded())
    }

    func testFullBleedCoverLeavesRoomForControlsOnAShortPhone() {
        let se = CGSize(width: 375, height: 667)
        XCTAssertEqual(PlayerStage.coverFrame(size: se, slot: .zero).height, (667 * 0.6 as CGFloat).rounded())
    }

    func testCardIsASquareCentredInItsSlot() {
        let slot = CGRect(x: 232, y: 52, width: 560, height: 700)
        let r = PlayerStage.coverFrame(size: pad, slot: slot)
        XCTAssertEqual(r.width, r.height)
        XCTAssertEqual(r.width, 460)
        XCTAssertEqual(r.midX, slot.midX)
        XCTAssertEqual(r.midY, slot.midY)
    }

    func testCardNeverGoesNegativeWhenThereIsNoRoom() {
        let r = PlayerStage.coverFrame(size: landscape, slot: CGRect(x: 0, y: 40, width: 500, height: 4))
        XCTAssertEqual(r.width, 0)
    }

    func testThumbnailSitsAtTheLeftOfTheContentColumn() {
        XCTAssertEqual(PlayerStage.thumbFrame(size: phone, safeTop: 62),
                       CGRect(x: 24, y: 62 + PlayerStage.grabberHeight, width: 56, height: 56))
        XCTAssertEqual(PlayerStage.thumbFrame(size: pad, safeTop: 24).minX, (1024 - 560) / 2 + 24)
    }

    func testCoverTravelsBetweenItsTwoFrames() {
        let a = CGRect(x: 0, y: 0, width: 400, height: 500), b = CGRect(x: 24, y: 100, width: 56, height: 56)
        XCTAssertEqual(PlayerStage.lerp(a, b, 0), a)
        XCTAssertEqual(PlayerStage.lerp(a, b, 1), b)
        XCTAssertEqual(PlayerStage.lerp(a, b, 0.5), CGRect(x: 12, y: 50, width: 228, height: 278))
    }

    func testSpringOvershootNeverGivesANegativeSize() {
        let a = CGRect(x: 0, y: 0, width: 400, height: 500)
        XCTAssertGreaterThanOrEqual(PlayerStage.lerp(a, .zero, 1.1).width, 0)
    }

    func testShortScreensGiveTheQueueTheTransportSpace() {
        XCTAssertFalse(PlayerStage.showsTransport(panel: .queue, size: landscape))
        XCTAssertTrue(PlayerStage.showsTransport(panel: .cover, size: landscape))
        XCTAssertTrue(PlayerStage.showsTransport(panel: .queue, size: phone))
        XCTAssertTrue(PlayerStage.showsTransport(panel: .queue, size: CGSize(width: 375, height: 667)))
    }

    func testVolumeRowIsDroppedOnlyOnShortScreens() {
        XCTAssertFalse(PlayerStage.showsVolume(size: landscape))
        XCTAssertTrue(PlayerStage.showsVolume(size: phone))
        XCTAssertTrue(PlayerStage.showsVolume(size: CGSize(width: 375, height: 667)))
        XCTAssertTrue(PlayerStage.showsVolume(size: pad))
    }

    func testDraggingTheQueueScrollsItInsteadOfClosingThePlayer() {
        let list = CGRect(x: 24, y: 180, width: 354, height: 340)
        XCTAssertFalse(PlayerStage.allowsPull(panel: .queue, start: CGPoint(x: 200, y: 300), list: list))
        XCTAssertTrue(PlayerStage.allowsPull(panel: .queue, start: CGPoint(x: 200, y: 120), list: list))
        XCTAssertTrue(PlayerStage.allowsPull(panel: .cover, start: CGPoint(x: 200, y: 300), list: list))
    }
}
