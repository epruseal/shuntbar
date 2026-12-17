import AppKit
import XCTest
@testable import Shuntbar

final class WindowFitTests: XCTestCase {
    private let screen = NSRect(x: 0, y: 50, width: 1000, height: 800)

    func testShrinkKeepsTopEdge() {
        // A panel left at an earlier, larger size shrinks to the content.
        let current = NSRect(x: 100, y: 400, width: 400, height: 437)
        let fitted = WindowFit.frame(current: current, chrome: 0, height: 402, limit: 800)
        XCTAssertEqual(fitted, NSRect(x: 100, y: 435, width: 400, height: 402))
        XCTAssertEqual(fitted.maxY, current.maxY)
        XCTAssertTrue(WindowFit.needsResize(current: current, fitted: fitted))
    }

    func testGrowKeepsTopEdgeAndAddsChrome() {
        // A titled window: 28 pt of title bar sits outside the content.
        let current = NSRect(x: 100, y: 600, width: 400, height: 166)
        let fitted = WindowFit.frame(current: current, chrome: 28, height: 703, limit: 800)
        XCTAssertEqual(fitted.height, 731)
        XCTAssertEqual(fitted.maxY, current.maxY)
    }

    func testHeightIsCappedAtLimit() {
        let current = NSRect(x: 0, y: 500, width: 400, height: 300)
        let fitted = WindowFit.frame(current: current, chrome: 28, height: 2000, limit: 722)
        XCTAssertEqual(fitted.height, 750)
        XCTAssertEqual(fitted.minY, 50)
    }

    func testNoResizeWithinRoundingNoise() {
        let current = NSRect(x: 0, y: 0, width: 400, height: 402.2)
        let fitted = WindowFit.frame(current: current, chrome: 0, height: 402, limit: 800)
        XCTAssertFalse(WindowFit.needsResize(current: current, fitted: fitted))
    }

    func testLimitIsSpaceBelowContentTop() {
        XCTAssertEqual(WindowFit.heightLimit(contentTop: 772, visibleFrame: screen), 722)
    }

    func testLimitNeverExceedsVisibleHeight() {
        XCTAssertEqual(WindowFit.heightLimit(contentTop: 2000, visibleFrame: screen), 800)
    }

    func testLimitIsZeroBelowScreen() {
        XCTAssertEqual(WindowFit.heightLimit(contentTop: 10, visibleFrame: screen), 0)
    }
}
