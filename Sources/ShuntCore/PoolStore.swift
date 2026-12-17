import Foundation
import Observation

/// Polls the pool and publishes the latest result for the UI.
///
/// The macOS app uses the defaults: `UserDefaults.standard`,
/// `Keychain.standard` and the live `PoolClient`. An iOS app that shares its
/// settings with a widget passes its App Group defaults and a token loader
/// that reads its shared keychain item.
@MainActor
@Observable
public final class PoolStore {
    public enum State: Equatable, Sendable {
        case unconfigured
        case loaded(PoolResponse)
        case failed(String)
    }

    public typealias Fetch = @Sendable (_ host: String, _ token: String) async throws -> PoolResponse
    public typealias LoadToken = @Sendable () -> String?

    nonisolated public static let hostKey = "host"
    nonisolated public static let intervalKey = "refreshInterval"

    public private(set) var state: State = .unconfigured
    public private(set) var lastUpdated: Date?
    public private(set) var isRefreshing = false
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let loadToken: LoadToken
    @ObservationIgnored private let fetch: Fetch
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    /// Set when refresh() is called while a fetch is in flight, so the
    /// request is honored right after instead of being dropped (the settings
    /// may have changed mid-fetch).
    @ObservationIgnored private var rerunRequested = false

    /// Drives the warning icon: fetch failed, not configured yet, or some
    /// provider has no available account left.
    public var hasProblem: Bool {
        switch state {
        case .unconfigured, .failed:
            return true
        case .loaded(let pool):
            return pool.providers.contains { provider in
                !provider.accounts.isEmpty && provider.accounts.allSatisfy { !$0.available }
            }
        }
    }

    public init(
        defaults: UserDefaults = .standard,
        loadToken: @escaping LoadToken = { Keychain.standard.loadToken() },
        fetch: @escaping Fetch = { try await PoolClient.fetch(host: $0, token: $1) },
        autoRefresh: Bool = true
    ) {
        self.defaults = defaults
        self.loadToken = loadToken
        self.fetch = fetch
        if autoRefresh {
            startAutoRefresh()
        }
    }

    /// The loop task holds `self` strongly until stopAutoRefresh() cancels
    /// it. The macOS store lives for the whole app lifetime, so it never
    /// stops.
    public func startAutoRefresh() {
        loopTask?.cancel()
        loopTask = Task {
            while !Task.isCancelled {
                await refresh()
                // Interval is re-read every cycle so a settings change takes
                // effect after at most one stale sleep.
                let stored = defaults.double(forKey: Self.intervalKey)
                let interval = stored > 0 ? max(10, stored) : 60
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    public func stopAutoRefresh() {
        loopTask?.cancel()
        loopTask = nil
    }

    public func refreshNow() {
        Task { await refresh() }
    }

    public func refresh() async {
        if isRefreshing {
            rerunRequested = true
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        repeat {
            rerunRequested = false
            await fetchOnce()
        } while rerunRequested
    }

    private func fetchOnce() async {
        let host = (defaults.string(forKey: Self.hostKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let token = loadToken() ?? ""
        guard !host.isEmpty, !token.isEmpty else {
            state = .unconfigured
            return
        }
        do {
            let pool = try await fetch(host, token)
            state = .loaded(pool)
            lastUpdated = Date()
        } catch {
            let message = (error as? ShuntError)?.errorDescription ?? error.localizedDescription
            state = .failed(message)
        }
    }
}
