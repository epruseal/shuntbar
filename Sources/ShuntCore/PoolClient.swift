import Foundation

// Wire types mirror shunt's `GET /admin/api/pool` response (src/accounts.rs
// AccountSnapshot). Explicit CodingKeys because keys like `utilization_5h`
// and `utilization_7d_oi` do not round-trip through convertFromSnakeCase.

public struct PoolResponse: Decodable, Equatable, Sendable {
    public let providers: [ProviderPool]
}

public struct ProviderPool: Decodable, Equatable, Sendable {
    public let provider: String
    public let auth: String?
    public let accounts: [Account]
}

public struct Account: Decodable, Equatable, Sendable {
    public let name: String
    public let priority: Int
    public let disabled: Bool
    public let available: Bool
    public let nearQuota: Bool
    public let hasState: Bool
    public let status: String?
    /// Subscription plan label, e.g. "max", "max 20x", "pro". Absent on
    /// older servers.
    public let plan: String?
    public let cooldownSecsRemaining: Int?
    public let cooldownFableSecsRemaining: Int?
    /// Burn-rate headroom in seconds; negative means the account is projected
    /// to run out before its tightest reset. Only present when the server has
    /// `[server.pool]` configured.
    public let headroomSecs: Int?
    public let utilization5h: Double?
    public let reset5h: Int?
    public let utilization7d: Double?
    public let reset7d: Int?
    /// The `7d_oi` window is the Fable-scoped weekly limit.
    public let utilization7dOi: Double?
    public let reset7dOi: Int?
    /// Provider-native windows that do not fit the 5h/7d fields, e.g. the
    /// Antigravity model-family pools. Display-only on the server side.
    public let quotaBuckets: [QuotaBucket]?

    enum CodingKeys: String, CodingKey {
        case name, priority, disabled, available, status, plan
        case quotaBuckets = "quota_buckets"
        case nearQuota = "near_quota"
        case hasState = "has_state"
        case cooldownSecsRemaining = "cooldown_secs_remaining"
        case cooldownFableSecsRemaining = "cooldown_fable_secs_remaining"
        case headroomSecs = "headroom_secs"
        case utilization5h = "utilization_5h"
        case reset5h = "reset_5h"
        case utilization7d = "utilization_7d"
        case reset7d = "reset_7d"
        case utilization7dOi = "utilization_7d_oi"
        case reset7dOi = "reset_7d_oi"
    }
}

/// One entry of shunt's `quota_buckets` (src/accounts.rs QuotaBucketSnapshot).
public struct QuotaBucket: Decodable, Equatable, Sendable {
    /// Server-made label, e.g. "Claude + GPT Models · weekly".
    public let label: String
    /// Fraction of the window still unused (1.0 = untouched), unlike the
    /// `utilization_*` fields, which report the used fraction.
    public let remaining: Double?
    /// RFC 3339 timestamp; absent while a window is untouched.
    public let resetTime: String?

    enum CodingKeys: String, CodingKey {
        case label, remaining
        case resetTime = "reset_time"
    }

    public var utilization: Double? { remaining.map { 1 - $0 } }

    /// `resetTime` as Unix seconds, or nil when absent or unparsable.
    public var resetEpoch: Int? {
        guard let resetTime else { return nil }
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions.insert(.withFractionalSeconds)
        guard let date = plain.date(from: resetTime) ?? fractional.date(from: resetTime)
        else { return nil }
        return Int(date.timeIntervalSince1970)
    }
}

public enum ShuntError: LocalizedError, Equatable, Sendable {
    case invalidURL
    case tokenRejected
    case server(Int)
    case decoding

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid server URL. Use http(s)://host:port."
        case .tokenRejected: return "Admin token rejected (HTTP 401/403)."
        case .server(let code): return "Server error (HTTP \(code))."
        case .decoding: return "Unexpected response format."
        }
    }
}

public enum PoolClient {
    // shunt moved its admin JSON endpoints under `/admin/api` when the
    // dashboard became a routed shell (pleaseai/shunt#600); the bare
    // `/admin/*` paths now fall through to that shell and answer with HTML.
    // Try the current path first and fall back to the legacy one, so the app
    // keeps working against a server that has not been updated yet.
    public static let poolPath = "/admin/api/pool"
    public static let legacyPoolPath = "/admin/pool"

    public static func poolURL(host: String, path: String = poolPath) -> URL? {
        var base = host.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + path),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil
        else { return nil }
        return url
    }

    public static func fetch(host: String, token: String) async throws -> PoolResponse {
        do {
            return try await fetch(host: host, token: token, path: poolPath)
        } catch ShuntError.server(404) {
            return try await fetch(host: host, token: token, path: legacyPoolPath)
        } catch ShuntError.decoding {
            // An older server behind a reverse proxy that rewrites unknown
            // paths to an index page answers 200 with HTML instead of 404, so
            // the miss surfaces as a decode failure. Retry the legacy path,
            // and report that path's own error if it fails too.
            return try await fetch(host: host, token: token, path: legacyPoolPath)
        }
    }

    private static func fetch(
        host: String,
        token: String,
        path: String
    ) async throws -> PoolResponse {
        guard let url = poolURL(host: host, path: path) else { throw ShuntError.invalidURL }
        var request = URLRequest(url: url, timeoutInterval: 5)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(token, forHTTPHeaderField: "x-shunt-admin-token")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ShuntError.server(-1) }
        switch http.statusCode {
        case 200: break
        case 401, 403: throw ShuntError.tokenRejected
        default: throw ShuntError.server(http.statusCode)
        }
        do {
            return try JSONDecoder().decode(PoolResponse.self, from: data)
        } catch {
            throw ShuntError.decoding
        }
    }
}
