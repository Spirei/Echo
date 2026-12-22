import SwiftUI

/// A compact account bar pinned below the sidebar's scrolling content.
struct SidebarAccountCard: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Pref.itemIconStyle) private var iconStyle = ItemIconStyle.roundedSquare
    @State private var switching = false
    let popoverWidth: CGFloat
    let popoverHeight: CGFloat
    #if DEBUG
    var previewShowsMenu = false
    #endif

    private var account: SavedAccount? {
        let id = model.focusedAccountID ?? model.defaultAccountId
        return model.accounts.first { $0.id == id } ?? model.accounts.first
    }

    private var individualAccount: SavedAccount? {
        model.accounts.count == 1 || model.focusedAccountID != nil ? account : nil
    }

    private var title: String {
        guard let account = individualAccount else { return String(localized: "All accounts") }
        return model.session(for: account.id)?.displayName ?? account.shortName
    }

    private var connected: Bool {
        if model.previewUnlocked { return true }
        guard let id = model.focusedAccountID else { return model.isOnline }
        guard let session = model.session(for: id) else { return false }
        return session.lastSyncError == nil && (session.lastSynced.map { Date.now.timeIntervalSince($0) < 330 } ?? false)
    }

    private var status: String {
        if model.isSyncing { return String(localized: "Syncing…") }
        return connected ? String(localized: "Synced") : String(localized: "Offline")
    }

    private var accountSummary: String {
        let identity = individualAccount?.email ?? title
        var lines = [identity, status]
        let lastSynced = individualAccount == nil ? model.lastSynced : individualAccount.flatMap { model.session(for: $0.id)?.lastSynced }
        if let lastSynced {
            lines.append(String(localized: "Last synced") + " " + lastSynced.formatted(.relative(presentation: .named)))
        }
        return lines.joined(separator: " · ")
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            HStack(spacing: 3) {
                accountButton
                    .frame(maxWidth: .infinity, alignment: .leading)

                SyncFooterButton(controlSize: 30, iconSize: 15) { Task { try? await model.refresh() } }
                    .disabled(!model.isUnlocked || model.accountDoor != nil)
                    .accessibilityIdentifier("sidebar-sync-now")

                Button { model.showSettings() } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .contentShape(.rect)
                }
                .buttonStyle(HeaderIconStyle())
                .disabled(!model.canOpenSettings)
                .help(Text("Settings"))
                .accessibilityLabel(Text("Settings"))
                .accessibilityIdentifier("sidebar-settings")
            }
            .frame(height: 36)
        }
        // Anchor the popup to the entire account bar, including Sync and Settings.
        .popover(isPresented: $switching, arrowEdge: .top) {
            AccountSwitcher(close: { switching = false }, width: popoverWidth, maxHeight: popoverHeight)
        }
        #if DEBUG
        .task {
            guard previewShowsMenu else { return }
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { switching = true }
        }
        #endif
    }

    private var accountButton: some View {
        Button { switching.toggle() } label: {
            HStack(spacing: 8) {
                avatar
                Text(verbatim: title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.84))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .frame(height: 34)
            .background(Color.primary.opacity(switching ? 0.07 : 0), in: .rect(cornerRadius: 8))
            .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.hover(cornerRadius: 8))
        .accessibilityLabel(Text("Accounts"))
        .accessibilityValue(Text(verbatim: accountSummary))
        .help(Text(verbatim: accountSummary))
    }

    private var avatar: some View {
        let size: CGFloat = 27
        return Group {
            if let account {
                AccountAvatar(account: account, size: size)
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
                    .background(Color.primary.opacity(0.07), in: iconStyle.shape(size: size))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Circle()
                .fill(connected ? Color.green : Color(nsColor: .systemGray))
                .frame(width: 7, height: 7)
                .overlay(Circle().strokeBorder(Color.windowBase, lineWidth: 1.25))
                .offset(x: 0.5, y: 0.5)
        }
    }
}
