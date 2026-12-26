import Foundation

@main struct Checks {
  static func main() throws {
    let now = Date()
    let stamp = Int(now.timeIntervalSince1970)
    let f = ISO8601DateFormatter()
    func event(_ used: String = "38", _ offset: Int = 0, _ id: String = "codex", _ scale: Int = 1)
      -> String
    {
      let ts = f.string(from: now.addingTimeInterval(Double(offset)))
      return
        #"{"timestamp":"\#(ts)", "type":"event_msg", "payload": {"type":"token_count","rate_limits":{"primary":{"window_minutes":10080,"used_percent":\#(used),"resets_at":\#((stamp+3000)*scale)},"secondary":null,"limit_id":"\#(id)"}}}"#
    }
    func parse(_ s: String) -> Reading? { LocalCodex.newest(Data(s.utf8)) }
    let valid = event()
    let fake = valid.replacingOccurrences(of: "token_count", with: "agent_message")
    precondition(parse("incomplete\n" + valid + "\n" + fake + "\n{")?.tightest?.left == 62)
    precondition(parse(valid)?.tightest?.minutes == 10080)
    precondition(parse(valid + "\n" + event("10", -100))?.tightest?.left == 62)
    precondition(
      parse(event("0", 0, "codex", 1000))?.tightest?.reset
        == Date(timeIntervalSince1970: Double(stamp + 3000)))
    precondition(parse(event("100"))?.tightest?.left == 0)
    for bad in [
      fake, event("true"), event("-1"), event("110"), event("null"), event("25", 0, "other"),
      event("10", 500), event("5", 0, "codex", 0),
    ] {
      precondition(parse(bad) == nil)
    }
    let both = valid.replacingOccurrences(
      of: #""secondary":null"#,
      with: #""secondary":{"window_minutes":300,"used_percent":90,"resets_at":\#(stamp+30)}"#)
    precondition(parse(both)?.tightest?.left == 10)
    let other = Data([34, 5]) + Data("user1".utf8) + Data([50, 7, 10, 5]) + Data("user9".utf8)
    precondition(GeminiBinding.selector(other, expected: "user9") == nil)
    precondition(GeminiBinding.selector(other, expected: "user1") == "user1")
    precondition(
      GeminiBinding.fingerprint("user1", 31, 22) != GeminiBinding.fingerprint("user1", 32, 22))
    let expired = Limit(minutes: 300, left: 83, reset: now.addingTimeInterval(-100))
    precondition(Pool(title: "offline", limits: [expired]).lowest == nil)
    precondition(Limit.percent(0.29) == "0.3%")
    let t = now.timeIntervalSince1970 * 1000
    let c: Dict = ["t": t, "u": ["fh": 12, "sd": 3]]
    let noData: Dict = ["t": t + 100, "u": Dict()]
    precondition(Parser.history(["samples": [c]])?.tightest?.left == 88)
    precondition(Parser.history(["samples": [c, noData]]) == nil)
    let lateMarker = valid.replacingOccurrences(
      of: "{", with: "{\"padding\":\"" + String(repeating: "x", count: 650) + "\",", range: valid.startIndex..<valid.index(after: valid.startIndex))
    precondition(parse(lateMarker)?.tightest?.left == 62)
    precondition(parse(String(repeating: " ", count: 16384) + valid) == nil)
    let tied: Dict = ["t": t, "u": ["sd": 77]]
    let mixed: [Any] = ["bad", c, tied]
    precondition(Parser.history(["samples": mixed])?.tightest?.left == 23)
    precondition(Parser.history(["samples": [c, ["t": t, "u": Dict()]]]) == nil)
    precondition(ManualEntry.percentage("１２／２０") == 60)
    precondition(ManualEntry.percentage("９９．５％") == 99.5)
    precondition(ManualEntry.percentage("０，５％") == 0.5)
    print("PASS · late event markers, tied samples and full-width numbers")
    let empty: (String, Date?) = ("", nil)
    let rows: [(String, Date?)] = [
      ("90%", nil), empty, empty, ("7,5", now.addingTimeInterval(86000)),
    ]
    precondition(ManualEntry.parse(.clone1, rows)?.tightest?.left == 7.5)
    precondition(ManualEntry.parse(.claude, [("1", now.addingTimeInterval(-10)), empty]) == nil)
    precondition(ManualEntry.parse(.claude, [("1", now.addingTimeInterval(20000)), empty]) == nil)
    precondition(ManualEntry.parse(.claude, [("0", nil), empty])?.tightest?.reset == nil)
    precondition(ManualEntry.parse(.codex, rows) == nil)
    precondition(Source.extras.count == 8)
    precondition(Set(Source.extras).isDisjoint(with: Set(Source.visible)))
    precondition(Set(Source.extras.map(\.shortName)).count == 8)
    for source in Source.extras {
      let future = now.addingTimeInterval(60 * 86400)
      let pair = ManualEntry.parse(source, [("12/20", future), ("70％", nil)], now: now)
      precondition(pair?.tightest?.left == 60)
      precondition(pair?.tightest?.reset == future && pair?.tightest?.input == "12/20")
      precondition(pair?.pools.first?.limits.map(\.minutes) == [-1, -2])
      precondition(ManualEntry.parse(source, [empty, ("0/80", nil)])?.tightest?.left == 0)
      precondition(ManualEntry.parse(source, [empty, ("100%", now)]) == nil)
      precondition(ManualEntry.parse(source, [empty, empty]) == nil)
    }
    for s in [
      "2/1", "1/0", "0/0", "1/2%", "1/2/3", "-1", "101%", "1e2", "NaN", "Inf", "/20", "", "1,0.2",
    ] {
      precondition(ManualEntry.percentage(s) == nil)
    }
    precondition(ManualEntry.percentage(" 3 ／ 4 ") == 75)
    precondition(ManualEntry.percentage("12,5％") == 12.5)
    precondition(ManualEntry.percentage("0.5/2.5") == 20)
    print(
      "PASS · eight extra providers, independent slots, ratios, expired dates and invalid input")
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
      .appendingPathComponent("build/" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let dir = root.appendingPathComponent("2020/01/01")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appendingPathComponent("rollout-old.jsonl")
    try Data((valid + "\n" + String(repeating: "x", count: 600000)).utf8).write(to: file)
    precondition(LocalCodex.fetch(root: root)?.tightest?.left == 62)
    try Data(event("67").utf8).write(to: file)
    precondition(LocalCodex.fetch(root: root)?.tightest?.left == 33)
    print("PASS · synthetic quota, expiry, filtering, resumed sessions, cache and manual input")
  }
}
