import Foundation
import Security
import ShuntCore
import WidgetKit

/// Settings that the app and the widget extension share.
///
/// Host and port live in the App Group defaults. The token lives in the
/// Keychain under the App Group as its access group, so the widget reads the
/// same item. The base URL built from host and port is also stored under
/// `PoolStore.hostKey`, so `PoolStore` and the widget use the same
/// `PoolClient.fetch(host:token:)` path as the macOS app.
enum SharedSettings {
    static let appGroup = "group.dev.shuntbar"
    static let hostKey = "serverHost"
    static let portKey = "serverPort"

    static let defaults = UserDefaults(suiteName: appGroup) ?? .standard

    /// AfterFirstUnlock lets the widget read the token while the device is
    /// locked.
    static let keychain = Keychain(
        accessGroup: appGroup,
        accessibility: kSecAttrAccessibleAfterFirstUnlock
    )

    static var host: String { defaults.string(forKey: hostKey) ?? "" }
    static var port: String { defaults.string(forKey: portKey) ?? "" }
    /// The URL that `PoolClient` gets, e.g. "http://rpi5-claw:3001".
    static var baseURL: String { defaults.string(forKey: PoolStore.hostKey) ?? "" }

    enum SaveError: LocalizedError, Equatable {
        case invalidAddress
        case keychain

        var errorDescription: String? {
            switch self {
            case .invalidAddress:
                return "Enter a host name or IP address and a port from 1 to 65535."
            case .keychain:
                return "The Keychain refused to store the token."
            }
        }
    }

    /// Validates and stores the three settings, then asks WidgetKit to
    /// reload the widget. The settings screen and the DEBUG launch seed both
    /// call this, so they take the same path.
    static func save(host: String, port: String, token: String) throws {
        guard let base = ServerAddress.baseURL(host: host, port: port) else {
            throw SaveError.invalidAddress
        }
        guard keychain.saveToken(token) else { throw SaveError.keychain }
        defaults.set(host.trimmingCharacters(in: .whitespacesAndNewlines), forKey: hostKey)
        defaults.set(port.trimmingCharacters(in: .whitespacesAndNewlines), forKey: portKey)
        defaults.set(base, forKey: PoolStore.hostKey)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
