import AppKit
import ServiceManagement
import SwiftUI

private class NotchPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  // A normal panel is moved below the menu bar. This one intentionally
  // shares the camera cutout's y coordinate.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}
private class ResponsiveHost: NSHostingView<AnyView> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
@MainActor final class Controller: NSObject, NSApplicationDelegate {
  let monitor = Monitor()
  private var panel: NotchPanel!
  private var follow: Timer?
  private var clicks: Any?
  private var origin: CGFloat = 0, top: CGFloat = 0
  private var entry = Date.distantPast, exitTime = Date.distantPast, hold = Date.distantPast
  private var hovering = false, menuOpen = false
  func applicationDidFinishLaunching(_ notification: Notification) {
    if let id = Bundle.main.bundleIdentifier,
      NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: {
        $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
      })
    {
      NSApp.terminate(nil)
      return
    }
    panel = NotchPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.title = tr("额度岛", "QuotaIsland Offline")
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    panel.isFloatingPanel = true
    panel.level = .popUpMenu
    panel.isMovable = false
    panel.animationBehavior = .none
    panel.acceptsMouseMovedEvents = true
    panel.isExcludedFromWindowsMenu = true
    monitor.resize = { [weak self] in self?.layout() }
    monitor.menu = { [weak self] in self?.showMenu() }
    monitor.toggle = { [weak self] in self?.togglePin() }
    monitor.edit = { [weak self] s in self?.editLocal(s) }
    let full = !UserDefaults.standard.bool(forKey: "welcomed")
    monitor.expanded = full
    monitor.pinned = false
    if full { hold = Date().addingTimeInterval(12) }
    UserDefaults.standard.set(true, forKey: "welcomed")
    let host = ResponsiveHost(rootView: AnyView(Island().environmentObject(monitor)))
    host.sizingOptions = []
    panel.contentView = host
    screen()
    panel.orderFrontRegardless()
    monitor.start()
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(screen), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] event in
      guard let self, event.window === self.panel, !self.menuOpen else { return event }
      if event.type == .rightMouseDown {
        self.showMenu()
        return nil
      }
      let p = event.locationInWindow
      if !self.monitor.expanded
        || (p.y >= self.panel.frame.height - self.monitor.capHeight
          && p.x < self.panel.frame.width - 92)
      {
        self.togglePin()
        return nil
      }
      return event
    }
    let timer = Timer(timeInterval: 0.09, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.track() }
    }
    timer.tolerance = 0.025
    RunLoop.main.add(timer, forMode: .common)
    follow = timer
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    reveal()
    return true
  }
  @objc private func woke() {
    screen()
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.monitor.refresh(manual: true) }
  }
  @objc private func screen() {
    guard let s = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main
    else { return }
    top = s.frame.maxY
    origin = s.frame.midX
    if let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea {
      monitor.notch = right.minX - left.maxX
      origin = (right.minX + left.maxX) * 0.5
      monitor.capHeight = max(29, s.safeAreaInsets.top)
    } else {
      monitor.notch = 28
      monitor.capHeight = max(25, NSStatusBar.system.thickness)
    }
    layout()
  }
  private func layout() {
    let size = monitor.dimensions
    let left = origin - size.width / 2 - (monitor.expanded || monitor.strip ? 0 : 20)
    let r = NSRect(x: floor(left), y: top - size.height, width: size.width, height: size.height)
    panel.hasShadow = monitor.expanded
    panel.setFrame(r, display: true)
    panel.contentView?.layoutSubtreeIfNeeded()
    panel.invalidateShadow()
  }
  private func reveal() {
    hold = Date().addingTimeInterval(8)
    if !monitor.expanded { open(true) }
  }
  private func togglePin() {
    monitor.pinned.toggle()
    if monitor.pinned {
      open(true)
    } else {
      open(false)
      hold = Date().addingTimeInterval(0.55)
      entry = hold
    }
  }
  private func open(_ expanded: Bool) {
    guard expanded != monitor.expanded else { return }
    monitor.checkGemini()
    monitor.clock = Date()
    monitor.expanded = expanded
    layout()
    if expanded {
      panel.orderFrontRegardless()
      if Date().timeIntervalSince(monitor.lastUpdate) > Double(monitor.interval * 60) {
        monitor.refresh()
      }
      if let layer = panel.contentView?.layer,
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 0.55
        animation.toValue = 1
        animation.duration = 0.16
        layer.add(animation, forKey: "appear")
      }
    }
  }
  private func track() {
    guard !menuOpen else { return }
    let p = NSEvent.mouseLocation
    let onTop = top - p.y < monitor.capHeight && top - p.y >= 0
    let aboveWing =
      onTop && (p.x < origin - monitor.notch / 2 - 76 || p.x > origin + monitor.notch / 2 + 36)
    let pass = monitor.strip && !monitor.expanded && aboveWing
    if pass != panel.ignoresMouseEvents { panel.ignoresMouseEvents = pass }
    let inside =
      p.y <= top && p.y >= panel.frame.minY && p.x >= panel.frame.minX && p.x <= panel.frame.maxX
      && !pass
    if inside != hovering {
      hovering = inside
      if inside {
        entry = Date()
        hold = .distantPast
      } else {
        exitTime = Date()
      }
    }
    guard Date() >= hold, !monitor.pinned else { return }
    if !monitor.expanded && inside && Date().timeIntervalSince(entry) > 0.16 { open(true) }
    if monitor.expanded && !inside && Date().timeIntervalSince(exitTime) > 0.35 { open(false) }
  }
  private func showMenu() {
    guard !menuOpen else { return }
    menuOpen = true
    let menu = NSMenu()
    menu.autoenablesItems = false
    func item(_ title: String, _ tag: Int, _ selected: Bool = false) {
      let i = NSMenuItem(title: title, action: #selector(selectedItem(_:)), keyEquivalent: "")
      i.target = self
      i.tag = tag
      i.state = selected ? .on : .off
      menu.addItem(i)
    }
    item(
      monitor.more
        ? tr("返回主面板", "Back to main panel") : tr("更多 AI · Grok 等", "More AI · Grok and others"), 29)
    item(tr("重新读取本机记录", "Refresh local records"), 20)
    item(tr("收起时隐藏所有额度", "Hide numbers when collapsed"), 24, monitor.hide)
    item(tr("常驻额度摘要", "Show summary strip"), 21, monitor.strip)
    item(tr("重置时间显示倒计时", "Show reset countdown"), 22, monitor.relative)
    item(tr("登录时启动", "Launch at login"), 23, SMAppService.mainApp.status == .enabled)
    menu.addItem(.separator())
    for n in [1, 2, 5, 10, 15] {
      item(tr("每 \(n) 分钟检查本机", "Check every \(n) min"), n, n == monitor.interval)
    }
    menu.addItem(.separator())
    item(UIStrings.english ? "简体中文" : "English", 28)
    item(tr("隐私与数据来源", "Privacy & data sources"), 27)
    menu.addItem(.separator())
    item(tr("退出额度岛", "Quit QuotaIsland Offline"), 99)
    menu.popUp(
      positioning: nil, at: NSPoint(x: panel.frame.maxX - 180, y: top - monitor.capHeight - 3),
      in: nil)
    menuOpen = false
    hold = Date().addingTimeInterval(1.5)
  }
  @objc private func selectedItem(_ sender: NSMenuItem) {
    switch sender.tag {
    case 1, 2, 5, 10, 15: monitor.interval = sender.tag
    case 29: monitor.more.toggle()
    case 20: monitor.refresh(manual: true)
    case 21: monitor.strip.toggle()
    case 22: monitor.relative.toggle()
    case 23: monitor.login()
    case 24: monitor.hide.toggle()
    case 28:
      UserDefaults.standard.set(!UIStrings.english, forKey: "englishUI")
      monitor.states[.gemini] = nil
      monitor.refresh()
    case 27:
      let alert = NSAlert()
      alert.messageText = tr("额度岛 · 仅限本机", "QuotaIsland Offline · Privacy")
      alert.informativeText =
        tr(
          "应用沙盒已禁止网络连接。不启动其他 AI，不读取密码、登录令牌或剪贴板。\n\nCodex 只提取本机用量事件。Claude 读取本机用量记录。反重力、Claude 和「更多 AI」可手填剩余量和重置时间。摘要取各行有效窗口的最低剩余，铅笔表示手填。手动值在本次退出时清除。\n\n灰色数字或小钟代表旧记录。重新读取不会向服务商请求额度。",
          "The macOS sandbox blocks network access. QuotaIsland reads local Codex events and Claude usage. Enter Claude, Antigravity and More AI quotas manually.\n\nThe summary shows the lowest remaining percentage. A pencil marks manual entries, cleared on quit. A clock marks older records. Refresh checks local files only."
        )
      alert.addButton(withTitle: tr("知道了", "OK"))
      NSApp.activate()
      alert.runModal()
    case 99: NSApp.terminate(nil)
    default: break
    }
  }
}
@main struct QuotaIsland {
  @MainActor static func main() {
    guard offlineGate() == 1 else { exit(73) }
    if CommandLine.arguments.dropFirst().first == "--verify-offline" {
      print("PASS · app sandbox active · outbound denied · inbound denied · no quota files opened")
      return
    }
    let app = NSApplication.shared
    let controller = Controller()
    app.setActivationPolicy(.accessory)
    app.delegate = controller
    withExtendedLifetime(controller) { app.run() }
  }
}
