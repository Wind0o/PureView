import AppKit
import XCTest
@testable import PureView

final class ScrollIntentResolverTests: XCTestCase {
    func testMouseWheelUpAndDownNavigateImages() {
        var resolver = ScrollIntentResolver()
        XCTAssertEqual(
            resolver.resolve(deltaX: 0, deltaY: 1, hasPreciseDeltas: false, modifiers: [], phase: [], timestamp: 1),
            .previousImage
        )
        XCTAssertEqual(
            resolver.resolve(deltaX: 0, deltaY: -1, hasPreciseDeltas: false, modifiers: [], phase: [], timestamp: 2),
            .nextImage
        )
    }

    func testControlWheelZoomsInsteadOfNavigating() {
        var resolver = ScrollIntentResolver()
        let zoomIn = resolver.resolve(
            deltaX: 0,
            deltaY: 1,
            hasPreciseDeltas: false,
            modifiers: [.control],
            phase: [],
            timestamp: 1
        )
        let zoomOut = resolver.resolve(
            deltaX: 0,
            deltaY: -1,
            hasPreciseDeltas: false,
            modifiers: [.control],
            phase: [],
            timestamp: 1.01
        )
        guard case let .zoom(up)? = zoomIn, case let .zoom(down)? = zoomOut else {
            return XCTFail("Control + wheel must produce zoom actions")
        }
        XCTAssertGreaterThan(up, 1)
        XCTAssertLessThan(down, 1)
    }

    func testPreciseTrackpadNavigatesQuicklyAndContinuously() {
        var resolver = ScrollIntentResolver()
        XCTAssertNil(resolver.resolve(deltaX: 0, deltaY: -3, hasPreciseDeltas: true, modifiers: [], phase: .began, timestamp: 10))
        XCTAssertEqual(
            resolver.resolve(deltaX: 0, deltaY: -3, hasPreciseDeltas: true, modifiers: [], phase: .changed, timestamp: 10.01),
            .nextImage
        )
        XCTAssertNil(
            resolver.resolve(deltaX: 0, deltaY: -6, hasPreciseDeltas: true, modifiers: [], phase: .changed, timestamp: 10.05)
        )
        XCTAssertEqual(
            resolver.resolve(deltaX: 0, deltaY: -6, hasPreciseDeltas: true, modifiers: [], phase: .changed, timestamp: 10.27),
            .nextImage
        )
        XCTAssertNil(resolver.resolve(deltaX: 0, deltaY: 0, hasPreciseDeltas: true, modifiers: [], phase: .ended, timestamp: 10.2))
    }
}
