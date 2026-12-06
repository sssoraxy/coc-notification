import SwiftUI

extension AppTheme {
    var detail: String {
        switch self {
        case .elixir: return "星光与圣水光晕，柔和胶囊和发光进度"
        case .clash: return "木纹工坊与铆钉，羊皮纸升级条和盾牌徽章"
        case .royal: return "皇冠徽章与金色细框，衬线标题和宝石标记"
        case .glass: return "透明浮层与折射圆环，圆润卡片和高光进度"
        case .mono: return "黑白留白与细分隔线，清晰的信息排版"
        case .graphite: return "工程网格与切角面板，等宽数字和分段刻度"
        }
    }
    var symbol: String {
        switch self {
        case .elixir: return "drop.fill"
        case .clash: return "hammer.fill"
        case .royal: return "crown.fill"
        case .glass: return "circle.hexagongrid.fill"
        case .mono: return "square.split.2x2"
        case .graphite: return "slider.horizontal.3"
        }
    }
    var fontDesign: Font.Design {
        switch self {
        case .royal: return .serif
        case .graphite: return .monospaced
        case .elixir, .glass: return .rounded
        default: return .default
        }
    }
    var foreground: Color { self == .mono ? Color(hex: 0x151719) : Color(hex: 0xF5F3EC) }
    var secondaryForeground: Color { foreground.opacity(self == .mono ? 0.58 : 0.6) }
    var rowForeground: Color { self == .clash ? Color(hex: 0x3F2C19) : foreground }
    var boostColor: Color { self == .mono ? Color(hex: 0x3E4147) : Color(hex: 0xF4CF7E) }
    var readyColor: Color {
        switch self {
        case .elixir: return Color(hex: 0xC2ADD9)
        case .clash: return Color(hex: 0x785C37)
        case .royal: return Color(hex: 0xCDB98B)
        case .glass: return Color(hex: 0xD0E5EA)
        case .mono: return Color(hex: 0x62676C)
        case .graphite: return Color(hex: 0xA5BCB4)
        }
    }
    func readyColor(in colorScheme: ColorScheme) -> Color {
        if colorScheme == .dark {
            return self == .clash ? Color(hex: 0xC7AB81) : self == .mono ? Color(hex: 0xBBBEC1) : readyColor
        }
        switch self {
        case .elixir: return Color(hex: 0x7B6193)
        case .clash: return Color(hex: 0x785C37)
        case .royal: return Color(hex: 0x8F713D)
        case .glass: return Color(hex: 0x4E7380)
        case .mono: return Color(hex: 0x62676C)
        case .graphite: return Color(hex: 0x526F65)
        }
    }
    var rowCornerRadius: CGFloat {
        switch self {
        case .mono: return 0
        case .graphite: return 3
        case .clash: return 4
        case .royal: return 5
        case .elixir: return 8
        case .glass: return 10
        }
    }
    var widgetRowHeight: CGFloat { self == .glass || self == .clash ? 23 : 22 }
    var cardCornerRadius: CGFloat {
        switch self {
        case .mono: return 3
        case .graphite: return 10
        case .clash: return 12
        case .royal: return 14
        case .elixir: return 18
        case .glass: return 22
        }
    }
}

struct ThemeBackground: View {
    let theme: AppTheme
    var body: some View {
        ZStack {
            theme.gradient
            switch theme {
            case .elixir:
                RadialGradient(colors: [Color(hex: 0x9B49C3).opacity(0.35), .clear], center: .topTrailing, startRadius: 1, endRadius: 270)
                RadialGradient(colors: [Color(hex: 0x4161CF).opacity(0.16), .clear], center: .bottomLeading, startRadius: 1, endRadius: 230)
            case .clash:
                ThemePattern(theme: theme).stroke(Color(hex: 0xE5AD69).opacity(0.12), lineWidth: 1)
                LinearGradient(colors: [.black.opacity(0.18), .clear, .black.opacity(0.2)], startPoint: .leading, endPoint: .trailing)
            case .royal:
                RadialGradient(colors: [Color(hex: 0xC29644).opacity(0.12), .clear], center: .top, startRadius: 1, endRadius: 230)
                ThemePattern(theme: theme).stroke(theme.accent.opacity(0.36), lineWidth: 0.7)
            case .glass:
                RadialGradient(colors: [Color(hex: 0xB2EAF6).opacity(0.48), .clear], center: .topLeading, startRadius: 1, endRadius: 240)
                RadialGradient(colors: [Color(hex: 0xA6A5FF).opacity(0.28), .clear], center: .bottomTrailing, startRadius: 1, endRadius: 220)
                ThemePattern(theme: theme).stroke(.white.opacity(0.14), lineWidth: 1.5)
            case .mono:
                Color(hex: 0xF5F5F1)
            case .graphite:
                ThemePattern(theme: theme).stroke(Color(hex: 0x8DA8A8).opacity(0.1), lineWidth: 0.6)
                LinearGradient(colors: [Color(hex: 0x12302A).opacity(0.24), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            if theme == .elixir {
                ThemePattern(theme: theme).stroke(.white.opacity(0.3), lineWidth: 0.8)
            }
        }.allowsHitTesting(false)
    }
}

private struct ThemePattern: Shape {
    let theme: AppTheme
    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch theme {
        case .elixir:
            for point in [(0.12, 0.09), (0.87, 0.16), (0.92, 0.54), (0.08, 0.78), (0.75, 0.91)] {
                let center = CGPoint(x: rect.width * point.0, y: rect.height * point.1)
                path.move(to: CGPoint(x: center.x - 2, y: center.y))
                path.addLine(to: CGPoint(x: center.x + 2, y: center.y))
                path.move(to: CGPoint(x: center.x, y: center.y - 2))
                path.addLine(to: CGPoint(x: center.x, y: center.y + 2))
            }
        case .clash:
            for offset in stride(from: CGFloat(18), to: rect.height, by: 46) {
                path.move(to: CGPoint(x: 0, y: offset))
                path.addLine(to: CGPoint(x: rect.width, y: offset))
                path.move(to: CGPoint(x: 0, y: offset + 2))
                path.addLine(to: CGPoint(x: rect.width, y: offset + 2))
                path.move(to: CGPoint(x: 22, y: offset + 15))
                path.addQuadCurve(to: CGPoint(x: rect.width - 25, y: offset + 13), control: CGPoint(x: rect.midX, y: offset + 4))
            }
        case .royal:
            for point in [CGPoint(x: 10, y: 10), CGPoint(x: rect.width - 10, y: 10),
                          CGPoint(x: 10, y: rect.height - 10), CGPoint(x: rect.width - 10, y: rect.height - 10)] {
                let horizontal: CGFloat = point.x < rect.midX ? 18 : -18
                let vertical: CGFloat = point.y < rect.midY ? 18 : -18
                path.move(to: CGPoint(x: point.x + horizontal, y: point.y))
                path.addLine(to: point)
                path.addLine(to: CGPoint(x: point.x, y: point.y + vertical))
            }
        case .glass:
            path.addEllipse(in: CGRect(x: -rect.width * 0.28, y: -rect.height * 0.18, width: rect.width * 1.1, height: rect.width * 1.1))
            path.addEllipse(in: CGRect(x: rect.width * 0.48, y: rect.height * 0.54, width: rect.width * 0.75, height: rect.width * 0.75))
        case .graphite:
            for offset in stride(from: CGFloat(0), to: rect.width, by: 20) {
                path.move(to: CGPoint(x: offset, y: 0))
                path.addLine(to: CGPoint(x: offset, y: rect.height))
            }
            for offset in stride(from: CGFloat(0), to: rect.height, by: 20) {
                path.move(to: CGPoint(x: 0, y: offset))
                path.addLine(to: CGPoint(x: rect.width, y: offset))
            }
        case .mono: break
        }
        return path
    }
}

struct ThemePanelShape: Shape {
    let theme: AppTheme
    var cornerRadius: CGFloat?
    func path(in rect: CGRect) -> Path {
        if theme == .graphite {
            let cut = min(7, rect.height / 3)
            return Path { path in
                path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
                path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
                path.closeSubpath()
            }
        }
        return RoundedRectangle(cornerRadius: cornerRadius ?? theme.rowCornerRadius).path(in: rect)
    }
}

struct ThemeSurface: View {
    let theme: AppTheme
    var appCard = false
    var appBackground = Color.clear
    private var fillColors: [Color] {
        if appCard { return [appBackground, appBackground] }
        switch theme {
        case .clash: return [Color(hex: 0xF0DCB2), Color(hex: 0xD7BA83)]
        case .glass: return [.white.opacity(0.18), .white.opacity(0.055)]
        case .mono: return [.clear, .clear]
        case .graphite: return [Color(hex: 0x1A2427), Color(hex: 0x141B20)]
        case .royal: return [.white.opacity(0.045), .black.opacity(0.08)]
        case .elixir: return [Color(hex: 0xB8A4EC).opacity(0.14), .white.opacity(0.035)]
        }
    }
    var body: some View {
        let shape = ThemePanelShape(theme: theme, cornerRadius: appCard ? theme.cardCornerRadius : nil)
        ZStack {
            shape.fill(LinearGradient(colors: fillColors, startPoint: .topLeading, endPoint: .bottomTrailing))
            if appCard, theme != .mono {
                ThemePattern(theme: theme).stroke(theme == .glass ? Color(hex: 0x6592B1).opacity(0.13) : theme.accent.opacity(0.1), lineWidth: 0.7)
                    .clipShape(shape)
                if theme == .glass {
                    shape.fill(LinearGradient(colors: [Color(hex: 0xB1D8EE).opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            switch theme {
            case .clash:
                shape.stroke(Color(hex: 0x946C35).opacity(appCard ? 0.4 : 0.65), lineWidth: 0.8)
                HStack {
                    Circle().fill(Color(hex: 0x9B794A).opacity(0.7)).frame(width: 3, height: 3)
                    Spacer()
                    Circle().fill(Color(hex: 0x9B794A).opacity(0.7)).frame(width: 3, height: 3)
                }.padding(.horizontal, 4)
            case .royal:
                shape.stroke(theme.accent.opacity(0.35), lineWidth: 0.7)
                HStack {
                    Rectangle().fill(theme.accent.opacity(0.8)).frame(width: 3, height: 3).rotationEffect(.degrees(45))
                    Spacer()
                    Rectangle().fill(theme.accent.opacity(0.8)).frame(width: 3, height: 3).rotationEffect(.degrees(45))
                }.padding(.horizontal, 3)
            case .glass:
                shape.stroke(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.05), .white.opacity(0.2)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
            case .mono:
                VStack { Spacer(); Rectangle().fill(Color.gray.opacity(0.3)).frame(height: 0.7) }
            case .graphite:
                shape.stroke(Color(hex: 0x81AA9D).opacity(0.34), style: StrokeStyle(lineWidth: 0.7, dash: appCard ? [4, 3] : []))
            case .elixir:
                shape.stroke(Color(hex: 0xC6ABFF).opacity(0.14), lineWidth: 0.6)
            }
        }.allowsHitTesting(false)
    }
}

struct ThemeEmblem: View {
    let theme: AppTheme
    var size: CGFloat = 28
    var adaptive = false
    @Environment(\.colorScheme) private var colorScheme
    private var color: Color {
        if adaptive, theme == .mono, colorScheme == .dark { return .white }
        if adaptive, theme == .glass, colorScheme == .light { return Color(hex: 0x3F7EAA) }
        if adaptive, theme == .graphite, colorScheme == .light { return Color(hex: 0x2F8269) }
        return theme.accent
    }
    var body: some View {
        ZStack {
            if theme == .clash {
                Image(systemName: "shield.fill").resizable().scaledToFit().foregroundStyle(Color(hex: 0xB78243).gradient)
            } else if theme == .royal {
                RoundedRectangle(cornerRadius: 4).stroke(theme.accent.opacity(0.6), lineWidth: 1).rotationEffect(.degrees(45)).padding(3)
            } else if theme == .glass || theme == .elixir {
                Circle().fill(color.opacity(0.12)).overlay { Circle().stroke(color.opacity(0.25), lineWidth: 0.7) }
            } else {
                ThemePanelShape(theme: theme, cornerRadius: 2).stroke(color.opacity(0.65), lineWidth: 1)
            }
            Image(systemName: theme.symbol).font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(color)
        }.frame(width: size, height: size)
    }
}

struct ThemeProgressBar: View {
    let theme: AppTheme
    let progress: Double
    let color: Color
    var style = ProgressStyle.bars
    var body: some View {
        GeometryReader { geometry in
            let fraction = max(0, min(1, progress))
            if style == .blocks || (style == .bars && (theme == .graphite || theme == .clash)) {
                HStack(spacing: theme == .clash ? 1 : 2) {
                    ForEach(0..<16, id: \.self) { index in
                        Rectangle().fill(Double(index) / 16 < fraction ? color : color.opacity(0.16))
                    }
                }
            } else {
                ZStack(alignment: .leading) {
                    Rectangle().fill(color.opacity(theme == .mono ? 0.1 : 0.16))
                    let colors = style == .heat ? [Color.blue, .purple, .pink, .orange] : [color.opacity(0.65), color]
                    Rectangle().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: geometry.size.width * fraction)
                    if theme == .glass || style == .tubes {
                        VStack { Rectangle().fill(.white.opacity(0.6)).frame(height: 0.7); Spacer(minLength: 0) }
                    }
                }
            }
        }.clipShape(RoundedRectangle(cornerRadius: theme == .elixir || theme == .glass ? 3 : 0))
    }
}
