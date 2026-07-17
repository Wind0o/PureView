import AppKit

enum ScrollAction: Equatable {
    case previousImage
    case nextImage
    case zoom(multiplier: CGFloat)
}

struct ScrollIntentResolver {
    private var accumulatedNavigationDelta: CGFloat = 0
    private var lastNavigationTimestamp: TimeInterval = -.infinity

    mutating func resolve(
        deltaX: CGFloat,
        deltaY: CGFloat,
        hasPreciseDeltas: Bool,
        modifiers: NSEvent.ModifierFlags,
        phase: NSEvent.Phase,
        timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> ScrollAction? {
        let dominantDelta = abs(deltaY) >= abs(deltaX) ? deltaY : -deltaX

        if modifiers.contains(.control) {
            let normalizedDelta = hasPreciseDeltas ? dominantDelta : dominantDelta * 8
            guard abs(normalizedDelta) > 0.01 else { return nil }
            let multiplier = exp(normalizedDelta * 0.018)
            return .zoom(multiplier: multiplier)
        }

        if phase.contains(.began) {
            accumulatedNavigationDelta = 0
        }
        if phase.contains(.ended) || phase.contains(.cancelled) {
            accumulatedNavigationDelta = 0
            return nil
        }

        accumulatedNavigationDelta += dominantDelta
        let threshold: CGFloat = hasPreciseDeltas ? 6 : 0.5
        guard abs(accumulatedNavigationDelta) >= threshold else { return nil }
        // Some mouse drivers split one wheel notch into a short burst of events.
        // Keep the visual switch instant while preventing that burst from skipping files.
        guard timestamp - lastNavigationTimestamp >= 0.25 else {
            accumulatedNavigationDelta = 0
            return nil
        }

        let action: ScrollAction = accumulatedNavigationDelta > 0 ? .previousImage : .nextImage
        accumulatedNavigationDelta = 0
        lastNavigationTimestamp = timestamp
        return action
    }

    mutating func reset() {
        accumulatedNavigationDelta = 0
        lastNavigationTimestamp = -.infinity
    }
}
