import Foundation
import ShuntCore
import WidgetKit

/// One widget timeline entry: the pool, or why there is none.
struct PoolEntry: TimelineEntry {
    enum Content {
        case unconfigured
        case failed(String)
        case loaded(PoolResponse)
    }

    let date: Date
    let content: Content

    /// Shown in the widget gallery before any fetch.
    static var placeholder: PoolEntry {
        let json = """
        {"providers":[{"provider":"claude","auth":"oauth","accounts":[
        {"name":"main","priority":1,"disabled":false,"available":true,"near_quota":false,
         "has_state":true,"utilization_5h":0.42,"utilization_7d":0.18},
        {"name":"backup","priority":2,"disabled":false,"available":true,"near_quota":false,
         "has_state":true,"utilization_5h":0.85,"utilization_7d":0.61}]}]}
        """
        let pool = try? JSONDecoder().decode(PoolResponse.self, from: Data(json.utf8))
        return PoolEntry(date: Date(), content: pool.map { .loaded($0) } ?? .unconfigured)
    }
}

/// Builds a timeline entry from the shared settings. The widget's timeline
/// provider and the app's DEBUG widget preview both call this.
enum PoolLoader {
    /// The widget asks WidgetKit for a new timeline after this interval.
    /// WidgetKit may stretch it to fit its refresh budget.
    static let refreshInterval: TimeInterval = 15 * 60

    static func entry(
        fetch: (String, String) async throws -> PoolResponse = { try await PoolClient.fetch(host: $0, token: $1) }
    ) async -> PoolEntry {
        let host = SharedSettings.baseURL
        let token = SharedSettings.keychain.loadToken() ?? ""
        guard !host.isEmpty, !token.isEmpty else {
            return PoolEntry(date: Date(), content: .unconfigured)
        }
        do {
            let pool = try await fetch(host, token)
            return PoolEntry(date: Date(), content: .loaded(pool))
        } catch {
            let message = (error as? ShuntError)?.errorDescription ?? error.localizedDescription
            return PoolEntry(date: Date(), content: .failed(message))
        }
    }
}
