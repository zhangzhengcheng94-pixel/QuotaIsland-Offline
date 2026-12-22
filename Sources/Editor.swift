import AppKit

extension Controller {
  func editLocal(_ source: Source) {
    let names = ManualEntry.names(source)
    guard !names.isEmpty else { return }
    let alert = NSAlert()
    alert.messageText = (source.isAG ? "Antigravity · " : "") + source.label
    alert.informativeText = tr(
      "填剩余百分比，未知请留空。勾选后填写本地重置时间。\n保存会替换本行，退出后清除。",
      "Enter remaining percentages. Leave unknown values blank. Check Reset to add local times. Saving replaces this row until quit."
    )
    if source.extra {
      alert.informativeText = tr(
        "独立额度 A / B，可只填一项。填剩余百分比（如 60%）或剩余量/总量（如 12/20）。按实际情况选填重置时间。仅本次运行有效。",
        "A and B are independent quotas. Enter one or both as remaining % (60%) or left/total (12/20). Reset times are optional. Cleared on quit."
      )
    }
    let count = names.count * 2
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 36 * count + 34))
    var fields = [NSTextField]()
    var checks = [NSButton]()
    var dates = [NSDatePicker]()
    let old = monitor.state(source).reading
    for i in 0..<count {
      let name = names[i / 2]
      let minutes = ManualEntry.slots(source)[i % 2]
      let title =
        source.extra
        ? (i == 0 ? tr("额度 A", "Quota A") : tr("额度 B", "Quota B"))
        : name + (minutes == 300 ? tr(" · 5 小时", " · 5 hours") : tr(" · 每周", " · Weekly"))
      let y = (count - 1 - i) * 36 + 4
      let label = NSTextField(labelWithString: title)
      label.frame = NSRect(x: 0, y: y, width: source.extra ? 85 : 144, height: 24)
      let field = NSTextField(
        frame: NSRect(x: source.extra ? 88 : 145, y: y, width: source.extra ? 125 : 68, height: 25))
      field.placeholderString = source.extra ? tr("60% 或 12/20", "60% or 12/20") : "— %"
      field.setAccessibilityLabel(title + tr(" 剩余百分比", " remaining %"))
      field.isAutomaticTextCompletionEnabled = false
      let check = NSButton(checkboxWithTitle: tr("重置", "Reset"), target: nil, action: nil)
      check.frame = NSRect(x: 218, y: y, width: 62, height: 25)
      let date = NSDatePicker(frame: NSRect(x: 282, y: y, width: 195, height: 26))
      date.datePickerStyle = .textFieldAndStepper
      date.datePickerElements = [.yearMonthDay, .hourMinute]
      date.dateValue = Date().addingTimeInterval(3600)
      date.setAccessibilityLabel(title + tr(" 重置时间", " reset time"))
      if old?.info == "手动",
        let limit = old?.pools.first(where: { $0.title == name })?.limits.first(where: {
          $0.minutes == minutes && !$0.expired
        })
      {
        field.stringValue = limit.input ?? String(limit.left)
        if let d = limit.reset {
          check.state = .on
          date.dateValue = d
        }
      }
      date.bind(.enabled, to: check, withKeyPath: "state")
      for v: NSView in [label, field, check, date] { view.addSubview(v) }
      fields.append(field)
      checks.append(check)
      dates.append(date)
    }
    defer { for d in dates { d.unbind(.enabled) } }
    alert.accessoryView = view
    alert.addButton(withTitle: tr("仅本次显示", "Save for session"))
    alert.addButton(withTitle: tr("取消", "Cancel")).keyEquivalent = "\u{1b}"
    alert.addButton(withTitle: tr("清除手填", "Clear entries"))
    alert.window.initialFirstResponder = fields.first
    NSApp.activate()
    while true {
      let response = alert.runModal()
      if response == .alertThirdButtonReturn {
        monitor.update(source, nil)
        return
      }
      guard response == .alertFirstButtonReturn else { return }
      let rows = fields.indices.map { i -> (String, Date?) in
        let reset = Calendar.current.dateInterval(of: .minute, for: dates[i].dateValue)?.start
        return (fields[i].stringValue, checks[i].state == .on ? reset : nil)
      }
      guard let r = ManualEntry.parse(source, rows) else {
        alert.informativeText =
          source.extra
          ? tr(
            "请输入 0–100% 或剩余量/总量（如 12/20）。重置时间须在未来，不知道可不选。",
            "Use 0–100% or left/total (12/20). Pick a future reset or leave it unchecked.")
          : tr(
            "请填 0–100 之间的剩余量。重置时间需要在未来的 5 小时或 7 天内。",
            "Enter 0–100%. Reset must be within the next 5 hours or 7 days.")
        continue
      }
      monitor.update(source, r)
      return
    }
  }
}
