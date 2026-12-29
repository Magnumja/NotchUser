import AppKit

/// The blurred cover behind the player: a bright one is shown fainter, so the white text over it stays legible.
enum CoverShade {
    /// The last cover read, held so a new one never shares its address (and its answer).
    private static var last: (image: NSImage, value: Double)?

    /// The brightest part of the cover as relative luminance (0 black…1 white), read from a 4×4 thumbnail:
    /// after the blur, a bright corner still lights the text near it.
    static func luminance(_ img: NSImage) -> Double {
        if let last, last.image === img { return last.value }
        guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return 0.5 }
        var px = [UInt8](repeating: 0, count: 4 * 16)
        guard let ctx = CGContext(data: &px, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0.5 }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 4, height: 4))
        var brightest = 0.0
        for i in stride(from: 0, to: px.count, by: 4) {
            brightest = max(brightest, relative(Double(px[i]) / 255, Double(px[i + 1]) / 255, Double(px[i + 2]) / 255))
        }
        last = (img, brightest)
        return brightest
    }

    static func relative(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// How strongly the cover may show. Up to `base` for dark and middling covers; a bright one is held so its
    /// light adds no more than about 0.16 of luminance, which keeps white text near 4.5:1 over the dark pane.
    static func opacity(base: Double, luminance l: Double) -> Double {
        min(base, 0.16 / max(l, 0.01))
    }
}
