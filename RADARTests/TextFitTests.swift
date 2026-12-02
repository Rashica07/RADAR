import SwiftUI
import XCTest
@testable import RADAR

final class TextFitTests: XCTestCase {
    func testNormalSizesKeepTitlesToOneLine() {
        for size in [DynamicTypeSize.xSmall, .large, .xxxLarge] { XCTAssertEqual(TextFit.lines(for: size), 1) }
    }

    func testAccessibilitySizesLetTitlesWrap() {
        for size in [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5] { XCTAssertEqual(TextFit.lines(for: size), 3) }
    }
}
