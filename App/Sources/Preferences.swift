import Foundation
import Security
import SwiftUI

/// UserDefaults keys for settings. Secrets (header values) live in the Keychain instead.
enum Pref {
    static let appearance = "appearance"           // "system" | "light" | "dark"
    static let pagePalette = "pagePalette"
    private static let legacyGraphiteDark = "graphiteDark"
    static let autoLockMinutes = "autoLockMinutes" // 0 = never
    static let lockOnSleep = "lockOnSleep"
    /// Opt-in: disables animations across Echo (sync spinner, transitions, lock-screen motion) to lower CPU and battery usage.
    static let reduceMotion = "reduceMotion"
    static let secretRevealAnimation = "secretRevealAnimation"
    static let appIconStyle = "appIconStyle"
    static let itemIconStyle = "itemIconStyle"
    static let menuBarIcon = "menuBarIcon"
    static let buttonAccent = "buttonAccent"
    static let customButtonAccent = "customButtonAccent"
    static let showPasswordsByDefault = "showPasswordsByDefault"
    static let codesLayout = "codesLayout"
    /// Opt-in: replaces window blur, translucent materials and gradient glows with solid backgrounds to lower GPU and CPU usage.
    static let reduceTransparency = "reduceTransparency"
    /// Opt-in, Classic lock screen only: the vault door drifts on the lock screen and plays its open/close sequences (by default only the gate's
    /// plates slide). A new key, so everyone starts with it off, including people who had the old default
    /// `lockAnimations` (retired: it was on by default, so its stored value says nothing about what anyone chose).
    static let fullDoorAnimation = "fullDoorAnimation"
    /// LockScreenStyle: "transparent" (default: the desktop shows through, blurred) | "classic".
    /// Registered only: a stored choice is left as it is.
    static let lockScreen = "lockScreen"
    static let clipboardSeconds = "clipboardSeconds" // 0 = never clear
    static let showIcons = "showIcons"
    static let sshAgent = "sshAgent"                 // serve SSH key items over the agent socket
    static let sshApprovalSeconds = "sshApprovalSeconds" // 0 = ask for every signature
    static let cli = "cli"                               // answer the `cw` command
    static let cliApprovalSeconds = "cliApprovalSeconds"
    static let browser = "browser"                       // answer the Safari/Chrome extension
    static let browserApprovalSeconds = "browserApprovalSeconds" // how long a Touch ID covers the extension (0 = every time)
    static let browserAutoShow = "browserAutoShow"       // the extension opens its suggestions when a login field is focused (on by default)
    /// Where to unlock when the browser asks to fill while the vault is locked: "window" | "palette" | "menuBar".
    static let browserUnlock = "browserUnlock"
    /// After filling a login with no one-time-code field on the page, put that login's code on the clipboard (off until dogfooded).
    static let browserCopyTotpAfterFill = "browserCopyTotpAfterFill"
    static let accessStatus = "accessStatus"             // temporary access shows at the notch (on unless turned off)
    static let accessStatusPosition = "accessStatusPosition" // NotchPosition: "notch" | "topLeft" | "topRight" | "custom"
    static let approvalStyle = "approvalStyle"               // "window" (default) | "notch": where approval requests appear
    static let accessStatusOrigin = "accessStatusOrigin"     // "x,y": top centre of the dragged status, in screen points
    static let checkUpdates = "checkUpdates"             // opt-in: look at GitHub's latest release daily
    static let hideFromCapture = "hideFromCapture"       // windows stay out of screen sharing, recordings and screenshots
    static let timeoutAction = "timeoutAction"           // after inactivity: "lock" or "logOut" (accounts may override)
    static let showMenuBar = "showMenuBar"               // the menu bar icon and its panel
    static let closeToMenuBar = "closeToMenuBar"         // closing the window leaves the Dock; Echo waits in the menu bar
    static let systemLists = "useSystemLists"           // the vault window's item list and sidebar as standard macOS lists
    /// Opt-in: ask the front browser for its tab address (Automation). A new key, so it stays off until chosen.
    static let matchFrontTab = "matchFrontTab"
    /// The menu bar and palette reminder was dismissed. Turning the feature off sets this too, so it does not return.
    static let matchFrontTabDismissed = "matchFrontTabDismissed"
    /// Opt-in: the login the front window's title names comes first in the palette, by the rule in `windowTitleRule`.
    static let matchWindowTitle = "matchWindowTitle"
    static let windowTitleRule = "windowTitleRule" // see AutoTypeRule
    /// Opt-in: the command palette opens where it was last dragged instead of centered on the screen.
    static let rememberPalettePosition = "rememberPalettePosition"
    /// That spot: the middle of the palette's top edge, "x,y" in screen coordinates. Cleared when the option goes off.
    static let palettePosition = "palettePosition"
    static let settingsWindowOrigin = "settingsWindowOrigin"
    static let vaultSidebarWidth = "vaultSidebarWidth"
    /// Opt-in: a new login's websites are saved as the site only ("https://example.com"), without path or query.
    static let newItemSiteOnly = "newItemSiteOnly"

    static func register() {
        // Preserve the chosen palette while making it available in light and dark appearances.
        let defaults = UserDefaults.standard
        if defaults.string(forKey: appearance) == "graphite" {
            defaults.set(PagePalette.graphite.rawValue, forKey: pagePalette)
            defaults.set("dark", forKey: appearance)
        } else if defaults.object(forKey: pagePalette) == nil, defaults.bool(forKey: legacyGraphiteDark) {
            defaults.set(PagePalette.graphite.rawValue, forKey: pagePalette)
        }
        UserDefaults.standard.register(defaults: [
            appearance: "system", pagePalette: PagePalette.original.rawValue, autoLockMinutes: 15, lockOnSleep: true,
            reduceMotion: false, reduceTransparency: false, fullDoorAnimation: false, secretRevealAnimation: false, appIconStyle: "echo", itemIconStyle: ItemIconStyle.roundedSquare.rawValue, menuBarIcon: MenuBarGlyph.Style.fingerprint.rawValue,
            buttonAccent: ButtonAccent.echo.rawValue, customButtonAccent: ButtonAccent.defaultCustomHex, showPasswordsByDefault: true, codesLayout: CodesLayout.tiles.rawValue,
            lockScreen: LockScreenStyle.whenUnset.rawValue, clipboardSeconds: 30,
            hideFromCapture: false, timeoutAction: "lock", // opt-in: some screen tools and recordings need the window
            showMenuBar: true, closeToMenuBar: false, matchFrontTab: false, matchFrontTabDismissed: false, matchWindowTitle: false,
            rememberPalettePosition: false, newItemSiteOnly: false, browserAutoShow: true, browserApprovalSeconds: 600,
            browserUnlock: "window",
        ])
        UserDefaults.standard.removeObject(forKey: "lockAnimations") // retired (see fullDoorAnimation)
        UserDefaults.standard.removeObject(forKey: "lockDoor") // retired: the Transparent lock screen has no door
        UserDefaults.standard.removeObject(forKey: "lockTransition") // retired: the Transparent lock screen doesn't animate
    }

    static var colorScheme: ColorScheme? {
        switch UserDefaults.standard.string(forKey: appearance) {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }
}

/// Shared by the verification code page and Appearance settings.
enum CodesLayout: String { case tiles, list }


/// Preserve explicitly chosen preferences outside the app bundle across a local reinstall.
@MainActor
final class PreferencePersistence {
    static let shared = PreferencePersistence()

    private let defaults = UserDefaults.standard
    private var observer: NSObjectProtocol?
    private var lastSaved: NSDictionary?

    private static var keys: Set<String> {
        Set([
            Pref.appearance, Pref.pagePalette, Pref.appIconStyle, Pref.itemIconStyle, Pref.menuBarIcon, Pref.buttonAccent,
            Pref.customButtonAccent, Pref.showPasswordsByDefault, Pref.codesLayout, Pref.reduceMotion,
            Pref.secretRevealAnimation, Pref.reduceTransparency, Pref.fullDoorAnimation, Pref.lockScreen,
            Pref.showIcons, Pref.autoLockMinutes, Pref.lockOnSleep, Pref.timeoutAction, Pref.clipboardSeconds,
            Pref.hideFromCapture, Pref.sshAgent, Pref.sshApprovalSeconds, Pref.cli, Pref.cliApprovalSeconds,
            Pref.browser, Pref.browserApprovalSeconds, Pref.browserAutoShow, Pref.browserUnlock,
            Pref.browserCopyTotpAfterFill, Pref.accessStatus, Pref.accessStatusPosition, Pref.approvalStyle,
            Pref.accessStatusOrigin, Pref.showMenuBar, Pref.closeToMenuBar, Pref.systemLists,
            Pref.matchFrontTab, Pref.matchFrontTabDismissed, Pref.matchWindowTitle, Pref.windowTitleRule, Pref.rememberPalettePosition,
            Pref.palettePosition, Pref.settingsWindowOrigin, Pref.vaultSidebarWidth, Pref.newItemSiteOnly,
            "graphiteDark", "AppleLanguages", "sidebarTypesExpanded", "sidebarFoldersExpanded",
            "itemSort", "itemSortAscending", "sendFilter", "sendSort", "sendSortAscending",
            "menuBarShelf", "generatorMode", "generator", "passphraseGenerator", "pinGenerator"
        ] + GlobalAction.allCases.map {
            $0 == .palette ? "paletteShortcut" : "shortcut." + $0.rawValue
        })
    }

    private var url: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Echo", directoryHint: .isDirectory)
            .appending(path: "Preferences.plist")
    }

    private var explicitValues: [String: Any] {
        guard let domain = Bundle.main.bundleIdentifier else { return [:] }
        return defaults.persistentDomain(forName: domain) ?? [:]
    }

    /// Existing preferences always win. Backfill only missing user choices from the saved snapshot.
    func restore() {
        guard let url, let data = try? Data(contentsOf: url),
              let saved = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return }
        let current = explicitValues
        for (key, value) in saved where Self.keys.contains(key) && current[key] == nil {
            defaults.set(value, forKey: key)
        }
    }

    func start() {
        guard observer == nil else { return }
        save()
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
                                                            object: nil, queue: .main) { _ in
            Task { @MainActor in PreferencePersistence.shared.save() }
        }
    }

    func save() {
        guard let url else { return }
        let values = explicitValues.filter { Self.keys.contains($0.key) }
        let snapshot = values as NSDictionary
        guard lastSaved?.isEqual(to: values) != true else { return }
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            lastSaved = snapshot
        } catch {
            // UserDefaults remains the primary store if its recovery copy is unavailable.
        }
    }
}
