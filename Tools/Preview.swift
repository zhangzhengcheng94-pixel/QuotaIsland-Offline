import ImageIO
import SwiftUI

// Render the view without starting Monitor or reading any user files.
@main struct PreviewApp {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    let m = Monitor()
    let base = Date().addingTimeInterval(120)
    m.used = false
    m.hide = false
    m.relative = true
    m.lastUpdate = base
    m.interval = 2
    m.strip = true
    func fake(_ name: String, _ left: Double, _ seconds: Int, _ days: Int) -> Pool {
      Pool(
        title: name,
        limits: [
          Limit(minutes: 300, left: left, reset: base.addingTimeInterval(Double(seconds))),
          Limit(
            minutes: 10080, left: left + 10,
            reset: base.addingTimeInterval(Double(days * 86400 + 15100))),
        ])
    }
    func set(_ s: Source, _ info: String, _ pools: [Pool]) {
      m.states[s] = MeterState(reading: Reading(time: base, pools: pools, info: info))
    }
    set(.codex, tr("本机记录", "Local"), [fake("Codex", 76, 183, 3)])
    set(
      .claude, tr("桌面记录", "Desktop"),
      [
        Pool(
          title: "Claude", limits: [Limit(minutes: 300, left: 18), Limit(minutes: 10080, left: 43)])
      ])
    for (i, s) in [Source.primary, .clone1, .clone2].enumerated() {
      set(
        s, "手动",
        [
          fake("Gemini", Double(68 - i * 20), 4140 + i * 2100, 2),
          fake("Claude / GPT", Double(32 + i * 18), 8100 + i * 3200, 4),
        ])
    }
    @MainActor func shot(_ full: Bool, _ tick: Int) -> CGImage {
      m.expanded = full
      m.clock = base.addingTimeInterval(Double(tick))
      let host = NSHostingView(rootView: Island().environmentObject(m))
      host.frame = NSRect(origin: .zero, size: m.dimensions)
      host.layoutSubtreeIfNeeded()
      let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
      host.cacheDisplay(in: host.bounds, to: rep)
      return rep.cgImage!
    }
    for (i, s) in Source.extras.enumerated() {
      let a = i == 0 ? "12/20" : String(14 + 8 * i)
      let b = i % 3 == 1 ? "" : String(92 - 11 * i)
      let r = ManualEntry.parse(
        s, [(a, base.addingTimeInterval(Double((i + 1) * 1800))), (b, nil)], now: base)!
      m.update(s, r)
    }
    let bar = shot(false, 0)
    let frames = (0...4).map { shot(true, $0) }
    let dir = URL(fileURLWithPath: "docs")
    m.more = true
    let extra = shot(true, 0)
    precondition(m.summary(.grok) == "✎60%")
    m.hide = true
    precondition(m.summary(.grok) == "•••")
    m.hide = false
    let extraFile = dir.appendingPathComponent(UIStrings.english ? "more-ai.png" : "more-ai-zh.png")
    let png = CGImageDestinationCreateWithURL(extraFile as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(png, extra, nil)
    precondition(CGImageDestinationFinalize(png))
    m.more = false
    let file = dir.appendingPathComponent(UIStrings.english ? "demo.gif" : "demo-zh.gif")
    let dest = CGImageDestinationCreateWithURL(
      file as CFURL, "com.compuserve.gif" as CFString, 23, nil)!
    CGImageDestinationSetProperties(
      dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    func frame(_ progress: Double, _ tick: Int, _ delay: Double) {
      let w = 720
      let h = 624
      let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      let colors = [
        CGColor(red: 0.12, green: 0.19, blue: 0.33, alpha: 1),
        CGColor(red: 0.28, green: 0.22, blue: 0.46, alpha: 1),
        CGColor(red: 0.08, green: 0.39, blue: 0.44, alpha: 1),
      ]
      let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
        locations: [0, 0.6, 1])!
      c.drawLinearGradient(
        gradient, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
      let k = progress * progress * (3 - 2 * progress)
      let width = 456 + 96 * k
      let height = 66 + 473 * k
      let box = CGRect(x: (720 - width) / 2, y: 624 - height, width: width, height: height)
      let clip = CGPath(roundedRect: box, cornerWidth: 23, cornerHeight: 23, transform: nil)
      c.saveGState()
      c.setShadow(
        offset: CGSize(width: 0, height: -7), blur: 24, color: CGColor(gray: 0, alpha: 0.42))
      c.addPath(clip)
      c.setFillColor(CGColor(gray: 0, alpha: 1))
      c.fillPath()
      c.restoreGState()
      c.addPath(clip)
      c.clip()
      c.interpolationQuality = .high
      if k < 1 { c.draw(bar, in: CGRect(x: 132, y: 558, width: 456, height: 66)) }
      if k > 0 {
        c.setAlpha(min(1, k * 2))
        c.draw(frames[tick], in: CGRect(x: 84, y: 85, width: 552, height: 539))
      }
      CGImageDestinationAddImage(
        dest, c.makeImage()!,
        [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
    }
    frame(0, 0, 1.3)
    for i in 1...8 { frame(Double(i) / 9, 0, 0.05) }
    for i in 0...4 { frame(1, i, 1) }
    for i in (0...8).reversed() { frame(Double(i) / 9, 4, 0.05) }
    precondition(CGImageDestinationFinalize(dest))
  }
}
