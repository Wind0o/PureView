import Foundation
import UniformTypeIdentifiers

enum ImageCatalog {
    static let bestEffortDefaultHandlerIdentifiers: Set<String> = [
        "com.apple.icns",
        "public.jpeg-xl"
    ]

    static let contentTypeIdentifiers = [
        "public.image",
        "public.jpeg",
        "public.jpeg-2000",
        "public.png",
        "public.tiff",
        "com.compuserve.gif",
        "com.microsoft.bmp",
        "com.microsoft.ico",
        "com.apple.icns",
        "org.webmproject.webp",
        "public.heic",
        "public.heif",
        "public.avif",
        "public.svg-image",
        "public.jpeg-xl",
        "com.adobe.photoshop-image",
        "com.truevision.tga-image",
        "public.camera-raw-image",
        "com.adobe.raw-image",
        "com.ilm.openexr-image",
        "public.radiance"
    ]

    static let defaultHandlerContentTypes: [UTType] = contentTypeIdentifiers
        .filter {
            $0 != "public.image"
                && !bestEffortDefaultHandlerIdentifiers.contains($0)
        }
        .compactMap(UTType.init)

    private static let fallbackExtensions: Set<String> = [
        "jpg", "jpeg", "jpe", "jfif", "png", "gif", "tif", "tiff", "bmp",
        "webp", "heic", "heif", "avif", "ico", "icns", "svg", "svgz", "psd",
        "tga", "jp2", "j2k", "jpf", "jpx", "jxl", "hdr", "exr",
        "dng", "raw", "arw", "cr2", "cr3", "nef", "nrw", "orf", "raf",
        "rw2", "pef", "srw", "x3f", "3fr", "erf", "kdc", "mos", "mrw"
    ]

    static func isImageURL(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        let ext = url.pathExtension.lowercased()
        if fallbackExtensions.contains(ext) { return true }
        guard let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .image)
    }

    static func images(in directory: URL) -> [URL] {
        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isHiddenKey,
            .contentTypeKey,
            .nameKey
        ]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )) ?? []

        return urls.filter { url in
            guard isImageURL(url) else { return false }
            let values = try? url.resourceValues(forKeys: Set(keys))
            return values?.isRegularFile != false && values?.isHidden != true
        }.sorted { lhs, rhs in
            lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
        }
    }

    static func images(around fileURL: URL) -> [URL] {
        var urls = images(in: fileURL.deletingLastPathComponent())
        if !urls.contains(where: { $0.standardizedFileURL == fileURL.standardizedFileURL }) {
            urls.append(fileURL)
            urls.sort {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }
        }
        return urls
    }
}
