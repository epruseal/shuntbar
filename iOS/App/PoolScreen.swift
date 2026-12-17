import ShuntCore
import SwiftUI

/// The main screen: the account pool grouped by provider.
struct PoolScreen: View {
    let store: PoolStore
    @Binding var showsSettings: Bool

    var body: some View {
        content
            .navigationTitle("Shunt Pool")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showsSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.refreshNow()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(store.isRefreshing)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch store.state {
        case .unconfigured:
            ContentUnavailableView {
                Label("Not Configured", systemImage: "gearshape")
            } description: {
                Text("Enter the shunt server host, port and admin token.")
            } actions: {
                Button("Open Settings") { showsSettings = true }
                    .buttonStyle(.borderedProminent)
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Cannot Load the Pool", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { store.refreshNow() }
                    .buttonStyle(.borderedProminent)
                Button("Open Settings") { showsSettings = true }
            }
        case .loaded(let pool):
            List {
                ForEach(pool.providers, id: \.provider) { provider in
                    Section {
                        ForEach(provider.sortedAccounts, id: \.name) { account in
                            AccountRow(account: account)
                        }
                    } header: {
                        HStack(spacing: 6) {
                            Text(provider.provider)
                            if let auth = provider.auth {
                                Text(auth).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if let updated = store.lastUpdated {
                    Section {
                        EmptyView()
                    } footer: {
                        Text("Updated \(updated.formatted(date: .omitted, time: .standard))")
                    }
                }
            }
            .refreshable { await store.refresh() }
        }
    }
}

struct AccountRow: View {
    let account: Account

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(status.kind.color)
                    .frame(width: 8, height: 8)
                Text(account.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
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
                Spacer(minLength: 4)
                Text(status.text)
                    .font(.caption)
                    .foregroundStyle(status.kind.color)
                    .multilineTextAlignment(.trailing)
            }
            if let headroom = account.headroomSecs {
                Text("headroom \(PoolFormat.signedHours(headroom))")
                    .font(.caption)
                    .foregroundStyle(headroom < 0 ? .orange : .secondary)
                    .padding(.leading, 14)
            }
            ForEach(account.usageWindows, id: \.label) { window in
                WindowRow(window: window)
            }
            .padding(.leading, 14)
        }
        .padding(.vertical, 2)
    }

    private var status: AccountStatus { account.statusSummary }
}

/// One quota window: label, reset and percent on a line, the bar below.
/// The bar spans the row so long `quota_buckets` labels are not cut.
struct WindowRow: View {
    let window: UsageWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(window.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(PoolFormat.resetText(window.reset))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(window.utilization, format: .percent.precision(.fractionLength(0)))
                    .font(.caption.monospacedDigit())
                    .frame(minWidth: 36, alignment: .trailing)
            }
            UsageBar(fraction: window.utilization)
                .frame(height: 6)
        }
    }
}
