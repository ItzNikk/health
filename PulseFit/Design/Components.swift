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
    var body: some View { Color.appCanvas.ignoresSafeArea() }
}

// MARK: - Colorful Opaque Cards

struct ColorfulCardModifier: ViewModifier {
    var palette: CardPalette = .neutral
    var cornerRadius: CGFloat = 14
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: .rect(cornerRadius: min(cornerRadius, 16)))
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
    func colorfulCard(_ palette: CardPalette = .neutral, cornerRadius: CGFloat = 14, padding: CGFloat = 14) -> some View {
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

        symbol
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: shape)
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

// MARK: - Gradient Text Helper

extension View {
    /// Applies a crisp multi-color linear gradient fill to text or symbols.
    func gradientForeground(_ colors: [Color]) -> some View {
        foregroundStyle(
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}

// MARK: - Multi-Layer Animated Gradient Ring

struct AnimatedRing: View {
    let progress: Double
    let color: Color
    var secondaryColor: Color?
    var tertiaryColor: Color?
    var lineWidth: CGFloat = 10
    var symbol: String?
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 86
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownProgress = 0.0
    @State private var celebrate = false
    @State private var shimmer = false

    private var ringSize: CGFloat { min(scaledSize, 112) }
    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        let midColor = secondaryColor ?? color.opacity(0.85)
        let endColor = tertiaryColor ?? midColor
        let stops: [Color] = [color, midColor, endColor, midColor, color]
        let ringGradient = AngularGradient(
            colors: stops,
            center: .center,
            startAngle: .degrees(-90),
            endAngle: .degrees(270)
        )

        ZStack {
            // Layer 1: Subtle outer ambient track
            Circle()
                .stroke(color.opacity(0.10), lineWidth: lineWidth + 4)

            // Layer 2: Crisp base track
            Circle()
                .stroke(color.opacity(0.20), lineWidth: lineWidth)

            // Layer 3: Soft blurred glow behind active arc
            Circle()
                .trim(from: 0, to: shownProgress)
                .stroke(ringGradient, style: StrokeStyle(lineWidth: lineWidth + 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .blur(radius: 5)
                .opacity(shownProgress > 0.02 ? (shimmer ? 0.55 : 0.35) : 0)

            // Layer 4: Primary multi-color gradient arc
            Circle()
                .trim(from: 0, to: shownProgress)
                .stroke(ringGradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))

            // Layer 5: Specular thin inner highlight for depth
            Circle()
                .trim(from: 0, to: shownProgress)
                .stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.42), .clear, .white.opacity(0.22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: max(1.5, lineWidth * 0.22), lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 2) {
                if symbol != nil, clamped >= 1 {
                    Image(systemName: "checkmark")
                        .font(.symbol)
                        .gradientForeground([color, endColor])
                        .symbolEffect(.bounce, value: celebrate)
                        .accessibilityHidden(true)
                } else if let symbol {
                    Image(systemName: symbol)
                        .font(.metricCaption)
                        .gradientForeground([color, endColor])
                        .accessibilityHidden(true)
                }
                Text(clamped, format: .percent.precision(.fractionLength(0)))
                    .font(.ringNumber)
                    .gradientForeground(clamped > 0 ? [Color.ink, midColor] : [Color.ink, Color.inkSecondary])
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
                withAnimation(.spring(duration: 0.9, bounce: 0.25)) {
                    shownProgress = clamped
                }
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                    shimmer = true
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

// MARK: - Interactive Circular Dial Slider

struct CircularGoalDial: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let title: String
    let unit: String
    var colors: [Color] = [Color(hex: 0x34D399), Color(hex: 0x38BDF8), Color(hex: 0x818CF8)]
    var size: CGFloat = 176

    private var fraction: Double {
        let span = max(range.upperBound - range.lowerBound, 1)
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    var body: some View {
        let radius = size * 0.42
        let angle = fraction * 2 * .pi - (.pi / 2)
        let knobX = cos(angle) * radius
        let knobY = sin(angle) * radius

        ZStack {
            Circle()
                .stroke(Color.cardBorder.opacity(0.45), lineWidth: 14)

            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    AngularGradient(
                        colors: colors + [colors.first ?? .brand],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.smooth(duration: 0.15), value: fraction)

            Circle()
                .fill(.white)
                .frame(width: 22, height: 22)
                .shadow(color: (colors.first ?? .brand).opacity(0.55), radius: 6, y: 2)
                .overlay(Circle().stroke(colors.first ?? .brand, lineWidth: 3))
                .offset(x: knobX, y: knobY)

            VStack(spacing: 2) {
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(Color.inkSecondary)
                Text("\(Int(value.rounded()))")
                    .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                    .gradientForeground(colors)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.inkSecondary)
            }
        }
        .frame(width: size, height: size)
        .contentShape(.circle)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    let center = CGPoint(x: size / 2, y: size / 2)
                    let dx = gesture.location.x - center.x
                    let dy = gesture.location.y - center.y
                    var theta = atan2(dy, dx) + (.pi / 2)
                    if theta < 0 { theta += 2 * .pi }
                    let pct = min(max(theta / (2 * .pi), 0), 1)
                    let raw = range.lowerBound + pct * (range.upperBound - range.lowerBound)
                    let snapped = (raw / step).rounded() * step
                    value = min(max(snapped, range.lowerBound), range.upperBound)
                }
        )
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(Int(value.rounded())) \(unit)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(value + step, range.upperBound)
            case .decrement: value = max(value - step, range.lowerBound)
            @unknown default: break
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
            Text(title)
                .font(.metricCaption)
                .foregroundStyle(Color.inkSecondary)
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

/// Non-blocking animated confetti/sparkle burst for hitting goals or finishing workouts.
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

// MARK: - Minimal Aesthetic Greeting Engine

struct GreetingLine: Equatable, Sendable {
    let tag: String
    let headline: String
    let subtitle: String
    let symbol: String
    let quote: DailyQuote
}

enum GreetingEngine {
    static func label(for mood: TimeMood) -> String {
        switch mood {
        case .dawn: "Early Morning"
        case .morning: "Good Morning"
        case .midday: "Good Afternoon"
        case .golden: "Evening"
        case .evening: "Good Evening"
        case .night: "Good Night"
        }
    }

    static func build(
        name: String,
        date: Date = .now,
        streak: Int = 0,
        steps: Double = 0,
        stepGoal: Double = 8000,
        sleepHours: Double = 0,
        cycleOffset: Int = 0,
        calendar: Calendar = .current
    ) -> GreetingLine {
        let mood = TimeMood.current(for: date, calendar: calendar)
        let who = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let headline = who.isEmpty ? label(for: mood) : "\(label(for: mood)), \(who)"
        let quote = DailyQuotes.today(for: date, offset: cycleOffset, calendar: calendar)
        let tag = date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())

        let subtitle: String
        if stepGoal > 0 && steps >= stepGoal {
            subtitle = "Daily step goal reached."
        } else if streak >= 2 {
            subtitle = "\(streak)-day streak · Stay steady."
        } else if sleepHours > 0 {
            subtitle = "\(sleepHours.clean) h sleep logged today."
        } else {
            subtitle = "Show up with quiet consistency."
        }

        return GreetingLine(tag: tag, headline: headline, subtitle: subtitle, symbol: mood.symbol, quote: quote)
    }
}

/// Calm, minimal, aesthetic greeting card with a daily serious life quote (including Bhagavad Gita).
struct GreetingHeroCard: View {
    let name: String
    var streak: Int = 0
    var steps: Double = 0
    var stepGoal: Double = 8000
    var sleepHours: Double = 0
    var healthSynced: Bool = false

    @State private var cycle = 0

    private var greeting: GreetingLine {
        GreetingEngine.build(
            name: name,
            streak: streak,
            steps: steps,
            stepGoal: stepGoal,
            sleepHours: sleepHours,
            cycleOffset: cycle
        )
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Button {
            withAnimation(.easeInOut(duration: 0.35)) {
                cycle += 1
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 8) {
                    Text(greeting.tag.uppercased())
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(Color.inkSecondary)

                    Spacer(minLength: 4)

                    if healthSynced {
                        Circle()
                            .fill(Color.success)
                            .frame(width: 7, height: 7)
                            .accessibilityLabel("Health synced")
                    }

                    if streak > 0 {
                        Label("\(streak)d", systemImage: "flame.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.warning)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.warning.opacity(0.14), in: .capsule)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting.headline)
                        .font(.system(size: 26, weight: .semibold, design: .serif))
                        .foregroundStyle(Color.ink)
                        .multilineTextAlignment(.leading)

                    Text(greeting.subtitle)
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                }

                Rectangle()
                    .fill(Color.cardBorder.opacity(0.85))
                    .frame(height: 0.75)

                VStack(alignment: .leading, spacing: 6) {
                    Text("“\(greeting.quote.text)”")
                        .font(.system(size: 15, weight: .regular, design: .serif))
                        .italic()
                        .foregroundStyle(Color.ink.opacity(0.92))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)

                    HStack(spacing: 6) {
                        Text("— \(greeting.quote.author)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.inkSecondary)
                        if greeting.quote.isGita {
                            Text("Gita")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.6)
                                .foregroundStyle(Color.warning)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.warning.opacity(0.14), in: .capsule)
                        }
                        Spacer()
                        Image(systemName: "arrow.trianglehead.2.clockwise")
                            .font(.caption2)
                            .foregroundStyle(Color.inkSecondary.opacity(0.65))
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [Color.surface, Color.elevatedSurface.opacity(0.92)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: shape
            )
            .overlay(shape.strokeBorder(Color.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: cycle)
        .accessibilityLabel("\(greeting.headline). \(greeting.quote.text), \(greeting.quote.author)")
        .accessibilityHint("Double tap for another quote.")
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
