import SwiftUI

extension Monitor {
  var fullHeight: CGFloat {
    if more { return capHeight + 44 + 1 + 8 * 51 + 50 }
    return capHeight + 44 + (Source.showGemini ? 174 : 116) + 40 + 3 * 84 + 50
      + (Source.showGemini ? 6 : 5)
  }
  var dimensions: NSSize {
    if expanded { return NSSize(width: 552, height: fullHeight) }
    if strip { return NSSize(width: stripWidth, height: capHeight + 34) }
    return NSSize(width: notch + 112, height: capHeight)
  }
  func summary(_ s: Source) -> String {
    if hide { return "•••" }
    let v = state(s)
    guard let b = v.reading?.tightest else {
      if s == .gemini && geminiActive && !v.busy { return "Ultra" }
      return v.busy ? "···" : "—"
    }
    return (v.reading?.info == "手动" ? "✎" : "") + Limit.percent(used ? 100 - b.left : b.left)
  }
}
struct SmallBar: View {
  @EnvironmentObject var model: Monitor
  var body: some View {
    HStack(spacing: 0) {
      HStack(spacing: 4) {
        if model.strip {
          Circle().fill(model.busy ? Color.periwinkle : Color.mintLight).frame(width: 5, height: 5)
          Text(model.used ? tr("已用", "Used") : tr("剩余", "Left")).font(
            .system(size: 12, weight: .medium))
        } else {
          Mark(source: .codex, size: 15)
          Text(model.summary(.codex)).font(
            .system(size: 12, weight: .semibold, design: .rounded).monospacedDigit()
          )
          .lineLimit(1).minimumScaleFactor(0.74).foregroundColor(
            model.state(.codex).stale ? .amberLight : .white)
        }
      }.frame(width: 65).padding(.leading, 8).padding(.trailing, 3)
      Color.clear.frame(width: model.notch)
      Mark(source: .primary, size: 18).frame(width: 36)
    }.frame(height: model.capHeight)
  }
}
struct SummaryBar: View {
  @EnvironmentObject var model: Monitor
  var body: some View {
    HStack(spacing: 0) {
      ForEach(model.more ? Source.extras : Source.visible, id: \.self) { s in
        let v = model.state(s)
        HStack(spacing: 4) {
          if s.isAG {
            Text(s == .primary ? tr("主", "A") : s == .clone1 ? tr("分1", "1") : tr("分2", "2"))
              .font(.system(size: 10, weight: .medium)).foregroundColor(.periwinkle)
          } else {
            Mark(source: s, size: 14)
          }
          if !model.hide && v.stale && v.reading != nil {
            Image(systemName: "clock").font(.system(size: 8, weight: .semibold)).foregroundColor(
              .amberLight)
          }
          Text(model.summary(s)).font(
            .system(size: 12, weight: .medium, design: .rounded).monospacedDigit()
          )
          .foregroundColor(
            model.hide || v.stale ? .dim : v.reading?.tightest.map { Color.meter($0.left) } ?? .dim)
        }.lineLimit(1).minimumScaleFactor(0.76).frame(width: model.more ? 80 : 73).help(s.label)
      }
    }.frame(width: model.stripWidth, height: 34).background(Color.black)
  }
}
struct Overview: View {
  @EnvironmentObject var model: Monitor
  var rule: some View { Rectangle().fill(Color.white.opacity(0.09)).frame(width: 512, height: 1) }
  func icon(_ name: String, _ tint: Color = .dim, action: @escaping () -> Void) -> some View {
    HoverButton(action: action) {
      Image(systemName: name).font(.system(size: 13, weight: .medium)).foregroundColor(tint).frame(
        width: 30, height: 27)
    }
  }
  var top: some View {
    HStack(spacing: 5) {
      HStack(spacing: 8) {
        Circle().fill(model.busy ? Color.periwinkle : Color.mintLight).frame(width: 6, height: 6)
        Text(tr("额度岛  ·  离线", "QuotaIsland Offline")).font(.system(size: 13, weight: .semibold))
      }.padding(.leading, 4)
      Spacer(minLength: model.notch)
      icon(model.pinned ? "pin.fill" : "pin", model.pinned ? .mintLight : .dim) { model.toggle?() }
        .help(tr("固定或收起面板", "Pin or collapse"))
      icon("ellipsis.circle") { model.menu?() }.help(tr("显示选项和退出", "Options and quit"))
    }.frame(width: 520, height: model.capHeight)
  }
  var bottom: some View {
    HStack(spacing: 10) {
      if !model.notice.isEmpty {
        Text(model.notice).foregroundColor(.amberLight)
      } else {
        Image(systemName: "lock.fill").foregroundColor(.mintLight)
        Text(model.busy ? tr("读取本机记录…", "Checking…") : tr("仅限本机", "Offline"))
        Text("·").foregroundColor(.muted)
        Button(tr("下次检查 ", "Next check ") + Format.seconds.string(from: model.nextCheck)) {
          model.menu?()
        }
        .buttonStyle(.plain)
        if model.states.values.contains(where: { $0.stale }) {
          Text(tr("小钟表示旧记录", "Clock = old sample")).font(.system(size: 10.5)).foregroundColor(
            .amberLight)
        }
      }
      Spacer(minLength: 3)
      HoverButton(action: { model.more.toggle() }) {
        HStack(spacing: 4) {
          Image(systemName: model.more ? "chevron.left" : "square.grid.2x2")
          Text(model.more ? tr("主面板", "Main") : tr("更多 AI", "More AI"))
        }.frame(width: 82, height: 28).foregroundColor(.mintLight)
          .background(Capsule().fill(Color.mintLight.opacity(0.1)))
      }.help(tr("切换 Grok 等八项离线记录", "Switch to eight offline trackers including Grok"))
      HoverButton(action: { model.refresh(manual: true) }) {
        HStack(spacing: 5) {
          Image(systemName: "arrow.clockwise").font(.system(size: 11.5, weight: .semibold))
          Text(tr("重读", "Refresh")).font(.system(size: 12, weight: .medium))
        }.frame(width: 70, height: 28).foregroundColor(.white)
          .background(Capsule().fill(Color.white.opacity(0.095)))
      }
    }.font(.system(size: 11.5)).foregroundColor(.dim).frame(width: 512, height: 50)
  }
  var body: some View {
    VStack(spacing: 0) {
      top
      TitleRow()
      rule
      if model.more {
        ForEach(Source.extras, id: \.self) { s in
          ServiceLine(src: s)
          rule
        }
      } else {
        ServiceLine(src: .codex)
        rule
        if Source.showGemini {
          ServiceLine(src: .gemini)
          rule
        }
        ServiceLine(src: .claude)
        HStack(spacing: 8) {
          Mark(source: .primary, size: 20)
          Text("Antigravity").font(.system(size: 15, weight: .semibold))
          Spacer()
          Text(tr("点击各行填写剩余量与重置时间", "Click a row to enter quota and reset time")).font(
            .system(size: 11.5)
          ).foregroundColor(.dim)
        }.padding(.horizontal, 20).frame(width: 552, height: 40)
          .background(
            LinearGradient(
              colors: [Color.periwinkle.opacity(0.125), Color.periwinkle.opacity(0.035)],
              startPoint: .leading, endPoint: .trailing))
        ServiceLine(src: .primary)
        rule
        ServiceLine(src: .clone1)
        rule
        ServiceLine(src: .clone2)
        rule
      }
      bottom
    }.frame(width: 552, height: model.fullHeight)
      .background(
        LinearGradient(
          colors: [.black, .ink, .ink, Color(red: 0.065, green: 0.069, blue: 0.080)],
          startPoint: .top, endPoint: .bottom))
  }
}
struct Island: View {
  @EnvironmentObject var model: Monitor
  var body: some View {
    Group {
      if model.expanded {
        Overview()
      } else {
        VStack(spacing: 0) {
          SmallBar().background(Color.black).offset(x: model.strip ? -20 : 0)
          if model.strip { SummaryBar() }
        }
      }
    }.frame(width: model.dimensions.width, height: model.dimensions.height)
      .foregroundColor(.white)
      .clipShape(PillShape(radius: model.expanded ? 26 : 15))
      .environment(\.colorScheme, .dark)
  }
}
