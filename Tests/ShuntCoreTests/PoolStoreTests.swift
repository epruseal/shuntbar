import XCTest
import ShuntCore

/// Records fetch calls and returns canned results, in order.
private final class FakeServer: @unchecked Sendable {
    private let lock = NSLock()
    private var results: [Result<PoolResponse, Error>]
    private var _calls: [(host: String, token: String)] = []
    /// When set, each fetch waits for this many gate openings first.
    private var gate: AsyncStream<Void>.Iterator?
    private let gateContinuation: AsyncStream<Void>.Continuation?

    init(_ results: [Result<PoolResponse, Error>], gated: Bool = false) {
        self.results = results
        if gated {
            let (stream, continuation) = AsyncStream<Void>.makeStream()
            gate = stream.makeAsyncIterator()
            gateContinuation = continuation
        } else {
            gateContinuation = nil
        }
    }

    var calls: [(host: String, token: String)] {
        lock.withLock { _calls }
    }

    func open() { gateContinuation?.yield() }

    func fetch(host: String, token: String) async throws -> PoolResponse {
        lock.withLock { _calls.append((host, token)) }
        if var iterator = lock.withLock({ gate }) {
            _ = await iterator.next()
            lock.withLock { gate = iterator }
        }
        let result = lock.withLock { results.isEmpty ? nil : results.removeFirst() }
        return try XCTUnwrap(result).get()
    }
}

@MainActor
final class PoolStoreTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "ShuntCoreTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func pool(_ json: String) throws -> PoolResponse {
        try JSONDecoder().decode(PoolResponse.self, from: Data(json.utf8))
    }

    private func store(token: String?, server: FakeServer) -> PoolStore {
        PoolStore(
            defaults: defaults,
            loadToken: { token },
            fetch: { try await server.fetch(host: $0, token: $1) },
            autoRefresh: false
        )
    }

    private let healthy = """
    {"providers":[{"provider":"anthropic","auth":null,"accounts":[
        {"name":"a","priority":100,"disabled":false,"available":false,"near_quota":false,"has_state":true},
        {"name":"b","priority":100,"disabled":false,"available":true,"near_quota":false,"has_state":true}
    ]},{"provider":"empty","auth":null,"accounts":[]}]}
    """

    private let exhausted = """
    {"providers":[{"provider":"codex","auth":null,"accounts":[
        {"name":"a","priority":100,"disabled":false,"available":false,"near_quota":true,"has_state":true}
    ]}]}
    """

    func testSettingsKeysAreUnchanged() {
        // The macOS app has stored its settings under these keys since 0.1.
        XCTAssertEqual(PoolStore.hostKey, "host")
        XCTAssertEqual(PoolStore.intervalKey, "refreshInterval")
    }

    func testUnconfiguredWithoutHostOrToken() async {
        let server = FakeServer([])
        let noHost = store(token: "t", server: server)
        await noHost.refresh()
        XCTAssertEqual(noHost.state, .unconfigured)
        XCTAssertTrue(noHost.hasProblem)

        defaults.set("  ", forKey: PoolStore.hostKey)
        await noHost.refresh()
        XCTAssertEqual(noHost.state, .unconfigured)

        defaults.set("http://h:1", forKey: PoolStore.hostKey)
        let noToken = store(token: nil, server: server)
        await noToken.refresh()
        XCTAssertEqual(noToken.state, .unconfigured)
        let emptyToken = store(token: "", server: server)
        await emptyToken.refresh()
        XCTAssertEqual(emptyToken.state, .unconfigured)

        XCTAssertTrue(server.calls.isEmpty)
        XCTAssertNil(noToken.lastUpdated)
    }

    func testLoadsPoolWithTrimmedHost() async throws {
        defaults.set(" http://h:1 \n", forKey: PoolStore.hostKey)
        let expected = try pool(healthy)
        let server = FakeServer([.success(expected)])
        let store = store(token: "secret", server: server)
        await store.refresh()
        XCTAssertEqual(store.state, .loaded(expected))
        XCTAssertNotNil(store.lastUpdated)
        XCTAssertFalse(store.isRefreshing)
        // One unavailable account and one empty provider are not a problem.
        XCTAssertFalse(store.hasProblem)
        XCTAssertEqual(server.calls.map(\.host), ["http://h:1"])
        XCTAssertEqual(server.calls.map(\.token), ["secret"])
    }

    func testProblemWhenAProviderHasNoAvailableAccount() async throws {
        defaults.set("http://h:1", forKey: PoolStore.hostKey)
        let server = FakeServer([.success(try pool(exhausted))])
        let store = store(token: "t", server: server)
        await store.refresh()
        XCTAssertTrue(store.hasProblem)
    }

    func testFailureMessages() async throws {
        defaults.set("http://h:1", forKey: PoolStore.hostKey)
        let server = FakeServer([
            .failure(ShuntError.tokenRejected),
            .failure(URLError(.timedOut)),
        ])
        let store = store(token: "t", server: server)
        await store.refresh()
        XCTAssertEqual(store.state, .failed("Admin token rejected (HTTP 401/403)."))
        XCTAssertTrue(store.hasProblem)
        await store.refresh()
        XCTAssertEqual(store.state, .failed(URLError(.timedOut).localizedDescription))
    }

    func testRefreshDuringFetchRunsOnceMore() async throws {
        defaults.set("http://h:1", forKey: PoolStore.hostKey)
        let first = try pool(healthy)
        let second = try pool(exhausted)
        let server = FakeServer([.success(first), .success(second)], gated: true)
        let store = store(token: "t", server: server)

        let running = Task { await store.refresh() }
        while server.calls.isEmpty { await Task.yield() }
        XCTAssertTrue(store.isRefreshing)
        // Settings changed mid-fetch: this call must not be dropped.
        await store.refresh()
        server.open()
        server.open()
        await running.value

        XCTAssertEqual(server.calls.count, 2)
        XCTAssertEqual(store.state, .loaded(second))
        XCTAssertFalse(store.isRefreshing)
    }

    func testAutoRefreshFetchesUntilStopped() async throws {
        defaults.set("http://h:1", forKey: PoolStore.hostKey)
        let server = FakeServer([.success(try pool(healthy))])
        let store = PoolStore(
            defaults: defaults,
            loadToken: { "t" },
            fetch: { try await server.fetch(host: $0, token: $1) }
        )
        defer { store.stopAutoRefresh() }
        while store.lastUpdated == nil { await Task.yield() }
        XCTAssertEqual(store.state, .loaded(try pool(healthy)))
        store.stopAutoRefresh()
        XCTAssertEqual(server.calls.count, 1)
    }
}
