import SwiftUI

struct ServiceLine: View {
  @EnvironmentObject var model: Monitor
  let src: Source
  var state: MeterState { model.state(src) }
  var reading: Reading? { state.reading }
  var ag: Bool { src.isAG }
  var pools: [Pool] { reading?.pools ?? [] }
  var height: CGFloat { ag ? 84 : src.extra ? 50 : 58 }
  var stamp: String {
    reading.map {
      Calendar.current.isDateInToday($0.time)
        ? Format.stamp.string(from: $0.time) : Format.day.string(from: $0.time)
    } ?? ""
  }
  var help: String {
    let name = (ag ? "Antigravity · " : "") + src.label
    var msg = name
    if let r = reading, r.hasLimits {
      msg +=
        "\n" + (r.info == "手动" ? tr("手动", "Manual") : r.info) + " · "
        + Format.day.string(from: r.time)
      for pool in r.pools {
        for b in pool.limits where !b.expired {
          msg +=
            "\n"
            + (src.extra
              ? src.label + (b.minutes == -1 ? " A" : " B")
              : pool.title + (b.minutes == 300 ? " 5h" : " 7d")) + tr(" · 剩余 ", " · Left ")
            + Limit.percent(b.left)
          msg +=
            " · "
            + (b.reset.map { tr("重置 ", "Reset ") + Format.day.string(from: $0) }
              ?? tr("重置未知", "Unknown"))
        }
      }
    }
    if !state.status.isEmpty { msg += "\n" + state.status }
    if src.editable {
      msg += tr("\n点击输入剩余百分比，仅本次运行有效", "\nClick to enter remaining quota for this session")
    }
    return msg
  }
  @ViewBuilder func columns(_ pool: Pool) -> some View {
    let short = pool.limits.first { $0.minutes == ManualEntry.slots(src)[0] }
    let long = pool.limits.first { $0.minutes == ManualEntry.slots(src)[1] }
    HStack(spacing: 18) {
      Meter(
        item: short, used: model.used, relative: model.relative, stale: state.stale,
        now: model.clock, empty: src == .codex && long != nil ? tr("仅提供周额度", "Weekly only") : "—")
      Meter(
        item: long, used: model.used, relative: model.relative, stale: state.stale, now: model.clock
      )
    }
  }
  var detail: String {
    if src == .gemini { return model.geminiActive ? "Ultra" : tr("未匹配", "Not matched") }
    if src.extra && reading == nil { return tr("手动记录", "Manual entry") }
    if state.busy { return tr("读取中…", "Checking…") }
    if state.stale && reading?.hasLimits == true {
      return (reading?.info == "手动" ? tr("手填 · ", "Manual · ") : tr("上次 ", "Last ")) + stamp
    }
    if reading?.hasLimits != true { return reading?.info ?? "" }
    return [reading?.info == "手动" ? tr("手动", "Manual") : (reading?.info ?? ""), stamp].filter {
      !$0.isEmpty
    }.joined(separator: "  ·  ")
  }
  @ViewBuilder var fallback: some View {
    HStack(spacing: 5) {
      Text(src.extra ? tr("点击填写剩余百分比或剩余量/总量", "Enter remaining % or left/total") : state.status)
        .lineLimit(2).font(.system(size: 12, weight: .regular)).foregroundColor(
          state.problem.isEmpty ? .dim : .amberLight)
      if src.editable && !state.busy {
        Image(systemName: "pencil").font(.system(size: 10, weight: .medium)).foregroundColor(.muted)
      }
    }.frame(width: 304, alignment: .leading)
  }
  @ViewBuilder var service: some View {
    HStack(spacing: 18) {
      HStack(spacing: 11) {
        Mark(source: src, size: 23).frame(width: 27)
        VStack(alignment: .leading, spacing: 3) {
          Text(src.label).font(.system(size: 15, weight: .semibold)).lineLimit(1)
            .minimumScaleFactor(0.86)
          Text(detail).font(.system(size: 11).monospacedDigit()).foregroundColor(
            state.stale ? .amberLight : .dim)
        }
      }.frame(width: 190, alignment: .leading)
      if let pool = pools.first {
        columns(pool)
      } else if src == .gemini && state.problem.isEmpty {
        HStack(spacing: 6) {
          Image(systemName: "person.crop.circle").font(.system(size: 13))
          Text(state.status)
        }.frame(width: 304, alignment: .leading).foregroundColor(.dim).font(.system(size: 12))
      } else {
        fallback
      }
    }
  }
  @ViewBuilder var instance: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 4) {
        Text(src.label).font(.system(size: 13.5, weight: .medium))
        if reading != nil {
          HStack(spacing: 3) {
            Image(systemName: reading?.info == "手动" ? "pencil" : "clock")
            Text(reading?.info == "手动" ? tr("手动", "Manual") : tr("上次记录", "Previous"))
          }.font(.system(size: 10.5)).foregroundColor(
            reading?.info == "手动" ? .periwinkle : .amberLight)
        }
        Text(stamp).font(.system(size: 10.5).monospacedDigit()).foregroundColor(.dim)
      }.frame(width: 80, alignment: .leading)
      if pools.isEmpty {
        Spacer().frame(width: 128)
        fallback
      } else {
        VStack(spacing: 6) {
          ForEach(pools.prefix(2).indices, id: \.self) { i in
            let pool = pools[i]
            HStack(spacing: 18) {
              HStack(spacing: 7) {
                Circle().fill(pool.title == "Gemini" ? Color.periwinkle : .apricot).frame(
                  width: 5, height: 5)
                Text(pool.title).foregroundColor(Color(white: 0.85)).font(
                  .system(size: 12, weight: .medium)
                )
                .lineLimit(1).minimumScaleFactor(0.78)
              }.frame(width: 110, alignment: .leading)
              columns(pool)
            }
          }
        }
      }
    }
  }
  var body: some View {
    HoverButton(action: { model.activate(src) }) {
      Group { if ag { instance } else { service } }
        .frame(width: 512, height: height).padding(.horizontal, 9)
    }.help(help)
  }
}
struct TitleRow: View {
  @EnvironmentObject var model: Monitor
  var body: some View {
    HStack(spacing: 18) {
      HStack(spacing: 0) {
        ForEach([false, true], id: \.self) { flag in
          Button {
            model.used = flag
          } label: {
            Text(flag ? tr("已用", "Used") : tr("剩余", "Left")).font(
              .system(size: 12, weight: .medium)
            )
            .foregroundColor(model.used == flag ? .white : .dim)
            .frame(width: 50, height: 24)
            .background(Capsule().fill(Color.white.opacity(model.used == flag ? 0.14 : 0)))
            .contentShape(Capsule())
          }.buttonStyle(.plain)
        }
      }.padding(2).background(Capsule().fill(Color.white.opacity(0.06))).frame(
        width: 190, alignment: .leading)
      ForEach(
        model.more
          ? [tr("额度 A", "Quota A"), tr("额度 B", "Quota B")]
          : [tr("5 小时", "5 hours"), tr("每周", "Weekly")], id: \.self
      ) { s in
        HStack(alignment: .firstTextBaseline) {
          Text(s).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
          Spacer()
          Text(model.relative ? tr("距重置", "Time left") : tr("重置时间", "Reset")).font(
            .system(size: 10.5)
          ).foregroundColor(.muted)
        }.frame(width: 143)
      }
    }.frame(height: 44)
  }
}
