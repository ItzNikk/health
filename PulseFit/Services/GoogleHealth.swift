import SwiftUI
import SwiftData
import AuthenticationServices
import CryptoKit

/// Reads steps, calories (active & total/resting), weight and sleep from the Google Health API (OAuth with PKCE, no client secret).
@MainActor
enum GoogleHealth {
    struct Failure: LocalizedError { let errorDescription: String? }

    /// Prefers a user-entered override; otherwise uses GOOGLE_CLIENT_ID baked into Info.plist at build time.
    static var bundledClientID: String {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "GOOGLE_CLIENT_ID") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.hasPrefix("$(") ? "" : raw
    }

    static var clientID: String {
        let override = (UserDefaults.standard.string(forKey: "googleClientID") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return override.isEmpty ? bundledClientID : override
    }

    static var isConfigured: Bool {
        clientID.hasSuffix(".apps.googleusercontent.com")
    }

    static var connected: Bool { token != nil }

    static var lastSyncDate: Date? {
        get { UserDefaults.standard.object(forKey: "googleHealthLastSync") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "googleHealthLastSync") }
    }

    /// Automatically syncs if connected and enough time has passed since the last sync.
    static func autoSyncIfNeeded(context: ModelContext, minInterval: TimeInterval = 60) async {
        guard connected, !clientID.isEmpty else { return }
        if let last = lastSyncDate, Date.now.timeIntervalSince(last) < minInterval { return }
        try? await sync(context: context)
    }

    static func connect(_ web: WebAuthenticationSession) async throws {
        let id = clientID
        guard id.hasSuffix(".apps.googleusercontent.com") else {
            throw Failure(errorDescription: "Enter a valid iOS Google OAuth Client ID ending in .apps.googleusercontent.com.")
        }
        let scheme = id.split(separator: ".").reversed().joined(separator: ".")
        let redirect = scheme + ":/oauth2redirect"
        let verifier = UUID().uuidString + UUID().uuidString
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let scopes = [
            "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly",
            "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.writeonly",
            "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly",
            "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.writeonly",
            "https://www.googleapis.com/auth/googlehealth.sleep.readonly"
        ].joined(separator: " ")
        var url = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        url.queryItems = [
            "client_id": id,
            "redirect_uri": redirect,
            "response_type": "code",
            "scope": scopes,
            "access_type": "offline",
            "prompt": "consent",
            "code_challenge": challenge,
            "code_challenge_method": "S256"
        ].map { URLQueryItem(name: $0.key, value: $0.value) }
        let back = try await web.authenticate(using: url.url!, callbackURLScheme: scheme)
        guard let code = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value
        else { throw Failure(errorDescription: "Google did not grant access.") }
        let json = try await exchange([
            "client_id": id,
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": redirect,
            "grant_type": "authorization_code"
        ])
        guard let refresh = json["refresh_token"] as? String else {
            throw Failure(errorDescription: "No refresh token returned. Try signing in again and granting all requested permissions.")
        }
        token = refresh
    }

    static func disconnect() { token = nil }

    /// Last 30 days.
    static func sync(context: ModelContext) async throws {
        guard let refresh = token, !clientID.isEmpty else { return }
        let auth = try await exchange(["client_id": clientID, "refresh_token": refresh, "grant_type": "refresh_token"])
        guard let access = auth["access_token"] as? String else { throw Failure(errorDescription: "Sign in again.") }
        let calendar = Calendar.current
        let since = calendar.startOfDay(for: Date.now.addingTimeInterval(-30 * 86400))
        let steps = try await points("steps", "steps.interval.start_time", since, access)
        let sleep = try await points("sleep", "sleep.interval.end_time", since, access)
        let weight = try await points("weight", "weight.sample_time.physical_time", since, access)

        // Fetch active & total calories (best-effort so older/restricted scopes still sync steps/sleep/weight).
        var activeCalTotals = (try? await dailyCaloriesRollUp(type: "active-energy-burned", key: "activeEnergyBurned", since: since, access: access)) ?? [:]
        if activeCalTotals.isEmpty, let rawActive = try? await points("active-energy-burned", "active_energy_burned.interval.start_time", since, access) {
            for p in rawActive {
                guard let c = p["activeEnergyBurned"] as? [String: Any],
                      let when = date((c["interval"] as? [String: Any])?["startTime"]) else { continue }
                let kcal = number(c["kcal"]) > 0 ? number(c["kcal"]) : number(c["kcalSum"])
                if kcal > 0 { activeCalTotals[calendar.startOfDay(for: when), default: 0] += kcal }
            }
        }
        let totalCalTotals = (try? await dailyCaloriesRollUp(type: "total-calories", key: "totalCalories", since: since, access: access)) ?? [:]

        var stepTotals: [Date: Double] = [:], sleepTotals: [Date: Double] = [:]
        for p in steps {
            guard let s = p["steps"] as? [String: Any], let when = date((s["interval"] as? [String: Any])?["startTime"]) else { continue }
            stepTotals[calendar.startOfDay(for: when), default: 0] += number(s["count"])
        }
        for p in sleep {
            guard let s = p["sleep"] as? [String: Any], let when = date((s["interval"] as? [String: Any])?["endTime"]) else { continue }
            sleepTotals[calendar.startOfDay(for: when), default: 0] += number((s["summary"] as? [String: Any])?["minutesAsleep"]) / 60
        }
        var days: [Date: HealthDay] = [:]
        for d in context.all(HealthDay.self) { days[calendar.startOfDay(for: d.date)] = d }
        func day(_ key: Date) -> HealthDay {
            if let d = days[key] { return d }
            let d = HealthDay(date: key); context.insert(d); days[key] = d; return d
        }
        for (key, value) in stepTotals { day(key).steps = value }
        for (key, value) in sleepTotals { day(key).sleepHours = value }
        for (key, value) in activeCalTotals where value > 0 { day(key).activeKcal = value }
        for (key, total) in totalCalTotals where total > 0 {
            let active = activeCalTotals[key] ?? day(key).activeKcal
            let resting = max(0, total - active)
            if resting > 0 { day(key).restingKcal = resting }
            if active == 0 && total > 0 { day(key).activeKcal = total }
        }

        var known = Set(context.all(WeightEntry.self).map(\.externalID))
        for p in weight {
            guard let w = p["weight"] as? [String: Any], let raw = (w["sampleTime"] as? [String: Any])?["physicalTime"] as? String,
                  let when = date(raw), number(w["weightGrams"]) > 0, known.insert("google:" + raw).inserted else { continue }
            context.insert(WeightEntry(date: when, kg: number(w["weightGrams"]) / 1000, note: "Google Health", externalID: "google:" + raw))
        }
        try context.save()

        // Two-way sync: push new local weight entries and workouts from the last 30 days.
        var uploadedWeights = Set(UserDefaults.standard.stringArray(forKey: "googleUploadedWeightIDs") ?? [])
        for entry in context.all(WeightEntry.self) where entry.date >= since && entry.kg > 0 {
            if entry.externalID.hasPrefix("google:") { continue }
            let key = entry.id.uuidString
            if uploadedWeights.contains(key) { continue }
            if (try? await writeWeight(entry, access: access)) != nil {
                uploadedWeights.insert(key)
            }
        }
        UserDefaults.standard.set(Array(uploadedWeights), forKey: "googleUploadedWeightIDs")

        var uploadedWorkouts = Set(UserDefaults.standard.stringArray(forKey: "googleUploadedWorkoutIDs") ?? [])
        for workout in context.all(Workout.self) where workout.date >= since {
            let key = workout.id.uuidString
            if uploadedWorkouts.contains(key) { continue }
            if (try? await writeWorkout(workout, access: access)) != nil {
                uploadedWorkouts.insert(key)
            }
        }
        UserDefaults.standard.set(Array(uploadedWorkouts), forKey: "googleUploadedWorkoutIDs")

        lastSyncDate = .now
        WidgetSnapshotWriter.write(context: context)
    }

    private static func writeWeight(_ entry: WeightEntry, access: String) async throws {
        let iso = entry.date.formatted(.iso8601)
        let offset = utcOffsetString(for: entry.date)
        let payload: [String: Any] = [
            "sampleTime": [
                "dateTime": iso,
                "utcOffset": offset
            ],
            "weight": [
                "weightGrams": Int((entry.kg * 1000).rounded())
            ]
        ]
        try await postDataPoint(type: "weight", body: payload, access: access)
    }

    private static func writeWorkout(_ workout: Workout, access: String) async throws {
        let durationSeconds = max(60, Int((workout.minutes * 60).rounded()))
        let endDate = workout.date.addingTimeInterval(TimeInterval(durationSeconds))
        let offset = utcOffsetSecondsString(for: workout.date)
        let payload: [String: Any] = [
            "dataSource": [
                "recordingMethod": "ACTIVELY_MEASURED",
                "platform": "GOOGLE_WEB_API"
            ],
            "exercise": [
                "interval": [
                    "startTime": workout.date.formatted(.iso8601),
                    "startUtcOffset": offset,
                    "endTime": endDate.formatted(.iso8601),
                    "endUtcOffset": offset
                ],
                "exerciseType": "WEIGHTLIFTING",
                "activeDuration": "\(durationSeconds)s"
            ]
        ]
        try await postDataPoint(type: "exercise", body: payload, access: access)
    }

    private static func postDataPoint(type: String, body: [String: Any], access: String) async throws {
        guard let url = URL(string: "https://health.googleapis.com/v4/users/me/dataTypes/\(type)/dataPoints") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200...299).contains(status) else {
            throw Failure(errorDescription: String(String(decoding: data, as: UTF8.self).prefix(300)))
        }
    }

    private static func utcOffsetString(for date: Date) -> String {
        let seconds = TimeZone.current.secondsFromGMT(for: date)
        let sign = seconds >= 0 ? "+" : "-"
        let absSeconds = abs(seconds)
        let hours = absSeconds / 3600
        let mins = (absSeconds % 3600) / 60
        return String(format: "%@%02d:%02d", sign, hours, mins)
    }

    private static func utcOffsetSecondsString(for date: Date) -> String {
        "\(TimeZone.current.secondsFromGMT(for: date))s"
    }

    private static func number(_ value: Any?) -> Double {
        (value as? NSNumber)?.doubleValue ?? Double(value as? String ?? "") ?? 0
    }

    private static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        return (try? Date(text, strategy: .iso8601)) ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }

    private static func dailyCaloriesRollUp(type: String, key: String, since: Date, access: String) async throws -> [Date: Double] {
        guard let url = URL(string: "https://health.googleapis.com/v4/users/me/dataTypes/\(type)/dataPoints:dailyRollUp") else { return [:] }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "range": [
                "startTime": since.formatted(.iso8601),
                "endTime": Date.now.formatted(.iso8601)
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let json = try await send(request)
        let calendar = Calendar.current
        var totals: [Date: Double] = [:]
        let items = (json["rollupDataPoints"] as? [[String: Any]]) ?? (json["dataPoints"] as? [[String: Any]]) ?? []
        for item in items {
            let startRaw = (item["startTime"] as? String)
                ?? ((item["interval"] as? [String: Any])?["startTime"] as? String)
                ?? ((item[key] as? [String: Any])?["interval"] as? [String: Any])?["startTime"] as? String
            guard let startRaw, let when = date(startRaw) else { continue }
            let inner = item[key] as? [String: Any]
            let kcal = number(inner?["kcalSum"]) > 0 ? number(inner?["kcalSum"])
                : (number(inner?["kcal"]) > 0 ? number(inner?["kcal"]) : number(item["kcalSum"]))
            if kcal > 0 {
                totals[calendar.startOfDay(for: when), default: 0] += kcal
            }
        }
        return totals
    }

    private static func points(_ type: String, _ field: String, _ since: Date, _ access: String) async throws -> [[String: Any]] {
        var all: [[String: Any]] = [], page = ""
        repeat {
            var url = URLComponents(string: "https://health.googleapis.com/v4/users/me/dataTypes/\(type)/dataPoints:reconcile")!
            url.queryItems = [URLQueryItem(name: "filter", value: "\(field) >= \"\(since.formatted(.iso8601))\"")]
            if !page.isEmpty { url.queryItems?.append(URLQueryItem(name: "pageToken", value: page)) }
            var request = URLRequest(url: url.url!)
            request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
            let json = try await send(request)
            all += json["dataPoints"] as? [[String: Any]] ?? []
            page = json["nextPageToken"] as? String ?? ""
        } while !page.isEmpty
        return all
    }

    private static func exchange(_ fields: [String: String]) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        var body = URLComponents()
        body.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = Data((body.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        return try await send(request)
    }

    private static func send(_ request: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure(errorDescription: String(String(decoding: data, as: UTF8.self).prefix(300)))
        }
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.pulsefit.tracker", kSecAttrAccount as String: "googleRefresh"]
    }
    private static var token: String? {
        get {
            var q = query; q[kSecReturnData as String] = true
            var out: AnyObject?
            guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            SecItemDelete(query as CFDictionary)
            guard let newValue else { return }
            var q = query; q[kSecValueData as String] = Data(newValue.utf8)
            SecItemAdd(q as CFDictionary, nil)
        }
    }
}

struct GoogleHealthSettings: View {
    @Environment(\.modelContext) private var context
    @Environment(\.webAuthenticationSession) private var web
    @AppStorage("googleClientID") private var overrideClientID = ""
    @State private var connected = GoogleHealth.connected
    @State private var message = ""
    @State private var busy = false
    @State private var showAdvanced = GoogleHealth.bundledClientID.isEmpty

    private var ready: Bool {
        let candidate = overrideClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let active = candidate.isEmpty ? GoogleHealth.bundledClientID : candidate
        return active.hasSuffix(".apps.googleusercontent.com")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                heroCard

                if !message.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        IconTile(systemImage: "info.circle.fill", color: CardPalette.ocean.tileColor, size: 26)
                        Text(message).font(.note).foregroundStyle(Color.ink)
                    }
                    .colorfulCard(.ocean, cornerRadius: 20, padding: 14)
                }

                VStack(alignment: .leading, spacing: 10) {
                    DisclosureGroup("OAuth Client ID Setup", isExpanded: $showAdvanced) {
                        VStack(alignment: .leading, spacing: 10) {
                            if !GoogleHealth.bundledClientID.isEmpty {
                                StatusPill(text: "Built-in Client ID ready", symbol: "checkmark.circle.fill", color: .success)
                            }
                            Text("Paste your iOS OAuth Client ID (optional if built into the app via GitHub secret GOOGLE_CLIENT_ID).")
                                .font(.note)
                                .foregroundStyle(Color.inkSecondary)
                            TextField("…apps.googleusercontent.com", text: $overrideClientID)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.identifier)
                                .padding(12)
                                .fieldBackground()
                            Text("Bundle ID: com.pulsefit.tracker")
                                .font(.identifier)
                                .foregroundStyle(Color.inkSecondary)
                        }
                        .padding(.top, 8)
                    }
                    .font(.rowTitle)
                    .foregroundStyle(Color.ink)
                }
                .colorfulCard(.neutral)
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen()
        .navigationTitle("Google Health")
    }

    private var heroCard: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            AdaptiveStack(alignment: .leading, spacing: 12) {
                IconTile(systemImage: "waveform.path.ecg", color: .actionBlue, size: 44, symbolScale: 0.5)
                VStack(alignment: .leading, spacing: 4) {
                    Text(connected ? "Google Health Connected" : "Sign in with Google")
                        .font(.detailTitle)
                        .foregroundStyle(Color.ink)
                    if connected, let last = GoogleHealth.lastSyncDate {
                        Text("Two-way auto-sync · Last synced \(last.formatted(.relative(presentation: .named)))")
                            .font(.cardDetail)
                            .foregroundStyle(Color.inkSecondary)
                    } else {
                        Text("Reads steps, active & resting calories, sleep, and weight. Writes your weight and workouts.")
                            .font(.cardDetail)
                            .foregroundStyle(Color.inkSecondary)
                    }
                }
            }

            AdaptiveStack(alignment: .leading, spacing: 10) {
                Button {
                    busy = true
                    message = ""
                    Task {
                        do {
                            if !connected { try await GoogleHealth.connect(web) }
                            connected = true
                            try await GoogleHealth.sync(context: context)
                            message = "Synced steps, calories, sleep & weight · \(Date.now.formatted(date: .abbreviated, time: .shortened))."
                        } catch {
                            message = error.localizedDescription
                        }
                        busy = false
                    }
                } label: {
                    Label(
                        busy ? "Syncing…" : connected ? "Sync Now" : "Sign in with Google",
                        systemImage: connected ? "arrow.clockwise" : "person.crop.circle.badge.checkmark"
                    )
                    .font(.buttonLabel)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(.actionBlue)
                .disabled(busy || !ready)

                if connected {
                    Button("Disconnect", role: .destructive) {
                        GoogleHealth.disconnect()
                        connected = false
                        message = "Disconnected Google Health."
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: shape)
        .overlay(shape.strokeBorder(Color.cardBorder, lineWidth: 0.75))
    }
}
