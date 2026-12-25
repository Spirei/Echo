import Foundation
import VaultwardenAPI

/// Sites that share sign-ins — the server's equivalent domains (yours, plus Bitwarden's global list unless you turned
/// a group off): a login saved for google.com also fills on youtube.com.
struct EquivalentDomains: Sendable, Equatable {
    /// Each group's domains, lowercased.
    let groups: [Set<String>]

    static let none = EquivalentDomains(groups: [])

    /// A server's equivalent-domain list may only expand suggestions for its own account.
    private let groupsByAccount: [String: [Set<String>]]

    init(groups: [Set<String>]) {
        self.groups = groups
        groupsByAccount = [:]
    }

    init(byAccount accounts: [String: EquivalentDomains]) {
        groups = []
        groupsByAccount = accounts.mapValues(\.groups)
    }

    /// Directly from the already-decoded `SyncResponse.Domains` (avoids re-parsing the sync payload).
    init(domains: SyncResponse.Domains?) {
        guard let domains else { self.init(groups: []); return }
        var groups: [Set<String>] = []
        for group in domains.equivalentDomains ?? [] {
            groups.append(Set(group.map { $0.lowercased() }))
        }
        for global in domains.globalEquivalentDomains ?? [] {
            guard global.excluded != true, let list = global.domains else { continue }
            groups.append(Set(list.map { $0.lowercased() }))
        }
        self.init(groups: groups.filter { $0.count > 1 })
    }

    /// From a sync payload (`domains`: `equivalentDomains` and `globalEquivalentDomains`, excluded ones skipped).
    init(syncData: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: syncData) as? [String: Any] else { self.init(groups: []); return }
        func value(_ dict: [String: Any], _ key: String) -> Any? { dict[key] ?? dict[key.prefix(1).uppercased() + key.dropFirst()] }
        guard let domains = value(root, "domains") as? [String: Any] else { self.init(groups: []); return }
        var groups: [Set<String>] = []
        for group in value(domains, "equivalentDomains") as? [[String]] ?? [] {
            groups.append(Set(group.map { $0.lowercased() }))
        }
        for global in value(domains, "globalEquivalentDomains") as? [[String: Any]] ?? [] {
            guard (value(global, "excluded") as? Bool) != true, let list = value(global, "domains") as? [String] else { continue }
            groups.append(Set(list.map { $0.lowercased() }))
        }
        self.init(groups: groups.filter { $0.count > 1 })
    }

    /// `host` itself or a subdomain of `domain`.
    static func within(_ host: String, _ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }

    /// Every domain that shares sign-ins with `host` (including the one it falls under).
    func related(to host: String, accountID: String? = nil) -> Set<String> {
        let host = host.lowercased()
        let applicable = accountID.flatMap { groupsByAccount[$0] } ?? groups
        return applicable.filter { $0.contains { Self.within(host, $0) } }.reduce(into: Set<String>()) { $0.formUnion($1) }
    }

    /// Prepare the suffix and equivalent groups once per page. A public suffix (including private hosting),
    /// IP, or single-label local host can only match itself or an explicitly equivalent domain.
    private func domainMatcher(for site: String) -> (String) -> Bool {
        let target = site.lowercased()
        let base = PublicSuffix.baseDomain(of: target)
        let related = related(to: target)
        return { saved in
            let host = saved.lowercased()
            if host == target || related.contains(where: { Self.within(host, $0) }) { return true }
            guard let base, Self.within(host, base) else { return false }
            return host == base || PublicSuffix.baseDomain(of: host) == base
        }
    }

    func matches(itemHost: String, site: String) -> Bool { domainMatcher(for: site)(itemHost) }

    func matches(_ item: VaultItem, site: String, page: URL? = nil) -> Bool { matcher(for: site, page: page)(item) }

    /// Keep the row's original match value, even for two rows with the same URL. A page-less
    /// caller can't establish a path or port restriction. Never silently widen an unknown rule.
    func matcher(for site: String, page: URL? = nil) -> (VaultItem) -> Bool {
        let host = site.lowercased()
        guard !host.isEmpty else { return { _ in false } }
        if let page, !["http", "https"].contains(page.scheme?.lowercased()) || page.host()?.lowercased() != host {
            return { _ in false }
        }
        let standard = domainMatcher(for: host)
        let perAccount = groupsByAccount.mapValues { EquivalentDomains(groups: $0).domainMatcher(for: host) }
        return { item in
            let matchesDomain = perAccount[item.accountId] ?? standard
            let entries = item.websiteRules
            if entries.isEmpty { return item.host.map(matchesDomain) ?? false }
            return entries.contains { entry in
                guard let rule = URIMatch(rawValue: entry.match ?? 0), rule != .never else { return false }
                if rule == .regularExpression {
                    guard let page, !entry.uri.isEmpty else { return false }
                    return page.absoluteString.range(of: entry.uri, options: [.regularExpression, .caseInsensitive]) != nil
                }
                guard let saved = VaultItem.webURL(entry.uri), let savedHost = saved.host()?.lowercased() else { return false }
                if rule == .domain { return matchesDomain(savedHost) }
                guard savedHost == host else { return false }
                if rule == .host {
                    guard let page else { return saved.port == nil }
                    return Self.port(saved) == Self.port(page) || (!entry.uri.contains("://") && saved.port == nil)
                }
                guard let page else { return false }
                if rule == .startsWith { return page.absoluteString.hasPrefix(saved.absoluteString) }
                return rule == .exact && Self.address(saved) == Self.address(page)
            }
        }
    }

    private static func port(_ url: URL) -> Int { url.port ?? (url.scheme?.lowercased() == "http" ? 80 : 443) }

    /// Browsers report https://example.com as https://example.com/.
    private static func address(_ url: URL) -> String {
        url.absoluteString + (url.path().isEmpty && url.query() == nil && url.fragment() == nil ? "/" : "")
    }
}
