import SwiftUI

/// How an account tells itself apart when several share the screen: one or two letters, unique among the accounts on
/// this Mac (alex2026 → "A2", alex+test01 → "AT"), on a soft tint of its own. The letters carry the identity
/// and the tint only helps, so ten accounts read as clearly as two. Accounts and items use matching rounded tiles.
enum AccountIdentity {
    /// Soft hues for the tints (fills only; letters stay neutral).
    static let palette: [Color] = [.indigo, .orange, .green, .pink, .teal, .purple, .brown, .mint, .red, .yellow]

    /// The tints a person can pick for an account (Settings › Accounts), by the key saved in `badgeColor`.
    static let colors: [(key: String, name: LocalizedStringResource, color: Color)] = [
        ("indigo", "Indigo", .indigo), ("blue", "Blue", .blue), ("teal", "Teal", .teal), ("mint", "Mint", .mint),
        ("green", "Green", .green), ("yellow", "Yellow", .yellow), ("orange", "Orange", .orange), ("red", "Red", .red),
        ("pink", "Pink", .pink), ("purple", "Purple", .purple), ("brown", "Brown", .brown), ("gray", "Gray", .gray),
    ]

    /// Longest label the avatar holds.
    static let maxLabelLength = 3

    static func tint(_ account: SavedAccount, among accounts: [SavedAccount]) -> Color {
        if let key = account.badgeColor, let chosen = colors.first(where: { $0.key == key }) { return chosen.color }
        return automaticTint(account, among: accounts)
    }

    static func automaticTint(_ account: SavedAccount, among accounts: [SavedAccount]) -> Color {
        palette[(accounts.firstIndex { $0.id == account.id } ?? 0) % palette.count]
    }

    /// Automatically distinguish accounts when no uploaded avatar is displayed.
    static func initials(_ account: SavedAccount, among accounts: [SavedAccount]) -> String {
        automaticInitials(account, among: accounts)
    }

    /// One or two letters, unique among the accounts on this Mac (ignoring any chosen labels).
    static func automaticInitials(_ account: SavedAccount, among accounts: [SavedAccount]) -> String {
        let others = accounts.filter { $0.id != account.id }
        let one = first(account)
        guard others.contains(where: { first($0) == one }) else { return one }
        let two = one + second(account)
        guard others.contains(where: { first($0) + second($0) == two }) else { return two }
        let position: Int = accounts.firstIndex { $0.id == account.id } ?? 0
        return one + String(position + 1)
    }

    /// The email's name part, split into runs of letters and of digits, before and after a "+tag".
    private static func parts(_ account: SavedAccount) -> (name: [String], tag: [String], domain: String) {
        let pieces = account.email.split(separator: "@", maxSplits: 1).map(String.init)
        let local = pieces.first ?? account.email
        let tagged = local.split(separator: "+", maxSplits: 1).map(String.init)
        func runs(_ s: String) -> [String] {
            var out: [String] = []
            var current = ""
            for c in s where c.isLetter || c.isNumber {
                if let last = current.last, last.isNumber != c.isNumber { out.append(current); current = "" }
                current.append(c)
            }
            if !current.isEmpty { out.append(current) }
            return out
        }
        return (runs(tagged.first ?? local), tagged.count > 1 ? runs(tagged[1]) : [], pieces.count > 1 ? pieces[1] : "")
    }

    private static func first(_ account: SavedAccount) -> String {
        let p = parts(account)
        var pick: Character? = p.name.first?.first
        if pick == nil { pick = p.tag.first?.first }
        if pick == nil { pick = account.email.first }
        return pick.map { String($0).uppercased() } ?? "?"
    }

    /// What tells two same-letter accounts apart: the +tag, else the name's last part (its digits), else the domain.
    private static func second(_ account: SavedAccount) -> String {
        let p = parts(account)
        var pick: Character? = p.tag.first?.first
        if pick == nil, p.name.count > 1 { pick = p.name.last?.first }
        if pick == nil { pick = p.domain.first }
        return pick.map { String($0).uppercased() } ?? ""
    }
}

/// An account's rounded avatar: its letters on its tint; optionally a lock while it's locked.
struct AccountAvatar: View {
    @AppStorage(Pref.itemIconStyle) private var iconStyle = ItemIconStyle.roundedSquare
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let account: SavedAccount
    var size: CGFloat = 28
    var showsLock = false

    var body: some View {
        // The stored account, so a label or colour chosen in Settings shows everywhere at once.
        let account = model.accounts.first { $0.id == self.account.id } ?? self.account
        let tint = AccountIdentity.tint(account, among: model.accounts)
        let letters = AccountIdentity.initials(account, among: model.accounts)
        let id = "account-avatar:" + account.id
        let store = IconStore.shared
        let image = store.image(for: id)
        let shape = iconStyle.shape(size: size)
        Text(verbatim: letters)
            .font(.system(size: size * (letters.count > 2 ? 0.3 : letters.count > 1 ? 0.36 : 0.44), weight: .semibold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, letters.count > 2 ? size * 0.1 : 0)
            .foregroundStyle(Color.primary.opacity(0.85))
            .frame(width: size, height: size)
            .background(shape.fill(tint.opacity(scheme == .dark ? 0.36 : 0.24)))
            .overlay(shape.stroke(tint.opacity(scheme == .dark ? 0.55 : 0.4), lineWidth: max(1, size / 32)))
            .overlay {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(shape)
                }
            }
            .task(id: image != nil) { store.requestCustom(id) }
            .overlay(alignment: .bottomTrailing) {
                if showsLock, !model.isUnlocked(account.id) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: size * 0.2, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: size * 0.42, height: size * 0.42)
                        .background(Color.windowBase, in: .circle)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                        .offset(x: size * 0.08, y: size * 0.08)
                }
            }
            .accessibilityHidden(true) // the email is read beside it
    }
}

/// Several accounts at once: up to three avatars overlapping, then "+N" for the rest.
struct AccountAvatarStack: View {
    @AppStorage(Pref.itemIconStyle) private var iconStyle = ItemIconStyle.roundedSquare
    @Environment(\.colorScheme) private var scheme
    let accounts: [SavedAccount]
    var size: CGFloat = 24

    /// How many tiles the stack draws (avatars + optional "+N"), capped the same way as `body`.
    private static func tileCount(forAccountCount count: Int) -> Int {
        guard count > 0 else { return 0 }
        // >3 accounts → 2 avatars + "+N"; otherwise one tile per account (max 3).
        return count > 3 ? 3 : count
    }

    /// Layout width for a stack of `count` accounts at `size` (overlap −0.26×size, plus the ring gap).
    static func width(forAccountCount count: Int, size: CGFloat) -> CGFloat {
        let n = CGFloat(tileCount(forAccountCount: count))
        guard n > 0 else { return 0 }
        let overlap = size * 0.26
        let rings: CGFloat = 3 // `.padding(-1.5)` halo on each end
        return size * n - overlap * (n - 1) + rings
    }

    var body: some View {
        let shown = Array(accounts.prefix(accounts.count > 3 ? 2 : 3))
        let extra = accounts.count - shown.count
        HStack(spacing: -size * 0.26) {
            // The first on top, so every one keeps its letters readable.
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, account in
                AccountAvatar(account: account, size: size)
                    .background(iconStyle.shape(size: size + 3).fill(Color.windowBase).padding(-1.5)) // a gap where they overlap
                    .zIndex(Double(shown.count - i))
            }
            if extra > 0 {
                Text(verbatim: "+\(extra)")
                    .font(.system(size: size * 0.36, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
                    .background(iconStyle.shape(size: size).fill(Color.primary.opacity(scheme == .dark ? 0.16 : 0.08)))
                    .background(iconStyle.shape(size: size + 3).fill(Color.windowBase).padding(-1.5))
            }
        }
        .accessibilityHidden(true)
    }
}

/// On an item, when several accounts are open: whose it is, as the account's letters in a small tinted tag.
struct AccountTag: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let accountId: String

    var body: some View {
        if model.sessions.count > 1, let account = model.accounts.first(where: { $0.id == accountId }) {
            let tint = AccountIdentity.tint(account, among: model.accounts)
            Text(verbatim: AccountIdentity.initials(account, among: model.accounts))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.primary.opacity(0.75))
                .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 16)
                .background(tint.opacity(scheme == .dark ? 0.32 : 0.2), in: .capsule)
                .help(Text(verbatim: account.email))
                .accessibilityLabel(Text(verbatim: account.email))
        }
    }
}
