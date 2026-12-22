import Foundation
import TriCrypto

/// Where a new passkey goes when you don't pick: the login you already have for the site, so saving one adds it to
/// that login instead of quietly making a second login beside it. Shared by the AutoFill extension and its tests.
enum PasskeySaveTarget {
    /// A retry must reuse an already stored credential only when both the identifier and private key match.
    static func confirmedItem(for credential: PasskeyCredential, among items: [VaultItem]) -> VaultItem? {
        items.first { item in
            item.kind == .login && !item.isDeleted && !item.isArchived && item.passkeys.contains {
                $0.credentialId == credential.credentialId && $0.keyValue == credential.keyValue && $0.rpId == credential.rpId
            }
        }
    }

    /// Do not overwrite a credential added or replaced since the user chose this login.
    static func canReplace(original: VaultItem, current: VaultItem) -> Bool {
        current.kind == .login && !current.isDeleted && !current.isArchived
            && original.hasPasskey == current.hasPasskey && original.passkeys == current.passkeys
    }

    /// `candidates`: the account's logins for the site. Returns the login to preselect, or nil for a new login.
    ///
    /// The login whose username is the account name the site gave the passkey comes first. Otherwise the site's only
    /// login, unless it clearly belongs to someone else (both names are email addresses, and they differ). A login that
    /// already holds a passkey is never picked for you: Bitwarden keeps one per login, so saving would replace it.
    static func suggested(userName: String, among candidates: [VaultItem]) -> String? {
        let open = candidates.filter { !$0.hasPasskey }
        let name = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        func username(_ item: VaultItem) -> String { (item.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        if !name.isEmpty, let same = open.first(where: { username($0).caseInsensitiveCompare(name) == .orderedSame }) {
            return same.id
        }
        guard candidates.count == 1, let only = open.first else { return nil }
        let theirs = username(only)
        let different = theirs.contains("@") && name.contains("@") && theirs.caseInsensitiveCompare(name) != .orderedSame
        return different ? nil : only.id
    }
}
