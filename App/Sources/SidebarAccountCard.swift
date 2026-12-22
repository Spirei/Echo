import AppKit
import SwiftUI

/// The account area stays pinned beneath the scroller. Quick actions sit beside a miniature scene;
/// the route separates them from the centered account avatar and the appearance/language controls.
struct SidebarAccountCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.reduceMotion) private var reduceMotion
    @Environment(\.sidebarScenePreview) private var preview
    @AppStorage(Pref.sidebarScenes) private var showsScene = true
    @AppStorage(Pref.itemIconStyle) private var iconStyle = ItemIconStyle.roundedSquare
    @State private var languageCode = AppLanguage.selectedCode
    @State private var hovering = false
    @State private var switching = false
    @State private var appearanceOpen = false
    @State private var languageOpen = false
    @State private var playbackTrigger = 0
    let popoverWidth: CGFloat
    let popoverHeight: CGFloat

    private var account: SavedAccount? {
        let id = model.focusedAccountID ?? model.defaultAccountId
        return model.accounts.first { $0.id == id } ?? model.accounts.first
    }

    private var title: String {
        if let id = model.focusedAccountID, let focused = model.accounts.first(where: { $0.id == id }) {
            return focused.email
        }
        if model.accounts.count == 1, let account { return account.email }
        return String(localized: "All accounts")
    }

    private var connected: Bool {
        if model.previewUnlocked { return true }
        guard let id = model.focusedAccountID else { return model.isOnline }
        guard let session = model.session(for: id) else { return false }
        return session.lastSyncError == nil && (session.lastSynced.map { Date.now.timeIntervalSince($0) < 330 } ?? false)
    }

    private var active: Bool { model.isUnlocked && model.accountDoor == nil }
    private var region: SidebarSceneRegion { preview?.region ?? SidebarSceneRegion(language: AppLanguage.resolved(languageCode)) }
    private var languageName: String { AppLanguage.name(for: preview?.region.languageCode ?? AppLanguage.resolved(languageCode)) }
    private var status: LocalizedStringKey { model.isSyncing ? "Syncing…" : connected ? "Synced" : "Offline" }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            if showsScene || preview != nil {
                VStack(spacing: 0) {
                    GeometryReader { geo in
                        ZStack(alignment: .topLeading) {
                            SidebarTravelScene(region: region, playbackTrigger: playbackTrigger, active: active)
                                .id(region)
                                .transition(.asymmetric(insertion: .offset(x: 14).combined(with: .opacity),
                                                        removal: .offset(x: -14).combined(with: .opacity)))
                            quickActions
                                .frame(width: max(82, geo.size.width * 0.46), alignment: .leading)
                                .padding(.leading, 6)
                                .padding(.top, 8)
                        }
                        .clipped()
                    }
                    .frame(height: SidebarTravelScene.height)
                    Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5)
                    HStack(spacing: 2) {
                        appearanceButton
                            .frame(maxWidth: .infinity)
                        VStack(spacing: 1) {
                            accountButton
                            Text(status)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .accessibilityHidden(true)
                        }
                        .frame(width: 74)
                        languageButton
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 7)
                }
                .background(Color.primary.opacity(scheme == .dark ? 0.035 : 0.028), in: .rect(cornerRadius: 13))
                .clipShape(.rect(cornerRadius: 13))
                .overlay {
                    RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5)
                        .allowsHitTesting(false)
                }
            } else {
                accountButton
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .animation(Motion.animation(.easeOut(duration: 0.4)), value: region)
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let code = AppLanguage.selectedCode
            if languageCode != code { languageCode = code }
        }
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button {
                playbackTrigger += 1
                Task { try? await model.refresh() }
            } label: {
                quickLabel("Sync Now", "arrow.triangle.2.circlepath", spinning: model.isSyncing)
            }
            .disabled(!active || model.isSyncing)
            .accessibilityIdentifier("sidebar-sync-now")
            Button { model.lock(animated: true) } label: { quickLabel("Lock", "lock") }
                .disabled(!active)
                .accessibilityLabel(Text("Lock Vault"))
                .accessibilityIdentifier("sidebar-lock-vault")
            Button { model.showSettings() } label: { quickLabel("Settings", "gearshape") }
                .disabled(!active)
                .accessibilityIdentifier("sidebar-settings")
        }
        .buttonStyle(.hover(cornerRadius: 6))
    }

    private func quickLabel(_ text: LocalizedStringKey, _ symbol: String, spinning: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .symbolEffect(.rotate, isActive: spinning && Motion.plays && !reduceMotion)
                .frame(width: 15)
                .accessibilityHidden(true)
            Text(text).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.72)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .frame(height: 24)
        .contentShape(.rect)
    }

    private var accountButton: some View {
        Button { switching.toggle() } label: {
            Group {
                if let account {
                    AccountAvatar(account: account, size: 34)
                } else {
                    Image(systemName: "person.fill")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .background(Color.primary.opacity(0.07), in: iconStyle.shape(size: 34))
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Circle()
                    .fill(connected ? Color.green : Color(nsColor: .systemGray))
                    .frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(Color.windowBase, lineWidth: 1.5))
                    .offset(x: 1, y: 1)
            }
            .padding(4)
            .background(Color.primary.opacity(hovering || switching ? 0.07 : 0), in: .rect(cornerRadius: 13))
            .contentShape(.rect(cornerRadius: 13))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Accounts"))
        .accessibilityValue(Text(verbatim: title + " · " + (connected ? String(localized: "Connected") : String(localized: "Offline"))))
        .help(Text(verbatim: title + " · " + (connected ? String(localized: "Connected") : String(localized: "Offline"))))
        .popover(isPresented: $switching, arrowEdge: .top) {
            AccountSwitcher(close: { switching = false }, width: popoverWidth, maxHeight: popoverHeight)
        }
        .onHover { hovering = $0 }
    }

    private var appearanceButton: some View {
        Button { appearanceOpen.toggle() } label: {
            bottomLabel(symbol: scheme == .dark ? "moon" : "sun.max", title: Text("Appearance"))
        }
        .buttonStyle(.hover(cornerRadius: 8))
        .accessibilityLabel(Text("Appearance"))
        .accessibilityIdentifier("sidebar-appearance")
        .popover(isPresented: $appearanceOpen, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 9) {
                Text("Appearance").font(.system(size: 12, weight: .semibold))
                AppearanceSelector(width: 184)
            }
            .padding(12)
        }
    }

    private var languageButton: some View {
        Button { languageOpen.toggle() } label: {
            bottomLabel(symbol: "globe", title: Text(verbatim: languageName))
        }
        .buttonStyle(.hover(cornerRadius: 8))
        .accessibilityLabel(Text("Language"))
        .accessibilityValue(Text(verbatim: languageName))
        .accessibilityIdentifier("sidebar-language")
        .popover(isPresented: $languageOpen, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Language").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 6)
                ScrollView {
                    VStack(spacing: 1) {
                        ForEach(AppLanguage.choices.indices, id: \.self) { index in
                            let choice = AppLanguage.choices[index]
                            Button {
                                languageCode = choice.code
                                AppLanguage.select(choice.code)
                            } label: {
                                HStack {
                                    Text(verbatim: choice.name)
                                    Spacer(minLength: 6)
                                    if choice.code == languageCode {
                                        Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .font(.system(size: 12))
                                .padding(.horizontal, 7)
                                .frame(height: 27)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.hover(cornerRadius: 6))
                            .accessibilityAddTraits(choice.code == languageCode ? .isSelected : [])
                        }
                    }
                }
                .thinScroller()
                .frame(maxHeight: min(300, popoverHeight - 54))
                if languageCode != AppLanguage.launchCode {
                    Divider()
                    Button("Relaunch to Apply") { AppLanguage.relaunch() }
                        .buttonStyle(.appPrimarySmall)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(8)
            .frame(width: max(180, min(216, popoverWidth)))
        }
    }

    private func bottomLabel(symbol: String, title: Text) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .accessibilityHidden(true)
            title.font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.72)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, minHeight: 40)
        .contentShape(.rect)
    }
}
