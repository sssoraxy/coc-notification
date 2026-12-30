import SwiftUI
import WidgetKit

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}
extension AppTheme {
    var background: Color {
        switch self {
        case .elixir: return Color(hex: 0x131127)
        case .clash: return Color(hex: 0x382417)
        case .royal: return Color(hex: 0x1B1D22)
        case .glass: return Color(hex: 0x2B4159)
        case .mono: return Color(hex: 0xF5F5F1)
        case .graphite: return Color(hex: 0x12171F)
        }
    }
    var accent: Color {
        switch self {
        case .elixir: return Color(hex: 0xC1A0FF)
        case .clash, .royal: return Color(hex: 0xF4C665)
        case .glass: return Color(hex: 0xE9FBFF)
        case .mono: return Color(hex: 0x24272B)
        case .graphite: return Color(hex: 0x82DCB0)
        }
    }
    var gradient: LinearGradient { LinearGradient(colors: [background.opacity(0.92), background], startPoint: .topLeading, endPoint: .bottomTrailing) }
    func color(for category: UpgradeCategory) -> Color {
        if self != .elixir { return accent }
        switch category {
        case .builder: return Color(hex: 0xF2C66C)
        case .lab: return Color(hex: 0xBBA0FF)
        case .pets: return Color(hex: 0xF198BE)
        case .bb, .starlab: return Color(hex: 0x77C9ED)
        case .other: return Color(hex: 0x88DCA5)
        }
    }
}

struct UpgradeIcon: View {
    let item: Upgrade
    let color: Color
    var size: CGFloat = 42
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28).fill(color.opacity(0.13))
            if let image = AssetCache.image(item) {
                #if canImport(UIKit)
                let art = Image(uiImage: image).resizable()
                Group {
                    if #available(iOS 18.0, *) { art.widgetAccentedRenderingMode(.fullColor) }
                    else { art }
                }.scaledToFit().padding(size < 20 ? 1 : 3)
                #else
                Image(nsImage: image).resizable().scaledToFit().padding(3)
                #endif
            } else {
                Image(systemName: item.category.symbol).font(.system(size: size * 0.43, weight: .semibold)).foregroundStyle(color)
            }
        }.frame(width: size, height: size)
    }
}

struct ProgressMark: View {
    let item: Upgrade
    let date: Date
    let color: Color
    let style: ProgressStyle
    var compact = false
    private var progress: Double { item.progress(at: date) }
    private var start: Date { min(item.end.addingTimeInterval(-max(1, item.duration)), date) }
    var body: some View {
        switch style {
        case .rings:
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: 4)
                Circle().trim(from: 0, to: progress).stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(Int(progress * 100))").font(.system(size: compact ? 10 : 13, weight: .bold, design: .rounded))
            }.frame(width: compact ? 30 : 40, height: compact ? 30 : 40)
        case .blocks:
            GeometryReader { geometry in
                HStack(spacing: 3) {
                    ForEach(0..<12, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2).fill(Double(index) / 12 < progress ? color : color.opacity(0.15))
                    }
                }.frame(width: geometry.size.width)
            }.frame(height: compact ? 5 : 9)
        case .heat:
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.14))
                    Capsule().fill(LinearGradient(colors: [.blue, .purple, .pink, .orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, geometry.size.width * progress))
                }
            }.frame(height: compact ? 4 : 7)
        case .tubes:
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.14))
                    Capsule().fill(color.gradient).frame(width: max(0, geometry.size.width * progress))
                    Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 1)
                }
            }.frame(height: compact ? 8 : 15)
        default:
            if item.end > date {
                ProgressView(timerInterval: start...item.end, countsDown: false).labelsHidden().tint(color)
                    .scaleEffect(x: 1, y: compact ? 0.8 : 1, anchor: .center)
            } else { ProgressView(value: 1).tint(color) }
        }
    }
}

struct UpgradeRow: View {
    let item: Upgrade
    let date: Date
    let theme: AppTheme
    let style: ProgressStyle
    var compact = false
    var subtitle: String?
    var widget = false
    var tint: Color?
    private var color: Color { theme.color(for: item.category) }
    var body: some View {
        HStack(spacing: compact ? 8 : 12) {
            if style == .timeline {
                VStack(spacing: 2) { Circle().fill(color).frame(width: 7, height: 7); Rectangle().fill(color.opacity(0.2)).frame(width: 1) }.frame(width: 10)
            } else if style == .rings {
                ProgressMark(item: item, date: date, color: color, style: style, compact: compact)
            } else { UpgradeIcon(item: item, color: color, size: compact ? 30 : 44) }
            VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                HStack(spacing: 4) {
                    Text(item.name).font(.system(size: compact ? 12 : 15, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(item.supercharge ? "充能" : "→ \(item.targetLevel)").font(.system(size: compact ? 10 : 12, weight: .medium)).foregroundStyle(widget ? Color.white.opacity(0.5) : Color.secondary)
                }
                if style != .rings && style != .timeline {
                    ProgressMark(item: item, date: date, color: color, style: style, compact: compact)
                }
                HStack(spacing: 4) {
                    if let subtitle { Text(subtitle).lineLimit(1).foregroundStyle(widget ? Color.white.opacity(0.45) : Color.secondary) }
                    else if !compact { Text(item.end, format: .dateTime.month().day().hour().minute()).foregroundStyle(widget ? Color.white.opacity(0.45) : Color.secondary) }
                    Spacer(minLength: 0)
                    if item.end > date {
                        CountdownText(end: item.end, date: date, widget: widget).multilineTextAlignment(.trailing)
                            .foregroundStyle(tint ?? color).frame(maxWidth: compact ? 155 : 190, alignment: .trailing)
                    } else { Text("已完成").foregroundStyle(.green) }
                }.font(.system(size: compact ? 10 : 12, weight: .medium))
            }
        }.foregroundStyle(widget ? Color.white : Color.primary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.label)，\(DisplayTime.remaining(until: item.end, now: date))")
    }
}

extension View {
    func trackerCard(theme: AppTheme? = nil) -> some View {
        modifier(TrackerCard(theme: theme))
    }
}

private struct TrackerCard: ViewModifier {
    var theme: AppTheme?
    @Environment(\.colorScheme) private var colorScheme
    func body(content: Content) -> some View {
        let base = colorScheme == .dark ? Color(hex: 0x1C1C1E) : Color.white
        if let theme {
            content.padding(12).background { ThemeSurface(theme: theme, appCard: true, appBackground: base) }
        } else {
            content.padding(12).background(base, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}
