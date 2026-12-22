import TriCrypto
import Foundation
import VaultwardenAPI

// Shared by the app and the AutoFill extension.

struct VaultItem: Identifiable, Hashable, Sendable {
    enum Kind: Int, Sendable {
        case unsupported = 0, login = 1, note = 2, card = 3, identity = 4, sshKey = 5
        case bankAccount = 6, driversLicense = 7, passport = 8
    }

    let id: String
    /// Which saved account this item belongs to (several can be unlocked at once).
    var accountId = ""
    var kind: Kind = .login
    /// The server's type, retained even when this client cannot interpret it.
    var unsupportedType: Int?
    var isSupported: Bool { kind != .unsupported }
    var name: String
    var username: String?
    let host: String?
    let password: String?
    let totp: TOTP?
    let notes: String?
    var totpSecret: String?
    /// The first website. The full list is `uris`.
    var uri: String?
    /// Every website on the login, in order.
    var uris: [String] = []
    var websiteEntries: [WebsiteEntry] = []
    var favorite: Bool
    var hasPasskey = false
    var folderId: String?
    /// Decrypted folder name, e.g. "Work/Servers" (nested by "/").
    var folderName: String?
    var isDeleted = false
    /// When it went to the Trash.
    var deleted: Date?
    /// When it was archived; archived items stay in the vault but out of the lists, search and AutoFill.
    var archived: Date?
    var isArchived: Bool { archived != nil }
    var organizationId: String?
    var collectionIds: [String] = []
    /// When the item was last changed and first created (from the server).
    var revised: Date?
    var created: Date?
    /// When the password was last changed, as the server recorded it.
    var passwordRevised: Date?
    /// Filled in after sync: how many other items share this password.
    var reuseCount = 0
    /// Ask for the master password before showing or using its secrets.
    var reprompt = false
    /// Earlier passwords, newest first.
    var passwordHistory: [PastPassword] = []

    struct PastPassword: Hashable, Sendable {
        var password: String
        var date: Date?
    }

    var hasTOTP: Bool { totp != nil }

    /// Websites to show and edit. Falls back to `uri` for an item decoded before the list was kept.
    var websites: [String] {
        let list = uris.filter { !$0.isEmpty }
        if !list.isEmpty { return list }
        if let uri, !uri.isEmpty { return [uri] }
        return []
    }

    /// Use the first actual web address for artwork, even if an Android URI or
    /// another non-web identifier appears first. Legacy records can have only a host.
    var iconHost: String? {
        let addresses = websites
        if addresses.isEmpty { return host?.lowercased() }
        return addresses.lazy.compactMap { address -> String? in
            let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
            let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
            guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https", let host = url.host(), !host.isEmpty else { return nil }
            return host.lowercased()
        }.first
    }

    var websiteRules: [WebsiteEntry] {
        websiteEntries.isEmpty ? websites.map { WebsiteEntry(uri: $0) } : websiteEntries
    }

    /// Match restricted URI rules only with the information available from the requesting app.
    func matchesWebsite(host: String, url: URL? = nil, equivalents: EquivalentDomains) -> Bool {
        if websiteRules.isEmpty {
            return self.host.map { equivalents.matches(itemHost: $0, site: host) } ?? false
        }
        return websiteRules.contains { rule in
            let address = rule.uri.contains("://") ? rule.uri : "https://" + rule.uri
            let saved = URL(string: address)
            switch rule.match {
            case nil, 0:
                return saved?.host().map { equivalents.matches(itemHost: $0, site: host) } ?? false
            case 1:
                guard saved?.host()?.lowercased() == host.lowercased() else { return false }
                return saved?.port == nil || saved?.port == url?.port
            case 2:
                // A prefix must also stay on the saved host; never offer credentials to a lookalike domain.
                return saved?.host()?.lowercased() == host.lowercased() && url?.absoluteString.hasPrefix(address) == true
            case 3:
                return url?.absoluteString == address
            case 4:
                guard let url else { return false }
                return url.absoluteString.range(of: rule.uri, options: [.regularExpression, .caseInsensitive]) != nil
            default:
                return false
            }
        }
    }

    /// System domain-only suggestions cannot represent a path, regex or Never rule.
    var defaultSuggestionHosts: [String] {
        if websiteRules.isEmpty { return hosts }
        return websiteRules.filter { $0.match == nil || $0.match == 0 }.compactMap {
            URL(string: $0.uri.contains("://") ? $0.uri : "https://" + $0.uri)?.host()?.lowercased()
        }
    }

    /// The item's website as a URL to open or copy, adding https:// to a bare host. Nil when it has none.
    var websiteURL: URL? {
        guard let address = uri ?? host, !address.isEmpty else { return nil }
        return Self.webURL(address)
    }

    static func webURL(_ address: String) -> URL? {
        guard !address.isEmpty,
              let url = URL(string: address.contains("://") ? address : "https://" + address),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host() != nil else { return nil }
        return url
    }

    /// Host of each website, for matching a page to this login.
    var hosts: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in websites {
            let address = raw.contains("://") ? raw : "https://\(raw)"
            guard let host = URL(string: address)?.host()?.lowercased(), seen.insert(host).inserted else { continue }
            out.append(host)
        }
        if out.isEmpty, let host = host?.lowercased(), seen.insert(host).inserted { out.append(host) }
        return out
    }

    /// Extra fields for non-login kinds (card, identity, SSH key, documents), in display order.
    var fields: [ItemField] = []
    /// Raw card / identity / SSH-key / document properties by API name, for editing.
    var properties: [String: String] = [:]
    /// Custom fields (text, hidden, boolean, linked).
    var customFields: [CustomField] = []
    /// Decrypted passkeys (ES256) on this login.
    var passkeys: [PasskeyCredential] = []
    var attachments: [Attachment] = []

    /// File metadata; contents are fetched and decrypted on demand.
    struct Attachment: Identifiable, Hashable, Sendable {
        var id: String
        var fileName: String
        var size: Int
        var sizeName: String
        var url: String?
        /// Decrypts the file contents.
        var fileKey: SymmetricKeyPair
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    /// Synthesized equality includes every field, including URI match rules, passkey counters and attachment keys.
    /// Hashing by ID remains useful for view identity.
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// A folder, organization or collection shown in the sidebar.
struct Grouping: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    var children: [Grouping] = []
    var accountId: String? = nil
    var canWrite = false
    var canManage = false
}

extension Array where Element == Grouping {
    /// The folder a new item goes in when there is no real choice: the only one this account can write to.
    /// Nil when there are several (the user picks) or none, which is when the checklist starts empty.
    var soleWritableCollection: String? {
        let writable = filter(\.canWrite)
        return writable.count == 1 ? writable[0].id : nil
    }
}

struct ItemField: Hashable, Identifiable, Sendable {
    /// Unique among an item's fields so two custom fields with the same name can both render.
    var id: String
    let label: String
    let value: String
    var secret = false
    var monospaced = false

    init(label: String, value: String, secret: Bool = false, monospaced: Bool = false, id: String? = nil) {
        self.id = id ?? label
        self.label = label
        self.value = value
        self.secret = secret
        self.monospaced = monospaced
    }

    /// Keeps the row's identity when the detail pane shows a friendlier label.
    func withLabel(_ label: String) -> ItemField {
        ItemField(label: label, value: value, secret: secret, monospaced: monospaced, id: id)
    }
}

extension Array where Element == ItemField {
    /// Rows for the item detail pane. Blank values are omitted so leftover empty custom fields
    /// (several "Account ID" rows with nothing in them) don't stack. Same-named fields that do
    /// have values keep distinct identities so SwiftUI can draw each one.
    func forDetailDisplay() -> [ItemField] {
        enumerated().compactMap { index, field in
            guard !field.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            var row = field
            row.id = "\(index)\u{1E}\(field.label)"
            return row
        }
    }
}

extension TOTP: @retroactive Hashable {
    public func hash(into h: inout Hasher) { h.combine(secret) }

    /// "621 115" — grouped for reading aloud and typing.
    func displayCode(at date: Date = .now) -> String {
        let c = code(at: date)
        return c.prefix(c.count / 2) + " " + c.suffix(c.count - c.count / 2)
    }
}


extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }

    /// Groups a card number for reading: Visa-style 4-4-4-4, Amex 4-6-5. Non-digits are stripped first.
    var formattedAsCardNumber: String {
        let digits = filter(\.isNumber)
        guard !digits.isEmpty else { return self }
        let groups: [Int]
        if digits.count == 15 { groups = [4, 6, 5] } // Amex
        else if digits.count == 14 { groups = [4, 6, 4] } // Diners
        else { groups = Array(repeating: 4, count: (digits.count + 3) / 4) }
        var i = digits.startIndex
        var parts: [Substring] = []
        for n in groups where i < digits.endIndex {
            let end = digits.index(i, offsetBy: n, limitedBy: digits.endIndex) ?? digits.endIndex
            parts.append(digits[i..<end])
            i = end
        }
        if i < digits.endIndex { parts.append(digits[i...]) }
        return parts.joined(separator: " ")
    }
}

/// A decrypted Send owned by one of the accounts.
struct SendItem: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case text, file, item }
    var id: String
    var accountId: String
    var accessId: String
    var kind: Kind
    var name: String
    var notes: String?
    var text: String?
    var hideText: Bool
    var fileName: String?
    var sizeName: String?
    /// Decrypted fields for an Item Send (`type == 2`), unsealed from `send.data.data`.
    var itemFields: [ItemField] = []
    /// Goes in the link's fragment; derives the Send key.
    var keyMaterial: Data
    var accessCount: Int
    var maxAccessCount: Int?
    var hasPassword: Bool
    /// Vaultwarden 1.38 `authType`: 0 email, 1 password, 2 none. Older servers omit it; inferred from the hash.
    var authType: Int = SendAuthType.none
    var hideEmail = false
    var disabled: Bool
    var deletionDate: Date?
    var expirationDate: Date?

    var isExpired: Bool { expirationDate.map { $0 < .now } ?? false }
    var isUsedUp: Bool { maxAccessCount.map { accessCount >= $0 } ?? false }
}
