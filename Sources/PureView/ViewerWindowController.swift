import AppKit

final class ViewerWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class ViewerWindowController: NSWindowController, NSWindowDelegate {
    private let canvas = ImageCanvasView()
    private let chrome = ChromeOverlayView()
    private let rootView = NSView()
    private let decodePipeline = ImageDecodePipeline()
    private let catalogQueue = DispatchQueue(
        label: "com.einek.pureview.catalog",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private var imageURLs: [URL] = []
    private var currentIndex = 0
    private var currentDecodedImage: DecodedImage?
    private var currentLoadOperation: Operation?
    private var fullResolutionLoadOperation: Operation?
    private var requestGeneration = 0
    private var catalogGeneration = 0
    private var lastNavigationDirection = 1
    private var chromeHideWorkItem: DispatchWorkItem?
    private var hasPresentedImage = false

    var currentURL: URL? {
        guard imageURLs.indices.contains(currentIndex) else { return nil }
        return imageURLs[currentIndex]
    }

    init() {
        let window = ViewerWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init(window: window)

        window.delegate = self
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.hasShadow = true
        window.minSize = NSSize(width: 240, height: 160)
        window.collectionBehavior = [.fullScreenPrimary, .managed]
        window.animationBehavior = .documentWindow
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true

        rootView.wantsLayer = true
        rootView.layer?.backgroundColor = NSColor.clear.cgColor
        rootView.layer?.cornerRadius = 14
        rootView.layer?.cornerCurve = .continuous
        rootView.layer?.masksToBounds = true
        window.contentView = rootView

        canvas.translatesAutoresizingMaskIntoConstraints = false
        chrome.translatesAutoresizingMaskIntoConstraints = false
        rootView.addSubview(canvas)
        rootView.addSubview(chrome)

        NSLayoutConstraint.activate([
            canvas.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            canvas.topAnchor.constraint(equalTo: rootView.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            chrome.leadingAnchor.constraint(equalTo: rootView.leadingAnchor, constant: 10),
            chrome.trailingAnchor.constraint(equalTo: rootView.trailingAnchor, constant: -10),
            chrome.topAnchor.constraint(equalTo: rootView.topAnchor, constant: 10),
            chrome.heightAnchor.constraint(equalToConstant: 38)
        ])

        chrome.alphaValue = 0
        chrome.isHidden = true
        wireActions()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func open(_ url: URL) {
        catalogGeneration &+= 1
        let generation = catalogGeneration
        var isDirectory: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)

        if isDirectory.boolValue {
            catalogQueue.async { [weak self] in
                let candidates = ImageCatalog.images(in: url)
                DispatchQueue.main.async {
                    guard let self, generation == self.catalogGeneration else { return }
                    guard let first = candidates.first else {
                        self.presentError("这个文件夹里没有可显示的图片")
                        return
                    }
                    self.imageURLs = candidates
                    self.currentIndex = 0
                    self.requestImage(first, direction: 1)
                }
            }
            return
        }

        guard ImageCatalog.isImageURL(url) else {
            presentError("不支持的图片格式：\(url.pathExtension)")
            return
        }
        let standardizedURL = url.standardizedFileURL
        imageURLs = [standardizedURL]
        currentIndex = 0
        requestImage(standardizedURL, direction: 1)

        catalogQueue.async { [weak self] in
            let candidates = ImageCatalog.images(around: standardizedURL)
            DispatchQueue.main.async {
                guard let self,
                      generation == self.catalogGeneration,
                      self.currentURL?.standardizedFileURL == standardizedURL else { return }
                self.imageURLs = candidates
                self.currentIndex = candidates.firstIndex(where: {
                    $0.standardizedFileURL == standardizedURL
                }) ?? 0
                if self.currentDecodedImage != nil {
                    self.prefetchNeighbors(direction: self.lastNavigationDirection)
                }
            }
        }
    }

    func navigate(by offset: Int) {
        guard !imageURLs.isEmpty else { return }
        let newIndex = currentIndex + offset
        guard imageURLs.indices.contains(newIndex) else { return }
        currentIndex = newIndex
        lastNavigationDirection = offset < 0 ? -1 : 1
        requestImage(imageURLs[currentIndex], direction: lastNavigationDirection)
    }

    func resetZoom() {
        canvas.resetZoom(animated: true)
    }

    func toggleFullscreen() {
        window?.toggleFullScreen(nil)
    }

    func revealCurrentImage() {
        guard let currentURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([currentURL])
    }

    private func wireActions() {
        canvas.onPreviousImage = { [weak self] in self?.navigate(by: -1) }
        canvas.onNextImage = { [weak self] in self?.navigate(by: 1) }
        canvas.onOpenURL = { [weak self] url in self?.open(url) }
        canvas.onChromeVisibilityChanged = { [weak self] visible in
            self?.setChromeVisible(visible)
        }
        canvas.onZoomChanged = { [weak self] factor in
            if factor >= 1.6 {
                self?.requestFullResolutionIfNeeded()
            }
        }
        canvas.onEscape = { [weak self] in self?.handleEscape() }
        canvas.onToggleFullscreen = { [weak self] in self?.toggleFullscreen() }

        chrome.onClose = { [weak self] in self?.close() }
        chrome.onMinimize = { [weak self] in self?.window?.miniaturize(nil) }
        chrome.onZoom = { [weak self] in self?.toggleFullscreen() }
    }

    private func requestImage(_ url: URL, direction: Int) {
        requestGeneration &+= 1
        let generation = requestGeneration
        currentLoadOperation?.cancel()
        fullResolutionLoadOperation?.cancel()
        decodePipeline.cancelPrefetch()
        currentDecodedImage = nil

        let variant = DecodeVariant.preview(maxPixelSize: previewMaxPixelSize)
        currentLoadOperation = decodePipeline.load(url, variant: variant) { [weak self] decoded in
            guard let self,
                  generation == self.requestGeneration,
                  self.currentURL?.standardizedFileURL == url.standardizedFileURL else { return }
            guard let decoded else {
                self.presentError("图片无法解码：\(url.lastPathComponent)")
                return
            }
            self.apply(decoded, preservingViewport: false)
            self.prefetchNeighbors(direction: direction)
        }
    }

    private func apply(_ decoded: DecodedImage, preservingViewport: Bool) {
        currentDecodedImage = decoded
        if window?.styleMask.contains(.fullScreen) != true {
            fitWindow(to: decoded.originalPixelSize)
        }
        canvas.display(
            decoded.image,
            pixelSize: decoded.originalPixelSize,
            preservingViewport: preservingViewport
        )
        chrome.updateTitle(decoded.url.lastPathComponent)
        window?.title = decoded.url.lastPathComponent
        window?.representedURL = decoded.url
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(canvas)
        hasPresentedImage = true
    }

    private func requestFullResolutionIfNeeded() {
        guard let currentDecodedImage,
              !currentDecodedImage.isFullResolution,
              fullResolutionLoadOperation == nil,
              (
                currentDecodedImage.originalPixelSize.width > currentDecodedImage.decodedPixelSize.width * 1.05
                    || currentDecodedImage.originalPixelSize.height > currentDecodedImage.decodedPixelSize.height * 1.05
              )
        else { return }

        let url = currentDecodedImage.url
        let generation = requestGeneration
        fullResolutionLoadOperation = decodePipeline.load(url, variant: .fullResolution) { [weak self] decoded in
            guard let self else { return }
            self.fullResolutionLoadOperation = nil
            guard generation == self.requestGeneration,
                  self.currentURL?.standardizedFileURL == url.standardizedFileURL,
                  let decoded else { return }
            self.apply(decoded, preservingViewport: true)
        }
    }

    private func prefetchNeighbors(direction: Int) {
        let indices = PrefetchPlanner.indices(
            current: currentIndex,
            count: imageURLs.count,
            direction: direction
        )
        decodePipeline.prefetch(indices.map { imageURLs[$0] }, maxPixelSize: previewMaxPixelSize)
    }

    private var previewMaxPixelSize: Int {
        let screen = window?.screen ?? NSScreen.main
        let scale = screen?.backingScaleFactor ?? 1
        let frame = screen?.frame.size ?? CGSize(width: 2_560, height: 1_440)
        return DecodeSizing.previewMaxPixelSize(
            forScreenPixelSize: CGSize(width: frame.width * scale, height: frame.height * scale)
        )
    }

    private func fitWindow(to pixelSize: CGSize) {
        guard pixelSize.width > 0, pixelSize.height > 0 else { return }
        let screenFrame = (window?.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1_440, height: 900)
        let backingScale = window?.backingScaleFactor ?? 2
        let shouldPreserveTopLeft = window?.isVisible == true && hasPresentedImage
        let frame = WindowFramePlanner.frame(
            forPixelSize: pixelSize,
            backingScale: backingScale,
            screenFrame: screenFrame,
            previousFrame: window?.frame,
            preserveTopLeft: shouldPreserveTopLeft
        )

        window?.aspectRatio = pixelSize
        window?.setFrame(frame, display: true, animate: false)
    }

    private func setChromeVisible(_ visible: Bool) {
        chromeHideWorkItem?.cancel()
        if visible {
            chrome.isHidden = false
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.1
                chrome.animator().alphaValue = 1
            }
        } else {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                NSAnimationContext.runAnimationGroup({ context in
                    context.duration = 0.14
                    self.chrome.animator().alphaValue = 0
                }, completionHandler: {
                    self.chrome.isHidden = true
                })
            }
            chromeHideWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
        }
    }

    private func handleEscape() {
        if canvas.zoomFactor > 1.001 {
            canvas.resetZoom(animated: true)
        } else if window?.styleMask.contains(.fullScreen) == true {
            window?.toggleFullScreen(nil)
        }
    }

    private func presentError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "PureView"
        alert.informativeText = message
        alert.runModal()
    }

    func windowWillEnterFullScreen(_ notification: Notification) {
        rootView.layer?.cornerRadius = 0
        window?.hasShadow = false
        canvas.setImmersiveFullscreen(true)
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        rootView.layer?.cornerRadius = 14
        window?.hasShadow = true
        canvas.setImmersiveFullscreen(false)
        if let currentDecodedImage {
            fitWindow(to: currentDecodedImage.originalPixelSize)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        window?.makeFirstResponder(canvas)
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard let currentURL else { return }
        requestImage(currentURL, direction: lastNavigationDirection)
    }

    func windowWillClose(_ notification: Notification) {
        currentLoadOperation?.cancel()
        fullResolutionLoadOperation?.cancel()
        decodePipeline.cancelPendingWork()
    }

    func window(
        _ window: NSWindow,
        willUseFullScreenPresentationOptions proposedOptions: NSApplication.PresentationOptions
    ) -> NSApplication.PresentationOptions {
        [.fullScreen, .autoHideDock, .autoHideMenuBar]
    }
}
