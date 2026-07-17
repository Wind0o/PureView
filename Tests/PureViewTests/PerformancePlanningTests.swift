import XCTest
@testable import PureView

final class PerformancePlanningTests: XCTestCase {
    private var pipeline: ImageDecodePipeline?

    func testM4QHDPreviewSizingLeavesZoomHeadroom() {
        XCTAssertEqual(
            DecodeSizing.previewMaxPixelSize(forScreenPixelSize: CGSize(width: 2_560, height: 1_440)),
            4_096
        )
    }

    func testCacheBudgetScalesWithoutConsumingAllMemory() {
        let gibibyte = UInt64(1_024 * 1_024 * 1_024)
        XCTAssertEqual(DecodeSizing.cacheLimitBytes(forPhysicalMemory: 16 * gibibyte), 819 * 1_024 * 1_024)
        XCTAssertEqual(DecodeSizing.cacheLimitBytes(forPhysicalMemory: 4 * gibibyte), 384 * 1_024 * 1_024)
        XCTAssertEqual(DecodeSizing.cacheLimitBytes(forPhysicalMemory: 64 * gibibyte), 1_024 * 1_024 * 1_024)
    }

    func testPrefetchFavorsNavigationDirection() {
        XCTAssertEqual(PrefetchPlanner.indices(current: 5, count: 20, direction: 1), [6, 7, 8, 9, 4, 3])
        XCTAssertEqual(PrefetchPlanner.indices(current: 5, count: 20, direction: -1), [4, 3, 2, 1, 6, 7])
        XCTAssertEqual(PrefetchPlanner.indices(current: 0, count: 3, direction: -1), [1, 2])
    }

    func testImageIOPipelineUsesPreviewThenFullResolution() throws {
        let path = "/System/Library/Desktop Pictures/iMac Blue.heic"
        guard FileManager.default.fileExists(atPath: path) else {
            throw XCTSkip("System HEIC benchmark fixture is unavailable")
        }
        let url = URL(fileURLWithPath: path)
        let pipeline = ImageDecodePipeline()
        self.pipeline = pipeline

        let previewExpectation = expectation(description: "preview decode")
        pipeline.load(url, variant: .preview(maxPixelSize: 4_096)) { decoded in
            XCTAssertEqual(decoded?.decodedPixelSize.width, 4_096)
            XCTAssertEqual(decoded?.decodedPixelSize.height, 4_096)
            XCTAssertEqual(decoded?.originalPixelSize.width, 6_016)
            XCTAssertFalse(decoded?.isFullResolution ?? true)
            previewExpectation.fulfill()
        }
        wait(for: [previewExpectation], timeout: 3)

        var cacheHitWasSynchronous = false
        var cacheHitOperation: Operation?
        let verifyCacheHit = {
            cacheHitOperation = pipeline.load(url, variant: .preview(maxPixelSize: 4_096)) { decoded in
                cacheHitWasSynchronous = decoded != nil
            }
        }
        if Thread.isMainThread {
            verifyCacheHit()
        } else {
            DispatchQueue.main.sync(execute: verifyCacheHit)
        }
        XCTAssertNil(cacheHitOperation)
        XCTAssertTrue(cacheHitWasSynchronous)

        let fullExpectation = expectation(description: "full decode")
        pipeline.load(url, variant: .fullResolution) { decoded in
            XCTAssertEqual(decoded?.decodedPixelSize.width, 6_016)
            XCTAssertEqual(decoded?.decodedPixelSize.height, 6_016)
            XCTAssertTrue(decoded?.isFullResolution ?? false)
            fullExpectation.fulfill()
        }
        wait(for: [fullExpectation], timeout: 3)
    }
}
