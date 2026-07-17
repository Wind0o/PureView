import XCTest
@testable import PureView

final class ImageCatalogTests: XCTestCase {
    func testRecognizesCommonAndRawImageExtensions() {
        for name in [
            "a.jpg", "a.PNG", "a.webp", "a.heic", "a.avif", "a.psd",
            "a.cr3", "a.svg", "a.jxl", "a.icns"
        ] {
            XCTAssertTrue(ImageCatalog.isImageURL(URL(fileURLWithPath: "/tmp/\(name)")), name)
        }
        XCTAssertFalse(ImageCatalog.isImageURL(URL(fileURLWithPath: "/tmp/a.txt")))
    }

    func testDefaultHandlersIncludeModernAndNativeFormats() {
        let identifiers = Set(ImageCatalog.defaultHandlerContentTypes.map(\.identifier))
        XCTAssertTrue(ImageCatalog.contentTypeIdentifiers.contains("public.jpeg-xl"))
        XCTAssertTrue(ImageCatalog.contentTypeIdentifiers.contains("com.apple.icns"))
        XCTAssertFalse(identifiers.contains("public.jpeg-xl"))
        XCTAssertFalse(identifiers.contains("com.apple.icns"))
        XCTAssertFalse(identifiers.contains("public.image"))
        XCTAssertEqual(
            ImageCatalog.bestEffortDefaultHandlerIdentifiers,
            ["com.apple.icns", "public.jpeg-xl"]
        )
    }

    func testUsesNaturalFilenameOrder() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("PureViewTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        for name in ["image10.png", "image2.jpg", "image1.webp", "ignore.txt"] {
            XCTAssertTrue(FileManager.default.createFile(atPath: folder.appendingPathComponent(name).path, contents: Data()))
        }

        XCTAssertEqual(
            ImageCatalog.images(in: folder).map(\.lastPathComponent),
            ["image1.webp", "image2.jpg", "image10.png"]
        )
    }
}
