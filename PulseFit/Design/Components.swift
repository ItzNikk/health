import SwiftUI

// MARK: - Layout Helpers

/// Horizontal layout that turns vertical at accessibility text sizes, keeping child view identity via `AnyLayout`.
struct AdaptiveStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var alignment: HorizontalAlignment = .leading
    var verticalAlignment: VerticalAlignment = .center
    var spacing: CGFloat? = 12
    @ViewBuilder var content: Content

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: alignment, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: verticalAlignment, spacing: spacing))
        layout { content }
    }
}

/// Balances line lengths for short headings, bubbles, and empty-state descriptions.
/// Cached by proposed width; never apply to actively streaming text.
struct BalancedText: Layout {
    struct Cache {
        var proposedWidth: CGFloat?
        var balancedWidth: CGFloat?
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let width = balancedWidth(for: text, proposal: proposal, cache: &cache)
        return text.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }

    private func balancedWidth(for text: LayoutSubview, proposal: ProposedViewSize, cache: inout Cache) -> CGFloat? {
        guard let maxWidth = proposal.width, maxWidth.isFinite else { return proposal.width }
        if cache.proposedWidth == maxWidth { return cache.balancedWidth }
        let wrapped = text.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
        let singleLine = text.sizeThatFits(.unspecified)
        var width = wrapped.width
        if wrapped.height > singleLine.height * 1.5 {
            var low: CGFloat = 1
            var high = wrapped.width
            for _ in 0..<10 {
                let mid = (low + high) / 2
                if text.sizeThatFits(ProposedViewSize(width: mid, height: nil)).height <= wrapped.height {
                    high = mid
                } else {
                    low = mid
                }
            }
            width = high.rounded(.up)
        }
        cache = Cache(proposedWidth: maxWidth, balancedWidth: width)
        return width
    }
}

// MARK: - Ambient Time-of-Day Canvas

/// Soft vibrant radial backdrop behind scrolling card screens. Adapts to Dark Mode and turns static/plain
/// when Reduce Motion or Reduce Transparency is enabled.
struct CanvasBackdrop: View {
    var mood: TimeMood = .current()
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var drift = false

    var body: some View {
        ZStack {
            Color.appCanvas
            if !reduceTransparency {
                let washes = mood.canvasWashes
                let alpha = scheme == .dark ? 0.22 : 0.40
                Circle()
                    .fill(RadialGradient(colors: [washes[0].opacity(alpha), .clear], center: .center, startRadius: 10, endRadius: 280))
                    .frame(width: 520, height: 520)
                    .offset(x: drift ? -110 : -160, y: drift ? -240 : -300)
                Circle()
                    .fill(RadialGradient(colors: [washes[1].opacity(alpha * 0.85), .clear], center: .center, startRadius: 10, endRadius: 260))
                    .frame(width: 480, height: 480)
                    .offset(x: drift ? 150 : 120, y: drift ? -100 : -40)
                Circle()
                    .fill(RadialGradient(colors: [washes[2].opacity(alpha * 0.7), .clear], center: .center, startRadius: 10, endRadius: 280))
                    .frame(width: 500, height: 500)
                    .offset(x: drift ? -40 : 60, y: drift ? 280 : 220)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion && !reduceTransparency else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }
}

// MARK: - Colorful Opaque Cards

struct ColorfulCardModifier: ViewModifier {
    var palette: CardPalette = .neutral
    var cornerRadius: CGFloat = 24
    var padding: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let still = reduceMotion
        return content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.gradient, in: shape)
            .overlay(shape.strokeBorder(palette.strokeColor, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.06), radius: 12, x: 0, y: 5)
            .scrollTransition(.animated(.smooth(duration: 0.28))) { view, phase in
                view
                    .opacity(phase.isIdentity || still ? 1 : 0.72)
                    .scaleEffect(phase.isIdentity || still ? 1 : 0.96)
                    .offset(y: phase.isIdentity || still ? 0 : 14)
            }
    }
}

struct StaggeredAppearModifier: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 18)
            .scaleEffect(shown || reduceMotion ? 1 : 0.97)
            .onAppear {
                if reduceMotion {
                    shown = true
                } else {
                    withAnimation(.spring(duration: 0.5, bounce: 0.22).delay(Double(min(index, 8)) * 0.05)) {
                        shown = true
                    }
                }
            }
    }
}

extension View {
    /// Opaque colorful content card. Keeps Liquid Glass strictly for navigation bars and floating controls.
    func colorfulCard(_ palette: CardPalette = .neutral, cornerRadius: CGFloat = 24, padding: CGFloat = 16) -> some View {
        modifier(ColorfulCardModifier(palette: palette, cornerRadius: cornerRadius, padding: padding))
    }

    /// Subtle spring entrance that disappears when Reduce Motion is enabled.
    func staggeredAppear(index: Int) -> some View {
        modifier(StaggeredAppearModifier(index: index))
    }

    /// Standard screen backdrop and high-contrast ink for dashboard scroll views.
    func pulseScreen(mood: TimeMood = .current()) -> some View {
        scrollContentBackground(.hidden)
            .background(CanvasBackdrop(mood: mood))
            .foregroundStyle(Color.ink)
    }

    /// Rounded fill behind input fields.
    func fieldBackground(cornerRadius: CGFloat = 16) -> some View {
        background(Color.fieldFill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    /// Standard system Liquid Glass Close button for sheets.
    func closeButton(isVisible: Bool = true) -> some View {
        modifier(CloseButtonModifier(isVisible: isVisible))
    }
}

private struct CloseButtonModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let isVisible: Bool

    func body(content: Content) -> some View {
        content.toolbar {
            if isVisible {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }
}

// MARK: - Controls & Tiles

/// Label for a round floating glass button, capped for Dynamic Type so chrome stays balanced.
struct GlassCircleLabel: View {
    let systemImage: String
    let size: CGFloat
    var font: Font = .symbol

    var body: some View {
        Image(systemName: systemImage)
            .font(font)
            .frame(width: size, height: size)
            .contentShape(.circle)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// Settings-style SF Symbol tile with continuous corners (radius ≈ 22.5% of side).
struct IconTile: View {
    enum Style { case filled, tinted }

    let systemImage: String
    let color: Color
    var size: CGFloat = 30
    var symbolScale: CGFloat = 0.52
    var style: Style = .filled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        let symbol = Image(systemName: systemImage)
            .font(.system(size: size * symbolScale, weight: .semibold))
            .frame(width: size, height: size)

        Group {
            switch style {
            case .filled:
                symbol
                    .foregroundStyle(.white)
                    .background(color.gradient, in: shape)
            case .tinted:
                symbol
                    .foregroundStyle(color)
                    .background(Color.iconTile.gradient, in: shape)
                    .overlay(shape.strokeBorder(Color.iconTileBorder, lineWidth: 0.5))
                    .environment(\.colorScheme, .dark)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Capsule count badge capped at `.accessibility1`.
struct CountBadge: View {
    let count: Int
    var color: Color = .info

    var body: some View {
        if count > 0 {
            Text(count, format: .number)
                .font(.badge)
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .frame(minWidth: 22, minHeight: 22)
                .background(color, in: .capsule)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
}

/// Status chip pairing a symbol + word + accessible color (never color alone).
struct StatusPill: View {
    let text: String
    let symbol: String
    var color: Color = .success

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol)
        }
        .font(.badge)
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.14), in: .capsule)
        .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 0.75))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

struct SectionHeading: View {
    let text: String
    var symbol: String?
    var color: Color = .ink

    init(_ text: String, symbol: String? = nil, color: Color = .ink) {
        self.text = text
        self.symbol = symbol
        self.color = color
    }

    var body: some View {
        HStack(spacing: 8) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.symbol)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.sectionTitle)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Animated Progress Ring

struct AnimatedRing: View {
    let progress: Double
    let color: Color
    var secondaryColor: Color?
    var lineWidth: CGFloat = 10
    var symbol: String?
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 86
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownProgress = 0.0
    @State private var celebrate = false

    private var ringSize: CGFloat { min(scaledSize, 112) }
    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        let endColor = secondaryColor ?? color
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: shownProgress)
                .stroke(
                    AngularGradient(
                        colors: [color, endColor, color],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                if let symbol, clamped >= 1 {
                    Image(systemName: "checkmark")
                        .font(.symbol)
                        .foregroundStyle(color)
                        .symbolEffect(.bounce, value: celebrate)
                        .accessibilityHidden(true)
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.metricCaption)
                        .foregroundStyle(color)
                        .accessibilityHidden(true)
                }
                Text(clamped, format: .percent.precision(.fractionLength(0)))
                    .font(.ringNumber)
                    .foregroundStyle(Color.ink)
                    .contentTransition(.numericText())
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .frame(width: ringSize, height: ringSize)
        .scaleEffect(celebrate && !reduceMotion ? 1.07 : 1)
        .onAppear {
            if reduceMotion {
                shownProgress = clamped
            } else {
                withAnimation(.spring(duration: 0.85, bounce: 0.25)) {
                    shownProgress = clamped
                }
            }
        }
        .onChange(of: clamped) { oldValue, newValue in
            if reduceMotion {
                shownProgress = newValue
            } else {
                withAnimation(.spring(duration: 0.55, bounce: 0.28)) {
                    shownProgress = newValue
                }
                if oldValue < 1 && newValue >= 1 {
                    withAnimation(.spring(duration: 0.22, bounce: 0.6)) { celebrate = true }
                    Task {
                        try? await Task.sleep(for: .milliseconds(320))
                        withAnimation(.spring(duration: 0.35, bounce: 0.3)) { celebrate = false }
                    }
                }
            }
        }
    }
}

// MARK: - Colorful Stat Card

struct StatCard: View {
    let title: String
    let value: String
    var detail: String = ""
    let symbol: String
    var palette: CardPalette = .neutral
    var badge: String?
    var badgeSymbol: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AdaptiveStack(alignment: .leading, spacing: 8) {
                if !dynamicTypeSize.isAccessibilitySize {
                    IconTile(systemImage: symbol, color: palette.tileColor, size: 28)
                }
                Text(title)
                    .font(.metricCaption)
                    .foregroundStyle(palette.accent)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            Text(value)
                .font(.statNumber)
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText())
            if !detail.isEmpty {
                Text(detail)
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            }
            if let badge {
                StatusPill(text: badge, symbol: badgeSymbol ?? "sparkles", color: palette.accent)
            }
        }
        .colorfulCard(palette)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Celebration Sparkle Overlay

/// Non-blocking animated confetti/sparkle burst for hitting goals, logging full water, or finishing workouts.
struct CelebrationBurst: View {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var active = false
    @State private var phase = 0.0

    private let colors: [Color] = [
        Color(hex: 0xFF6B6B), Color(hex: 0xFFD93D), Color(hex: 0x6BCB77),
        Color(hex: 0x4D96FF), Color(hex: 0xC77DFF), Color(hex: 0xFF9F43)
    ]

    var body: some View {
        ZStack {
            if active && !reduceMotion {
                ForEach(0..<18, id: \.self) { index in
                    let angle = (Double(index) / 18.0) * 2 * .pi
                    let radius = 40 + Double((index * 23) % 80)
                    let dx = cos(angle) * radius * phase
                    let dy = sin(angle) * radius * phase - (phase * 28)
                    Image(systemName: index.isMultiple(of: 3) ? "sparkle" : index.isMultiple(of: 2) ? "star.fill" : "circle.fill")
                        .font(.caption)
                        .foregroundStyle(colors[index % colors.count])
                        .offset(x: dx, y: dy)
                        .scaleEffect(1.2 - phase * 0.8)
                        .opacity(1 - phase)
                        .rotationEffect(.degrees(phase * Double(index.isMultiple(of: 2) ? 160 : -160)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in
            guard !reduceMotion, trigger > 0 else { return }
            phase = 0
            active = true
            withAnimation(.easeOut(duration: 0.95)) {
                phase = 1
            }
            Task {
                try? await Task.sleep(for: .seconds(1))
                active = false
            }
        }
    }
}

// MARK: - Dynamic Cultural & Colorful Greeting Engine

struct GreetingLine: Equatable, Sendable {
    let tag: String
    let headline: String
    let subtitle: String
    let symbol: String
}

enum GreetingEngine {
    static func culturalTags(for mood: TimeMood) -> [String] {
        switch mood {
        case .dawn:
            ["Early spark", "Namaste · Fresh start", "Bonjour · New dawn", "Ohayō · Rise gently"]
        case .morning:
            ["Good morning", "Hola · Bright day", "Namaste · Let's move", "Bonjour · Strong start"]
        case .midday:
            ["Good afternoon", "Konnichiwa · Keep flowing", "Ciao · Midday boost", "Salaam · Stay steady"]
        case .golden:
            ["Golden hour", "Hola · Strong finish", "Namaste · Evening energy", "Boa tarde · You got this"]
        case .evening:
            ["Good evening", "Bonsoir · Wind down", "Shubh sandhya · Unwind", "Buonasera · Reflect"]
        case .night:
            ["Rest mode", "Oyasumi · Recover well", "Buenas noches · Recharge", "Quiet hours"]
        }
    }

    static func headlines(for mood: TimeMood, name: String) -> [String] {
        let who = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Friend" : name.trimmingCharacters(in: .whitespaces)
        switch mood {
        case .dawn:
            return ["Rise & shine, \(who)", "Fresh day, \(who)", "Soft start, \(who)"]
        case .morning:
            return ["Hello, \(who)", "Make it bright, \(who)", "Ready to move, \(who)?"]
        case .midday:
            return ["Keep glowing, \(who)", "Afternoon check, \(who)", "Strong momentum, \(who)"]
        case .golden:
            return ["Golden vibes, \(who)", "Almost there, \(who)", "Finish bright, \(who)"]
        case .evening:
            return ["Warm evening, \(who)", "You showed up, \(who)", "Ease into rest, \(who)"]
        case .night:
            return ["Sleep tight, \(who)", "Rest & rebuild, \(who)", "Good night, \(who)"]
        }
    }

    static func build(
        name: String,
        date: Date = .now,
        streak: Int = 0,
        steps: Double = 0,
        stepGoal: Double = 8000,
        waterMl: Double = 0,
        waterGoalMl: Double = 2500,
        sleepHours: Double = 0,
        cycleOffset: Int = 0,
        calendar: Calendar = .current
    ) -> GreetingLine {
        let mood = TimeMood.current(for: date, calendar: calendar)
        let dayIndex = calendar.ordinality(of: .day, in: .year, for: date) ?? 0
        let tags = culturalTags(for: mood)
        let heads = headlines(for: mood, name: name)
        let tag = tags[abs(dayIndex + cycleOffset) % tags.count]
        let headline = heads[abs(dayIndex + cycleOffset) % heads.count]

        let subtitle: String
        if stepGoal > 0 && steps >= stepGoal {
            subtitle = "You crushed your step goal today. Celebrate the momentum."
        } else if waterGoalMl > 0 && waterMl >= waterGoalMl {
            subtitle = "Hydration goal hit! Your body loves the consistency."
        } else if streak >= 7 {
            subtitle = "\(streak)-day workout streak going strong. Unstoppable rhythm."
        } else if streak >= 3 {
            subtitle = "\(streak)-day streak alive. Small steps compound fast."
        } else if sleepHours > 0 && sleepHours < 6 {
            subtitle = "Short night (\(sleepHours.clean) h). Be kind and go lighter today."
        } else if sleepHours >= 7.5 {
            subtitle = "Well rested (\(sleepHours.clean) h). Great energy for your goals."
        } else if mood == .night {
            subtitle = "Recovery builds strength. Wind down and recharge tonight."
        } else if mood == .dawn || mood == .morning {
            subtitle = "A quick glass of water and a few steps set a great tone."
        } else {
            subtitle = "Every rep, sip, and walk counts. Tap to shuffle greetings."
        }

        return GreetingLine(tag: tag, headline: headline, subtitle: subtitle, symbol: mood.symbol)
    }
}

/// Animated, vibrant time-of-day greeting hero card with rotating cheerful & cultural greetings.
struct GreetingHeroCard: View {
    let name: String
    var streak: Int = 0
    var steps: Double = 0
    var stepGoal: Double = 8000
    var waterMl: Double = 0
    var waterGoalMl: Double = 2500
    var sleepHours: Double = 0
    var healthSynced: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var cycle = 0
    @State private var pulse = false
    @State private var glowShift = false

    private var mood: TimeMood { TimeMood.current() }
    private var greeting: GreetingLine {
        GreetingEngine.build(
            name: name,
            streak: streak,
            steps: steps,
            stepGoal: stepGoal,
            waterMl: waterMl,
            waterGoalMl: waterGoalMl,
            sleepHours: sleepHours,
            cycleOffset: cycle
        )
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        Button {
            withAnimation(.spring(duration: 0.45, bounce: 0.35)) {
                cycle += 1
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                LinearGradient(
                    colors: mood.heroColors,
                    startPoint: glowShift ? .topLeading : .bottomLeading,
                    endPoint: glowShift ? .bottomTrailing : .topTrailing
                )

                if !reduceMotion {
                    Circle()
                        .fill(Color.white.opacity(0.18))
                        .frame(width: 190, height: 190)
                        .offset(x: glowShift ? 55 : 25, y: glowShift ? -65 : -45)
                    Circle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 140, height: 140)
                        .offset(x: glowShift ? -210 : -180, y: glowShift ? 110 : 85)
                }

                VStack(alignment: .leading, spacing: 12) {
                    AdaptiveStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: greeting.symbol)
                                .font(.metricCaption)
                                .symbolEffect(.pulse, isActive: pulse && !reduceMotion)
                                .accessibilityHidden(true)
                            Text(greeting.tag)
                                .font(.greetingTag)
                                .contentTransition(.interpolate)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.22), in: .capsule)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)

                        Spacer(minLength: 4)

                        if healthSynced {
                            HStack(spacing: 4) {
                                Image(systemName: "heart.fill")
                                    .font(.caption2)
                                    .accessibilityHidden(true)
                                Text("Health Live")
                                    .font(.greetingTag)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.2), in: .capsule)
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        }
                    }

                    AdaptiveStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(greeting.headline)
                                .font(.greetingTitle)
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.leading)
                                .contentTransition(.interpolate)
                            BalancedText {
                                Text(greeting.subtitle)
                                    .font(.cardDetail)
                                    .foregroundStyle(Color.white.opacity(0.92))
                                    .multilineTextAlignment(.leading)
                            }
                        }

                        if !dynamicTypeSize.isAccessibilitySize {
                            Spacer(minLength: 0)
                            Image(systemName: greeting.symbol)
                                .font(.symbolHero)
                                .foregroundStyle(.white.opacity(0.95))
                                .symbolRenderingMode(.hierarchical)
                                .symbolEffect(.bounce, value: cycle)
                                .offset(y: pulse && !reduceMotion ? -4 : 4)
                                .accessibilityHidden(true)
                        }
                    }

                    HStack(spacing: 10) {
                        if streak > 0 {
                            heroPill(symbol: "flame.fill", text: "\(streak)d streak")
                        }
                        if sleepHours > 0 {
                            heroPill(symbol: "bed.double.fill", text: "\(sleepHours.clean) h sleep")
                        }
                        heroPill(symbol: "sparkles", text: Date.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    }
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
            .shadow(color: mood.heroColors.first?.opacity(0.32) ?? Color.black.opacity(0.18), radius: 16, x: 0, y: 8)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: cycle)
        .accessibilityLabel("\(greeting.tag). \(greeting.headline). \(greeting.subtitle)")
        .accessibilityHint("Double tap to switch greeting style.")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
            withAnimation(.easeInOut(duration: 7.5).repeatForever(autoreverses: true)) {
                glowShift = true
            }
        }
    }

    private func heroPill(symbol: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.caption2)
                .accessibilityHidden(true)
            Text(text)
                .font(.badge)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.18), in: .capsule)
    }
}

// MARK: - Form Helpers

/// Labeled decimal input shared across logging forms. Accepts comma or dot decimals.
struct NumberRow: View {
    let title: String
    @Binding var text: String
    var unit: String = ""

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.rowDetail)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
        }
    }
}

extension String {
    var number: Double? {
        guard let value = Double(trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
              value.isFinite, value >= 0 else { return nil }
        return value
    }
}

extension Double {
    var clean: String { formatted(.number.precision(.fractionLength(0...1))) }
    var plain: String { String(format: "%g", (self * 10).rounded() / 10) }
}
