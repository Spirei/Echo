import Darwin
import Foundation

/// Per-service URLs for a self-hosted server ("Custom environment"). Any empty one is derived like the
/// official clients do: base + suffix, else web vault + suffix.
public struct CustomURLs: Sendable, Hashable, Codable {
    public var base: URL?
    public var webVault: URL?
    public var api: URL?
    public var identity: URL?
    public var icons: URL?
    public var notifications: URL?

    public init(base: URL? = nil, webVault: URL? = nil, api: URL? = nil, identity: URL? = nil,
                icons: URL? = nil, notifications: URL? = nil) {
        self.base = base; self.webVault = webVault; self.api = api
        self.identity = identity; self.icons = icons; self.notifications = notifications
    }

    /// Explicit URL, else base + suffix, else web vault + suffix.
    func resolve(_ explicit: URL?, suffix: String) -> URL? {
        if let explicit { return explicit.appendingSlash }
        if let root = base ?? webVault { return root.appendingSlash.appending(path: suffix + "/") }
        return nil
    }

    public var isUsable: Bool {
        guard resolve(api, suffix: "api") != nil, resolve(identity, suffix: "identity") != nil else { return false }
        return [base, webVault, api, identity, icons, notifications].compactMap { $0 }.allSatisfy(ServerEnvironment.isAllowedServerURL)
    }
}

/// Where an account lives: the official Bitwarden cloud or a self-hosted (Vaultwarden) server.
public enum ServerEnvironment: Sendable, Hashable, Codable {
    case bitwardenUS
    case bitwardenEU
    case selfHosted(URL)
    /// Self-hosted with some services on their own URLs.
    case custom(CustomURLs)

    /// Use the same normalization for typed addresses and addresses saved by earlier versions.
    public static func parseServerURL(_ text: String) -> URL? {
        var address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while address.hasSuffix("/") { address.removeLast() }
        guard !address.isEmpty else { return nil }
        if !address.contains("://") {
            let lower = address.lowercased()
            if lower.hasPrefix("http:") || lower.hasPrefix("https:") { return nil }
            address = "https://" + address
        }
        guard let url = URL(string: address),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(), !host.isEmpty,
              url.user() == nil, url.password() == nil, url.query() == nil, url.fragment() == nil else { return nil }
        return url
    }

    /// The scheme, host and effective port form the boundary for credentials and custom headers.
    public static func requestOrigin(_ url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host()?.lowercased(), !host.isEmpty,
              url.user() == nil, url.password() == nil else { return nil }
        let port = url.port ?? (scheme == "https" ? 443 : 80)
        guard var origin = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let encodedHost = origin.percentEncodedHost else { return nil }
        origin.scheme = scheme
        // Reuse the parsed host representation so bracketed IPv6 literals retain their brackets.
        origin.percentEncodedHost = encodedHost.lowercased()
        origin.port = port == (scheme == "https" ? 443 : 80) ? nil : port
        origin.path = ""
        origin.query = nil
        origin.fragment = nil
        return origin.url?.absoluteString
    }

    /// Allow plain HTTP only for the local-network endpoints supported by Echo.
    public static func isAllowedServerURL(_ url: URL) -> Bool {
        guard requestOrigin(url) != nil, url.query() == nil, url.fragment() == nil else { return false }
        return url.scheme?.lowercased() == "https" || isLocalHost(url.host() ?? "")
    }

    public static func isLocalHost(_ value: String) -> Bool {
        let host = value.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host.contains(":") {
            var address = in6_addr()
            let literal = String(host.split(separator: "%", maxSplits: 1)[0])
            guard inet_pton(AF_INET6, literal, &address) == 1 else { return false }
            return withUnsafeBytes(of: &address) { bytes in
                let local = (bytes[0] & 0xfe) == 0xfc || (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80)
                let loopback = bytes.prefix(15).allSatisfy { $0 == 0 } && bytes[15] == 1
                return local || loopback
            }
        }
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".lan")
            || host.hasSuffix(".home.arpa") || host.hasSuffix(".internal") { return true }
        var address = in_addr()
        if inet_pton(AF_INET, host, &address) == 1 {
            return withUnsafeBytes(of: &address) { bytes in
                bytes[0] == 10 || bytes[0] == 127 || (bytes[0] == 192 && bytes[1] == 168)
                || (bytes[0] == 169 && bytes[1] == 254) || (bytes[0] == 172 && (16...31).contains(bytes[1]))
            }
        }
        return !host.isEmpty && !host.contains(".") && host.first?.isLetter == true
    }

    public var apiURL: URL {
        switch self {
        case .bitwardenUS: URL(string: "https://api.bitwarden.com/")!
        case .bitwardenEU: URL(string: "https://api.bitwarden.eu/")!
        case .selfHosted(let base): base.appendingSlash.appending(path: "api/")
        case .custom(let urls): urls.resolve(urls.api, suffix: "api") ?? URL(string: "https://invalid.invalid/")!
        }
    }

    public var identityURL: URL {
        switch self {
        case .bitwardenUS: URL(string: "https://identity.bitwarden.com/")!
        case .bitwardenEU: URL(string: "https://identity.bitwarden.eu/")!
        case .selfHosted(let base): base.appendingSlash.appending(path: "identity/")
        case .custom(let urls): urls.resolve(urls.identity, suffix: "identity") ?? URL(string: "https://invalid.invalid/")!
        }
    }

    /// Icon service root: `<iconsURL>/<domain>/icon.png`.
    public var iconsURL: URL? {
        switch self {
        case .bitwardenUS, .bitwardenEU: URL(string: "https://icons.bitwarden.net/")
        case .selfHosted(let base): base.appendingSlash.appending(path: "icons/")
        case .custom(let urls): urls.resolve(urls.icons, suffix: "icons")
        }
    }

    public var isOfficialCloud: Bool {
        switch self {
        case .bitwardenUS, .bitwardenEU: true
        case .selfHosted, .custom: false
        }
    }

    /// Short label for UI, e.g. "bitwarden.com" or "vault.home.arpa".
    public var displayHost: String {
        switch self {
        case .bitwardenUS: "bitwarden.com"
        case .bitwardenEU: "bitwarden.eu"
        case .selfHosted(let base): base.host() ?? base.absoluteString
        case .custom(let urls): (urls.webVault ?? urls.base ?? urls.api)?.host() ?? "custom"
        }
    }
}
