import AppKit
import ShuntCore
import SwiftUI

struct PoolView: View {
    let store: PoolStore
    /// Hidden when this view already lives in the standalone window.
    var showsWindowButton = true
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            Divider()
            switch store.state {
            case .unconfigured:
                unconfigured
            case .failed(let message):
                failed(message)
            case .loaded(let pool):
                providers(pool)
            }
        }
        .padding(12)
        .frame(width: 400)
        // Pin the height to the content. With a flexible height the
        // menu bar panel keeps an earlier, larger size and centers the
        // content in it, which leaves empty bands above and below.
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { store.refreshNow() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Shunt Pool").font(.headline)
            Spacer()
            if let updated = store.lastUpdated {
                Text(updated, style: .time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                store.refreshNow()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .disabled(store.isRefreshing)
            .help("Refresh now")
            if showsWindowButton {
                Button {
                    openWindow(id: "pool")
                    NSApp.activate(ignoringOtherApps: true)
                    closePopover()
                } label: {
                    Image(systemName: "macwindow")
                }
                .buttonStyle(.borderless)
                .help("Open as a window")
            }
            SettingsLink {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings")
            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.borderless)
            .help("Quit Shuntbar")
        }
        // The standalone window hands initial key focus to the first
        // control, which paints a focus ring on these icon-only buttons.
        .focusEffectDisabled()
    }

    private var unconfigured: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Set the shunt server URL and admin token to get started.")
                .foregroundStyle(.secondary)
            SettingsLink {
                Text("Open Settings")
            }
        }
        .padding(.vertical, 4)
    }

    private func failed(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
            Button("Retry") { store.refreshNow() }
        }
        .padding(.vertical, 4)
    }

    private func providers(_ pool: PoolResponse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(pool.providers, id: \.provider) { provider in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(provider.provider)
                            .font(.subheadline.weight(.semibold))
                        if let auth = provider.auth {
                            Text(auth)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(provider.sortedAccounts, id: \.name) { account in
                        AccountRow(account: account)
                    }
                }
            }
        }
    }

    private func closePopover() {
        dismiss()
        // Fallback for macOS versions where dismiss() is a no-op inside
        // MenuBarExtra content: close the status-bar panel directly.
        for window in NSApp.windows where window.className.contains("MenuBarExtraWindow") {
            window.close()
        }
    }
}

struct AccountRow: View {
    let account: Account

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                Text(account.name)
                    .font(.callout.weight(.medium))
                if let plan = account.plan {
                    Text(planDisplayName(plan))
                        .font(.caption2)
                        .padding(.vertical, 1)
                        .padding(.horizontal, 5)
                        .background(Color.secondary.opacity(0.15))
                        .clipShape(Capsule())
                        .foregroundStyle(.secondary)
                }
                Text("P\(account.priority)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let headroom = account.headroomSecs {
                    Text("headroom \(PoolFormat.signedHours(headroom))")
                        .font(.caption)
                        .foregroundStyle(headroom < 0 ? .orange : .secondary)
                }
                Spacer()
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(statusColor)
            }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 2) {
                windowRow("5h", account.utilization5h, account.reset5h)
                windowRow("7d", account.utilization7d, account.reset7d)
                windowRow("7d Fable", account.utilization7dOi, account.reset7dOi)
                ForEach(account.quotaBuckets ?? [], id: \.label) { bucket in
                    windowRow(PoolFormat.bucketLabel(bucket.label), bucket.utilization, bucket.resetEpoch)
                }
            }
            .padding(.leading, 14)
        }
    }

    @ViewBuilder
    private func windowRow(_ label: String, _ utilization: Double?, _ reset: Int?) -> some View {
        if let utilization {
            GridRow {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                UsageBar(fraction: utilization, color: barColor(utilization))
                    .frame(width: 110, height: 6)
                Text(utilization, format: .percent.precision(.fractionLength(0)))
                    .font(.caption.monospacedDigit())
                    .gridColumnAlignment(.trailing)
                Text(PoolFormat.resetText(reset))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusText: String { account.statusSummary.text }

    private var statusColor: Color {
        switch account.statusSummary.kind {
        case .disabled, .unused: return .gray
        case .rejected: return .red
        case .warning, .unavailable: return .orange
        case .available: return .green
        }
    }

    private func barColor(_ utilization: Double) -> Color {
        switch UsageLevel(utilization: utilization) {
        case .exhausted: return .red
        case .high: return .orange
        case .normal: return .accentColor
        }
    }
}

/// A plain capsule meter. ProgressView drops its tint and draws in the
/// inactive gray whenever its window is not key, so a full red bar in the
/// popover or a background window reads like an empty track.
struct UsageBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(color)
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
        }
        .accessibilityElement()
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}
