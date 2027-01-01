import AppKit

/// A compact single-pill meter. The soft track and clipped solid fill read as
/// usage without a battery outline, end cap, or toggle knob.
enum UsageIcon {
    static let size = NSSize(width: 24, height: 12)

    static func make(usedFraction: Double) -> NSImage {
        let fraction = CGFloat(min(max(usedFraction, 0), 1))
        let image = NSImage(size: size, flipped: false) { rect in
            let trackRect = rect.insetBy(dx: 0, dy: 2)
            let trackPath = NSBezierPath(roundedRect: trackRect, xRadius: 4, yRadius: 4)
            NSColor.black.withAlphaComponent(0.25).setFill()
            trackPath.fill()

            let fillWidth = trackRect.width * fraction
            if fillWidth > 0 {
                NSGraphicsContext.saveGraphicsState()
                trackPath.addClip()
                NSColor.black.setFill()
                NSRect(
                    x: trackRect.minX,
                    y: trackRect.minY,
                    width: fillWidth,
                    height: trackRect.height
                ).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
