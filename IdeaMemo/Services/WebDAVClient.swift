import Foundation

/// A backup file found in the remote WebDAV directory.
struct WebDAVItem: Identifiable, Hashable {
    let name: String
    let href: String
    let lastModified: Date?
    let size: Int64?

    var id: String { href }
}

enum WebDAVError: LocalizedError {
    case invalidURL
    case notConfigured
    case http(status: Int, message: String)
    case network(String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return L("服务器地址无效，需要以 http:// 或 https:// 开头")
        case .notConfigured:
            return L("请先填写服务器地址、账号和密码")
        case .http(let status, let message):
            switch status {
            case 401, 403:
                return Lf("认证失败（HTTP %lld），请检查账号或应用密码", status)
            case 404:
                return L("远程路径不存在（HTTP 404）")
            case 409:
                return L("远程父目录不存在（HTTP 409），请检查服务器地址")
            case 507:
                return L("云端空间不足（HTTP 507）")
            default:
                if message.isEmpty {
                    return Lf("服务器返回错误 HTTP %lld", status)
                }
                return Lf("服务器返回错误 HTTP %lld：%@", status, message)
            }
        case .network(let message):
            return Lf("网络错误：%@", message)
        case .badResponse:
            return L("服务器响应无法解析")
        }
    }
}

/// Minimal WebDAV client (Basic auth + PROPFIND / MKCOL / PUT / GET / DELETE).
///
/// The remote layout mirrors the Android app: `<server>/<directory>/IdeaMemo-<timestamp>.json`.
final class WebDAVClient {
    private let rootURL: URL
    private let directory: String
    private let username: String
    private let password: String
    private let session: URLSession

    init(server: String, username: String, password: String, directory: String) throws {
        let trimmedServer = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmedServer),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            throw WebDAVError.invalidURL
        }
        let normalized = trimmedServer.hasSuffix("/") ? trimmedServer : trimmedServer + "/"
        guard let root = URL(string: normalized) else {
            throw WebDAVError.invalidURL
        }
        rootURL = root

        let components = directory
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "/")
            .map(String.init)
            .filter { !$0.isEmpty }
        self.directory = components.isEmpty ? "IdeaMemo" : components.joined(separator: "/")
        self.username = username
        self.password = password

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        session = URLSession(configuration: configuration)
    }

    // MARK: - URL helpers

    private var encodedDirectory: String {
        let encoded = directory.split(separator: "/").map { component -> String in
            let value = String(component)
            return value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
        }
        return encoded.joined(separator: "/") + "/"
    }

    private var directoryURLString: String {
        rootURL.absoluteString + encodedDirectory
    }

    private func fileURLString(_ name: String) -> String {
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name
        return directoryURLString + encoded
    }

    /// Resolves an href returned by PROPFIND (absolute URL, absolute path or relative path).
    private func resolve(_ href: String) -> URL? {
        URL(string: href, relativeTo: rootURL)?.absoluteURL
    }

    // MARK: - Transport

    private func makeRequest(
        method: String,
        url: URL,
        body: Data? = nil,
        contentType: String? = nil,
        depth: String? = nil
    ) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        let token = Data("\(username):\(password)".utf8).base64EncodedString()
        request.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        if let body = body {
            request.httpBody = body
        }
        if let contentType = contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        if let depth = depth {
            request.setValue(depth, forHTTPHeaderField: "Depth")
        }
        return request
    }

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw WebDAVError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw WebDAVError.badResponse
        }
        return (data, http)
    }

    private func snippet(_ data: Data) -> String {
        let text = String(data: Data(data.prefix(200)), encoding: .utf8) ?? ""
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
    }

    // MARK: - Operations

    /// PROPFIND Depth: 0 on the server root. Succeeds when the URL is reachable and credentials are valid.
    func testConnection() async throws {
        let request = makeRequest(method: "PROPFIND", url: rootURL, depth: "0")
        let (data, http) = try await send(request)
        guard http.statusCode == 207 || http.statusCode == 200 else {
            throw WebDAVError.http(status: http.statusCode, message: snippet(data))
        }
    }

    /// Creates the remote directory when missing. 405 means it already exists.
    func ensureDirectory() async throws {
        guard let url = URL(string: directoryURLString) else {
            throw WebDAVError.invalidURL
        }
        let request = makeRequest(method: "MKCOL", url: url)
        let (data, http) = try await send(request)
        switch http.statusCode {
        case 200, 201, 204, 301, 405:
            return
        default:
            throw WebDAVError.http(status: http.statusCode, message: snippet(data))
        }
    }

    /// Lists `.json` backup files inside the remote directory, newest name first.
    func listBackups() async throws -> [WebDAVItem] {
        try await ensureDirectory()
        guard let url = URL(string: directoryURLString) else {
            throw WebDAVError.invalidURL
        }
        let request = makeRequest(method: "PROPFIND", url: url, depth: "1")
        let (data, http) = try await send(request)
        guard http.statusCode == 207 || http.statusCode == 200 else {
            throw WebDAVError.http(status: http.statusCode, message: snippet(data))
        }

        let parserDelegate = PropfindParser()
        let parser = XMLParser(data: data)
        parser.delegate = parserDelegate
        _ = parser.parse()

        let directoryName = directory.split(separator: "/").last.map(String.init) ?? directory
        var items: [WebDAVItem] = []
        for raw in parserDelegate.items {
            let href = raw.href
            let decoded = href.removingPercentEncoding ?? href
            let trimmed = decoded.hasSuffix("/") ? String(decoded.dropLast()) : decoded
            let name = String(trimmed.split(separator: "/").last ?? "")
            guard !name.isEmpty, name != directoryName, name.lowercased().hasSuffix(".json") else {
                continue
            }
            items.append(
                WebDAVItem(
                    name: name,
                    href: href,
                    lastModified: WebDAVClient.parseDate(raw.lastModified),
                    size: Int64(raw.size)
                )
            )
        }
        return items.sorted { $0.name > $1.name }
    }

    func upload(name: String, data: Data) async throws {
        try await ensureDirectory()
        guard let url = URL(string: fileURLString(name)) else {
            throw WebDAVError.invalidURL
        }
        let request = makeRequest(
            method: "PUT",
            url: url,
            body: data,
            contentType: "application/json; charset=utf-8"
        )
        let (responseData, http) = try await send(request)
        guard (200...299).contains(http.statusCode) else {
            throw WebDAVError.http(status: http.statusCode, message: snippet(responseData))
        }
    }

    func download(href: String) async throws -> Data {
        guard let url = resolve(href) else {
            throw WebDAVError.invalidURL
        }
        let request = makeRequest(method: "GET", url: url)
        let (data, http) = try await send(request)
        guard http.statusCode == 200 else {
            throw WebDAVError.http(status: http.statusCode, message: snippet(data))
        }
        return data
    }

    func delete(href: String) async throws {
        guard let url = resolve(href) else {
            throw WebDAVError.invalidURL
        }
        let request = makeRequest(method: "DELETE", url: url)
        let (data, http) = try await send(request)
        guard http.statusCode == 200 || http.statusCode == 204 || http.statusCode == 404 else {
            throw WebDAVError.http(status: http.statusCode, message: snippet(data))
        }
    }

    private static func parseDate(_ raw: String) -> Date? {
        guard !raw.isEmpty else { return nil }
        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss zzz",
            "yyyy-MM-dd'T'HH:mm:ss'Z'",
            "yyyy-MM-dd'T'HH:mm:ssZZZZZ"
        ]
        for format in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = format
            if let date = formatter.date(from: raw) {
                return date
            }
        }
        return nil
    }
}

/// Parses a WebDAV `multistatus` response. Namespace prefixes (`d:`, `D:`, `lp1:`, none) are ignored.
private final class PropfindParser: NSObject, XMLParserDelegate {
    struct Raw {
        var href: String = ""
        var lastModified: String = ""
        var size: String = ""
    }

    private(set) var items: [Raw] = []
    private var current: Raw?
    private var text = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = localName(elementName)
        if name == "response" {
            current = Raw()
        }
        text = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = localName(elementName)
        if var item = current {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch name {
            case "href":
                if item.href.isEmpty { item.href = value }
            case "getlastmodified":
                item.lastModified = value
            case "getcontentlength":
                item.size = value
            default:
                break
            }
            current = item
            if name == "response" {
                if !item.href.isEmpty {
                    items.append(item)
                }
                current = nil
            }
        }
        text = ""
    }

    private func localName(_ name: String) -> String {
        let stripped = name.split(separator: ":").last.map(String.init) ?? name
        return stripped.lowercased()
    }
}
