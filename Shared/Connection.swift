import Foundation
import VaultwardenAPI

/// How to reach servers — trusted CAs, extra headers, device id — shared by the app and the AutoFill
/// extension through the App Group, so a passkey saved from Safari goes through the same proxy/CA setup.
enum Connection {
    nonisolated(unsafe) static let defaults = UserDefaults(suiteName: AccountStore.appGroup) ?? .standard
    private static let systemSession = ServerTrust(certificates: []).makeSession()

    /// PEM/DER certificates (public). Falls back to the app's own defaults from before they were shared.
    static var trustedCAs: [Data] {
        get { defaults.array(forKey: "trustedCAs") as? [Data] ?? UserDefaults.standard.array(forKey: "trustedCAs") as? [Data] ?? [] }
        set { defaults.set(newValue, forKey: "trustedCAs") }
    }

    static var deviceIdentifier: String {
        if let id = defaults.string(forKey: "deviceIdentifier") ?? UserDefaults.standard.string(forKey: "deviceIdentifier") {
            defaults.set(id, forKey: "deviceIdentifier")
            return id
        }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: "deviceIdentifier")
        return id
    }

    static func makeSession(environment: ServerEnvironment? = nil) -> URLSession {
        let cas = trustedCAs
        guard !cas.isEmpty else { return systemSession }
        let saved = AccountStore.accounts().compactMap(\.environment)
        let environments = saved + [environment].compactMap { $0 }
        let hosts = Set(environments.filter { !$0.isOfficialCloud }.flatMap { server in
            [server.apiURL, server.identityURL, server.notificationsURL, server.iconsURL].compactMap { $0?.host()?.lowercased() }
        })
        return ServerTrust(certificates: cas, allowedHosts: hosts).makeSession()
    }

    /// A client for `environment` with the user's extra headers and trusted CAs applied.
    static func makeClient(_ environment: ServerEnvironment) -> VaultClient {
        VaultClient(environment: environment, deviceIdentifier: deviceIdentifier,
                    scopedHeaders: HeaderStore.dictionary, session: makeSession(environment: environment))
    }
}

/// An extra HTTP header scoped to an explicitly selected server origin.
struct CustomHeader: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var value: String
    var serverAddress: String? = nil
}

/// Stores custom headers as one Keychain item, since values are often credentials.
enum HeaderStore {
    private static let service = "com.spire.echo.headers"
    private static let legacyOriginKey = "extraHeadersLegacyOrigin"

    static var defaultServerAddress: String {
        let origins = Set(AccountStore.accounts().compactMap(\.environment)
            .filter { !$0.isOfficialCloud }
            .flatMap { [ServerEnvironment.requestOrigin($0.apiURL), ServerEnvironment.requestOrigin($0.identityURL)].compactMap { $0 } })
        return origins.count == 1 ? (origins.first ?? "") : ""
    }

    static func load() -> [CustomHeader] {
        var headers = Keychain.read(service: service).flatMap { try? JSONDecoder().decode([CustomHeader].self, from: $0) } ?? []
        // Older headers were global. Bind them once only if the existing account has an unambiguous origin.
        if headers.contains(where: { $0.serverAddress == nil }) {
            let origin = Connection.defaults.string(forKey: legacyOriginKey) ?? defaultServerAddress
            if !origin.isEmpty { Connection.defaults.set(origin, forKey: legacyOriginKey) }
            for index in headers.indices where headers[index].serverAddress == nil {
                headers[index].serverAddress = origin
            }
        }
        return headers
    }

    static func save(_ headers: [CustomHeader]) {
        let clean = headers.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        if !clean.isEmpty, let data = try? JSONEncoder().encode(clean) { Keychain.write(data, service: service) } else { Keychain.delete(service: service) }
    }

    static var dictionary: [String: [String: String]] {
        var result: [String: [String: String]] = [:]
        let headerCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$%&'*+-.^`_|~")
        for header in load() {
            guard let address = header.serverAddress,
                  let url = ServerEnvironment.parseServerURL(address),
                  ServerEnvironment.isAllowedServerURL(url),
                  let origin = ServerEnvironment.requestOrigin(url) else { continue }
            let name = header.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !name.isEmpty, name.unicodeScalars.allSatisfy(headerCharacters.contains),
                  !header.value.isEmpty, !header.value.unicodeScalars.contains(where: { $0.value == 0 || $0.value == 10 || $0.value == 13 }) else { continue }
            result[origin, default: [:]][name] = header.value
        }
        return result
    }
}
