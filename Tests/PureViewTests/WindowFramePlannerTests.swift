import XCTest
@testable import PureView

final class WindowFramePlannerTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 2_560, height: 1_415)

    func testSwitchingFromSquareToLandscapeKeepsTopLeftFixed() {
        let previous = CGRect(x: 620, y: 180, width: 1_100, height: 1_100)
        let next = WindowFramePlanner.frame(
            forPixelSize: CGSize(width: 2_560, height: 1_440),
            backingScale: 1,
            screenFrame: screen,
            previousFrame: previous,
            preserveTopLeft: true
        )

        XCTAssertEqual(next.minX, previous.minX, accuracy: 0.5)
        XCTAssertEqual(next.maxY, previous.maxY, accuracy: 0.5)
        XCTAssertEqual(next.width / next.height, 2_560.0 / 1_440.0, accuracy: 0.002)
    }

    func testSwitchingFromLandscapeToPortraitKeepsTopLeftFixed() {
        let previous = CGRect(x: 420, y: 360, width: 1_400, height: 788)
        let next = WindowFramePlanner.frame(
            forPixelSize: CGSize(width: 2_000, height: 3_000),
            backingScale: 1,
            screenFrame: screen,
            previousFrame: previous,
            preserveTopLeft: true
        )

        XCTAssertEqual(next.minX, previous.minX, accuracy: 0.5)
        XCTAssertEqual(next.maxY, previous.maxY, accuracy: 0.5)
        XCTAssertEqual(next.width / next.height, 2.0 / 3.0, accuracy: 0.002)
    }

    func testNearScreenEdgeShrinksInsteadOfMovingAnchor() {
        let previous = CGRect(x: 2_100, y: 900, width: 320, height: 320)
        let next = WindowFramePlanner.frame(
            forPixelSize: CGSize(width: 3_840, height: 2_160),
            backingScale: 1,
            screenFrame: screen,
            previousFrame: previous,
            preserveTopLeft: true
        )

        XCTAssertEqual(next.minX, previous.minX, accuracy: 0.5)
        XCTAssertEqual(next.maxY, previous.maxY, accuracy: 0.5)
        XCTAssertLessThanOrEqual(next.maxX, screen.maxX + 0.5)
        XCTAssertGreaterThanOrEqual(next.minY, screen.minY - 0.5)
    }

    func testFirstImageStillOpensCentered() {
        let frame = WindowFramePlanner.frame(
            forPixelSize: CGSize(width: 1_600, height: 900),
            backingScale: 1,
            screenFrame: screen,
            previousFrame: nil,
            preserveTopLeft: false
        )

        XCTAssertEqual(frame.midX, screen.midX, accuracy: 0.5)
        XCTAssertEqual(frame.midY, screen.midY, accuracy: 0.5)
    }
}
