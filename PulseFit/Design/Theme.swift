import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case orange, forest, violet, ocean, rose
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .orange: .adaptive(light: 0xB84300, dark: 0xFF8A3D)
        case .forest: .adaptive(light: 0x11634F, dark: 0x5ED3AE)
        case .violet: .adaptive(light: 0x62448D, dark: 0xB99BF0)
        case .ocean: .adaptive(light: 0x1D5880, dark: 0x72BEF0)
        case .rose: .adaptive(light: 0x944258, dark: 0xFF8FAB)
        }
    }
}

enum Theme {
    /// Category paper colours; each title always gets the same one.
    static let sun = Color.adaptive(light: 0xFFE58B, dark: 0x3A3216)
    static let sky = Color.adaptive(light: 0xCEE9FF, dark: 0x16293A)
    static let lilac = Color.adaptive(light: 0xE7DCFF, dark: 0x2A2240)
    static let mint = Color.adaptive(light: 0xBFF1D9, dark: 0x14332A)
    static let peach = Color.adaptive(light: 0xFFDACA, dark: 0x3B231C)
    static let blush = Color.adaptive(light: 0xFFD9EB, dark: 0x3A1F2E)
    static func paper(_ title: String) -> Color {
        let all = [sun, sky, lilac, mint, peach, blush]
        return all[title.unicodeScalars.reduce(0) { $0 + Int($1.value) } % all.count]
    }
    static let canvas = Color.adaptive(light: 0xFFF5CC, dark: 0x0E0F11)
    static let card = Color.adaptive(light: 0xFFFBE9, dark: 0x1A1C20)
    static let ink = Color.adaptive(light: 0x153D34, dark: 0xF4F1EA)
    static let secondary = Color.adaptive(light: 0x41584E, dark: 0xA9ADB5)
    static let green = Color.adaptive(light: 0x09634E, dark: 0x5ED3AE)
    static let blue = Color.adaptive(light: 0x1D5880, dark: 0x72BEF0)
    static let violet = Color.adaptive(light: 0x62448D, dark: 0xB99BF0)
    static let warm = Color.adaptive(light: 0x983D30, dark: 0xFF9F5A)
    static let title = Font.system(.title2, design: .serif, weight: .bold)
    static let number = Font.system(.title, design: .rounded, weight: .bold).monospacedDigit()
}

/// One static canvas with soft edge washes. Disabled for Reduce Transparency.
struct CanvasBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Theme.canvas
            if !reduce {
                wash(0xFFB52E, .topLeading, scheme == .dark ? 0.2 : 0.56)
                wash(0xFF91B2, .topTrailing, scheme == .dark ? 0.07 : 0.22)
                wash(0x9FE1BF, .bottomLeading, scheme == .dark ? 0.06 : 0.28)
                wash(0xACABFF, .bottomTrailing, scheme == .dark ? 0.08 : 0.26)
            }
        }
        .ignoresSafeArea()
    }

    private func wash(_ hex: UInt32, _ center: UnitPoint, _ opacity: Double) -> some View {
        RadialGradient(colors: [Color(hex: hex).opacity(opacity), .clear], center: center, startRadius: 0, endRadius: 280)
    }
}

struct CardStyle: ViewModifier {
    var tint: Color = Theme.card
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        let still = still
        return content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint, in: .rect(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.ink.opacity(0.06)))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
            .scrollTransition(.animated(.easeOut(duration: 0.22))) { view, phase in
                view.opacity(phase.isIdentity || still ? 1 : 0.55)
                    .offset(y: phase.isIdentity || still ? 0 : 12)
            }
    }
}

extension View {
    func card(_ tint: Color = Theme.card) -> some View { modifier(CardStyle(tint: tint)) }
    func screenStyle() -> some View {
        scrollContentBackground(.hidden)
            .background(CanvasBackground())
            .foregroundStyle(Theme.ink)
    }
}

struct SectionHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(Theme.title).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var detail: String = ""
    let symbol: String
    var color: Color = Theme.green

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(color)
            Text(value).font(Theme.number).minimumScaleFactor(0.6).lineLimit(1).contentTransition(.numericText())
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(Theme.secondary) }
        }
        .card(Theme.paper(title))
        .accessibilityElement(children: .combine)
    }
}

struct ProgressRing: View {
    let progress: Double
    let color: Color
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: 10)
            Circle().trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(progress, format: .percent.precision(.fractionLength(0))).font(.headline.monospacedDigit())
        }
        .frame(width: 84, height: 84)
        .animation(.smooth, value: progress)
    }
}

/// Labelled numeric input used by every form. Accepts comma or dot decimals.
struct NumberRow: View {
    let title: String
    @Binding var text: String
    var unit: String = ""
    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField("0", text: $text).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                if !unit.isEmpty { Text(unit).foregroundStyle(.secondary) }
            }
        }
    }
}

extension String {
    var number: Double? {
        guard let value = Double(trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")), value.isFinite, value >= 0 else { return nil }
        return value
    }
}

extension Double {
    var clean: String { formatted(.number.precision(.fractionLength(0...1))) }
    var plain: String { String(format: "%g", (self * 10).rounded() / 10) }
}
