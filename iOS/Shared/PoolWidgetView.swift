import ShuntCore
import SwiftUI
import WidgetKit

/// The widget body for one entry and size. The family is a parameter, not
/// read from the environment, so the app's DEBUG preview can draw both
/// sizes with the same view.
struct PoolWidgetContent: View {
    let entry: PoolEntry
    let family: WidgetFamily

    var body: some View {
        if family == .accessoryRectangular {
            LockScreenPoolContent(entry: entry)
        } else {
            homeScreenBody
        }
    }

    private var homeScreenBody: some View {
        VStack(alignment: .leading, spacing: 4) {
            header(hidden: hiddenCount)
            switch entry.content {
            case .unconfigured:
                message("Open Shuntbar and enter the host, port and token.", icon: "gearshape")
            case .failed(let text):
                message(text, icon: "exclamationmark.triangle")
            case .loaded(let pool):
                accounts(pool)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The "+N more" count sits in the header so it costs no row.
    private func header(hidden: Int) -> some View {
        HStack(spacing: 4) {
            Text("Shunt").font(.caption.weight(.semibold))
            if hidden > 0 {
                Text("+\(hidden) more")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(entry.date, style: .time)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func message(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.top, 4)
    }

    /// Rows that fit the family's height with the default text size.
    private var rowLimit: Int { family == .systemSmall ? 4 : 5 }

    private var hiddenCount: Int {
        guard case .loaded(let pool) = entry.content else { return 0 }
        return max(pool.enabledAccounts.count - rowLimit, 0)
    }

    @ViewBuilder
    private func accounts(_ pool: PoolResponse) -> some View {
        let all = pool.enabledAccounts
        let shown = all.prefix(rowLimit)
        VStack(alignment: .leading, spacing: family == .systemSmall ? 5 : 4) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, account in
                if family == .systemSmall {
                    smallRow(account)
                } else {
                    mediumRow(account)
                }
            }
            if all.isEmpty {
                message("No enabled accounts.", icon: "person.slash")
            }
        }
    }

    /// Name over the fullest window's bar.
    private func smallRow(_ account: Account) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 3) {
                statusDot(account)
                Text(account.name)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let peak = account.peakWindow {
                    percent(peak.utilization)
                }
            }
            if let peak = account.peakWindow {
                UsageBar(fraction: peak.utilization).frame(height: 4)
            }
        }
    }

    /// Name, then the first two windows.
    private func mediumRow(_ account: Account) -> some View {
        HStack(spacing: 6) {
            statusDot(account)
            Text(account.name)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
                .frame(width: 92, alignment: .leading)
            let windows = Array(account.usageWindows.prefix(2))
            ForEach(0..<2, id: \.self) { index in
                if index < windows.count {
                    windowCell(windows[index])
                } else {
                    Spacer().frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func windowCell(_ window: UsageWindow) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 2) {
                Text(window.label)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    // Bucket labels share a long prefix ("Claude + GPT ·
                    // weekly"), so keep both ends visible.
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                percent(window.utilization)
            }
            UsageBar(fraction: window.utilization).frame(height: 4)
        }
        .frame(maxWidth: .infinity)
    }

    private func percent(_ value: Double) -> some View {
        Text(value, format: .percent.precision(.fractionLength(0)))
            .font(.caption2.monospacedDigit())
    }

    private func statusDot(_ account: Account) -> some View {
        Circle()
            .fill(account.statusSummary.kind.color)
            .frame(width: 6, height: 6)
            .accessibilityLabel(account.statusSummary.text)
    }
}

/// The Lock Screen (`accessoryRectangular`) body. The Lock Screen draws
/// widgets in a single tint, so nothing here depends on color: the bars use
/// the foreground style and opacity only, and there are no status dots.
struct LockScreenPoolContent: View {
    let entry: PoolEntry

    /// The most rows under the header. The Lock Screen can use a larger
    /// text size, so the view drops to fewer rows when these do not fit.
    static let rowLimit = 3

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach((1...Self.rowLimit).reversed(), id: \.self) { rows in
                content(rows: rows)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func content(rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            switch entry.content {
            case .unconfigured:
                header(hidden: 0)
                note("Set up in Shuntbar")
            case .failed(let text):
                header(hidden: 0)
                note(text)
            case .loaded(let pool):
                let ranked = pool.mostUsedAccounts
                header(hidden: max(ranked.count - rows, 0))
                if ranked.isEmpty {
                    note("No usage data")
                } else {
                    ForEach(Array(ranked.prefix(rows).enumerated()), id: \.offset) { _, account in
                        row(account)
                    }
                }
            }
        }
    }

    private func header(hidden: Int) -> some View {
        HStack(spacing: 3) {
            Text("Shunt").fontWeight(.bold)
            if hidden > 0 {
                Text("+\(hidden)")
            }
            Spacer(minLength: 0)
            Text(entry.date, style: .time)
        }
        .font(.caption2)
        .lineLimit(1)
        .widgetAccentable()
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }

    private func row(_ account: Account) -> some View {
        let fraction = account.peakWindow?.utilization ?? 0
        return HStack(spacing: 4) {
            Text(account.name)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            MonochromeBar(fraction: fraction)
                .frame(width: 26, height: 4)
            // The hidden "100%" reserves the widest value, so the bars of
            // all rows line up.
            ZStack(alignment: .trailing) {
                Text("100%").hidden()
                Text(fraction, format: .percent.precision(.fractionLength(0)))
            }
            .monospacedDigit()
            .fixedSize()
        }
        .font(.caption2)
    }
}

/// A meter drawn with the foreground style only, for the tinted Lock Screen.
struct MonochromeBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.25))
                Capsule()
                    .fill(.primary)
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
        }
        .accessibilityElement()
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}
