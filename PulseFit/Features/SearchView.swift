import SwiftUI
import SwiftData

struct GlobalSearchView: View {
    @Environment(Router.self) private var router
    @Query private var profiles: [Profile]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query(sort: \FoodEntry.date, order: .reverse) private var food: [FoodEntry]
    @Query(sort: \MeasurementEntry.date, order: .reverse) private var measurements: [MeasurementEntry]
    @Query(sort: \Goal.created, order: .reverse) private var goals: [Goal]
    @Query(sort: \ChatThread.created, order: .reverse) private var threads: [ChatThread]

    @State private var query = ""
    @State private var filter: SearchFilter = .all

    private enum SearchFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case workouts = "Workouts"
        case meals = "Meals"
        case body = "Body"
        case goals = "Goals"
        case coach = "Chats"
        var id: String { rawValue }
    }

    private struct SearchResult: Identifiable {
        let id: String
        let date: Date
        let title: String
        let subtitle: String
        let symbol: String
        let color: Color
        let category: SearchFilter
        let targetTab: AppTab
    }

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }

    private var allResults: [SearchResult] {
        var list: [SearchResult] = []
        list += workouts.map {
            let ex = $0.exercises.map(\.name).joined(separator: ", ")
            return SearchResult(
                id: "w-\($0.id)",
                date: $0.date,
                title: $0.name.isEmpty ? $0.kind : $0.name,
                subtitle: "\($0.kind) · \($0.minutes.clean) min" + (ex.isEmpty ? "" : " · \(ex)"),
                symbol: "dumbbell.fill",
                color: CardPalette.sunset.tileColor,
                category: .workouts,
                targetTab: .workouts
            )
        }
        list += weights.map {
            SearchResult(
                id: "wt-\($0.id)",
                date: $0.date,
                title: "Weight \(units.weightText($0.kg))",
                subtitle: $0.note.isEmpty ? "Weigh-in" : $0.note,
                symbol: "scalemass.fill",
                color: CardPalette.indigo.tileColor,
                category: .body,
                targetTab: .insights
            )
        }
        list += measurements.map {
            SearchResult(
                id: "m-\($0.id)",
                date: $0.date,
                title: "\($0.type) \(units.show($0.value, type: $0.type).clean) \(units.unit(for: $0.type))",
                subtitle: $0.note.isEmpty ? "Measurement" : $0.note,
                symbol: "ruler.fill",
                color: CardPalette.berry.tileColor,
                category: .body,
                targetTab: .insights
            )
        }
        list += food.map {
            SearchResult(
                id: "f-\($0.id)",
                date: $0.date,
                title: $0.name,
                subtitle: "\($0.meal) · \($0.kcal.clean) kcal · P \($0.protein.clean)g",
                symbol: "fork.knife",
                color: CardPalette.coral.tileColor,
                category: .meals,
                targetTab: .home
            )
        }
        list += goals.map {
            SearchResult(
                id: "g-\($0.id)",
                date: $0.achieved ?? $0.created,
                title: $0.title,
                subtitle: $0.achieved == nil ? "Active goal" : "Achieved",
                symbol: $0.achieved == nil ? "target" : "rosette",
                color: $0.achieved == nil ? CardPalette.mint.tileColor : CardPalette.solar.tileColor,
                category: .goals,
                targetTab: .home
            )
        }
        list += threads.map {
            SearchResult(
                id: "c-\($0.id)",
                date: $0.created,
                title: $0.title,
                subtitle: "AI Coach conversation",
                symbol: "sparkles",
                color: CardPalette.lavender.tileColor,
                category: .coach,
                targetTab: .coach
            )
        }
        return list.sorted { $0.date > $1.date }
    }

    private var filtered: [SearchResult] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return allResults.filter { item in
            let matchesFilter = filter == .all || item.category == filter
            guard matchesFilter else { return false }
            if q.isEmpty { return true }
            return item.title.localizedStandardContains(q) || item.subtitle.localizedStandardContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(SearchFilter.allCases) { item in
                                Button {
                                    withAnimation(.smooth(duration: 0.2)) { filter = item }
                                } label: {
                                    Text(item.rawValue)
                                        .font(.metricCaption)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .foregroundStyle(filter == item ? Color.white : Color.ink)
                                        .background(
                                            filter == item ? Color.accentColor : Color.surface,
                                            in: .capsule
                                        )
                                        .overlay(
                                            Capsule().strokeBorder(filter == item ? Color.clear : Color.cardBorder, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)

                    if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && filter == .all {
                        quickJumpCard
                    }

                    if filtered.isEmpty {
                        ContentUnavailableView.search(text: query)
                            .padding(.top, 24)
                    } else {
                        VStack(spacing: 2) {
                            ForEach(Array(filtered.prefix(60).enumerated()), id: \.element.id) { index, item in
                                Button {
                                    router.tab = item.targetTab
                                } label: {
                                    HStack(spacing: 12) {
                                        IconTile(systemImage: item.symbol, color: item.color, size: 32)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.rowTitle)
                                                .foregroundStyle(Color.ink)
                                                .lineLimit(1)
                                            Text(item.subtitle)
                                                .font(.note)
                                                .foregroundStyle(Color.inkSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 6)
                                        Text(item.date, format: .dateTime.month(.abbreviated).day())
                                            .font(.note)
                                            .foregroundStyle(Color.inkSecondary)
                                    }
                                    .frame(minHeight: 50)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                if index < min(filtered.count, 60) - 1 { Divider() }
                            }
                        }
                        .colorfulCard(.neutral)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .pulseScreen()
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Search workouts, meals, weight, goals…")
        }
    }

    private var quickJumpCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Quick Jump", symbol: "arrow.up.right.circle.fill", color: CardPalette.ocean.tileColor)
            HStack(spacing: 10) {
                jumpChip("Apple Health", "heart.fill", CardPalette.health.tileColor) { HealthHubView() }
                jumpChip("Nutrition", "fork.knife", CardPalette.coral.tileColor) { NutritionView() }
            }
            HStack(spacing: 10) {
                jumpChip("Goals", "trophy.fill", CardPalette.solar.tileColor) { GoalsView() }
                jumpChip("Weight", "scalemass.fill", CardPalette.indigo.tileColor) { WeightView() }
            }
        }
        .colorfulCard(.neutral)
    }

    private func jumpChip<Destination: View>(_ title: String, _ symbol: String, _ color: Color, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 8) {
                IconTile(systemImage: symbol, color: color, size: 26)
                Text(title)
                    .font(.rowTitle)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
