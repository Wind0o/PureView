import AppKit

private final class PassthroughImageView: NSImageView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

final class ImageCanvasView: NSView {
    var onPreviousImage: (() -> Void)?
    var onNextImage: (() -> Void)?
    var onOpenURL: ((URL) -> Void)?
    var onChromeVisibilityChanged: ((Bool) -> Void)?
    var onZoomChanged: ((CGFloat) -> Void)?
    var onEscape: (() -> Void)?
    var onToggleFullscreen: (() -> Void)?

    private let imageView = PassthroughImageView()
    private let immersiveBackgroundLayer = CALayer()
    private let immersiveDimmingLayer = CALayer()
    private var scrollResolver = ScrollIntentResolver()
    private var panOffset = CGPoint.zero
    private var dragOrigin = CGPoint.zero
    private var panAtDragStart = CGPoint.zero
    private var imagePixelSize = CGSize(width: 1, height: 1)
    private var trackingAreaReference: NSTrackingArea?
    private var cursorHideWorkItem: DispatchWorkItem?
    private var isImmersiveFullscreen = false

    private(set) var zoomFactor: CGFloat = 1

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = true
        layer?.drawsAsynchronously = true

        immersiveBackgroundLayer.contentsGravity = .resizeAspectFill
        immersiveBackgroundLayer.minificationFilter = .trilinear
        immersiveBackgroundLayer.magnificationFilter = .linear
        immersiveBackgroundLayer.opacity = 0
        immersiveBackgroundLayer.drawsAsynchronously = true
        layer?.addSublayer(immersiveBackgroundLayer)

        immersiveDimmingLayer.backgroundColor = NSColor.black.cgColor
        immersiveDimmingLayer.opacity = 0
        layer?.addSublayer(immersiveDimmingLayer)

        imageView.imageAlignment = .alignCenter
        imageView.imageScaling = .scaleAxesIndependently
        imageView.animates = true
        imageView.wantsLayer = true
        imageView.layer?.minificationFilter = .trilinear
        imageView.layer?.magnificationFilter = .linear
        imageView.layer?.drawsAsynchronously = true
        addSubview(imageView)

        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        cursorHideWorkItem?.cancel()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
        window?.makeFirstResponder(self)
        updateLayerScale()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaReference {
            removeTrackingArea(trackingAreaReference)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaReference = area
    }

    func display(_ image: NSImage, pixelSize: CGSize, preservingViewport: Bool = false) {
        imagePixelSize = pixelSize.width > 0 && pixelSize.height > 0
            ? pixelSize
            : image.size
        imageView.image = image
        immersiveBackgroundLayer.contents = image
        if preservingViewport {
            needsLayout = true
        } else {
            resetZoom(animated: false)
        }
    }

    func setImmersiveFullscreen(_ enabled: Bool) {
        isImmersiveFullscreen = enabled
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.18)
        immersiveBackgroundLayer.opacity = enabled ? 0.86 : 0
        immersiveDimmingLayer.opacity = enabled ? 0.24 : 0
        CATransaction.commit()
        scheduleCursorHide()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        updateLayerScale()
        constrainPan()
        let fittedRect = aspectFitRect(imageSize: imagePixelSize, inside: bounds)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        immersiveBackgroundLayer.frame = bounds.insetBy(dx: -18, dy: -18)
        immersiveDimmingLayer.frame = bounds

        imageView.layer?.setAffineTransform(.identity)
        imageView.frame = fittedRect
        imageView.layer?.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        imageView.layer?.position = CGPoint(
            x: fittedRect.midX + panOffset.x,
            y: fittedRect.midY + panOffset.y
        )
        imageView.layer?.setAffineTransform(CGAffineTransform(scaleX: zoomFactor, y: zoomFactor))
        CATransaction.commit()
    }

    override func scrollWheel(with event: NSEvent) {
        let action = scrollResolver.resolve(
            deltaX: event.scrollingDeltaX,
            deltaY: event.scrollingDeltaY,
            hasPreciseDeltas: event.hasPreciseScrollingDeltas,
            modifiers: event.modifierFlags,
            phase: event.phase,
            timestamp: event.timestamp
        )

        switch action {
        case .previousImage:
            onPreviousImage?()
        case .nextImage:
            onNextImage?()
        case let .zoom(multiplier):
            setZoom(zoomFactor * multiplier, anchoredAt: convert(event.locationInWindow, from: nil))
        case nil:
            break
        }
    }

    override func magnify(with event: NSEvent) {
        setZoom(zoomFactor * (1 + event.magnification), anchoredAt: convert(event.locationInWindow, from: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        let isNearTop = location.y >= bounds.height - 58
        onChromeVisibilityChanged?(isNearTop)
        if isNearTop {
            cursorHideWorkItem?.cancel()
        } else {
            scheduleCursorHide()
        }
    }

    override func mouseExited(with event: NSEvent) {
        cursorHideWorkItem?.cancel()
        onChromeVisibilityChanged?(false)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            if zoomFactor > 1.001 {
                resetZoom(animated: true)
            } else {
                onToggleFullscreen?()
            }
            return
        }
        if zoomFactor <= 1.001 {
            window?.performDrag(with: event)
            return
        }
        dragOrigin = convert(event.locationInWindow, from: nil)
        panAtDragStart = panOffset
        NSCursor.closedHand.push()
    }

    override func mouseDragged(with event: NSEvent) {
        guard zoomFactor > 1.001 else { return }
        let location = convert(event.locationInWindow, from: nil)
        panOffset = CGPoint(
            x: panAtDragStart.x + location.x - dragOrigin.x,
            y: panAtDragStart.y + location.y - dragOrigin.y
        )
        constrainPan()
        needsLayout = true
    }

    override func mouseUp(with event: NSEvent) {
        if zoomFactor > 1.001 {
            NSCursor.pop()
        }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123, 126: // left / up
            onPreviousImage?()
        case 124, 125, 49: // right / down / space
            onNextImage?()
        case 53: // escape
            onEscape?()
        case 3: // f
            onToggleFullscreen?()
        case 24: // +
            setZoom(zoomFactor * 1.2, anchoredAt: CGPoint(x: bounds.midX, y: bounds.midY))
        case 27: // -
            setZoom(zoomFactor / 1.2, anchoredAt: CGPoint(x: bounds.midX, y: bounds.midY))
        case 29: // 0
            resetZoom(animated: true)
        default:
            super.keyDown(with: event)
        }
    }

    func resetZoom(animated: Bool) {
        zoomFactor = 1
        panOffset = .zero
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animator().needsLayout = true
            }
        } else {
            needsLayout = true
        }
        onZoomChanged?(zoomFactor)
    }

    private func setZoom(_ proposedZoom: CGFloat, anchoredAt anchor: CGPoint) {
        let newZoom = min(max(proposedZoom, 1), 32)
        guard abs(newZoom - zoomFactor) > 0.0001 else { return }

        let oldZoom = zoomFactor
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let relativeX = anchor.x - center.x - panOffset.x
        let relativeY = anchor.y - center.y - panOffset.y
        let ratio = newZoom / oldZoom
        panOffset = CGPoint(
            x: anchor.x - center.x - relativeX * ratio,
            y: anchor.y - center.y - relativeY * ratio
        )
        zoomFactor = newZoom
        constrainPan()
        needsLayout = true
        onZoomChanged?(zoomFactor)
    }

    private func constrainPan() {
        guard zoomFactor > 1 else {
            panOffset = .zero
            return
        }
        let fitted = aspectFitRect(imageSize: imagePixelSize, inside: bounds)
        let maxX = max(0, (fitted.width * zoomFactor - bounds.width) / 2)
        let maxY = max(0, (fitted.height * zoomFactor - bounds.height) / 2)
        panOffset.x = min(max(panOffset.x, -maxX), maxX)
        panOffset.y = min(max(panOffset.y, -maxY), maxY)
    }

    private func aspectFitRect(imageSize: CGSize, inside bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              bounds.width > 0, bounds.height > 0 else { return bounds }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    private func updateLayerScale() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        layer?.contentsScale = scale
        imageView.layer?.contentsScale = scale
        immersiveBackgroundLayer.contentsScale = scale
        immersiveDimmingLayer.contentsScale = scale
    }

    private func scheduleCursorHide() {
        cursorHideWorkItem?.cancel()
        let work = DispatchWorkItem {
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        cursorHideWorkItem = work
        let delay = isImmersiveFullscreen ? 0.7 : 1.25
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggedImageURL(from: sender) == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = draggedImageURL(from: sender) else { return false }
        onOpenURL?(url)
        return true
    }

    private func draggedImageURL(from sender: NSDraggingInfo) -> URL? {
        guard let item = sender.draggingPasteboard.pasteboardItems?.first,
              let value = item.string(forType: .fileURL),
              let url = URL(string: value),
              ImageCatalog.isImageURL(url) else { return nil }
        return url
    }
}
