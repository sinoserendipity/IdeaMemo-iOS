import Foundation

/// A release published on the GitHub repository.
struct AppRelease: Equatable {
    let version: String
    let name: String
    let notes: String
    let pageURL: URL
    let publishedAt: Date?
}

/// Checks the project's GitHub Releases for a newer version (no third-party dependencies).
enum UpdateChecker {
    static let repository = "sinoserendipity/IdeaMemo-iOS"
    static let releasesPage = "https://github.com/sinoserendipity/IdeaMemo-iOS/releases"

    enum UpdateError: LocalizedError {
        case invalidResponse
        case http(Int)
        case network(String)

        var errorDescription: String? {
            switch self {
            case .invalidResponse:
                return L("服务器响应无法解析")
            case .http(let status):
                return Lf("服务器返回错误 HTTP %lld", status)
            case .network(let message):
                return Lf("网络错误：%@", message)
            }
        }
    }

    /// `CFBundleShortVersionString`, e.g. `3.2.0`.
    static var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "3.2.0"
    }

    /// Fetches the latest published release. Returns `nil` when the repository has no release yet (HTTP 404).
    static func fetchLatestRelease() async throws -> AppRelease? {
        guard let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            throw UpdateError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("IdeaMemo-iOS", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw UpdateError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError.invalidResponse
        }
        if http.statusCode == 404 {
            return nil
        }
        guard http.statusCode == 200 else {
            throw UpdateError.http(http.statusCode)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UpdateError.invalidResponse
        }
        let version = normalize((json["tag_name"] as? String) ?? "")
        guard !version.isEmpty else { return nil }

        let name = ((json["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = (json["body"] as? String) ?? ""
        let pageString = (json["html_url"] as? String) ?? releasesPage
        let pageURL = URL(string: pageString) ?? URL(string: releasesPage)!
        let publishedAt = parseDate(json["published_at"] as? String)
        return AppRelease(version: version, name: name, notes: notes, pageURL: pageURL, publishedAt: publishedAt)
    }

    /// Strips whitespace and a leading `v` / `V` from a tag such as `v3.3.0`.
    static func normalize(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("v") || value.hasPrefix("V") {
            value.removeFirst()
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Numeric dotted comparison (`3.10.0` is newer than `3.9.1`). Returns `true` when `lhs` > `rhs`.
    static func isNewer(_ lhs: String, than rhs: String) -> Bool {
        let left = components(of: lhs)
        let right = components(of: rhs)
        let count = max(left.count, right.count)
        for index in 0..<count {
            let l = index < left.count ? left[index] : 0
            let r = index < right.count ? right[index] : 0
            if l != r {
                return l > r
            }
        }
        return false
    }

    private static func components(of version: String) -> [Int] {
        normalize(version)
            .split(separator: ".")
            .map { part in
                let digits = part.prefix(while: { $0.isNumber })
                return Int(digits) ?? 0
            }
    }

    private static func parseDate(_ raw: String?) -> Date? {
        guard let raw = raw, !raw.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: raw)
    }
}
