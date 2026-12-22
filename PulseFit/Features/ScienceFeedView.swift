import SwiftUI
import SwiftData

// MARK: - Evidence-Based Science Models

struct ScienceTip: Identifiable, Sendable {
    let id = UUID()
    let category: String
    let title: String
    let summary: String
    let takeaway: String
    let source: String
    let symbol: String
    let colors: [Color]
}

struct ResearchPaper: Identifiable, Sendable {
    let id: String
    let title: String
    let journal: String
    let pubDate: String
    let url: URL?
}

enum ScienceLibrary {
    static let tips: [ScienceTip] = [
        ScienceTip(
            category: "Protein",
            title: "Optimal Daily Protein for Muscle",
            summary: "Meta-analyses of resistance training show muscle protein synthesis plateaus around 1.6 g/kg/day, with up to 2.2 g/kg useful during a calorie deficit to protect lean mass.",
            takeaway: "Spread intake across 3–4 meals of ~25–40 g high-leucine protein.",
            source: "Morton et al., Br J Sports Med (2018)",
            symbol: "fish.fill",
            colors: [Color(hex: 0x34D399), Color(hex: 0x38BDF8)]
        ),
        ScienceTip(
            category: "Hypertrophy",
            title: "Weekly Volume Sweet Spot",
            summary: "Most lifters maximize muscle growth around 10–20 hard working sets per muscle group per week, performed 0–3 reps short of failure (RIR 0–3).",
            takeaway: "Start near 10–12 sets/week per muscle and add 1–2 sets when recovery feels strong.",
            source: "Schoenfeld et al., J Sports Sci (2017)",
            symbol: "chart.bar.fill",
            colors: [Color(hex: 0x818CF8), Color(hex: 0xC084FC)]
        ),
        ScienceTip(
            category: "Recovery",
            title: "Rest Periods Between Sets",
            summary: "Longer rest intervals (2–3 minutes) for compound lifts allow higher mechanical tension and total volume compared to rushing 60-second rests.",
            takeaway: "Rest 2–3 min on squats, presses & rows; 60–90 s on isolation moves.",
            source: "Schoenfeld et al., J Strength Cond Res (2016)",
            symbol: "timer",
            colors: [Color(hex: 0xFB923C), Color(hex: 0xFACC15)]
        ),
        ScienceTip(
            category: "Sleep",
            title: "Sleep & Muscle Retention",
            summary: "Restricting sleep below 6 hours significantly shifts weight loss toward lean muscle rather than fat and impairs next-day strength output.",
            takeaway: "Prioritize 7–9 hours nightly for optimal recovery and hormone balance.",
            source: "Nedeltcheva et al., Ann Intern Med (2010)",
            symbol: "bed.double.fill",
            colors: [Color(hex: 0xA78BFA), Color(hex: 0xEC4899)]
        ),
        ScienceTip(
            category: "Training",
            title: "Frequency Per Muscle",
            summary: "When weekly volume is equated, training each muscle group twice per week consistently produces equal or better hypertrophy than once-weekly bro splits.",
            takeaway: "Hit each major muscle ~2× per week for fresher, higher-quality sets.",
            source: "Schoenfeld et al., Sports Med (2016)",
            symbol: "arrow.triangle.2.circlepath",
            colors: [Color(hex: 0x38BDF8), Color(hex: 0x6366F1)]
        ),
        ScienceTip(
            category: "Nutrition",
            title: "Creatine Monohydrate",
            summary: "One of the most studied sports supplements: 3–5 g daily increases intramuscular phosphocreatine, supporting strength, power, and lean mass.",
            takeaway: "Take 3–5 g daily at any time — no loading phase required.",
            source: "Kreider et al., J Int Soc Sports Nutr (2017)",
            symbol: "bolt.fill",
            colors: [Color(hex: 0xF43F5E), Color(hex: 0xFB923C)]
        )
    ]

    static func fetchLatestResearch(query: String = "resistance training hypertrophy protein") async throws -> [ResearchPaper] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "hypertrophy"
        guard let searchURL = URL(string: "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?db=pubmed&term=\(encoded)&sort=pub_date&retmax=6&retmode=json") else {
            return []
        }
        let (sData, _) = try await URLSession.shared.data(from: searchURL)
        guard let sJSON = try JSONSerialization.jsonObject(with: sData) as? [String: Any],
              let esearch = sJSON["esearchresult"] as? [String: Any],
              let ids = esearch["idlist"] as? [String], !ids.isEmpty else {
            return []
        }

        let joined = ids.joined(separator: ",")
        guard let sumURL = URL(string: "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esummary.fcgi?db=pubmed&id=\(joined)&retmode=json") else {
            return []
        }
        let (sumData, _) = try await URLSession.shared.data(from: sumURL)
        guard let sumJSON = try JSONSerialization.jsonObject(with: sumData) as? [String: Any],
              let result = sumJSON["result"] as? [String: Any] else {
            return []
        }

        var papers: [ResearchPaper] = []
        for id in ids {
            guard let item = result[id] as? [String: Any],
                  let title = item["title"] as? String else { continue }
            let journal = item["fulljournalname"] as? String ?? (item["source"] as? String ?? "PubMed")
            let pubDate = item["pubdate"] as? String ?? ""
            papers.append(
                ResearchPaper(
                    id: id,
                    title: title.trimmingCharacters(in: CharacterSet(charactersIn: ". ")),
                    journal: journal,
                    pubDate: pubDate,
                    url: URL(string: "https://pubmed.ncbi.nlm.nih.gov/\(id)/")
                )
            )
        }
        return papers
    }
}

// MARK: - Protein Target & Science Research View

struct ScienceHubView: View {
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var weightKg: Double = 70
    @State private var goal: ProteinGoal = .build
    @State private var category = "All"
    @State private var papers: [ResearchPaper] = []
    @State private var loadingPapers = false
    @State private var paperError = ""

    enum ProteinGoal: String, CaseIterable, Identifiable {
        case maintain = "Maintain"
        case build = "Build"
        case cut = "Cut"
        var id: String { rawValue }
        var factorRange: ClosedRange<Double> {
            switch self {
            case .maintain: 1.4...1.8
            case .build: 1.6...2.2
            case .cut: 1.8...2.4
            }
        }
        var subtitle: String {
            switch self {
            case .maintain: "Preserve strength & health"
            case .build: "Maximize hypertrophy"
            case .cut: "Protect lean muscle in deficit"
            }
        }
    }

    private let categories = ["All", "Protein", "Hypertrophy", "Recovery", "Sleep", "Training", "Nutrition"]

    private var filteredTips: [ScienceTip] {
        category == "All" ? ScienceLibrary.tips : ScienceLibrary.tips.filter { $0.category == category }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                proteinCalculatorCard
                latestResearchSection
                tipsSection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen()
        .navigationTitle("Science & Protein")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let latest = weights.first?.kg, latest > 20 {
                weightKg = (latest * 2).rounded() / 2
            }
        }
        .task {
            if papers.isEmpty { await loadPapers() }
        }
    }

    private var proteinCalculatorCard: some View {
        let low = Int((weightKg * goal.factorRange.lowerBound).rounded())
        let high = Int((weightKg * goal.factorRange.upperBound).rounded())
        let perMeal = Int((Double(low + high) / 2.0 / 4.0).rounded())

        return VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily Protein Target")
                        .font(.sectionTitle)
                        .gradientForeground([Color(hex: 0x34D399), Color(hex: 0x38BDF8)])
                    Text(goal.subtitle)
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                Spacer()
                StatusPill(text: "Science", symbol: "checkmark.seal.fill", color: .success)
            }

            CircularGoalDial(
                value: $weightKg,
                range: 35...150,
                step: 1,
                title: "Body Weight",
                unit: "kg",
                colors: [Color(hex: 0x34D399), Color(hex: 0x38BDF8), Color(hex: 0x818CF8)],
                size: 170
            )

            Picker("Goal", selection: $goal) {
                ForEach(ProteinGoal.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("RECOMMENDED RANGE")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Color.inkSecondary)
                    Text("\(low)–\(high) g/day")
                        .font(.title2.weight(.bold).monospacedDigit())
                        .gradientForeground([Color(hex: 0x34D399), Color(hex: 0x818CF8)])
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("PER MEAL (×4)")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Color.inkSecondary)
                    Text("~\(perMeal) g")
                        .font(.headline.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.ink)
                }
            }
            .padding(14)
            .background(Color.appCanvas.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .colorfulCard(.mint, cornerRadius: 24, padding: 18)
    }

    private var latestResearchSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeading("Latest Research (PubMed)", symbol: "newspaper.fill", color: Color(hex: 0x38BDF8))
                Button {
                    Task { await loadPapers() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                }
                .disabled(loadingPapers)
            }

            if loadingPapers {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading recent studies…")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                .padding(.vertical, 8)
            } else if !paperError.isEmpty {
                Text(paperError)
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            } else if papers.isEmpty {
                Text("Pull to refresh for the latest peer-reviewed studies.")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                ForEach(papers) { paper in
                    if let url = paper.url {
                        Link(destination: url) {
                            paperRow(paper)
                        }
                        .buttonStyle(.plain)
                    } else {
                        paperRow(paper)
                    }
                }
            }
        }
        .colorfulCard(.ocean, cornerRadius: 22, padding: 16)
    }

    private func paperRow(_ paper: ResearchPaper) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(paper.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack {
                Text(paper.journal)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color(hex: 0x38BDF8))
                    .lineLimit(1)
                Spacer()
                Text(paper.pubDate)
                    .font(.caption2)
                    .foregroundStyle(Color.inkSecondary)
                Image(systemName: "arrow.up.right")
                    .font(.caption2)
                    .foregroundStyle(Color.inkSecondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.appCanvas.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var tipsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("Evidence-Based Tips", symbol: "flask.fill", color: Color(hex: 0xA78BFA))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories, id: \.self) { item in
                        Button {
                            withAnimation(.smooth(duration: 0.25)) { category = item }
                        } label: {
                            Text(item)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(category == item ? .white : Color.inkSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(category == item ? Color.brand : Color.elevatedSurface, in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ForEach(filteredTips) { tip in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LinearGradient(colors: tip.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 30, height: 30)
                            Image(systemName: tip.symbol)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                        }
                        Text(tip.category.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(tip.colors.first ?? .brand)
                        Spacer()
                    }
                    Text(tip.title)
                        .font(.headline)
                        .gradientForeground(tip.colors)
                    Text(tip.summary)
                        .font(.cardDetail)
                        .foregroundStyle(Color.ink)
                    Text("Takeaway: \(tip.takeaway)")
                        .font(.note.weight(.medium))
                        .foregroundStyle(Color.inkSecondary)
                    Text(tip.source)
                        .font(.caption2)
                        .foregroundStyle(Color.inkSecondary.opacity(0.75))
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 1))
            }
        }
    }

    private func loadPapers() async {
        loadingPapers = true
        paperError = ""
        do {
            papers = try await ScienceLibrary.fetchLatestResearch()
        } catch {
            paperError = "Couldn't load live PubMed feed right now."
        }
        loadingPapers = false
    }
}
