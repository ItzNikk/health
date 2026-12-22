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

    // MARK: Apple DESIGN.md Surface Hierarchy (Parchment Light / Obsidian Dark)

    /// Primary canvas behind scrollable content (`#F5F5F7` light / `#000000` dark).
    static let appCanvas = Color.adaptive(light: 0xF5F5F7, dark: 0x000000)
    /// Crisp opaque card surface (`#FFFFFF` light / `#1C1C1E` dark).
    static let surface = Color.adaptive(light: 0xFFFFFF, dark: 0x1C1C1E)
    /// Raised subtle surface for nested chips, cells, or secondary tiles (`#FAFAFC` light / `#272729` dark).
    static let elevatedSurface = Color.adaptive(light: 0xF0F0F2, dark: 0x272729)
    /// Text fields and inputs drawn on a surface.
    static let fieldFill = Color.adaptive(light: 0xEFEFF4, dark: 0x2A2A2C)
    /// Primary high-contrast ink (`#1D1D1F` light / `#F5F5F7` dark).
    static let ink = Color.adaptive(light: 0x1D1D1F, dark: 0xF5F5F7)
    /// Muted secondary ink (`#6E6E73` light / `#A1A1A6` dark).
    static let inkSecondary = Color.adaptive(light: 0x6E6E73, dark: 0xA1A1A6)
    /// User's primary action fill (Apple ink / crisp contrast).
    static let ownContent = Color.adaptive(light: 0x1D1D1F, dark: 0xF5F5F7)
    /// Foreground drawn on top of `ownContent`.
    static let onOwnContent = Color.adaptive(light: 0xFFFFFF, dark: 0x000000)
    /// Near-black square behind tinted icon tiles.
    static let iconTile = Color.adaptive(light: 0x1D1D1F, dark: 0x272729)
    /// Crisp hairline border around tinted icon tiles.
    static let iconTileBorder = Color.adaptive(light: 0xE0E0E0, dark: 0x3A3A3C)
    /// Single-pixel hairline divider/border around cards (`#E0E0E0` light / `#2C2C2E` dark).
    static let cardBorder = Color.adaptive(light: 0xE0E0E0, dark: 0x2C2C2E)

    // MARK: Interactive & Semantic Roles (Action Blue + WCAG AA Data Accents)

    /// Apple Action Blue (`#0066CC` light / `#2997FF` dark) as the default interactive accent.
    static let actionBlue = Color.adaptive(light: 0x0066CC, dark: 0x2997FF)
    static let actionBlueFocus = Color.adaptive(light: 0x0071E3, dark: 0x47A3FF)

    static var brand: Color {
        (AccentChoice(rawValue: UserDefaults.standard.string(forKey: "accent") ?? "") ?? .ocean).color
    }
    static let success = Color.adaptive(light: 0x1B873F, dark: 0x30D158)
    static let warning = Color.adaptive(light: 0xC93400, dark: 0xFF9F0A)
    static let info = actionBlue
    static let critical = Color.adaptive(light: 0xD70015, dark: 0xFF453A)
    static let healthAccent = Color.adaptive(light: 0xD70040, dark: 0xFF375F)
    static let streakAccent = Color.adaptive(light: 0xC93400, dark: 0xFF9F0A)
    static let sleepAccent = Color.adaptive(light: 0x3634A3, dark: 0x5E5CE6)
    static let hydrationAccent = Color.adaptive(light: 0x0066CC, dark: 0x64D2FF)
    static let strengthAccent = Color.adaptive(light: 0x1B873F, dark: 0x30D158)
    static let nutritionAccent = Color.adaptive(light: 0xB25000, dark: 0xFFD60A)
}

// MARK: - App Accent Choices

enum AccentChoice: String, CaseIterable, Identifiable {
    case ocean, coral, emerald, indigo, berry

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ocean: "Blue"
        case .coral: "Orange"
        case .emerald: "Green"
        case .indigo: "Indigo"
        case .berry: "Rose"
        }
    }

    var color: Color {
        switch self {
        case .ocean: .adaptive(light: 0x0066CC, dark: 0x2997FF)
        case .coral: .adaptive(light: 0xC93400, dark: 0xFF9F0A)
        case .emerald: .adaptive(light: 0x1B873F, dark: 0x30D158)
        case .indigo: .adaptive(light: 0x3634A3, dark: 0x5E5CE6)
        case .berry: .adaptive(light: 0xD70040, dark: 0xFF375F)
        }
    }

    var secondary: Color {
        switch self {
        case .ocean: .adaptive(light: 0x0071E3, dark: 0x64D2FF)
        case .coral: .adaptive(light: 0xEA580C, dark: 0xFFD60A)
        case .emerald: .adaptive(light: 0x0D9488, dark: 0x63E6E2)
        case .indigo: .adaptive(light: 0x5856D6, dark: 0x8E8CEB)
        case .berry: .adaptive(light: 0xFF2D55, dark: 0xFF6482)
        }
    }
}

// MARK: - Restrained Apple Card Palettes

/// Cards stay flat, opaque, and monochrome (`Color.surface` + hairline border);
/// palettes supply only the semantic accent for icons, symbols, and data marks.
enum CardPalette: String, CaseIterable, Identifiable {
    case neutral, sunset, ocean, mint, berry, lavender, solar, coral, health, indigo

    var id: String { rawValue }

    var startColor: Color { .surface }
    var endColor: Color { .surface }

    /// Semantic accent ink for labels, symbols, and chart strokes on this card.
    var accent: Color {
        switch self {
        case .neutral: .ink
        case .ocean: .actionBlue
        case .mint: .success
        case .sunset, .coral: .warning
        case .solar: .nutritionAccent
        case .berry, .health: .healthAccent
        case .lavender, .indigo: .sleepAccent
        }
    }

    /// Icon tile color paired with translucent tinted background.
    var tileColor: Color {
        switch self {
        case .neutral: .actionBlue
        default: accent
        }
    }

    var strokeColor: Color { .cardBorder }

    var gradient: LinearGradient {
        LinearGradient(colors: [startColor, endColor], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func forKey(_ key: String) -> CardPalette {
        let choices: [CardPalette] = [.ocean, .mint, .sunset, .health, .indigo, .solar, .coral]
        let sum = key.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return choices[abs(sum) % choices.count]
    }
}

// MARK: - Time-of-Day Mood Metadata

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

    var heroColors: [Color] {
        switch self {
        case .dawn, .golden: [Color(hex: 0x1D1D1F), Color(hex: 0x2A2A2C)]
        case .morning, .midday: [Color(hex: 0x0066CC), Color(hex: 0x0071E3)]
        case .evening, .night: [Color(hex: 0x1C1C1E), Color(hex: 0x272729)]
        }
    }

    var canvasWashes: [Color] {
        [.clear, .clear, .clear]
    }
}
