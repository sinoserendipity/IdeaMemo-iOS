import Foundation
import CryptoKit

/// Errors surfaced by the DeepSeek client. Messages mirror the Android `DeepSeekSummaryRepository`.
enum DeepSeekError: LocalizedError {
    case missingKey
    case emptyReply
    case incompatibleRequest
    case badRequest
    case invalidKey
    case insufficientBalance
    case rateLimited
    case serverUnavailable
    case http(code: Int)

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return L("请先在设置中配置 DeepSeek API Key")
        case .emptyReply:
            return L("DeepSeek 返回了空内容，请稍后重试")
        case .incompatibleRequest:
            return L("DeepSeek 请求格式不兼容，请稍后重试")
        case .badRequest:
            return L("DeepSeek 无法处理本次请求，请稍后重试")
        case .invalidKey:
            return L("DeepSeek API Key 无效或没有模型权限")
        case .insufficientBalance:
            return L("DeepSeek 账户余额不足")
        case .rateLimited:
            return L("DeepSeek 请求过于频繁，请稍后重试")
        case .serverUnavailable:
            return L("DeepSeek 服务暂时不可用，请稍后重试")
        case .http(let code):
            return Lf("DeepSeek 请求失败（HTTP %lld）", code)
        }
    }
}

private struct ChatRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    struct Thinking: Encodable {
        let type: String = "disabled"
    }

    // `model` / `thinking` are `let` with defaults so they are always encoded (encodeDefaults).
    let model: String = "deepseek-v4-flash"
    let messages: [Message]
    let thinking: Thinking = Thinking()
    let maxTokens: Int

    enum CodingKeys: String, CodingKey {
        case model, messages, thinking
        case maxTokens = "max_tokens"
    }
}

private struct ChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }
        let message: Message
    }

    struct ApiError: Decodable {
        let message: String?
    }

    let choices: [Choice]?
    let error: ApiError?
}

/// DeepSeek Chat Completions client for note summaries (mirrors Android `DeepSeekSummaryRepository`).
///
/// - The API key lives in the Keychain only (see `DeepSeekKeychain`) and is never part of a backup.
/// - Notes in the selected range are only sent when the user explicitly taps Generate / Ask.
/// - Summaries are cached in memory by a SHA-256 signature of the notes source to avoid double billing.
@MainActor
final class DeepSeekService {
    static let shared = DeepSeekService()

    private var memoryCache: [String: String] = [:]

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 90
        configuration.timeoutIntervalForResource = 120
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    private init() {}

    /// Summarizes the notes in the selected range. Results are cached per notes source.
    func summarize(notesText: String, rangeLabel: String) async throws -> String {
        let signature = Self.signature(notesText)
        if let cached = memoryCache[signature] {
            return cached
        }
        let result = try await chat(messages: [
            ChatRequest.Message(role: "system", content: AIPrompt.summarySystem),
            ChatRequest.Message(role: "user", content: AIPrompt.summaryUser(notesText: notesText, rangeLabel: rangeLabel))
        ])
        memoryCache[signature] = result
        return result
    }

    /// Answers a user question using only the notes in the selected range. Never cached.
    func ask(userText: String, notesText: String, rangeLabel: String) async throws -> String {
        try await chat(messages: [
            ChatRequest.Message(role: "system", content: AIPrompt.askSystem),
            ChatRequest.Message(role: "user", content: AIPrompt.askUser(userText: userText, notesText: notesText, rangeLabel: rangeLabel))
        ])
    }

    /// Validates the key / network with a tiny request. `keyOverride` is a not-yet-saved key.
    func testConnection(keyOverride: String? = nil) async throws -> String {
        let reply = try await chat(
            messages: [ChatRequest.Message(role: "user", content: AIPrompt.testMessage)],
            maxTokens: 8,
            keyOverride: keyOverride
        )
        if reply.isEmpty {
            throw DeepSeekError.emptyReply
        }
        return L("连接成功，API Key 可用")
    }

    private func chat(
        messages: [ChatRequest.Message],
        maxTokens: Int = 1200,
        keyOverride: String? = nil
    ) async throws -> String {
        let override = keyOverride?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let key = override.isEmpty ? (DeepSeekKeychain.load() ?? "") : override
        guard !key.isEmpty else { throw DeepSeekError.missingKey }

        var request = URLRequest(url: URL(string: "https://api.deepseek.com/chat/completions")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(ChatRequest(messages: messages, maxTokens: maxTokens))

        let data: Data
        let response: URLResponse
        do {
            let result = try await session.data(for: request)
            data = result.0
            response = result.1
        } catch {
            throw error
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let decoded = try? JSONDecoder().decode(ChatResponse.self, from: data)
        if !(200...299).contains(status) {
            throw Self.error(status: status, detail: decoded?.error?.message)
        }
        let content = decoded?.choices?.first?.message.content?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !content.isEmpty else { throw DeepSeekError.emptyReply }
        return content
    }

    private static func error(status: Int, detail: String?) -> DeepSeekError {
        switch status {
        case 400:
            if let detail, detail.lowercased().contains("missing field") {
                return .incompatibleRequest
            }
            return .badRequest
        case 401, 403:
            return .invalidKey
        case 402:
            return .insufficientBalance
        case 429:
            return .rateLimited
        case 500...599:
            return .serverUnavailable
        default:
            return .http(code: status)
        }
    }

    private static func signature(_ source: String) -> String {
        let digest = SHA256.hash(data: Data(source.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
