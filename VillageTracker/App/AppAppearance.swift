import SwiftUI
import UIKit

extension AppAppearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AppPalette {
    static let background = Color(uiColor: .systemGroupedBackground)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let inset = Color(uiColor: .tertiarySystemGroupedBackground)
    static let accent = adaptive(0x3267CF, 0x91B8FF)

    static func color(for category: UpgradeCategory) -> Color {
        switch category {
        case .builder: return adaptive(0xAF6F20, 0xEDC376)
        case .lab: return adaptive(0x7952BE, 0xC2A7FF)
        case .pets: return adaptive(0x24846B, 0x85D7B8)
        case .bb, .starlab: return adaptive(0x257F9B, 0x82CDE9)
        case .other: return accent
        }
    }
    static func color(for category: UpgradeCategory, theme: AppTheme) -> Color {
        switch theme {
        case .elixir: return color(for: category)
        case .clash: return adaptive(0x85602D, 0xDDB887)
        case .royal: return adaptive(0x927035, 0xD8BF8C)
        case .glass: return adaptive(0x3E6F86, 0xBFDFEB)
        case .mono: return adaptive(0x41464C, 0xC2C6CA)
        case .graphite: return adaptive(0x416E62, 0xA3C6B8)
        }
    }
    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}
