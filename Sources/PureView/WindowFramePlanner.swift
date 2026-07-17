import CoreGraphics

enum WindowFramePlanner {
    static func frame(
        forPixelSize pixelSize: CGSize,
        backingScale: CGFloat,
        screenFrame: CGRect,
        previousFrame: CGRect?,
        preserveTopLeft: Bool
    ) -> CGRect {
        guard pixelSize.width > 0, pixelSize.height > 0 else {
            return previousFrame ?? CGRect(
                x: screenFrame.midX - 320,
                y: screenFrame.midY - 220,
                width: 640,
                height: 440
            )
        }

        let safeScale = max(backingScale, 1)
        let maximumSize = CGSize(width: screenFrame.width * 0.88, height: screenFrame.height * 0.88)
        var size = CGSize(width: pixelSize.width / safeScale, height: pixelSize.height / safeScale)

        let grow = max(1, max(320 / max(size.width, 1), 220 / max(size.height, 1)))
        size.width *= grow
        size.height *= grow
        let initialShrink = min(1, min(maximumSize.width / size.width, maximumSize.height / size.height))
        size.width *= initialShrink
        size.height *= initialShrink

        if preserveTopLeft, let previousFrame {
            let topLeftX = min(max(previousFrame.minX, screenFrame.minX), screenFrame.maxX - 240)
            let topLeftY = min(max(previousFrame.maxY, screenFrame.minY + 160), screenFrame.maxY)
            let availableSize = CGSize(
                width: max(1, screenFrame.maxX - topLeftX),
                height: max(1, topLeftY - screenFrame.minY)
            )
            let anchoredShrink = min(1, min(availableSize.width / size.width, availableSize.height / size.height))
            size.width *= anchoredShrink
            size.height *= anchoredShrink

            let roundedWidth = size.width.rounded()
            let roundedHeight = size.height.rounded()
            return CGRect(
                x: topLeftX.rounded(),
                y: topLeftY.rounded() - roundedHeight,
                width: roundedWidth,
                height: roundedHeight
            )
        }

        let roundedWidth = size.width.rounded()
        let roundedHeight = size.height.rounded()
        return CGRect(
            x: (screenFrame.midX - roundedWidth / 2).rounded(),
            y: (screenFrame.midY - roundedHeight / 2).rounded(),
            width: roundedWidth,
            height: roundedHeight
        )
    }
}
