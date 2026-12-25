import AuthenticationServices
import TriCrypto
import Foundation

/// Tells macOS which domains/usernames we can fill, so QuickType suggests them. Only identifiers are
/// shared with the system — never passwords; those come from the extension after unlock.
enum AutoFillIdentities {
    struct PasskeyReference: Codable, Hashable {
        var accountID: String
        var itemID: String
    }

    /// Off during self-tests so test data never reaches the system's AutoFill store.
    nonisolated(unsafe) static var isEnabled = true

    private static var passkeyIndexURL: URL { AccountStore.metadataURL("autofill-passkeys.json") }

    /// Versioned because existing identity stores contain the legacy bare item id. Both forms remain readable.
    static func passkeyRecordIdentifier(accountID: String, itemID: String) -> String {
        "tw1:\(accountID):\(itemID)"
    }

    static func parsePasskeyRecordIdentifier(_ value: String?) -> PasskeyReference? {
        guard let value else { return nil }
        let parts = value.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "tw1", !parts[1].isEmpty, !parts[2].isEmpty else { return nil }
        return PasskeyReference(accountID: String(parts[1]), itemID: String(parts[2]))
    }

    /// The one account that owns the matching named credentials. Nil keeps the chooser for missing, stale or ambiguous data.
    static func preferredAccountID(for credentialIDs: [Data]) -> String? {
        guard !credentialIDs.isEmpty,
              let data = try? Data(contentsOf: passkeyIndexURL),
              let index = try? JSONDecoder().decode([String: [PasskeyReference]].self, from: data) else { return nil }
        return preferredAccountID(for: credentialIDs, index: index)
    }

    static func preferredAccountID(for credentialIDs: [Data], index: [String: [PasskeyReference]]) -> String? {
        guard !credentialIDs.isEmpty else { return nil }
        let references = credentialIDs.flatMap { index[$0.base64EncodedString()] ?? [] }
        let accounts = Set(references.map(\.accountID))
        return accounts.count == 1 ? accounts.first : nil
    }

    /// Keep only public identity metadata in the comparison cache, never the decrypted vault.
    private enum Entry: Hashable, Sendable {
        case password(site: String, username: String, itemID: String)
        case code(site: String, label: String, itemID: String)
        case passkey(rp: String, username: String, credentialID: Data, userHandle: Data, accountID: String, itemID: String)

        var identity: any ASCredentialIdentity {
            switch self {
            case let .password(site, username, itemID):
                ASPasswordCredentialIdentity(serviceIdentifier: ASCredentialServiceIdentifier(identifier: site, type: .domain),
                                             user: username, recordIdentifier: itemID)
            case let .code(site, label, itemID):
                ASOneTimeCodeCredentialIdentity(serviceIdentifier: ASCredentialServiceIdentifier(identifier: site, type: .domain),
                                                label: label, recordIdentifier: itemID)
            case let .passkey(rp, username, credentialID, userHandle, accountID, itemID):
                ASPasskeyCredentialIdentity(relyingPartyIdentifier: rp, userName: username, credentialID: credentialID,
                                             userHandle: userHandle, recordIdentifier: passkeyRecordIdentifier(accountID: accountID, itemID: itemID))
            }
        }
    }

    private enum Update {
        case replace([VaultItem], EquivalentDomains, force: Bool)
        case clear
    }

    @MainActor private static var pending: Update?
    @MainActor private static var worker: Task<Void, Never>?
    @MainActor private static var applied: Set<Entry>?

    /// Coalesce redraws/activations into one publication and skip an identical set of credential identities.
    @MainActor
    static func publish(_ items: [VaultItem], equivalents: EquivalentDomains = .none, force: Bool = false) {
        guard isEnabled else { return }
        enqueue(.replace(items, equivalents, force: force))
    }

    @MainActor
    static func clear() {
        guard isEnabled else { return }
        enqueue(.clear)
    }

    @MainActor
    private static func enqueue(_ update: Update) {
        pending = update
        guard worker == nil else { return }
        worker = Task {
            while let update = pending {
                pending = nil
                switch update {
                case let .replace(items, equivalents, force):
                    let entries = await Task.detached(priority: .utility) { Self.entries(for: items, equivalents: equivalents) }.value
                    // If another vault snapshot arrived during preparation, publish the newer one instead.
                    guard pending == nil else { continue }
                    do {
                        try await AccountStore.withVaultLock("autofill-identity-store") {
                            let store = ASCredentialIdentityStore.shared
                            let enabled = await store.state().isEnabled
                            guard pending == nil else { return }
                            if !enabled {
                                writeIndex(passkeyIndex(for: entries))
                                applied = nil
                                return
                            }
                            guard force || applied != entries else { return }
                            try await store.replaceCredentialIdentities(entries.map(\.identity))
                            writeIndex(passkeyIndex(for: entries))
                            applied = entries
                        }
                    } catch { applied = nil }
                case .clear:
                    do {
                        try await AccountStore.withVaultLock("autofill-identity-store") {
                            try? FileManager.default.removeItem(at: passkeyIndexURL)
                            try await ASCredentialIdentityStore.shared.removeAllCredentialIdentities()
                        }
                    } catch { /* Retry on the next publication. */ }
                    applied = nil
                }
            }
            worker = nil
        }
    }

    /// Extensions can be terminated as soon as they complete. Update the saved account's identities incrementally
    /// when supported, so saving a passkey from an extension doesn't discard other accounts' system suggestions.
    @MainActor
    static func publishAndWait(previous: DecodedVault, current: DecodedVault, allOpened: [VaultItem],
                               accountID: String, equivalents: EquivalentDomains) async {
        guard isEnabled else { return }
        let snapshots = await Task.detached(priority: .utility) {
            (entries(for: previous.items, equivalents: previous.equivalents),
             entries(for: current.items, equivalents: current.equivalents),
             entries(for: allOpened, equivalents: equivalents))
        }.value
        do {
            try await AccountStore.withVaultLock("autofill-identity-store") {
                let store = ASCredentialIdentityStore.shared
                let state = await store.state()
                if state.supportsIncrementalUpdates {
                    if state.isEnabled {
                        let removed = snapshots.0.subtracting(snapshots.1)
                        if !removed.isEmpty { try await store.removeCredentialIdentities(removed.map(\.identity)) }
                        if !snapshots.1.isEmpty { try await store.saveCredentialIdentities(snapshots.1.map(\.identity)) }
                    }
                    var index = (try? JSONDecoder().decode([String: [PasskeyReference]].self,
                                                            from: Data(contentsOf: passkeyIndexURL))) ?? [:]
                    index = index.compactMapValues { references in
                        let remaining = references.filter { $0.accountID != accountID }
                        return remaining.isEmpty ? nil : remaining
                    }
                    for (credential, references) in passkeyIndex(for: snapshots.1) { index[credential, default: []] += references }
                    writeIndex(index)
                } else {
                    if state.isEnabled { try await store.replaceCredentialIdentities(snapshots.2.map(\.identity)) }
                    writeIndex(passkeyIndex(for: snapshots.2))
                }
            }
        } catch { /* The server and validated encrypted cache already contain the credential. */ }
    }

    private static func entries(for items: [VaultItem], equivalents: EquivalentDomains) -> Set<Entry> {
        var entries = Set<Entry>()
        for item in items where !item.isDeleted && !item.isArchived && item.kind == .login {
            let hosts = item.defaultSuggestionHosts
            if item.password != nil {
                for host in hosts {
                    entries.insert(.password(site: host, username: item.username ?? "", itemID: item.id))
                    for related in equivalents.related(to: host, accountID: item.accountId) where !EquivalentDomains.within(host, related) {
                        entries.insert(.password(site: related, username: item.username ?? "", itemID: item.id))
                    }
                }
            }
            if let host = hosts.first, item.totp != nil {
                entries.insert(.code(site: host, label: item.name, itemID: item.id))
            }
            for passkey in item.passkeys {
                guard let id = passkey.rawId else { continue }
                entries.insert(.passkey(rp: passkey.rpId, username: passkey.userName ?? item.username ?? "", credentialID: id,
                                        userHandle: passkey.rawUserHandle ?? Data(), accountID: item.accountId, itemID: item.id))
            }
        }
        return entries
    }

    private static func passkeyIndex(for entries: Set<Entry>) -> [String: [PasskeyReference]] {
        var index: [String: [PasskeyReference]] = [:]
        for case let .passkey(_, _, credentialID, _, accountID, itemID) in entries {
            index[credentialID.base64EncodedString(), default: []].append(PasskeyReference(accountID: accountID, itemID: itemID))
        }
        return index
    }

    private static func writeIndex(_ index: [String: [PasskeyReference]]) {
        if let data = try? JSONEncoder().encode(index) { try? data.write(to: passkeyIndexURL, options: .atomic) }
    }
}
