import Foundation

struct AppReleaseInfo: Equatable, Sendable {
    let version: String
    let tag: String
    let notes: String
    let releaseURL: URL
    let ipaURL: URL?

    var sideStoreURL: URL? {
        guard let ipaURL, let encoded = ipaURL.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "sidestore://install?url=\(encoded)")
    }

    var altStoreURL: URL? {
        guard let ipaURL, let encoded = ipaURL.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "altstore://install?url=\(encoded)")
    }
}

enum UpdateChecker {
    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    static var currentBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    static func check(repo: String) async throws -> (latest: AppReleaseInfo, isNewer: Bool) {
        let trimmed = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("/"),
              let url = URL(string: "https://api.github.com/repos/\(trimmed)/releases/latest") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let info = try parseRelease(data)
        let newer = isVersion(info.version, newerThan: currentVersion)
        return (info, newer)
    }

    static func parseRelease(_ data: Data) throws -> AppReleaseInfo {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let html = json["html_url"] as? String,
              let releaseURL = URL(string: html) else {
            throw URLError(.cannotParseResponse)
        }
        let version = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
        let notes = (json["body"] as? String) ?? ""
        let assets = (json["assets"] as? [[String: Any]]) ?? []
        let ipaString = assets.first(where: { ($0["name"] as? String)?.lowercased().hasSuffix(".ipa") == true })?["browser_download_url"] as? String
        return AppReleaseInfo(
            version: version,
            tag: tag,
            notes: notes,
            releaseURL: releaseURL,
            ipaURL: ipaString.flatMap(URL.init(string:))
        )
    }

    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = candidate.split(separator: ".").compactMap { Int($0) }
        let rhs = current.split(separator: ".").compactMap { Int($0) }
        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let l = index < lhs.count ? lhs[index] : 0
            let r = index < rhs.count ? rhs[index] : 0
            if l != r { return l > r }
        }
        return false
    }
}
