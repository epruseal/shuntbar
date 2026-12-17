import XCTest
import ShuntCore

final class PoolFormatTests: XCTestCase {
    /// Builds an account from wire JSON. The required keys get neutral
    /// defaults; `fields` overrides or adds keys.
    private func account(_ fields: [String: Any] = [:]) throws -> Account {
        var json: [String: Any] = [
            "name": "a", "priority": 100, "disabled": false, "available": true,
            "near_quota": false, "has_state": true,
        ]
        json.merge(fields) { _, new in new }
        let data = try JSONSerialization.data(withJSONObject: json)
        return try JSONDecoder().decode(Account.self, from: data)
    }

    func testPlanDisplayNames() {
        XCTAssertEqual(planDisplayName("self_serve_business_prolite"), "Business Premium")
        XCTAssertEqual(planDisplayName("prolite"), "Pro 100")
        XCTAssertEqual(planDisplayName("pro"), "Pro")
        XCTAssertEqual(planDisplayName("max 20x"), "Max 20x")
        XCTAssertEqual(planDisplayName("some_new_plan"), "Some New Plan")
    }

    func testStatusWithoutLabels() throws {
        XCTAssertEqual(
            try account().statusSummary,
            AccountStatus(text: "available", kind: .available)
        )
        XCTAssertEqual(
            try account(["available": false, "has_state": false]).statusSummary,
            AccountStatus(text: "unused", kind: .unused)
        )
        XCTAssertEqual(
            try account(["available": false]).statusSummary,
            AccountStatus(text: "unavailable", kind: .unavailable)
        )
    }

    func testDisabledWinsOverEveryOtherState() throws {
        let status = try account([
            "disabled": true, "status": "rejected", "near_quota": true,
            "cooldown_secs_remaining": 600,
        ]).statusSummary
        XCTAssertEqual(status, AccountStatus(text: "disabled", kind: .disabled))
    }

    func testStatusLabelsJoinInOrder() throws {
        let status = try account([
            "available": false, "status": "rejected", "near_quota": true,
            "cooldown_secs_remaining": 2151, "cooldown_fable_secs_remaining": 30,
        ]).statusSummary
        XCTAssertEqual(
            status,
            AccountStatus(
                text: "rejected / cooldown 35m / fable cooldown 1m / near quota",
                kind: .rejected
            )
        )
    }

    func testCooldownAndNearQuotaWithoutRejectionAreWarnings() throws {
        XCTAssertEqual(
            try account(["cooldown_secs_remaining": 7500]).statusSummary,
            AccountStatus(text: "cooldown 2h 5m", kind: .warning)
        )
        XCTAssertEqual(
            try account(["near_quota": true]).statusSummary,
            AccountStatus(text: "near quota", kind: .warning)
        )
        // A zero cooldown is no cooldown.
        XCTAssertEqual(
            try account(["cooldown_secs_remaining": 0]).statusSummary.kind,
            .available
        )
    }

    func testUsageLevelThresholds() {
        XCTAssertEqual(UsageLevel(utilization: 0), .normal)
        XCTAssertEqual(UsageLevel(utilization: 0.79), .normal)
        XCTAssertEqual(UsageLevel(utilization: 0.8), .high)
        XCTAssertEqual(UsageLevel(utilization: 0.99), .high)
        XCTAssertEqual(UsageLevel(utilization: 1.0), .exhausted)
        XCTAssertEqual(UsageLevel(utilization: 1.2), .exhausted)
    }

    func testShortDuration() {
        XCTAssertEqual(PoolFormat.shortDuration(5), "1m")
        XCTAssertEqual(PoolFormat.shortDuration(2151), "35m")
        XCTAssertEqual(PoolFormat.shortDuration(3600), "1h 0m")
        XCTAssertEqual(PoolFormat.shortDuration(7500), "2h 5m")
        XCTAssertEqual(PoolFormat.shortDuration(86400 * 3 + 3600 * 4 + 59), "3d 4h")
    }

    func testSignedHours() {
        XCTAssertEqual(PoolFormat.signedHours(5400), "+1.5h")
        XCTAssertEqual(PoolFormat.signedHours(-13922), "-3.9h")
    }

    func testResetText() {
        let now = Date(timeIntervalSince1970: 1_787_200_000)
        let base = Int(now.timeIntervalSince1970)
        XCTAssertEqual(PoolFormat.resetText(nil, now: now), "")
        XCTAssertEqual(PoolFormat.resetText(base, now: now), "resetting")
        XCTAssertEqual(PoolFormat.resetText(base - 60, now: now), "resetting")
        // The clock part depends on the locale, so check the remaining part.
        XCTAssertTrue(PoolFormat.resetText(base + 7500, now: now).hasSuffix(" (2h 5m)"))
        XCTAssertTrue(PoolFormat.resetText(base + 86400 * 2, now: now).hasSuffix(" (2d 0h)"))
    }

    func testBucketLabelDropsModels() {
        XCTAssertEqual(
            PoolFormat.bucketLabel("Claude + GPT Models · weekly"),
            "Claude + GPT · weekly"
        )
        XCTAssertEqual(PoolFormat.bucketLabel("Gemini · 5h"), "Gemini · 5h")
    }

    func testSortedAccountsByPriorityThenName() throws {
        let json = """
        {"provider":"anthropic","auth":null,"accounts":[
            {"name":"c","priority":100,"disabled":false,"available":true,"near_quota":false,"has_state":true},
            {"name":"b","priority":50,"disabled":false,"available":true,"near_quota":false,"has_state":true},
            {"name":"a","priority":100,"disabled":false,"available":true,"near_quota":false,"has_state":true}
        ]}
        """
        let provider = try JSONDecoder().decode(ProviderPool.self, from: Data(json.utf8))
        XCTAssertEqual(provider.sortedAccounts.map(\.name), ["b", "a", "c"])
    }

    func testUsageWindowsOrderAndSkipMissing() throws {
        let a = try account([
            "utilization_5h": 0.25, "reset_5h": 100,
            "utilization_7d_oi": 0.5,
            "quota_buckets": [
                ["label": "Claude + GPT Models \u{00B7} weekly", "remaining": 0.25, "reset_time": "1970-01-01T00:01:40Z"],
                ["label": "Gemini Models \u{00B7} 5h"],
            ],
        ])
        XCTAssertEqual(a.usageWindows, [
            UsageWindow(label: "5h", utilization: 0.25, reset: 100),
            UsageWindow(label: "7d Fable", utilization: 0.5, reset: nil),
            UsageWindow(label: "Claude + GPT \u{00B7} weekly", utilization: 0.75, reset: 100),
        ])
        XCTAssertEqual(a.peakWindow?.label, "Claude + GPT \u{00B7} weekly")
    }

    func testPeakWindowTieKeepsFirstAndEmptyIsNil() throws {
        let a = try account(["utilization_5h": 0.4, "utilization_7d": 0.4])
        XCTAssertEqual(a.peakWindow?.label, "5h")
        XCTAssertNil(try account().peakWindow)
    }

    func testMostUsedAccountsOrder() throws {
        func row(_ name: String, _ priority: Int, _ extra: String = "") -> String {
            """
            {"name":"\(name)","priority":\(priority),"disabled":false,"available":true,\
            "near_quota":false,"has_state":true\(extra)}
            """
        }
        let json = """
        {"providers":[
          {"provider":"anthropic","auth":null,"accounts":[
            \(row("low", 1, ",\"utilization_5h\":0.1")),
            \(row("tieB", 3, ",\"utilization_7d\":0.5")),
            \(row("tieA", 2, ",\"utilization_5h\":0.5,\"utilization_7d\":0.2")),
            {"name":"off","priority":4,"disabled":true,"available":false,"near_quota":false,
             "has_state":true,"utilization_5h":0.99},
            \(row("none", 5))
          ]},
          {"provider":"codex","auth":null,"accounts":[
            \(row("high", 1, ",\"utilization_7d\":0.9")),
            \(row("tieC", 2, ",\"utilization_5h\":0.5"))
          ]}
        ]}
        """
        let pool = try JSONDecoder().decode(PoolResponse.self, from: Data(json.utf8))
        // Disabled "off" and window-less "none" drop out. Equal peaks keep
        // provider order, then selection order.
        XCTAssertEqual(pool.mostUsedAccounts.map(\.name), ["high", "tieA", "tieB", "tieC", "low"])
        XCTAssertEqual(pool.enabledAccounts.map(\.name), ["low", "tieA", "tieB", "none", "high", "tieC"])
    }

    func testMostUsedAccountsEmpty() throws {
        let json = """
        {"providers":[{"provider":"anthropic","auth":null,"accounts":[
          {"name":"a","priority":1,"disabled":false,"available":true,"near_quota":false,"has_state":false}
        ]}]}
        """
        let pool = try JSONDecoder().decode(PoolResponse.self, from: Data(json.utf8))
        XCTAssertEqual(pool.enabledAccounts.count, 1)
        XCTAssertTrue(pool.mostUsedAccounts.isEmpty)
    }
}
