import SwiftUI

extension Color {
  static let ink = Color(red: 0.045, green: 0.048, blue: 0.055)
  static let secondaryInk = Color(white: 0.098)
  static let dim = Color(red: 0.65, green: 0.68, blue: 0.72)
  static let muted = Color(red: 0.51, green: 0.54, blue: 0.60)
  static let mintLight = Color(red: 0.40, green: 0.91, blue: 0.77)
  static let periwinkle = Color(red: 0.56, green: 0.73, blue: 1)
  static let coral = Color(red: 1, green: 0.46, blue: 0.42)
  static let amberLight = Color(red: 1, green: 0.75, blue: 0.36)
  static let apricot = Color(red: 1, green: 0.61, blue: 0.42)
  static func meter(_ left: Double) -> Color {
    if left <= 5 { return .coral }
    if left <= 20 { return .amberLight }
    return .mintLight
  }
}
enum Format {
  static let stamp: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f
  }()
  static let day: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "M/d HH:mm"
    return f
  }()
  static let seconds: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss"
    return f
  }()
  static func reset(_ b: Limit, relative: Bool, now: Date) -> String {
    guard let d = b.reset else { return tr("重置未知", "Unknown") }
    if d <= now { return tr("待更新", "Pending") }
    if !relative {
      return Calendar.current.isDate(d, inSameDayAs: now)
        ? tr("今天 ", "Today ") + stamp.string(from: d) : day.string(from: d)
    }
    let seconds = Int(ceil(d.timeIntervalSince(now)))
    if seconds < 3600 { return String(format: "%02d:%02d", seconds / 60, seconds % 60) }
    let minutes = Int(ceil(d.timeIntervalSince(now) / 60))
    if minutes >= 1440 {
      return tr(
        "\(minutes/1440)天\((minutes%1440)/60)时\(minutes%60)分",
        "\(minutes/1440)d \((minutes%1440)/60)h \(minutes%60)m")
    }
    if minutes >= 60 { return tr("\(minutes/60)时\(minutes%60)分", "\(minutes/60)h \(minutes%60)m") }
    return tr("\(minutes)分后", "\(minutes)m")
  }
}
struct Spark: Shape {
  func path(in r: CGRect) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: r.midX, y: 0))
    p.addCurve(
      to: CGPoint(x: r.maxX, y: r.midY), control1: CGPoint(x: r.width * 0.56, y: r.height * 0.28),
      control2: CGPoint(x: r.width * 0.72, y: r.height * 0.44))
    p.addCurve(
      to: CGPoint(x: r.midX, y: r.maxY), control1: CGPoint(x: r.width * 0.72, y: r.height * 0.56),
      control2: CGPoint(x: r.width * 0.56, y: r.height * 0.72))
    p.addCurve(
      to: CGPoint(x: 0, y: r.midY), control1: CGPoint(x: r.width * 0.44, y: r.height * 0.72),
      control2: CGPoint(x: r.width * 0.28, y: r.height * 0.56))
    p.addCurve(
      to: CGPoint(x: r.midX, y: 0), control1: CGPoint(x: r.width * 0.28, y: r.height * 0.44),
      control2: CGPoint(x: r.width * 0.44, y: r.height * 0.28))
    return p
  }
}
struct Mark: View {
  var source: Source
  var size: CGFloat = 21
  @ViewBuilder var body: some View {
    Group {
      switch source {
      case .grok, .chatgpt, .copilot, .cursor, .perplexity, .deepseek, .kimi, .qwen:
        Text(source.shortName).font(.system(size: size * 0.55, weight: .bold, design: .rounded))
          .foregroundColor(.mintLight).frame(width: size, height: size)
          .background(
            RoundedRectangle(cornerRadius: size * 0.29).fill(Color.mintLight.opacity(0.13)))
      case .gemini:
        Spark().fill(
          LinearGradient(
            colors: [
              Color(red: 1, green: 0.56, blue: 0.4), Color(red: 0.70, green: 0.68, blue: 1),
              .periwinkle, .blue,
            ], startPoint: .topLeading, endPoint: .bottomTrailing))
      case .codex:
        Image(systemName: "circle.hexagongrid.fill").renderingMode(.template).resizable()
          .scaledToFit().foregroundStyle(.white)
      case .claude:
        Image(systemName: "sun.max.fill").renderingMode(.template).resizable().scaledToFit()
          .foregroundStyle(Color.apricot)
      default:
        LinearGradient(
          colors: [.periwinkle, Color(red: 0.48, green: 0.84, blue: 1), .mintLight],
          startPoint: .leading, endPoint: .trailing
        )
        .mask(Image(systemName: "chevron.up").resizable().scaledToFit())
      }
    }.frame(width: size, height: size)
  }
}
struct PillShape: Shape {
  var radius: CGFloat
  func path(in r: CGRect) -> Path {
    let k = min(radius, min(r.height * 0.85, r.width / 2))
    var p = Path()
    p.move(to: .zero)
    p.addLine(to: CGPoint(x: r.width, y: 0))
    p.addLine(to: CGPoint(x: r.width, y: r.height - k))
    p.addCurve(
      to: CGPoint(x: r.width - k, y: r.height),
      control1: CGPoint(x: r.width, y: r.height - k * 0.3),
      control2: CGPoint(x: r.width - k * 0.7, y: r.height))
    p.addLine(to: CGPoint(x: k, y: r.height))
    p.addCurve(
      to: CGPoint(x: 0, y: r.height - k), control1: CGPoint(x: k * 0.3, y: r.height),
      control2: CGPoint(x: 0, y: r.height - k * 0.3))
    p.closeSubpath()
    return p
  }
}
struct HoverButton<Content: View>: View {
  let action: () -> Void
  @ViewBuilder var content: () -> Content
  @State private var hot = false
  var body: some View {
    Button(action: action) { content().contentShape(Rectangle()) }
      .buttonStyle(.plain).background(
        RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(hot ? 0.07 : 0))
      )
      .onHover { hot = $0 }
  }
}
struct Meter: View {
  let item: Limit?
  let used: Bool
  let relative: Bool
  let stale: Bool
  let now: Date
  var empty: String = "—"
  var body: some View {
    if let b = item, !b.expired {
      let v = used ? 100 - b.left : b.left
      let color = stale ? Color.dim : Color.meter(b.left)
      let text = Format.reset(b, relative: relative, now: now)
      VStack(alignment: .leading, spacing: 5) {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
          Text(Limit.percent(v)).font(
            .system(size: 14, weight: .semibold, design: .rounded).monospacedDigit()
          )
          .foregroundColor(stale || b.left <= 20 ? color : .white)
          Spacer(minLength: 0)
          Text(text).font(.system(size: 10.5, weight: .regular).monospacedDigit()).foregroundColor(
            .dim)
        }.lineLimit(1).minimumScaleFactor(0.8)
        GeometryReader { g in
          ZStack(alignment: .leading) {
            Capsule().fill(.white.opacity(0.12))
            Capsule().fill(color)
              .frame(width: v > 0 ? max(2, g.size.width * v / 100) : 0)
          }
        }.frame(height: 3.5)
      }.frame(width: 143, height: 32).help(
        (used ? tr("已用 ", "Used ") : tr("剩余 ", "Left ")) + Limit.percent(v)
          + (text.isEmpty ? "" : tr(" · 重置 ", " · Reset ") + text))
    } else {
      Text(item?.expired == true ? tr("等待重置后更新", "Awaiting update") : empty)
        .font(.system(size: 11.5)).foregroundStyle(Color.muted)
        .frame(width: 143, height: 32, alignment: .leading)
    }
  }
}
