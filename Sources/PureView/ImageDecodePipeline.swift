import AppKit
import ImageIO
import UniformTypeIdentifiers

enum DecodeVariant: Hashable {
    case preview(maxPixelSize: Int)
    case fullResolution

    var cacheSuffix: String {
        switch self {
        case let .preview(maxPixelSize):
            return "preview-\(maxPixelSize)"
        case .fullResolution:
            return "full"
        }
    }
}

struct DecodedImage {
    let url: URL
    let image: NSImage
    let originalPixelSize: CGSize
    let decodedPixelSize: CGSize
    let isFullResolution: Bool
    let byteCost: Int
}

enum DecodeSizing {
    static func previewMaxPixelSize(forScreenPixelSize size: CGSize) -> Int {
        let longestEdge = max(size.width, size.height)
        let withZoomHeadroom = Int((longestEdge * 1.6).rounded(.up))
        let aligned = ((withZoomHeadroom + 511) / 512) * 512
        return min(max(aligned, 3_072), 6_144)
    }

    static func cacheLimitBytes(forPhysicalMemory memory: UInt64) -> Int {
        let mebibyte = UInt64(1_024 * 1_024)
        let proportional = memory / 20
        let lowerBound = UInt64(384) * mebibyte
        let upperBound = UInt64(1_024) * mebibyte
        let bounded = min(max(proportional, lowerBound), upperBound)
        return Int((bounded / mebibyte) * mebibyte)
    }
}

enum PrefetchPlanner {
    static func indices(current: Int, count: Int, direction: Int) -> [Int] {
        guard count > 1, current >= 0, current < count else { return [] }
        let forward = direction < 0 ? -1 : 1
        let primary = (1...4).map { current + ($0 * forward) }
        let secondary = (1...2).map { current - ($0 * forward) }
        return (primary + secondary).filter { $0 >= 0 && $0 < count }
    }
}

private final class DecodedImageBox: NSObject {
    let value: DecodedImage
    init(_ value: DecodedImage) { self.value = value }
}

private final class ImageDecodeOperation: Operation, @unchecked Sendable {
    private let url: URL
    private let variant: DecodeVariant
    private let cache: NSCache<NSString, DecodedImageBox>
    private let key: NSString
    private let completion: ((DecodedImage?) -> Void)?

    init(
        url: URL,
        variant: DecodeVariant,
        cache: NSCache<NSString, DecodedImageBox>,
        key: NSString,
        completion: ((DecodedImage?) -> Void)?
    ) {
        self.url = url
        self.variant = variant
        self.cache = cache
        self.key = key
        self.completion = completion
        super.init()
    }

    override func main() {
        guard !isCancelled else { return }
        let result = autoreleasepool { Self.decode(url: url, variant: variant) }
        guard !isCancelled else { return }
        if let result {
            cache.setObject(DecodedImageBox(result), forKey: key, cost: result.byteCost)
        }
        guard let completion else { return }
        DispatchQueue.main.async {
            guard !self.isCancelled else { return }
            completion(result)
        }
    }

    private static func decode(url: URL, variant: DecodeVariant) -> DecodedImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
            return fallbackDecode(url: url, variant: variant)
        }

        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
        let height = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
        let orientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        var originalSize = CGSize(width: width, height: height)
        if (5...8).contains(orientation) {
            originalSize = CGSize(width: height, height: width)
        }

        let sourceType = CGImageSourceGetType(source) as String?
        if sourceType == UTType.gif.identifier, CGImageSourceGetCount(source) > 1,
           let animatedImage = NSImage(contentsOf: url) {
            let size = originalSize.width > 0 ? originalSize : animatedImage.size
            return DecodedImage(
                url: url,
                image: animatedImage,
                originalPixelSize: size,
                decodedPixelSize: size,
                isFullResolution: true,
                byteCost: estimatedByteCost(width: Int(size.width), height: Int(size.height))
            )
        }

        let maxPixelSize: Int
        let isFullResolution: Bool
        switch variant {
        case let .preview(requestedMax):
            maxPixelSize = max(1, requestedMax)
            isFullResolution = max(width, height) <= Double(requestedMax)
        case .fullResolution:
            maxPixelSize = max(1, Int(max(width, height).rounded(.up)))
            isFullResolution = true
        }

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCache: true,
            kCGImageSourceShouldCacheImmediately: true
        ]

        let cgImage = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            thumbnailOptions as CFDictionary
        ) ?? CGImageSourceCreateImageAtIndex(
            source,
            0,
            [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        )

        guard let cgImage else { return fallbackDecode(url: url, variant: variant) }
        let decodedSize = CGSize(width: cgImage.width, height: cgImage.height)
        if originalSize.width <= 0 || originalSize.height <= 0 {
            originalSize = decodedSize
        }
        let image = NSImage(cgImage: cgImage, size: decodedSize)
        image.isTemplate = false
        return DecodedImage(
            url: url,
            image: image,
            originalPixelSize: originalSize,
            decodedPixelSize: decodedSize,
            isFullResolution: isFullResolution,
            byteCost: cgImage.bytesPerRow * cgImage.height
        )
    }

    private static func fallbackDecode(url: URL, variant: DecodeVariant) -> DecodedImage? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        var proposedRect = NSRect(origin: .zero, size: image.size)
        let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
        let decodedSize = cgImage.map { CGSize(width: $0.width, height: $0.height) } ?? image.size
        return DecodedImage(
            url: url,
            image: image,
            originalPixelSize: decodedSize,
            decodedPixelSize: decodedSize,
            isFullResolution: true,
            byteCost: cgImage.map { $0.bytesPerRow * $0.height }
                ?? estimatedByteCost(width: Int(decodedSize.width), height: Int(decodedSize.height))
        )
    }

    private static func estimatedByteCost(width: Int, height: Int) -> Int {
        max(1, width) * max(1, height) * 4
    }
}

final class ImageDecodePipeline {
    private let interactiveQueue = OperationQueue()
    private let prefetchQueue = OperationQueue()
    private let cache = NSCache<NSString, DecodedImageBox>()
    private var memoryPressureSource: DispatchSourceMemoryPressure?

    let cacheLimitBytes: Int

    init(physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory) {
        cacheLimitBytes = DecodeSizing.cacheLimitBytes(forPhysicalMemory: physicalMemory)
        cache.totalCostLimit = cacheLimitBytes
        cache.countLimit = 80

        interactiveQueue.name = "com.einek.pureview.decode.interactive"
        interactiveQueue.qualityOfService = .userInteractive
        interactiveQueue.maxConcurrentOperationCount = ProcessInfo.processInfo.activeProcessorCount >= 10 ? 3 : 2

        prefetchQueue.name = "com.einek.pureview.decode.prefetch"
        prefetchQueue.qualityOfService = .utility
        prefetchQueue.maxConcurrentOperationCount = 2

        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .main
        )
        source.setEventHandler { [weak self, weak source] in
            guard let self, let source else { return }
            self.cache.removeAllObjects()
            if source.data.contains(.critical) {
                self.prefetchQueue.cancelAllOperations()
            }
        }
        source.activate()
        memoryPressureSource = source
    }

    deinit {
        memoryPressureSource?.cancel()
        interactiveQueue.cancelAllOperations()
        prefetchQueue.cancelAllOperations()
    }

    @discardableResult
    func load(
        _ url: URL,
        variant: DecodeVariant,
        completion: @escaping (DecodedImage?) -> Void
    ) -> Operation? {
        let key = cacheKey(url: url, variant: variant)
        if let cached = cache.object(forKey: key)?.value {
            if Thread.isMainThread {
                completion(cached)
            } else {
                DispatchQueue.main.async { completion(cached) }
            }
            return nil
        }

        let operation = ImageDecodeOperation(
            url: url,
            variant: variant,
            cache: cache,
            key: key,
            completion: completion
        )
        operation.queuePriority = .veryHigh
        interactiveQueue.addOperation(operation)
        return operation
    }

    func prefetch(_ urls: [URL], maxPixelSize: Int) {
        prefetchQueue.cancelAllOperations()
        for url in urls {
            let variant = DecodeVariant.preview(maxPixelSize: maxPixelSize)
            let key = cacheKey(url: url, variant: variant)
            guard cache.object(forKey: key) == nil else { continue }
            let operation = ImageDecodeOperation(
                url: url,
                variant: variant,
                cache: cache,
                key: key,
                completion: nil
            )
            operation.queuePriority = .low
            prefetchQueue.addOperation(operation)
        }
    }

    func cancelPendingWork() {
        interactiveQueue.cancelAllOperations()
        prefetchQueue.cancelAllOperations()
    }

    func cancelPrefetch() {
        prefetchQueue.cancelAllOperations()
    }

    func purgeCache() {
        cache.removeAllObjects()
    }

    private func cacheKey(url: URL, variant: DecodeVariant) -> NSString {
        "\(url.standardizedFileURL.path)|\(variant.cacheSuffix)" as NSString
    }
}
