import SwiftUI
import UIKit

// MARK: - Color Helpers

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// Dynamic color that adapts automatically to Light Mode, Dark Mode, and system surface changes.
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    // MARK: System-First Surface Roles

    /// Primary app canvas behind scrollable dashboard cards.
    static let appCanvas = Color.adaptive(light: 0xF6F7FB, dark: 0x0B0C10)
    /// Neutral opaque card surface.
    static let surface = Color.adaptive(light: 0xFFFFFF, dark: 0x171920)
    /// Raised subtle surface for nested chips or coach bubbles.
    static let elevatedSurface = Color.adaptive(light: 0xF0F2F7, dark: 0x222530)
    /// Text fields and inputs drawn on a surface.
    static let fieldFill = Color(uiColor: .tertiarySystemFill)
    /// High-contrast primary ink.
    static let ink = Color(uiColor: .label)
    /// High-contrast secondary ink.
    static let inkSecondary = Color(uiColor: .secondaryLabel)
    /// User's own action fills (Send button inside glass composer).
    static let ownContent = Color.adaptive(light: 0x12151C, dark: 0xF4F5F8)
    /// Foreground drawn on top of `ownContent`.
    static let onOwnContent = Color.adaptive(light: 0xFFFFFF, dark: 0x12151C)
    /// Near-black square behind tinted icon tiles.
    static let iconTile = Color(white: 0.1)
    /// Crisp hairline border around tinted icon tiles.
    static let iconTileBorder = Color.white.opacity(0.14)
    /// Subtle opaque border around cards for crisp separation in both appearances and Increase Contrast.
    static let cardBorder = Color.adaptive(light: 0xE2E5EE, dark: 0x2A2E3B)

    // MARK: Status Roles (WCAG AA ≥ 4.5:1 text contrast on light & dark surfaces)

    static let success = Color.adaptive(light: 0x0C6E43, dark: 0x4BE3A3)
    static let warning = Color.adaptive(light: 0xA84400, dark: 0xFFA252)
    static let info = Color.adaptive(light: 0x0B569E, dark: 0x6BBFFF)
    static let critical = Color.adaptive(light: 0xB4232E, dark: 0xFF6B78)
    static let healthAccent = Color.adaptive(light: 0xC41E4A, dark: 0xFF5C87)
    static let streakAccent = Color.adaptive(light: 0xB54708, dark: 0xFF9F43)
    static let sleepAccent = Color.adaptive(light: 0x5B3AA6, dark: 0xB89BFF)
    static let hydrationAccent = Color.adaptive(light: 0x0369A1, dark: 0x5AC8FA)
    static let strengthAccent = Color.adaptive(light: 0x0F766E, dark: 0x5EEAD4)
    static let nutritionAccent = Color.adaptive(light: 0xB45309, dark: 0xFBBF24)
}

// MARK: - App Accent Choices

enum AccentChoice: String, CaseIterable, Identifiable {
    case coral, emerald, indigo, ocean, berry

    var id: String { rawValue }

    var label: String {
        switch self {
        case .coral: "Coral"
        case .emerald: "Emerald"
        case .indigo: "Indigo"
        case .ocean: "Ocean"
        case .berry: "Berry"
        }
    }

    /// Light-mode variants are darkened to meet WCAG AA contrast on white.
    var color: Color {
        switch self {
        case .coral: .adaptive(light: 0xC2410C, dark: 0xFF8A4C)
        case .emerald: .adaptive(light: 0x047857, dark: 0x34D399)
        case .indigo: .adaptive(light: 0x4F46E5, dark: 0x99A0FF)
        case .ocean: .adaptive(light: 0x0369A1, dark: 0x5AC8FA)
        case .berry: .adaptive(light: 0xBE185D, dark: 0xFF7AB8)
        }
    }

    var secondary: Color {
        switch self {
        case .coral: .adaptive(light: 0xEA580C, dark: 0xFBBF24)
        case .emerald: .adaptive(light: 0x0D9488, dark: 0x5EEAD4)
        case .indigo: .adaptive(light: 0x7C3AED, dark: 0xC4B5FD)
        case .ocean: .adaptive(light: 0x0284C7, dark: 0x7DD3FC)
        case .berry: .adaptive(light: 0xDB2777, dark: 0xF472B6)
        }
    }
}

// MARK: - Vibrant Opaque Card Palettes

/// Curated opaque colorful card styles that stay legible (≥ 4.5:1 text contrast) in Light and Dark Mode.
/// Content cards stay solid so Liquid Glass bars floating above them have rich color to refract.
enum CardPalette: String, CaseIterable, Identifiable {
    case neutral, sunset, ocean, mint, berry, lavender, solar, coral, health, indigo

    var id: String { rawValue }

    var startColor: Color {
        switch self {
        case .neutral: .surface
        case .sunset: .adaptive(light: 0xFFF0E3, dark: 0x2B1B12)
        case .ocean: .adaptive(light: 0xE3F4FF, dark: 0x102436)
        case .mint: .adaptive(light: 0xE2FAF0, dark: 0x102A22)
        case .berry: .adaptive(light: 0xFFE6F1, dark: 0x2D1624)
        case .lavender: .adaptive(light: 0xEFEAFF, dark: 0x211A36)
        case .solar: .adaptive(light: 0xFFF7D6, dark: 0x2D2610)
        case .coral: .adaptive(light: 0xFFEAE5, dark: 0x2E1917)
        case .health: .adaptive(light: 0xFFE6EC, dark: 0x2E151E)
        case .indigo: .adaptive(light: 0xE8EEFF, dark: 0x171F38)
        }
    }

    var endColor: Color {
        switch self {
        case .neutral: .surface
        case .sunset: .adaptive(light: 0xFFD9BE, dark: 0x3D2315)
        case .ocean: .adaptive(light: 0xC6E8FF, dark: 0x15334C)
        case .mint: .adaptive(light: 0xC2F2DE, dark: 0x143A2E)
        case .berry: .adaptive(light: 0xFFC7DF, dark: 0x3E1C31)
        case .lavender: .adaptive(light: 0xDDD0FF, dark: 0x2F2250)
        case .solar: .adaptive(light: 0xFFEBA1, dark: 0x3F3312)
        case .coral: .adaptive(light: 0xFFD1C6, dark: 0x41211E)
        case .health: .adaptive(light: 0xFFC8D6, dark: 0x411B29)
        case .indigo: .adaptive(light: 0xCFE0FF, dark: 0x1F2B4F)
        }
    }

    /// High-contrast accent ink for labels, symbols, and chart strokes on this card.
    var accent: Color {
        switch self {
        case .neutral: .accentColor
        case .sunset: .adaptive(light: 0xA83800, dark: 0xFF9F5A)
        case .ocean: .adaptive(light: 0x03598C, dark: 0x5CC8FF)
        case .mint: .adaptive(light: 0x086B49, dark: 0x49E3AB)
        case .berry: .adaptive(light: 0x9E1653, dark: 0xFF7EB8)
        case .lavender: .adaptive(light: 0x5B3AA6, dark: 0xBCA3FF)
        case .solar: .adaptive(light: 0x8F5300, dark: 0xFFD15C)
        case .coral: .adaptive(light: 0xA82E1B, dark: 0xFF8C75)
        case .health: .adaptive(light: 0xB31942, dark: 0xFF6B93)
        case .indigo: .adaptive(light: 0x3730A3, dark: 0x9AA5FF)
        }
    }

    /// Vibrant icon tile fill paired with white SF Symbols.
    var tileColor: Color {
        switch self {
        case .neutral: .accentColor
        case .sunset: Color(hex: 0xF26419)
        case .ocean: Color(hex: 0x0284C7)
        case .mint: Color(hex: 0x059669)
        case .berry: Color(hex: 0xDB2777)
        case .lavender: Color(hex: 0x7C3AED)
        case .solar: Color(hex: 0xD97706)
        case .coral: Color(hex: 0xE14B32)
        case .health: Color(hex: 0xE11D48)
        case .indigo: Color(hex: 0x4F46E5)
        }
    }

    var strokeColor: Color {
        switch self {
        case .neutral: .cardBorder
        default: accent.opacity(0.20)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [startColor, endColor], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Deterministic colorful palette for any section title.
    static func forKey(_ key: String) -> CardPalette {
        let choices: [CardPalette] = [.sunset, .ocean, .mint, .berry, .lavender, .solar, .coral, .indigo]
        let sum = key.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return choices[abs(sum) % choices.count]
    }
}

// MARK: - Time-of-Day Vibrant Mood Palettes

enum TimeMood: String, CaseIterable {
    case dawn, morning, midday, golden, evening, night

    static func current(for date: Date = .now, calendar: Calendar = .current) -> TimeMood {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5..<8: return .dawn
        case 8..<12: return .morning
        case 12..<16: return .midday
        case 16..<19: return .golden
        case 19..<22: return .evening
        default: return .night
        }
    }

    var symbol: String {
        switch self {
        case .dawn: "sunrise.fill"
        case .morning: "sun.max.fill"
        case .midday: "sun.min.fill"
        case .golden: "sunset.fill"
        case .evening: "moon.haze.fill"
        case .night: "moon.stars.fill"
        }
    }

    /// Deep saturated gradient stops guaranteeing crisp white text contrast in Light and Dark Mode.
    var heroColors: [Color] {
        switch self {
        case .dawn: [Color(hex: 0xC83E6B), Color(hex: 0xE86A33), Color(hex: 0xD98A16)]
        case .morning: [Color(hex: 0x0369A1), Color(hex: 0x0D9488), Color(hex: 0x15803D)]
        case .midday: [Color(hex: 0x2563EB), Color(hex: 0x4F46E5), Color(hex: 0x7C3AED)]
        case .golden: [Color(hex: 0xBE185D), Color(hex: 0xD9480F), Color(hex: 0xC2410C)]
        case .evening: [Color(hex: 0x4C1D95), Color(hex: 0x6D28D9), Color(hex: 0xBE185D)]
        case .night: [Color(hex: 0x1E1B4B), Color(hex: 0x312E81), Color(hex: 0x0F4C81)]
        }
    }

    /// Soft radial washes painted behind dashboard scrolls (disabled for Reduce Transparency).
    var canvasWashes: [Color] {
        switch self {
        case .dawn: [Color(hex: 0xFF8A80), Color(hex: 0xFFD180), Color(hex: 0xCE93D8)]
        case .morning: [Color(hex: 0x7DD3FC), Color(hex: 0x6EE7B7), Color(hex: 0xFDE68A)]
        case .midday: [Color(hex: 0x93C5FD), Color(hex: 0xC4B5FD), Color(hex: 0x6EE7B7)]
        case .golden: [Color(hex: 0xFDBA74), Color(hex: 0xF9A8D4), Color(hex: 0xFDE047)]
        case .evening: [Color(hex: 0xC4B5FD), Color(hex: 0xF9A8D4), Color(hex: 0x93C5FD)]
        case .night: [Color(hex: 0x818CF8), Color(hex: 0x38BDF8), Color(hex: 0xC084FC)]
        }
    }
}
