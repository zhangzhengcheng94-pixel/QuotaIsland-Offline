import ServiceManagement
import SwiftUI

struct MeterState {
  var reading: Reading?
  var problem = ""
  var busy = false
  var stale: Bool {
    if reading?.hasLimits != true { return false }
    if !problem.isEmpty { return true }
    return Date().timeIntervalSince(reading!.time) > 900
  }
  var status: String {
    if !problem.isEmpty { return problem }
    return reading?.note
      ?? (busy ? tr("正在读取本机记录…", "Reading local data…") : tr("暂无记录", "No record"))
  }
}
@MainActor final class Monitor: ObservableObject {
  @Published var states = [Source: MeterState]()
  @Published var clock = Date()
  @Published var expanded = false
  @Published var pinned = false
  @Published var more = false { didSet { resize?() } }
  var stripWidth: CGFloat { more ? 656 : 456 }
  @Published var interval: Int {
    didSet { UserDefaults.standard.set(interval, forKey: "interval") }
  }
  @Published var used: Bool { didSet { UserDefaults.standard.set(used, forKey: "used") } }
  @Published var strip: Bool {
    didSet {
      UserDefaults.standard.set(strip, forKey: "strip")
      resize?()
    }
  }
  @Published var relative: Bool {
    didSet { UserDefaults.standard.set(relative, forKey: "relative") }
  }
  @Published var notch: CGFloat = 185
  @Published var capHeight: CGFloat = 32
  @Published var notice = ""
  @Published var geminiActive = false
  @Published var hide: Bool { didSet { UserDefaults.standard.set(hide, forKey: "privateDisplay") } }
  var resize: (() -> Void)?
  var menu: (() -> Void)?
  var toggle: (() -> Void)?
  var edit: ((Source) -> Void)?
  var lastUpdate = Date.distantPast
  var nextCheck: Date { lastUpdate.addingTimeInterval(Double(interval * 60)) }
  var timer: Timer?
  private var manual = [Source: Reading]()
  var busy: Bool { states.values.contains { $0.busy } }
  func state(_ s: Source) -> MeterState { states[s] ?? MeterState() }
  init() {
    let pref = UserDefaults.standard
    let n = pref.integer(forKey: "interval")
    interval = [1, 2, 5, 10, 15].contains(n) ? n : 2
    used = pref.bool(forKey: "used")
    strip = pref.object(forKey: "strip") as? Bool ?? true
    relative = pref.bool(forKey: "relative")
    hide = pref.bool(forKey: "privateDisplay")
  }
  func start() {
    refresh()
    let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.tick() }
    }
    t.tolerance = 0.15
    RunLoop.main.add(t, forMode: .common)
    timer = t
  }
  func tick() {
    if Source.showGemini && Int(Date().timeIntervalSince1970) % 5 == 0 { checkGemini() }
    clock = Date()
    if clock >= nextCheck || clock < lastUpdate { refresh() }
  }
  func checkGemini() {
    let active = GeminiBinding.active
    guard active != geminiActive || states[.gemini] == nil else { return }
    geminiActive = active
    states[.gemini] = MeterState(
      reading: Reading(
        info: active ? "Ultra" : "",
        note: active
          ? tr("指定账号 · 已隐藏身份信息", "Selected profile · Identity hidden")
          : tr("未匹配指定账号，已隐藏", "Profile mismatch · Hidden"))
    )
  }
  func refresh(manual: Bool = false) {
    lastUpdate = Date()
    clock = lastUpdate
    checkGemini()
    for s in Source.visible where s != .gemini {
      if !state(s).busy { request(s) }
    }
    if manual { showNotice(tr("正在检查本机记录", "Checking local records")) }
  }
  private func request(_ s: Source) {
    // An expired Claude override must not indefinitely hide a future local sample.
    if s == .claude, let r = manual[s], r.hasLimits, r.tightest == nil,
      let last = r.pools.flatMap(\.limits).compactMap(\.reset).max()
    {
      if !state(s).busy {
        states[s, default: MeterState()].busy = true
        Task {
          let sample = await Task.detached(priority: .utility) { Readers.read(s) }.value
          guard manual[s]?.time == r.time else { return }
          if let sample, sample.hasLimits, sample.time >= last {
            manual[s] = nil
            states[s] = MeterState(reading: sample)
          } else {
            states[s] = MeterState(reading: r)
          }
        }
      }
      return
    }
    if let r = manual[s] {
      states[s] = MeterState(reading: r)
      return
    }
    if s == .gemini {
      checkGemini()
      return
    }
    if s.extra {
      states[s] = MeterState()
      return
    }
    if state(s).busy { return }
    states[s, default: MeterState()].busy = true
    Task {
      let r = await Task.detached(priority: .utility) { Readers.read(s) }.value
      if let updated = manual[s] {
        states[s] = MeterState(reading: updated)
      } else if let r {
        states[s] = MeterState(reading: r)
      } else {
        states[s] = MeterState(
          problem: s.isAG
            ? tr("暂无记录 · 点击手动填写", "No data · Click to enter")
            : tr("暂无本机额度记录", "No local quota data"))
      }
      clock = Date()
    }
  }
  func showNotice(_ text: String) {
    notice = text
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
      if self?.notice == text { self?.notice = "" }
    }
  }
  func activate(_ s: Source) {
    if s.editable {
      edit?(s)
      return
    }
    if s == .gemini {
      checkGemini()
      showNotice(tr("只核对本机账号，不联网查询", "Local profile check only"))
      return
    }
    request(s)
    showNotice(tr("只读取本机记录", "Reading local records only"))
  }
  func update(_ source: Source, _ value: Reading?) {
    guard source.editable else { return }
    manual[source] = value
    if let value {
      states[source] = MeterState(reading: value)
    } else {
      states[source] = MeterState()
      request(source)
    }
  }
  func login() {
    do {
      if SMAppService.mainApp.status == .enabled {
        try SMAppService.mainApp.unregister()
      } else {
        try SMAppService.mainApp.register()
      }
    } catch { showNotice(tr("请在系统设置的登录项中管理额度岛", "Use Login Items in System Settings")) }
  }
}
