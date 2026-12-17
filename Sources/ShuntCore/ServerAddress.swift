import Foundation

/// Builds the server base URL from a separate host and port, as the iOS
/// settings screen asks for them in two fields. The macOS app takes the full
/// URL in one field and does not use this type.
public enum ServerAddress {
    /// The port as a number, or nil when it is not an integer in 1...65535.
    public static func port(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed), (1...65535).contains(value) else { return nil }
        return value
    }

    /// Returns a base URL such as "http://rpi5-claw:3001", or nil when the
    /// input cannot form an http(s) URL.
    ///
    /// - A host without a scheme gets "http://", because self-hosted shunt
    ///   servers are commonly plain HTTP on a LAN.
    /// - A host with a scheme keeps it, and any path it has.
    /// - An empty port keeps the scheme's default port. A port that is not
    ///   in 1...65535 is an error.
    /// - A bare IPv6 address gets brackets.
    public static func baseURL(host: String, port portText: String) -> String? {
        var raw = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if !raw.contains("://") {
            if raw.filter({ $0 == ":" }).count > 1, !raw.hasPrefix("[") {
                raw = "[\(raw)]"
            }
            raw = "http://" + raw
        }
        guard var components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let parsedHost = components.host, !parsedHost.isEmpty
        else { return nil }

        let trimmedPort = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPort.isEmpty {
            guard let port = port(trimmedPort) else { return nil }
            components.port = port
        }
        components.scheme = scheme
        while components.path.hasSuffix("/") { components.path.removeLast() }
        guard let url = components.string,
              PoolClient.poolURL(host: url) != nil
        else { return nil }
        return url
    }
}
