import SwiftUI

@main struct PreviewApp {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    let m = Monitor()
    m.expanded = true
    m.used = false
    m.hide = false
    m.relative = true
    m.lastUpdate = Date()
    m.interval = 2
    func fake(_ name: String, _ value: Double, _ days: Int) -> Pool {
      Pool(
        title: name,
        limits: [
          Limit(minutes: 300, left: value, reset: Date().addingTimeInterval(5180)),
          Limit(
            minutes: 10080, left: value + 10,
            reset: Date().addingTimeInterval(Double(days * 86400 + 15100))),
        ])
    }
    m.states[.codex] = MeterState(reading: Reading(pools: [fake("Codex", 76, 3)], info: "本机记录"))
    m.states[.claude] = MeterState(
      reading: Reading(
        pools: [
          Pool(
            title: "Claude",
            limits: [Limit(minutes: 300, left: 18), Limit(minutes: 10080, left: 43)])
        ], info: "桌面记录"))
    for (i, s) in [Source.primary, .clone1, .clone2].enumerated() {
      m.states[s] = MeterState(
        reading: Reading(
          pools: [
            fake("Gemini", Double(68 - i * 20), 2), fake("Claude / GPT", Double(32 + i * 18), 4),
          ], info: "手动"))
    }
    let host = NSHostingView(rootView: Island().environmentObject(m))
    host.frame = NSRect(origin: .zero, size: m.dimensions)
    host.layoutSubtreeIfNeeded()
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: "docs/preview.png"))
  }
}
