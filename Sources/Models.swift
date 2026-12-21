import Foundation

typealias Dict = [String: Any]
enum Source: String, CaseIterable, Codable {
  case codex, gemini, claude, primary, clone1, clone2
  static let showGemini = Bundle.main.object(forInfoDictionaryKey: "PinnedGeminiSlot") != nil
  static let visible = allCases.filter { $0 != .gemini || showGemini }
  var isAG: Bool { self == .primary || self == .clone1 || self == .clone2 }
  var label: String {
    switch self {
    case .codex: return "Codex"
    case .gemini: return "Gemini"
    case .claude: return "Claude"
    case .primary: return tr("主程序", "Main")
    case .clone1: return tr("分身 1", "Clone 1")
    case .clone2: return tr("分身 2", "Clone 2")
    }
  }

}
struct Limit: Codable {
  let minutes: Int
  let left: Double
  var reset: Date? = nil
  var expired: Bool { reset.map { $0 <= Date() } ?? false }
  static func percent(_ n: Double) -> String {
    if n == 0 { return "0%" }
    if n == 100 { return "100%" }
    if n < 0.1 { return "<0.1%" }
    if n > 99.9 { return ">99.9%" }
    if n == n.rounded() { return String(format: "%.0f%%", n) }
    return String(format: "%.1f%%", n)
  }
}
struct Pool: Codable {
  let title: String
  let limits: [Limit]
  var lowest: Limit? { limits.filter { !$0.expired }.min { $0.left < $1.left } }
}
struct Reading: Codable {
  var time = Date()
  var pools: [Pool] = []
  var info = ""
  var note = ""
  var tightest: Limit? { pools.compactMap(\.lowest).min { $0.left < $1.left } }
  var hasLimits: Bool { pools.contains { !$0.limits.isEmpty } }
}

func number(_ v: Any?) -> Double? {
  if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.doubleValue }
  if let s = v as? String { return Double(s) }
  return nil
}
enum Parser {
  static func instant(_ raw: Any?) -> Date? {
    guard let n = number(raw), n.isFinite else { return nil }
    let seconds = n >= 1e12 ? n / 1000 : n
    guard (1e9...4e9).contains(seconds) else { return nil }
    return Date(timeIntervalSince1970: seconds)
  }

  static func history(_ obj: Dict) -> Reading? {
    guard let samples = obj["samples"] as? [Dict],
      let s = samples.max(by: {
        (instant($0["t"]) ?? .distantPast) < (instant($1["t"]) ?? .distantPast)
      }),
      let time = instant(s["t"]), let d = s["u"] as? Dict
    else { return nil }
    var limits = [Limit]()
    for (key, mins) in [("fh", 300), ("sd", 10080)] {
      if let used = number(d[key]), (0...100).contains(used) {
        limits.append(Limit(minutes: mins, left: 100 - used))
      }
    }
    guard !limits.isEmpty, time.timeIntervalSinceNow < 90, time.timeIntervalSinceNow > -3600 else {
      return nil
    }
    return Reading(
      time: time, pools: [Pool(title: "Claude", limits: limits)], info: tr("桌面记录", "Desktop"))
  }
}

enum ManualEntry {
  static func names(_ source: Source) -> [String] {
    if source.isAG { return ["Gemini", "Claude / GPT"] }
    return source == .claude ? ["Claude"] : []
  }
  static func parse(_ source: Source, _ rows: [(String, Date?)], now: Date = Date()) -> Reading? {
    let titles = names(source)
    guard rows.count == titles.count * 2 else { return nil }
    var pools = [Pool]()
    for (i, name) in titles.enumerated() {
      var limits = [Limit]()
      for (j, m) in [300, 10080].enumerated() {
        let (raw, reset) = rows[i * 2 + j]
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty && reset == nil { continue }
        if s.last == "%" || s.last == "％" { s.removeLast() }
        guard let left = Double(s.replacingOccurrences(of: ",", with: ".")),
          (0...100).contains(left)
        else { return nil }
        if let d = reset, d <= now || d.timeIntervalSince(now) > Double(m * 60) + 60 { return nil }
        limits.append(Limit(minutes: m, left: left, reset: reset))
      }
      if !limits.isEmpty { pools.append(Pool(title: name, limits: limits)) }
    }
    guard !pools.isEmpty else { return nil }
    return Reading(
      time: now, pools: pools, info: "手动",
      note: tr("手动填写 · 退出后清除", "Manual entry · Cleared on quit"))
  }
}

enum UIStrings {
  static var english: Bool {
    if UserDefaults.standard.object(forKey: "englishUI") != nil {
      return UserDefaults.standard.bool(forKey: "englishUI")
    }
    return !(Locale.preferredLanguages.first?.hasPrefix("zh") ?? false)
  }
}
func tr(_ zh: String, _ en: String) -> String { UIStrings.english ? en : zh }
