import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
  for scale in 1...2 {
    let pixels = s * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let q = CGFloat(pixels) / 1024
    let t = NSAffineTransform()
    t.scale(by: q)
    t.concat()
    let rect = NSRect(x: 92, y: 92, width: 840, height: 840)
    let square = NSBezierPath(roundedRect: rect, xRadius: 204, yRadius: 204)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
    shadow.shadowBlurRadius = q * 22
    shadow.shadowOffset = NSSize(width: 0, height: -10 * q)
    shadow.set()
    NSColor.black.setFill()
    square.fill()
    NSShadow().set()
    NSGradient(starting: NSColor(white: 0.16, alpha: 1), ending: NSColor(white: 0.025, alpha: 1))!
      .draw(in: square, angle: -90)
    NSColor.black.setFill()
    let capsule = NSBezierPath(
      roundedRect: NSRect(x: 238, y: 355, width: 548, height: 314), xRadius: 157, yRadius: 157)
    capsule.fill()
    NSColor(white: 0.2, alpha: 1).setStroke()
    capsule.lineWidth = 6
    capsule.stroke()
    let colors = [
      NSColor(srgbRed: 0.38, green: 0.91, blue: 0.77, alpha: 1),
      NSColor(srgbRed: 0.54, green: 0.70, blue: 1, alpha: 1),
      NSColor(srgbRed: 1, green: 0.62, blue: 0.40, alpha: 1),
    ]
    for i in 0..<3 {
      let path = NSBezierPath()
      path.lineWidth = 36
      path.lineCapStyle = .round
      path.appendArc(
        withCenter: NSPoint(x: 512, y: 512), radius: CGFloat(346 - i * 56), startAngle: 90,
        endAngle: CGFloat([371, 271, 210][i]), clockwise: false)
      colors[i].setStroke()
      path.stroke()
    }
    for i in 0..<3 {
      colors[i].setFill()
      NSBezierPath(ovalIn: NSRect(x: CGFloat(368 + 108 * i), y: 476, width: 72, height: 72)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(s)x\(s)" + (scale == 1 ? "" : "@2x") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent(name))
  }
}
