// Draws the app icon: swift icon.swift <folder.iconset>
import AppKit

let folder = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }

func draw(_ pixels: Int, to name: String) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: Double(pixels) / 1024, y: Double(pixels) / 1024)
    c.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil))
    c.clip()
    func gradient(_ colors: [CGColor], _ from: CGPoint, _ to: CGPoint) {
        c.drawLinearGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!, start: from, end: to,
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    gradient([color(0.02, 0.14, 0.36), color(0.03, 0.45, 0.72)], CGPoint(x: 100, y: 924), CGPoint(x: 924, y: 100))
    func ring(front: Bool) {
        c.saveGState()
        c.translateBy(x: 512, y: 512)
        c.rotate(by: 0.32)
        c.clip(to: CGRect(x: -600, y: front ? -300 : -2, width: 1200, height: 302))
        c.setStrokeColor(color(0.78, 0.96, 1))
        c.setLineWidth(34)
        c.strokeEllipse(in: CGRect(x: -372, y: -104, width: 744, height: 208))
        c.restoreGState()
    }
    /// Heavy slanted capitals across the middle, with a dark edge so they read over the planet.
    func letters(_ text: String, width: Double) {
        let font = NSFont.systemFont(ofSize: 300, weight: .black)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .kern: -6]))
        let outline = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            for index in 0..<CTRunGetGlyphCount(run) {
                var glyph = CGGlyph(), place = CGPoint.zero
                CTRunGetGlyphs(run, CFRange(location: index, length: 1), &glyph)
                CTRunGetPositions(run, CFRange(location: index, length: 1), &place)
                if let shape = CTFontCreatePathForGlyph(font, glyph, nil) {
                    outline.addPath(shape, transform: CGAffineTransform(translationX: place.x, y: place.y))
                }
            }
        }
        var slant = CGAffineTransform(a: 1, b: 0, c: 0.18, d: 1, tx: 0, ty: 0)
        let slanted = outline.copy(using: &slant)!
        let box = slanted.boundingBoxOfPath
        let scale = width / box.width
        var center = CGAffineTransform(translationX: 512, y: 512).scaledBy(x: scale, y: scale).translatedBy(x: -box.midX, y: -box.midY)
        let path = slanted.copy(using: &center)!
        c.setLineJoin(.round)
        c.setLineWidth(66)
        c.setStrokeColor(color(0.02, 0.12, 0.32))
        c.addPath(path)
        c.strokePath()
        c.setFillColor(color(1, 1, 1))
        c.addPath(path)
        c.fillPath()
    }
    ring(front: false)
    c.saveGState()
    c.addEllipse(in: CGRect(x: 292, y: 292, width: 440, height: 440))
    c.clip()
    gradient([color(0.85, 0.98, 1), color(0.16, 0.62, 0.86), color(0.02, 0.25, 0.52)], CGPoint(x: 370, y: 720), CGPoint(x: 660, y: 300))
    c.restoreGState()
    ring(front: true)
    letters("PSO", width: pixels <= 64 ? 760 : 660)
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: URL(filePath: "\(folder)/\(name).png"))
}

for size in [16, 32, 128, 256, 512] {
    try draw(size, to: "icon_\(size)x\(size)")
    try draw(size * 2, to: "icon_\(size)x\(size)@2x")
}
