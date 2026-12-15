import AppKit

/// A render of a layer tree into an sRGB bitmap, for the probe to count
/// coloured pixels in (a layer's border is drawn by Core Animation, so a
/// view's `cacheDisplay` never shows it).
struct SampleSuiteLayerPixels {

    private let bitmap: NSBitmapImageRep
    private let scale: CGFloat

    init?(layer: CALayer, size: CGSize, scale: CGFloat = 2) {
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        guard width > 0, height > 0,
              let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0),
              let graphics = NSGraphicsContext(bitmapImageRep: bitmap)
        else { return nil }
        let context = graphics.cgContext
        context.scaleBy(x: scale, y: scale)
        if !layer.isGeometryFlipped {
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
        }
        layer.render(in: context)
        self.bitmap = bitmap
        self.scale = scale
    }

    /// The render as a PNG file's bytes.
    func pngData() -> Data? {
        bitmap.representation(using: .png, properties: [:])
    }

    /// The pixels within `band` points of the edge of `rect` (in the
    /// layer's coordinates, origin bottom left) that are close to `colour`.
    func count(onEdgeOf rect: CGRect, band: CGFloat, matching colour: NSColor) -> Int {
        let outer = rect.insetBy(dx: -1, dy: -1)
        let inner = rect.insetBy(dx: band + 1, dy: band + 1)
        var count = 0
        let minX = max(0, Int(outer.minX * scale)), maxX = min(bitmap.pixelsWide - 1, Int(outer.maxX * scale))
        let minY = max(0, Int(outer.minY * scale)), maxY = min(bitmap.pixelsHigh - 1, Int(outer.maxY * scale))
        guard minX <= maxX, minY <= maxY else { return 0 }
        for px in minX...maxX {
            for py in minY...maxY {
                let point = CGPoint(x: CGFloat(px) / scale, y: CGFloat(py) / scale)
                guard !inner.contains(point) else { continue }
                // NSBitmapImageRep rows run top down.
                guard let pixel = bitmap.colorAt(x: px, y: bitmap.pixelsHigh - 1 - py)?.usingColorSpace(.sRGB),
                      pixel.alphaComponent > 0.5 else { continue }
                if abs(pixel.redComponent - colour.redComponent) < 0.15,
                   abs(pixel.greenComponent - colour.greenComponent) < 0.15,
                   abs(pixel.blueComponent - colour.blueComponent) < 0.15 {
                    count += 1
                }
            }
        }
        return count
    }
}
