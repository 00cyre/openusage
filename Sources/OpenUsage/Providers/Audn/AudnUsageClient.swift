import Foundation

/// Checks only the account's API connection. The model catalog is not evidence of a subscription,
/// balance, entitlement or usage, and this client never sends an inference request.
struct AudnUsageClient: Sendable {
    static let modelsURL = URL(string: "https://platform.audn.ai/api/v1/models")!
    var http: any HTTPClient

    func connection(apiKey: String) async throws -> ProviderUsage {
        let response = try await LoginHTTP.get(Self.modelsURL, bearerToken: apiKey, using: http,
                                               headers: ["Accept": "application/json"])
        try ProviderError.requireSuccess(response, kind: .audn)
        guard let body = ProviderParse.jsonObject(response.body),
              body["object"] as? String == "list",
              let models = body["data"] as? [[String: Any]],
              models.allSatisfy({ ($0["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }) else {
            throw ProviderError.invalidResponse
        }
        return ProviderUsage(plan: nil, lines: [],
                             notice: "Audn is connected. Usage, balances and subscription billing are available on Audn’s dashboard.")
    }
}

extension AccountProviderRuntime {
    func refreshAudn(_ credential: AccountCredential) async throws -> ProviderUsage {
        guard case .apiKey(let key) = credential else { throw ProviderError.invalidResponse }
        return try await AudnUsageClient(http: http).connection(apiKey: key)
    }
}
