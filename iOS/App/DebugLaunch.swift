#if DEBUG
import Foundation
import SwiftUI
import WidgetKit

/// Simulator hooks for DEBUG builds only, so the app can be driven by
/// `xcrun simctl launch` without synthetic touches.
///
/// - `-ShuntbarScreen settings|widgets` opens that screen at launch.
/// - The environment variables `SHUNTBAR_SEED_HOST`, `SHUNTBAR_SEED_PORT` and
///   `SHUNTBAR_SEED_TOKEN` are saved through `SharedSettings.save`, the same
///   path as the Save button. Pass them with simctl's `SIMCTL_CHILD_` prefix
///   so the token never appears in a command line.
enum DebugLaunch {
    static var screen: String? {
        UserDefaults.standard.string(forKey: "ShuntbarScreen")
    }

    static func applySeed() {
        let env = ProcessInfo.processInfo.environment
        guard let host = env["SHUNTBAR_SEED_HOST"],
              let port = env["SHUNTBAR_SEED_PORT"],
              let token = env["SHUNTBAR_SEED_TOKEN"]
        else { return }
        do {
            try SharedSettings.save(host: host, port: port, token: token)
            print("shuntbar-seed: saved \(SharedSettings.baseURL)")
        } catch {
            print("shuntbar-seed: failed: \(error.localizedDescription)")
        }
    }
}

/// Draws the widget's small, medium and Lock Screen layouts with an entry from
/// `PoolLoader`, the same loader and view the widget extension uses. It
/// shows the error and unconfigured layouts without editing the home screen.
struct WidgetPreviewScreen: View {
    @State private var entry: PoolEntry?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                if let entry {
                    tile("systemSmall", entry: entry, family: .systemSmall, size: CGSize(width: 170, height: 170))
                    tile("systemMedium", entry: entry, family: .systemMedium, size: CGSize(width: 364, height: 170))
                    lockScreenTile(entry)
                } else {
                    ProgressView()
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .background(Color(red: 0.16, green: 0.30, blue: 0.45).ignoresSafeArea())
        .navigationTitle("Widget Preview")
        .task {
            entry = await PoolLoader.entry()
            print("shuntbar-widget-preview: \(describe(entry))")
        }
    }

    private func tile(_ name: String, entry: PoolEntry, family: WidgetFamily, size: CGSize) -> some View {
        VStack(spacing: 6) {
            PoolWidgetContent(entry: entry, family: family)
                .padding(16)
                .frame(width: size.width, height: size.height)
                // A real widget cuts content at its edge; show the same.
                .clipped()
                .background(.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            Text(name)
                .font(.caption)
                .foregroundStyle(.white)
        }
    }

    /// The Lock Screen size, drawn in one tint on a dark background as the
    /// Lock Screen does.
    private func lockScreenTile(_ entry: PoolEntry) -> some View {
        VStack(spacing: 6) {
            PoolWidgetContent(entry: entry, family: .accessoryRectangular)
                .foregroundStyle(.white)
                .frame(width: 170, height: 76)
                .clipped()
                .padding(8)
                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("accessoryRectangular")
                .font(.caption)
                .foregroundStyle(.white)
        }
    }

    private func describe(_ entry: PoolEntry?) -> String {
        switch entry?.content {
        case .loaded(let pool):
            let count = pool.providers.reduce(0) { $0 + $1.accounts.count }
            return "loaded \(pool.providers.count) providers, \(count) accounts"
        case .failed(let message): return "failed: \(message)"
        case .unconfigured: return "unconfigured"
        case nil: return "none"
        }
    }
}
#endif
