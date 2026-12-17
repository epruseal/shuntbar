import Foundation

// Display rules that interpret the pool response. They live here, not in the
// app UIs, so the macOS and iOS apps read the server fields the same way.
// Colors stay in each UI; these types only name the state.

/// What an account status line means. Each UI maps it to a color.
public enum AccountStatusKind: Equatable, Sendable {
    case disabled
    /// The server rejected the account's credentials.
    case rejected
    /// Cooldown or near-quota labels are present.
    case warning
    case available
    /// The server has no state for the account yet.
    case unused
    case unavailable
}

/// A status line text plus its kind. The text always names the state, so a
/// UI never relies on color alone.
public struct AccountStatus: Equatable, Sendable {
    public let text: String
    public let kind: AccountStatusKind

    public init(text: String, kind: AccountStatusKind) {
        self.text = text
        self.kind = kind
    }
}

/// How full a quota window is.
public enum UsageLevel: Equatable, Sendable {
    case normal
    /// At or above 80%.
    case high
    /// At or above 100%.
    case exhausted

    public init(utilization: Double) {
        if utilization >= 1.0 {
            self = .exhausted
        } else if utilization >= 0.8 {
            self = .high
        } else {
            self = .normal
        }
    }
}

extension Account {
    public var statusSummary: AccountStatus {
        if disabled { return AccountStatus(text: "disabled", kind: .disabled) }
        var labels: [String] = []
        var kind = AccountStatusKind.warning
        if status == "rejected" {
            labels.append("rejected")
            kind = .rejected
        }
        if let cooldown = cooldownSecsRemaining, cooldown > 0 {
            labels.append("cooldown \(PoolFormat.shortDuration(cooldown))")
        }
        if let fable = cooldownFableSecsRemaining, fable > 0 {
            labels.append("fable cooldown \(PoolFormat.shortDuration(fable))")
        }
        if nearQuota {
            labels.append("near quota")
        }
        if labels.isEmpty {
            if available { return AccountStatus(text: "available", kind: .available) }
            if !hasState { return AccountStatus(text: "unused", kind: .unused) }
            return AccountStatus(text: "unavailable", kind: .unavailable)
        }
        return AccountStatus(text: labels.joined(separator: " / "), kind: kind)
    }
}

/// One quota window of an account that the server reported a utilization
/// for.
public struct UsageWindow: Equatable, Sendable {
    public let label: String
    /// Used fraction; 1.0 is full.
    public let utilization: Double
    /// Unix seconds, or nil when the server sent no reset time.
    public let reset: Int?

    public init(label: String, utilization: Double, reset: Int?) {
        self.label = label
        self.utilization = utilization
        self.reset = reset
    }
}

extension Account {
    /// The windows with a utilization, in display order: 5h, 7d, 7d Fable,
    /// then `quota_buckets` with their short labels.
    public var usageWindows: [UsageWindow] {
        var windows: [UsageWindow] = []
        func add(_ label: String, _ utilization: Double?, _ reset: Int?) {
            if let utilization {
                windows.append(UsageWindow(label: label, utilization: utilization, reset: reset))
            }
        }
        add("5h", utilization5h, reset5h)
        add("7d", utilization7d, reset7d)
        add("7d Fable", utilization7dOi, reset7dOi)
        for bucket in quotaBuckets ?? [] {
            add(PoolFormat.bucketLabel(bucket.label), bucket.utilization, bucket.resetEpoch)
        }
        return windows
    }

    /// The fullest window, for compact views that show one bar per account.
    /// The first one wins a tie.
    public var peakWindow: UsageWindow? {
        usageWindows.reduce(nil) { best, window in
            guard let best else { return window }
            return window.utilization > best.utilization ? window : best
        }
    }
}

extension ProviderPool {
    /// Accounts in selection order: priority, then name.
    public var sortedAccounts: [Account] {
        accounts.sorted {
            ($0.priority, $0.name) < ($1.priority, $1.name)
        }
    }
}

extension PoolResponse {
    /// Enabled accounts in display order: provider order, then selection
    /// order.
    public var enabledAccounts: [Account] {
        providers.flatMap { provider in
            provider.sortedAccounts.filter { !$0.disabled }
        }
    }

    /// Enabled accounts that have a usage window, fullest peak window first.
    /// Equal peaks keep the display order. The Lock Screen widget shows the
    /// first few of these.
    public var mostUsedAccounts: [Account] {
        enabledAccounts.enumerated()
            .compactMap { index, account in
                account.peakWindow.map { (index, account, $0.utilization) }
            }
            .sorted { ($1.2, $0.0) < ($0.2, $1.0) }
            .map(\.1)
    }
}

public enum PoolFormat {
    /// "45m", "2h 5m" or "3d 4h". Durations under a minute show as "1m".
    public static func shortDuration(_ seconds: Int) -> String {
        if seconds < 3600 { return "\(max(seconds, 60) / 60)m" }
        if seconds < 86400 { return "\(seconds / 3600)h \(seconds % 3600 / 60)m" }
        return "\(seconds / 86400)d \(seconds % 86400 / 3600)h"
    }

    /// Signed hours with one decimal, e.g. "+1.5h" or "-3.9h".
    public static func signedHours(_ seconds: Int) -> String {
        String(format: "%+.1fh", Double(seconds) / 3600)
    }

    /// The reset time plus the time left, e.g. "14:30 (2h 5m)". Uses the
    /// weekday when the reset is a day or more away. Empty when the server
    /// sent no reset time.
    public static func resetText(_ ts: Int?, now: Date = Date()) -> String {
        guard let ts else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        let remaining = date.timeIntervalSince(now)
        if remaining <= 0 { return "resetting" }
        let absolute: String
        if remaining < 86400 {
            absolute = date.formatted(date: .omitted, time: .shortened)
        } else {
            absolute = date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        }
        return "\(absolute) (\(shortDuration(Int(remaining))))"
    }

    /// "Claude + GPT Models · weekly" -> "Claude + GPT · weekly", so the
    /// label column stays narrow.
    public static func bucketLabel(_ label: String) -> String {
        label.replacingOccurrences(of: " Models", with: "")
    }
}

/// Display names for raw plan codes. ChatGPT accounts report the
/// `chatgpt_plan_type` claim verbatim; the names follow the Codex CLI status
/// line (openai/codex `codex-rs/tui/src/subscription.rs`). Bare "pro" is
/// left alone because Claude accounts use it too. Unknown codes fall back to
/// title case with underscores turned into spaces.
public func planDisplayName(_ plan: String) -> String {
    let known: [String: String] = [
        "prolite": "Pro 100",
        "promax": "Pro 500",
        "team": "Business",
        "self_serve_business_usage_based": "Business",
        "self_serve_business_prolite": "Business Premium",
        "enterprise_cbp_automation": "Enterprise (Automation)",
        "enterprise_cbp_usage_based": "Enterprise",
        "ent26": "Enterprise",
        "hc": "Enterprise",
        "edu_plus": "Edu Plus",
        "edu_pro": "Edu Pro",
        "sci_plus": "Sci Plus",
    ]
    if let name = known[plan.lowercased()] { return name }
    return plan.replacingOccurrences(of: "_", with: " ")
        .split(separator: " ")
        .map { $0.prefix(1).uppercased() + $0.dropFirst() }
        .joined(separator: " ")
}
