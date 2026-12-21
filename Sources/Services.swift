import CryptoKit
import Darwin
import Foundation

@_silgen_name("island_offline_gate") func offlineGate() -> Int32

// Only names and fixed local paths are used here. No CLI, assistant automation,
// sockets, web views, account credentials, remote filesystem or URL loading.
enum Local {
  static let home: URL = {
    guard let p = getpwuid(getuid())?.pointee.pw_dir else { exit(71) }
    return URL(fileURLWithPath: String(cString: p), isDirectory: true)
  }()
  static let support = home.appendingPathComponent("Library/Application Support")
  static let own = support.appendingPathComponent(
    Bundle.main.bundleIdentifier ?? "org.quotaisland.mac")
  static func bytes(_ file: URL, maxLength: Int, tail: Bool = false) -> Data? {
    guard file.isFileURL else { return nil }
    let fd = Darwin.open(file.path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK | O_CLOEXEC)
    guard fd >= 0 else { return nil }
    defer { Darwin.close(fd) }
    var st = stat()
    var fs = statfs()
    guard fstat(fd, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_uid == getuid(),
      fstatfs(fd, &fs) == 0, (fs.f_flags & UInt32(MNT_LOCAL)) != 0, st.st_size > 0,
      tail || st.st_size <= maxLength
    else { return nil }
    let n = min(Int(st.st_size), maxLength)
    let offset = st.st_size - off_t(n)
    var data = Data(count: n)
    let count = data.withUnsafeMutableBytes { raw in pread(fd, raw.baseAddress, n, offset) }
    guard count == n else { return nil }
    if offset > 0 {
      guard let newline = data.firstIndex(of: 10) else { return nil }
      data.removeSubrange(data.startIndex...newline)
    }
    return data
  }
  static func object(_ file: URL) -> Dict? {
    guard let data = bytes(file, maxLength: 524288) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? Dict
  }
}

enum GeminiBinding {
  static func selector(_ config: Data, expected: String) -> String? {
    guard expected.range(of: "^user[0-9]{1,4}$", options: .regularExpression) != nil,
      config.starts(with: Data([34, UInt8(expected.utf8.count)]) + Data(expected.utf8))
    else { return nil }
    return expected
  }
  static func fingerprint(_ slot: String, _ inode: UInt64, _ birth: Int) -> String {
    SHA256.hash(data: Data("\(slot):\(inode):\(birth)".utf8)).map { String(format: "%02x", $0) }
      .joined()
  }
  static var active: Bool {
    let root = Local.support.appendingPathComponent("com.google.GeminiMacOS")
    guard let slotID = Bundle.main.object(forInfoDictionaryKey: "PinnedGeminiSlot") as? String,
      let target = Local.object(Local.own.appendingPathComponent("selected.json"))?["profile"]
        as? String,
      let data = Local.bytes(root.appendingPathComponent("account_config"), maxLength: 4096),
      let slot = selector(data, expected: slotID)
    else { return false }
    var st = stat()
    let path = root.appendingPathComponent("Data/" + slot).path
    guard lstat(path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR, st.st_uid == getuid() else {
      return false
    }
    return target == fingerprint(slot, UInt64(st.st_ino), Int(st.st_birthtimespec.tv_sec))
  }
}

enum LocalCodex {
  // Discard lines other than token-count events before decoding JSON.
  // The bounded suffix may contain conversation bytes. It lives in memory
  // for this read only; no transcript is retained, displayed, logged or copied out.
  private static let eventMarker = Data(#""event_msg""#.utf8)
  private static let marker = Data(#""token_count""#.utf8)
  private static let fraction: ISO8601DateFormatter = {
    let d = ISO8601DateFormatter()
    d.formatOptions.insert(.withFractionalSeconds)
    return d
  }()
  static func decode(_ line: Data.SubSequence) -> Reading? {
    guard line.count < 16384, line.prefix(512).range(of: marker) != nil,
      line.prefix(512).range(of: eventMarker) != nil,
      let record = (try? JSONSerialization.jsonObject(with: Data(line))) as? Dict,
      record["type"] as? String == "event_msg", let p = record["payload"] as? Dict,
      p["type"] as? String == "token_count",
      let d = p["rate_limits"] as? Dict, (d["limit_id"] as? String ?? "codex") == "codex",
      let ts = record["timestamp"] as? String,
      let time = fraction.date(from: ts) ?? ISO8601DateFormatter().date(from: ts),
      time.timeIntervalSinceNow < 120
    else { return nil }
    var limits = [Limit]()
    for key in ["primary", "secondary"] {
      guard let w = d[key] as? Dict, let used = number(w["used_percent"]), (0...100).contains(used),
        let duration = number(w["window_minutes"]), [300, 10080].contains(duration),
        let reset = Parser.instant(w["resets_at"]), reset >= time.addingTimeInterval(-120),
        reset.timeIntervalSince(time) <= duration * 60 + 300
      else { continue }
      let minutes = Int(duration)
      guard !limits.contains(where: { $0.minutes == minutes }) else { return nil }
      limits.append(Limit(minutes: minutes, left: 100 - used, reset: reset))
    }
    guard !limits.isEmpty else { return nil }
    return Reading(
      time: time, pools: [Pool(title: "Codex", limits: limits)], info: tr("本机记录", "Local"))
  }
  static func newest(_ data: Data) -> Reading? {
    var best: Reading?
    for line in data.split(separator: 10) where line.count < 16384 {
      if let r = decode(line), r.time >= (best?.time ?? .distantPast) { best = r }
    }
    return best
  }

  // A resumed session keeps its creation directory. Order by file mtime,
  // then compare actual event timestamps, never directory dates.
  private struct Entry {
    let modified: Date
    let size: Int
    let result: Reading?
  }
  private static var cache = [URL: Entry]()
  private static let lock = NSLock()
  static func fetch(root: URL = Local.home.appendingPathComponent(".codex/sessions")) -> Reading? {
    lock.lock()
    defer { lock.unlock() }
    let keys: Set<URLResourceKey> = [
      .contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
    ]
    guard
      let files = FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: Array(keys),
        options: [.skipsHiddenFiles, .skipsPackageDescendants])
    else { return nil }
    var candidates = [(Date, URL, Int)]()
    for case let u as URL in files
    where u.pathExtension == "jsonl" && u.lastPathComponent.hasPrefix("rollout-") {
      guard let meta = try? u.resourceValues(forKeys: keys), meta.isRegularFile == true,
        meta.isSymbolicLink != true, let t = meta.contentModificationDate, let size = meta.fileSize,
        t.timeIntervalSinceNow > -8 * 86400
      else { continue }
      candidates.append((t, u, size))
    }
    var best: Reading?
    var next = [URL: Entry]()
    for (modified, url, size) in candidates.sorted(by: { $0.0 > $1.0 }) {
      if let best, modified < best.time.addingTimeInterval(-120) { break }
      if let old = cache[url], old.modified == modified, old.size == size {
        next[url] = old
      } else {
        var data = Local.bytes(url, maxLength: 512 * 1024, tail: true)
        var r = data.flatMap(newest)
        if r == nil && size > 524288 {
          data = Local.bytes(url, maxLength: 4_194_304, tail: true)
          r = data.flatMap(newest)
        }
        guard data != nil else { continue }
        next[url] = Entry(modified: modified, size: size, result: r)
      }
      if let r = next[url]?.result, r.time > (best?.time ?? .distantPast) { best = r }
    }
    cache = next
    return best
  }
}
enum Readers {
  static func read(_ source: Source) -> Reading? {
    switch source {
    case .codex: return LocalCodex.fetch()
    case .gemini:
      let active = GeminiBinding.active
      return Reading(
        info: active ? "Ultra" : "",
        note: active
          ? tr("指定账号 · 仅显示套餐", "Selected profile · Plan only")
          : tr("未匹配指定账号，已隐藏", "Profile mismatch · Hidden"))
    case .claude:
      if let d = Local.object(
        Local.support.appendingPathComponent("Claude/plan-usage-history.json")),
        let active = Parser.history(d)
      {
        return active
      }
      return Reading(
        info: tr("暂无额度", "No sample"),
        note: tr("缺少近期百分比 · 点击手填", "No recent percentage · Click to enter"))
    default: return nil
    }
  }
}
