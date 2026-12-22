import AppKit
import SwiftUI

/// The app's language selection applies when the bundle is relaunched. Both Settings and the sidebar
/// use the same preference; changing it never treats an uncommitted preview as the running UI language.
@MainActor
struct AppLanguage {
    static let choices: [(code: String, name: String)] = [
        ("", String(localized: "System Default")), ("en", "English"), ("de", "Deutsch"), ("zh-Hant", "繁體中文"),
        ("zh-HK", "粵語"), ("zh-Hans", "简体中文"), ("ja", "日本語"), ("ko", "한국어"), ("fr", "Français"),
        ("es", "Español"), ("pl", "Polski"), ("th", "ไทย"),
    ]

    static let launchCode = selectedCode

    static var selectedCode: String {
        let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        return (domain?["AppleLanguages"] as? [String])?.first ?? ""
    }

    static func select(_ code: String) {
        guard choices.contains(where: { $0.code == code }), selectedCode != code else { return }
        if code.isEmpty {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([code], forKey: "AppleLanguages")
        }
    }

    /// Opens a fresh copy once the current app has quit, retaining the existing restart workflow.
    static func relaunch() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; open \"$0\"", path]
        do {
            try task.run()
            NSApp.terminate(nil)
        } catch {
            // Keep the app open; the chosen language remains available for the next launch.
            NSApp.presentError(error)
        }
    }
}
