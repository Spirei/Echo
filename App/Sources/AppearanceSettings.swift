import SwiftUI

/// A single place for display preferences across the vault, settings, and lock screen.
struct AppearanceSettings: View {
    @AppStorage(Pref.pagePalette) private var pagePalette = PagePalette.original
    @AppStorage(Pref.sidebarScenes) private var sidebarScenes = true
    @AppStorage(Pref.menuBarIcon) private var menuBarIcon = MenuBarGlyph.Style.fingerprint
    @AppStorage(Pref.reduceMotion) private var reduceMotion = false
    @AppStorage(Pref.secretRevealAnimation) private var secretRevealAnimation = false
    @AppStorage(Pref.reduceTransparency) private var reduceTransparency = false
    @AppStorage(Pref.fullDoorAnimation) private var fullDoorAnimation = false
    @AppStorage(Pref.lockScreen) private var lockScreen = LockScreenStyle.whenUnset.rawValue
    @AppStorage(Pref.buttonAccent) private var buttonAccent = ButtonAccent.echo
    @AppStorage(Pref.customButtonAccent) private var customButtonAccent = ButtonAccent.defaultCustomHex
    @AppStorage(Pref.showPasswordsByDefault) private var showPasswordsByDefault = true
    @AppStorage(Pref.codesLayout) private var codesLayout = CodesLayout.tiles
    @AppStorage(Pref.showIcons) private var showIcons = true
    @AppStorage(Pref.itemIconStyle) private var itemIconStyle = ItemIconStyle.roundedSquare

    var body: some View {
        Form {
            Section {
                LabeledContent("Appearance") {
                    AppearanceSelector(width: 280)
                }
                LabeledContent("Page palette") {
                    AppSegmented(options: PagePalette.allCases.map { ($0, $0.title) },
                                 selection: $pagePalette, compact: true)
                        .frame(width: 360)
                        .accessibilityLabel(Text("Page palette"))
                }
                Toggle("Sidebar scenes", isOn: $sidebarScenes)
                ApplicationArtworkPicker()
                LabeledContent("Menu bar icon") {
                    HStack(spacing: 12) {
                        Image(nsImage: MenuBarGlyph.image(style: menuBarIcon))
                            .renderingMode(.template)
                            .foregroundStyle(.primary)
                            .accessibilityHidden(true)
                        AppSegmented(options: MenuBarGlyph.Style.allCases.map { ($0, $0.title) },
                                     selection: $menuBarIcon, compact: true)
                            .frame(width: 160)
                            .accessibilityLabel(Text("Menu bar icon"))
                    }
                }

                LabeledContent("Button accent color") {
                    ButtonAccentPicker(selection: $buttonAccent, customHex: $customButtonAccent)
                }
            } header: {
                Text("Theme")
            }

            Section {
                Toggle("Show passwords by default", isOn: $showPasswordsByDefault)
                LabeledContent("Verification code layout") {
                    AppSegmented(options: [(CodesLayout.tiles, "Tiles"), (.list, "List")],
                                 selection: $codesLayout, compact: true)
                        .frame(width: 160)
                }
                LabeledContent("Icon and avatar shape") {
                    HStack(spacing: 12) {
                        Image(systemName: "globe")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.black.opacity(0.7))
                            .frame(width: 26, height: 26)
                            .background(.white, in: itemIconStyle.shape(size: 26))
                            .accessibilityHidden(true)
                        AppSegmented(options: ItemIconStyle.allCases.map { ($0, $0.title) },
                                     selection: $itemIconStyle, compact: true)
                            .frame(width: 190)
                    }
                    .accessibilityLabel(Text("Icon and avatar shape"))
                }
                Toggle("Show website icons", isOn: $showIcons)
                    .onChange(of: showIcons) { _, on in if !on { IconStore.shared.clear() } }
            } header: {
                Text("Vault")
            } footer: {
                Text("Website icons use the built-in catalog or your vault server. Cached icons are encrypted.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                LabeledContent {
                    AppSegmented(options: LockScreenStyle.allCases.map { ($0.rawValue, $0.title) },
                                 selection: $lockScreen, compact: true)
                        .accessibilityLabel(Text("Lock screen"))
                        .frame(width: 210)
                } label: {
                    Text("Lock screen")
                    Text("Classic: a frosted layer with the vault door, opening like a gate. Transparent: the desktop shows through, blurred.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if LockScreenStyle.showsDoor(style: lockScreen) {
                    Toggle(isOn: $fullDoorAnimation) {
                        Text("Full vault-door animation")
                        Text("The door drifts while it waits, turns its rings into line and comes apart before the gate opens, and builds itself again when you lock. Enabling this increases CPU usage and power consumption.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .disabled(reduceMotion)
                }
            } header: {
                Text("Lock screen")
            }
            Section {
                Toggle(isOn: $secretRevealAnimation) {
                    Text("Password reveal animation")
                    Text("Roll characters when showing or hiding passwords and other secret fields.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .disabled(reduceMotion)
                Toggle(isOn: $reduceMotion) {
                    Text("Reduce motion")
                    Text("Turns off animations across Echo, including sync spinning and transitions, to lower CPU and battery usage.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle(isOn: $reduceTransparency) {
                    Text("Reduce transparency")
                    Text("Replaces window blur, translucent panels and gradient glows with solid backgrounds to lower GPU and CPU usage.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("Motion and transparency")
            } footer: {
                if LockScreenStyle.showsDoor(style: lockScreen) {
                    Text("With Reduce Motion on, the lock screen fades in and out instead of sliding.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("Use standard macOS lists", isOn: Binding(
                    get: { AssistiveTech.shared.systemListsOn },
                    set: { AssistiveTech.shared.systemListsOn = $0 }))
            } footer: {
                Text("Shows the item list and sidebar the way Mail and Finder do. They turn on by themselves while VoiceOver or Switch Control is running. Groups open with the standard arrow and some animations are simpler.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .thinScroller()
    }
}

/// The same appearance selector in Settings and the account area.
struct AppearanceSelector: View {
    @AppStorage(Pref.appearance) private var appearance = AppearanceSetting.system
    @State private var selectedAppearance = AppearanceSetting.current
    let width: CGFloat

    var body: some View {
        AppSegmented(options: [(AppearanceSetting.system, "System"), (.light, "Light"), (.dark, "Dark")],
                     selection: $selectedAppearance, compact: true)
            .accessibilityLabel(Text("Appearance"))
            .frame(width: width)
            .onChange(of: selectedAppearance) { _, selected in
                DispatchQueue.main.async {
                    guard selectedAppearance == selected else { return }
                    appearance = selected
                }
            }
            .onChange(of: appearance) { _, value in
                if selectedAppearance != value { selectedAppearance = value }
            }
    }
}
