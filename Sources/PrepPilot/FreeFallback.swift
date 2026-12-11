import Foundation

struct APIRequestFailure: LocalizedError {
    let status: Int
    let message: String
    var blocked = false
    var errorDescription: String? { status > 0 ? "OpenRouter (\(status)): \(message)" : "OpenRouter: \(message)" }

    static func decode(_ object: [String: Any]?, status: Int) -> APIRequestFailure {
        let error = object?["error"] as? [String: Any] ?? [:]
        let metadata = error["metadata"] as? [String: Any] ?? [:]
        let kind = (metadata["error_type"] as? String ?? error["type"] as? String ?? "").lowercased()
        let code = error["code"] as? Int ?? (error["code"] as? String).flatMap(Int.init) ?? status
        let blockedKinds = ["permission_denied", "content_policy_violation", "content_filter", "moderation", "guardrail"]
        return APIRequestFailure(status: status >= 400 ? status : code,
                                 message: error["message"] as? String ?? "The request could not be completed.",
                                 blocked: blockedKinds.contains(where: { kind.contains($0) }))
    }
}

struct FreeFallbackFailure: LocalizedError {
    let primary: Error
    let fallback: Error
    var errorDescription: String? { "The selected model failed (\(primary.localizedDescription)). Free tier also failed: \(fallback.localizedDescription)" }
}

enum FreeFallback {
    static let model = "openrouter/free"
    static func eligible(_ error: Error, model: String, enabled: Bool) -> Bool {
        guard enabled, model != Self.model, !(error is CancellationError) else { return false }
        if let failure = error as? APIRequestFailure {
            guard !failure.blocked else { return false }
            return [402, 404, 408, 429].contains(failure.status) || (500...599).contains(failure.status)
        }
        if let network = error as? URLError { return [.timedOut, .networkConnectionLost].contains(network.code) }
        return false
    }

    /// Exactly two attempts at most. A fresh attempt gets the same immutable
    /// request context; onFallback clears the displayed partial reply first.
    @MainActor
    static func stream(primary: String, enabled: Bool,
                       onFallback: @escaping @MainActor (Error) -> Void,
                       onDelta: @escaping @MainActor (String) -> Void,
                       attempt: @escaping @MainActor (String, @escaping @MainActor (String) -> Void) async throws -> Void) async throws -> String {
        try Task.checkCancellation()
        do {
            try await attempt(primary, onDelta)
            try Task.checkCancellation()
            return primary
        } catch {
            let original = error
            guard !Task.isCancelled, eligible(error, model: primary, enabled: enabled) else { throw error }
            try Task.checkCancellation()
            onFallback(original)
            // Stop may have been clicked while the UI changed to retrying.
            try Task.checkCancellation()
            do {
                try await attempt(Self.model, onDelta)
                try Task.checkCancellation()
                return Self.model
            } catch {
                if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled { throw error }
                throw FreeFallbackFailure(primary: original, fallback: error)
            }
        }
    }
}

struct ChatRequest {
    let key: String
    let model: String
    let context: String
    let messages: [ChatMessage]
    let mode: String
    let style: String
}
typealias ChatStreamAttempt = @MainActor (ChatRequest, @escaping @MainActor (String) -> Void) async throws -> Void
