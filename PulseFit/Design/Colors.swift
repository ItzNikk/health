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

    // MARK: Dark-First Surface Hierarchy

    /// Primary app canvas behind scrollable dashboard cards.
    static let appCanvas = Color.adaptive(light: 0xF2F2F7, dark: 0x000000)
    /// Neutral opaque card surface.
    static let surface = Color.adaptive(light: 0xFFFFFF, dark: 0x141416)
    /// Raised subtle surface for nested chips, cells, or coach bubbles.
    static let elevatedSurface = Color.adaptive(light: 0xE9E9EF, dark: 0x252528)
    /// Text fields and inputs drawn on a surface.
    static let fieldFill = Color(uiColor: .tertiarySystemFill)
    /// High-contrast primary ink.
    static let ink = Color(uiColor: .label)
    /// High-contrast secondary ink.
    static let inkSecondary = Color(uiColor: .secondaryLabel)
    /// User's own action fills (Send button inside glass composer).
    static let ownContent = Color.adaptive(light: 0x111319, dark: 0xF3F4F8)
    /// Foreground drawn on top of `ownContent`.
    static let onOwnContent = Color.adaptive(light: 0xFFFFFF, dark: 0x090A0F)
    /// Near-black square behind tinted icon tiles.
    static let iconTile = Color(hex: 0x181B24)
    /// Crisp hairline border around tinted icon tiles.
    static let iconTileBorder = Color.white.opacity(0.12)
    /// Subtle opaque border around cards for crisp separation in both appearances and Increase Contrast.
    static let cardBorder = Color.adaptive(light: 0xE3E3E8, dark: 0x2A2A2E)

    // MARK: Status & Semantic Roles (WCAG AA ≥ 4.5:1 contrast on light & dark surfaces)

    static var brand: Color {
        (AccentChoice(rawValue: UserDefaults.standard.string(forKey: "accent") ?? "") ?? .ocean).color
    }
    static let success = Color.adaptive(light: 0x047857, dark: 0x34D399)
    static let warning = Color.adaptive(light: 0xC2410C, dark: 0xFF7A45)
    static let info = Color.adaptive(light: 0x0369A1, dark: 0x38BDF8)
    static let critical = Color.adaptive(light: 0xBE123C, dark: 0xFB7185)
    static let healthAccent = Color.adaptive(light: 0xBE123C, dark: 0xFB7185)
    static let streakAccent = Color.adaptive(light: 0xC2410C, dark: 0xFF7A45)
    static let sleepAccent = Color.adaptive(light: 0x4F46E5, dark: 0x818CF8)
    static let hydrationAccent = Color.adaptive(light: 0x0369A1, dark: 0x38BDF8)
    static let strengthAccent = Color.adaptive(light: 0x047857, dark: 0x34D399)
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
        case .coral: .adaptive(light: 0xC2410C, dark: 0xFF7A45)
        case .emerald: .adaptive(light: 0x047857, dark: 0x34D399)
        case .indigo: .adaptive(light: 0x4F46E5, dark: 0x818CF8)
        case .ocean: .adaptive(light: 0x0A6CFF, dark: 0x2F8CFF)
        case .berry: .adaptive(light: 0xBE123C, dark: 0xFB7185)
        }
    }

    var secondary: Color {
        switch self {
        case .coral: .adaptive(light: 0xEA580C, dark: 0xFBBF24)
        case .emerald: .adaptive(light: 0x0D9488, dark: 0x6EE7B7)
        case .indigo: .adaptive(light: 0x6366F1, dark: 0xA5B4FC)
        case .ocean: .adaptive(light: 0x0284C7, dark: 0x7DD3FC)
        case .berry: .adaptive(light: 0xE11D48, dark: 0xFDA4AF)
        }
    }
}

// MARK: - Refined Opaque Card Palettes

/// Curated opaque card styles grounded on the dark-first surface hierarchy (#14161D -> #1E212B)
/// with subtle tonal tints and vibrant accents that stay crisp in Light and Dark Mode.
enum CardPalette: String, CaseIterable, Identifiable {
    case neutral, sunset, ocean, mint, berry, lavender, solar, coral, health, indigo

    var id: String { rawValue }

    var startColor: Color { .surface }
    var endColor: Color { .surface }

    /// High-contrast accent ink for labels, symbols, and chart strokes on this card.
    var accent: Color { .brand }

    /// Vibrant icon tile fill paired with white SF Symbols.
    var tileColor: Color { .brand }

    var strokeColor: Color { .clear }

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
        case .dawn: [Color(hex: 0x9F1239), Color(hex: 0xC2410C), Color(hex: 0xB45309)]
        case .morning: [Color(hex: 0x075985), Color(hex: 0x0F766E), Color(hex: 0x047857)]
        case .midday: [Color(hex: 0x1D4ED8), Color(hex: 0x4338CA), Color(hex: 0x6D28D9)]
        case .golden: [Color(hex: 0x9F1239), Color(hex: 0xC2410C), Color(hex: 0x9A3412)]
        case .evening: [Color(hex: 0x312E81), Color(hex: 0x4338CA), Color(hex: 0x831843)]
        case .night: [Color(hex: 0x0F172A), Color(hex: 0x1E1B4B), Color(hex: 0x1E293B)]
        }
    }

    /// Subtle radial washes painted behind dashboard scrolls (disabled for Reduce Transparency).
    var canvasWashes: [Color] {
        switch self {
        case .dawn: [Color(hex: 0xFF7A45), Color(hex: 0xFB7185), Color(hex: 0xFBBF24)]
        case .morning: [Color(hex: 0x38BDF8), Color(hex: 0x34D399), Color(hex: 0x818CF8)]
        case .midday: [Color(hex: 0x38BDF8), Color(hex: 0x818CF8), Color(hex: 0x34D399)]
        case .golden: [Color(hex: 0xFF7A45), Color(hex: 0xFB7185), Color(hex: 0xFBBF24)]
        case .evening: [Color(hex: 0x818CF8), Color(hex: 0xFB7185), Color(hex: 0x38BDF8)]
        case .night: [Color(hex: 0x818CF8), Color(hex: 0x38BDF8), Color(hex: 0x34D399)]
        }
    }
}
