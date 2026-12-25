import SSHAgent
import AppIntents
import AuthenticationServices
#if DEBUG
import AppKit
import TriCrypto
import SwiftUI
import TipKit
import VaultwardenAPI
import SecretsAgent

/// Debug-only: `Echo --snapshot` renders key screens offscreen in light and dark
/// to PNGs, so UI can be reviewed without screen-recording permission. Exits when done.
@MainActor
enum Snapshot {
    /// Scalable Tools/Access layouts, with isolated accounts and entirely synthetic records.
    static func runToolsWorkspaceIfRequested() {
        guard CommandLine.arguments.contains("--selftest-tools-preview") else { return }
        AccountStore.namespace = "SecretsUXPreview-" + UUID().uuidString
        AutoFillIdentities.isEnabled = false
        // ECHO_SNAPSHOT_DIR (the group container) lets tools outside the sandbox read the renders.
        let root = ProcessInfo.processInfo.environment["ECHO_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.temporaryDirectory
        let directory = root.appendingPathComponent("tools-workspace-preview-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let model = AppModel()
        model.setPreviewAccounts([SavedAccount(id: "demo", email: "alex@example.com", serverKind: "selfHosted",
            serverURL: "https://vault.example.com", kdf: .pbkdf2(iterations: 600_000), protectedUserKey: "")])
        model.previewUnlocked = true; model.phase = .vault
        model.showsAPIKeyTools = true
        model.items = ToolsPreviewFixture.keys() + ToolsPreviewFixture.realKeys
        let profiles = ToolsPreviewFixture.profiles(64)
        let real = ToolsPreviewFixture.realTools
        let envImport = try? EnvImportFile(data: Data("OPENAI_API_KEY=test-only-one\nSEARCH_API_KEY=test-only-two\nPORT=3000\nVITE_PUBLIC_KEY=test-only-public\nNODE_OPTIONS=--require=disabled\n".utf8))
        var long = profiles[0]
        long.displayName = "Documentation and research assistant for customer support projects across multiple development environments"
        long.directory = "/Users/alex/Projects/customer-support-and-documentation-assistant/experiments/knowledge-base"
        var grants = SecretsGrantStore()
        var target = real[0]; target.executable = "/usr/bin/true"; target.directory = "/tmp"
        if let launch = try? LaunchIdentity.capture(target) {
            for n in 0..<2 {
                let caller = SecretsCallerIdentity(pid: Int32(1200 + n), uid: 501, startedSeconds: 1, startedMicros: 0, codeHash: Data([1]), path: "/bin/zsh")
                grants.grant(n == 0 ? .tenMinutes : .untilLock, for: .init(caller: caller, helper: "/Applications/Echo.app/Contents/MacOS/tw",
                    revision: "synthetic", credentialFingerprint: "synthetic", launch: launch, tool: real[n].name))
            }
        }
        let sshTrusts = [
            SSHTrust(trustKey: "terminal", keyID: "fake-github", displayName: "Terminal", keyName: "GitHub development", until: Date.now.addingTimeInterval(600)),
            SSHTrust(trustKey: "editor", keyID: "fake-server", displayName: "Editor", keyName: "Development server", until: nil),
            SSHTrust(trustKey: "expired", keyID: "old", displayName: "Expired fixture must stay hidden", keyName: "Expired key", until: Date.now.addingTimeInterval(-1))
        ]
        let always = [SSHAllowlistEntry(trustKey: "trusted-terminal", displayName: "Trusted Terminal")]
        // Typed pieces: one long inferred expression here is past the compiler's type-check budget on CI.
        let outcomes: [SSHAccessOutcome] = [.allowedOnce, .denied, .timedOut, .allowlisted, .locked,
                                            .allowedForTenMinutes, .allowedUntilLock, .reusedTrust]
        let history: [SSHAccessEvent] = (0..<200).map { (n: Int) -> SSHAccessEvent in
            let date: Date = Date.now.addingTimeInterval(-Double(n * 60))
            let via: String = n % 2 == 0 ? "ssh" : "git"
            return SSHAccessEvent(id: UUID(), date: date, appName: "Terminal \(n % 12)", via: via,
                                  path: "/usr/bin/ssh", keyName: "Development Key \(n % 16)", outcome: outcomes[n % 8],
                                  operation: [SSHOperationRecord(kind: "login", detail: "git"), SSHOperationRecord(kind: "git"), nil][n % 3])
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let views: [(String, AnyView, CGSize)] = [
                ("guide-key", AnyView(ToolSetupGuide(previewStep: .key, previewProfiles: [])), CGSize(width: 640, height: 640)),
                ("guide-tool", AnyView(ToolSetupGuide(previewStep: .tool, previewProfiles: real)), CGSize(width: 640, height: 640)),
                ("guide-tool-selected", AnyView(ToolSetupGuide(previewStep: .tool, previewProfiles: [real[0]])), CGSize(width: 640, height: 640)),
                ("guide-tool-attention", AnyView(ToolSetupGuide(previewStep: .tool, previewProfiles: [profiles[3]])), CGSize(width: 640, height: 640)),
                ("guide-helper", AnyView(ToolSetupGuide(previewStep: .helper, previewProfiles: real)), CGSize(width: 640, height: 640)),
                ("guide-launch", AnyView(ToolSetupGuide(previewStep: .launch, previewProfiles: real)), CGSize(width: 640, height: 640)),
                ("guide-daily", AnyView(ToolSetupGuide(previewStep: .daily, previewProfiles: real)), CGSize(width: 640, height: 640)),
                ("env-import", AnyView(EnvKeyImportSheet(previewFile: envImport)), CGSize(width: 600, height: 640)),
                ("env-export", AnyView(EnvReferenceExport(profile: real[2])), CGSize(width: 520, height: 480)),
                ("env-saved", AnyView(EnvReferenceExport(profile: real[2], previewSavedURL: URL(fileURLWithPath: "/Users/alex/Projects/storefront/.env.echo"))), CGSize(width: 520, height: 480)),
                ("ready-detail", AnyView(ToolLaunchesPane(previewProfiles: [real[2]], previewDetail: true)), CGSize(width: 440, height: 780)),
                ("repair-key", AnyView(ToolLaunchesPane(previewProfiles: [ToolsPreviewFixture.profiles(4, keys: 1)[3]], previewDetail: true)), CGSize(width: 440, height: 900)),
                ("repair-paused", AnyView(ToolLaunchesPane(previewProfiles: [real[6]], previewDetail: true)), CGSize(width: 440, height: 900)),
                ("repair-account", AnyView(ToolLaunchesPane(previewProfiles: [ToolsPreviewFixture.profiles(6, keys: 1)[5]], previewDetail: true)), CGSize(width: 440, height: 900)),
                ("repair-helper", AnyView(ToolLaunchesPane(previewProfiles: Array(profiles.prefix(1)), previewHelperState: .wrongLink)), CGSize(width: 440, height: 780)),
                ("repair-helper-detail", AnyView(ToolLaunchesPane(previewProfiles: [real[0]], previewDetail: true, previewHelperState: .wrongLink)), CGSize(width: 440, height: 780)),
                ("helper-setup", AnyView(TerminalHelperSetup()), CGSize(width: 580, height: 600)),
                ("launch-advanced", AnyView(ToolLaunchesPane(previewProfiles: Array(profiles.prefix(1)), previewDetail: true, previewAdvanced: true)), CGSize(width: 740, height: 1000)),
                ("empty", AnyView(ToolLaunchesPane(previewProfiles: [])), CGSize(width: 1040, height: 720)),
                ("one", AnyView(ToolLaunchesPane(previewProfiles: [real[0]])), CGSize(width: 1040, height: 760)),
                ("real", AnyView(ToolLaunchesPane(previewProfiles: real)), CGSize(width: 1040, height: 760)),
                ("ten", AnyView(ToolLaunchesPane(previewProfiles: Array(profiles.prefix(10)))), CGSize(width: 1040, height: 760)),
                ("64", AnyView(ToolLaunchesPane(previewProfiles: profiles)), CGSize(width: 1100, height: 800)),
                ("64-compact", AnyView(ToolLaunchesPane(previewProfiles: profiles)), CGSize(width: 440, height: 780)),
                ("16-key-detail", AnyView(ToolLaunchesPane(previewProfiles: Array(profiles.prefix(1)), previewDetail: true)), CGSize(width: 440, height: 820)),
                ("no-results", AnyView(ToolLaunchesPane(previewProfiles: profiles, previewQuery: "not-a-saved-tool")), CGSize(width: 1040, height: 760)),
                ("attention", AnyView(ToolLaunchesPane(previewProfiles: profiles, previewFilter: .attention)), CGSize(width: 1040, height: 760)),
                ("duplicates", AnyView(ToolLaunchesPane(previewProfiles: profiles, previewQuery: "Shared assistant")), CGSize(width: 1040, height: 760)),
                ("long", AnyView(ToolLaunchesPane(previewProfiles: [long], previewDetail: true)), CGSize(width: 440, height: 820)),
                ("access", AnyView(AccessPane(previewProfiles: real, previewGrants: grants.activeGrants(), previewSSHTrusts: sshTrusts, previewAlways: always, previewHistory: history)), CGSize(width: 960, height: 850)),
                ("access-compact", AnyView(AccessPane(previewProfiles: real, previewGrants: grants.activeGrants(), previewSSHTrusts: sshTrusts, previewAlways: always, previewHistory: history)), CGSize(width: 440, height: 800)),
                ("history-200", AnyView(AccessPane(previewProfiles: [], previewGrants: [], previewSSHTrusts: [], previewAlways: [], previewHistory: history, previewShowsHistory: true)), CGSize(width: 960, height: 760)),
                ("notch-collapsed", AnyView(NotchPreview(expanded: false, notch: true, real: real)), CGSize(width: 620, height: 380)),
                ("notch-expanded", AnyView(NotchPreview(expanded: true, notch: true, real: real)), CGSize(width: 620, height: 380)),
                ("notch-request", AnyView(NotchPreview(expanded: true, notch: true, real: real, request: true)), CGSize(width: 620, height: 380)),
                ("notch-capsule", AnyView(NotchPreview(expanded: false, notch: false, real: real)), CGSize(width: 620, height: 380)),
                ("history-compact", AnyView(AccessPane(previewProfiles: [], previewGrants: [], previewSSHTrusts: [], previewAlways: [], previewHistory: history, previewShowsHistory: true)), CGSize(width: 440, height: 800))
            ]
            let only = ProcessInfo.processInfo.environment["ECHO_TOOLS_PREVIEW_ONLY"]
            for (stage, view, size) in views where only == nil || only == stage || stage.hasPrefix((only ?? "") + "-") {
                render(view.background { WindowBackdrop() }.environment(model).environment(\.colorScheme, name == "dark" ? .dark : .light),
                       size: size, appearance: appearance, to: directory.appendingPathComponent("tools-workspace-" + stage + "-" + name + ".png"))
            }
        }
        if ProcessInfo.processInfo.environment["ECHO_SNAPSHOT_STDOUT"] == "1" {
            try? FileManager.default.removeItem(at: directory)
        } else { print(directory.path) }
        exit(0)
    }

    /// Synthetic journey renders, isolated before model construction; no provider, account login or key delivery.
    static func runAPIKeyJourneyIfRequested() {
        guard CommandLine.arguments.contains("--selftest-api-key-preview") else { return }
        AccountStore.namespace = "SecretsUXPreview-" + UUID().uuidString
        AutoFillIdentities.isEnabled = false
        let dir = (ProcessInfo.processInfo.environment["ECHO_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.temporaryDirectory).appendingPathComponent("api-key-preview-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let model = AppModel()
        model.showsAPIKeyTools = true
        model.setPreviewAccounts([SavedAccount(id: "demo", email: "alex@example.com", serverKind: "selfHosted",
            serverURL: "https://vault.example.com", kdf: .pbkdf2(iterations: 600_000), protectedUserKey: "")])
        model.previewUnlocked = true; model.phase = .vault
        let item = APIKeyTemplate.fixture
        var secondKey = VaultItem(id: "search-key-demo", accountId: "demo", kind: .note, name: "Search API · development",
            username: nil, host: nil, password: nil, totp: nil, notes: nil, favorite: false)
        secondKey.customFields = [CustomField(name: APIKeyTemplate.keyField, value: "second-test-only", kind: .hidden),
                                 CustomField(name: APIKeyTemplate.environmentField, value: "SEARCH_API_KEY", kind: .text)]
        model.items = [item, secondKey]
        var longVariableItem = item
        let longVariable = String(repeating: "PROJECT_", count: 15) + "API_KEY"
        if let index = longVariableItem.customFields.firstIndex(where: { $0.name == APIKeyTemplate.environmentField }) {
            longVariableItem.customFields[index].value = longVariable
        }
        longVariableItem.fields = item.fields.map { field in
            field.label == APIKeyTemplate.environmentField
                ? ItemField(label: field.label, value: longVariable, monospaced: true) : field
        }
        let reference = ToolLaunchReference(accountID: item.accountId, itemID: item.id)
        let profile = SecretsProfile(name: "tool-demo", accountID: item.accountId, itemID: item.id,
            field: .hidden(APIKeyTemplate.keyField), variable: "ANTHROPIC_API_KEY", executable: "/usr/bin/env",
            arguments: ["node", "scripts/assistant.mjs"], directory: "/Users/alex/Projects/documentation-assistant",
            displayName: "Documentation assistant")
        var multiProfile = profile
        multiProfile.name = "tool-research"; multiProfile.displayName = "Research assistant"
        multiProfile.additionalBindings = [.init(accountID: "demo", itemID: secondKey.id, field: .hidden(APIKeyTemplate.keyField), variable: "SEARCH_API_KEY")]
        var prefill = EditItemSheet.Prefill(); prefill.apiKey = true; prefill.accountIDs = ["demo"]
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let scheme: ColorScheme = name == "dark" ? .dark : .light
            let views: [(String, AnyView, CGSize)] = [
                ("editor", AnyView(EditItemSheet(mode: .create(.secureNote), prefill: prefill, inPanel: true)), CGSize(width: 760, height: 760)),
                ("key-detail", AnyView(ItemDetail(item: item, previewSecretProfiles: [profile, multiProfile])), CGSize(width: 720, height: 920)),
                ("key-detail-compact", AnyView(ItemDetail(item: item, previewSecretProfiles: [profile, multiProfile])), CGSize(width: 360, height: 920)),
                ("key-detail-long-variable", AnyView(ItemDetail(item: longVariableItem, previewSecretProfiles: [profile])), CGSize(width: 480, height: 980)),
                ("tools-empty", AnyView(ToolLaunchesPane()), CGSize(width: 760, height: 680)),
                ("setup", AnyView(ToolLaunchSetup(reference: reference)), CGSize(width: 640, height: 720)),
                ("claude-setup", AnyView(ToolLaunchSetup(reference: reference, previewRecipe: .claudeCode)), CGSize(width: 640, height: 1000)),
                ("review", AnyView(ToolLaunchSetup(reference: reference, previewReview: true, previewProfile: profile)), CGSize(width: 640, height: 720)),
                ("saved-tool", AnyView(ToolLaunchesPane(previewProfile: profile, previewDetail: true)), CGSize(width: 760, height: 900)),
                ("multi-tools", AnyView(ToolLaunchesPane(previewProfiles: [profile, multiProfile])), CGSize(width: 760, height: 1640)),
                ("multi-tools-compact", AnyView(ToolLaunchesPane(previewProfiles: [multiProfile])), CGSize(width: 440, height: 1240)),
                ("multi-key-setup", AnyView(ToolLaunchSetup(reference: reference, previewProfile: multiProfile)), CGSize(width: 640, height: 1100)),
                ("multi-key-review", AnyView(ToolLaunchSetup(reference: reference, previewReview: true, previewProfile: multiProfile)), CGSize(width: 640, height: 1100))
            ]
            for (stage, view, size) in views {
                render(view.background { WindowBackdrop() }.environment(model).environment(\.colorScheme, scheme), size: size, appearance: appearance,
                       to: dir.appendingPathComponent("api-key-" + stage + "-" + name + ".png"))
            }
        }
        print(dir.path)
        exit(0)
    }

    /// Standalone SSH forms only; no vault, private key, agent socket or device authentication.
    static func runSSHIfRequested() {
        guard CommandLine.arguments.contains("--selftest-ssh-preview") else { return }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ssh-preview-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let cases: [(String, NSAppearance.Name, CGSize, Bool, Bool, Int)] = [
            ("light", .aqua, CGSize(width: 560, height: 660), false, false, 60),
            ("dark", .darkAqua, CGSize(width: 560, height: 660), false, false, 38),
            ("compact", .aqua, CGSize(width: 500, height: 460), false, false, 24),
            ("repeat", .darkAqua, CGSize(width: 560, height: 660), true, false, 18),
            ("long", .aqua, CGSize(width: 560, height: 660), false, true, 12),
            ("urgent", .darkAqua, CGSize(width: 500, height: 460), false, false, 5),
            ("git", .darkAqua, CGSize(width: 560, height: 660), false, false, 50),
            ("unrecognized", .aqua, CGSize(width: 560, height: 660), false, false, 50),
            ("unverified", .aqua, CGSize(width: 560, height: 660), false, false, 50)
        ]
        for (name, appearance, size, repeated, long, seconds) in cases {
            let operation: SSHOperation = switch name {
            case "git": .git
            case "unrecognized": .unrecognized(digest: Data([1]))
            case "long": .login(user: "deploy-documentation-and-support", hostKey: Data([1]))
            default: .login(user: "git", hostKey: nil)
            }
            let prompt = SSHPrompt(id: UUID(), trustKey: "synthetic", displayName: long ? "Local development assistant with a long application name" : "Terminal",
                via: "ssh", path: long ? "/Users/alex/Projects/development-assistant/tools/isolated-environment/bin/ssh" : "/usr/bin/ssh",
                keyID: "synthetic", keyName: long ? "Development signing key for documentation and customer support projects" : "GitHub · development",
                appPath: long ? nil : "/System/Applications/Utilities/Terminal.app", waitingCount: repeated ? 3 : 1,
                operation: operation, tools: name == "git" ? ["git", "ssh-keygen"] : ["git", "ssh"], signature: name == "unverified" ? .invalid : .verified)
            render(SSHApprovalView(prompt: prompt, deadline: .now.advanced(by: .seconds(seconds)),
                                   pendingCount: repeated ? 2 : 1, leadsWithUntilLock: repeated, choose: { _ in })
                .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light),
                size: size, appearance: appearance, to: dir.appendingPathComponent("ssh-approval-" + name + ".png"))
        }
        print(dir.path)
        exit(0)
    }

    /// Reference-only previews: no AppModel, vault, Keychain, live socket or authentication is opened.
    static func runSecretsIfRequested() {
        guard CommandLine.arguments.contains("--selftest-secrets-preview") else { return }
        let dir = (ProcessInfo.processInfo.environment["ECHO_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.temporaryDirectory).appendingPathComponent("secrets-preview-" + UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let cases: [(String, NSAppearance.Name, CGSize, Bool, Bool, Int)] = [
                ("light", NSAppearance.Name.aqua, CGSize(width: 600, height: 720), false, false, 60),
                ("dark", .darkAqua, CGSize(width: 600, height: 720), false, false, 37),
                ("compact", .aqua, CGSize(width: 540, height: 520), false, false, 24),
                ("long", .aqua, CGSize(width: 600, height: 720), false, true, 18),
                ("busy", .darkAqua, CGSize(width: 600, height: 720), true, false, 12),
                ("urgent", .darkAqua, CGSize(width: 540, height: 520), false, false, 5),
                ("ten-minutes", .darkAqua, CGSize(width: 600, height: 800), false, false, 48),
                ("until-lock", .aqua, CGSize(width: 600, height: 800), false, false, 42),
                ("unverified-caller", .aqua, CGSize(width: 600, height: 720), false, false, 60),
                ("multi-key", .darkAqua, CGSize(width: 600, height: 920), false, false, 60),
                ("multi-key-light", .aqua, CGSize(width: 600, height: 920), false, false, 60)
            ]
            for (name, appearance, size, busy, long, seconds) in cases {
                // A real-looking Claude Code launch; the long case keeps the stress test for wrapping.
                var profile = SecretsProfile(name: "claude-code", accountID: "synthetic", itemID: "synthetic", field: .hidden("api-key"),
                    variable: "ANTHROPIC_API_KEY", executable: "/usr/bin/env", // capture needs a file that exists on every Mac
                    arguments: long ? ["node", "./packages/development-assistant/scripts/run-local-agent-with-project-configuration.mjs", "--project", "/Users/alex/Projects/assistant/experiments/customer-support-and-document-search", ""] : ["claude"],
                    directory: "/tmp", displayName: long ? nil : "Claude Code")
                if name.hasPrefix("multi-key") {
                    profile = SecretsProfile(name: "storefront-dev", accountID: "synthetic", itemID: "synthetic", field: .hidden("api-key"),
                        variable: "STRIPE_SECRET_KEY", executable: "/usr/bin/env", arguments: ["pnpm", "run", "dev"], directory: "/tmp",
                        displayName: "Storefront dev server",
                        additionalBindings: [.init(accountID: "synthetic", itemID: "second", field: .hidden("api-key"), variable: "SUPABASE_SERVICE_ROLE_KEY"),
                                             .init(accountID: "synthetic", itemID: "third", field: .hidden("api-key"), variable: "RESEND_API_KEY")])
                }
                let request = SecretsRunRequest(profile: profile, revision: try profile.revision(), launch: try LaunchIdentity.capture(profile))
                let prompt = SecretsController.Prompt(request: request,
                    credential: long ? "Development API credential for the local documentation and customer support assistant" : "Anthropic · personal",
                    account: "alex@example.com · vault.example.com", helper: "/Applications/Echo.app/Contents/MacOS/tw",
                    deadline: .now.advanced(by: .seconds(seconds)),
                    caller: name == "unverified-caller" ? nil : SecretsCallerIdentity(pid: 1234, uid: 501, startedSeconds: 1,
                        startedMicros: 0, codeHash: Data([1]), path: "/bin/zsh"),
                    credentials: name.hasPrefix("multi-key") ? [
                        .init(name: "Stripe · test mode", account: "alex@example.com · vault.example.com", field: "api-key", variable: "STRIPE_SECRET_KEY"),
                        .init(name: "Supabase · service role", account: "alex@example.com · vault.example.com", field: "api-key", variable: "SUPABASE_SERVICE_ROLE_KEY"),
                        .init(name: "Resend", account: "alex@example.com · vault.example.com", field: "api-key", variable: "RESEND_API_KEY")
                    ] : [])
                render(SecretsApprovalView(prompt: prompt, authenticating: busy, deny: {}, allow: { _ in },
                    initialDuration: name == "ten-minutes" ? .tenMinutes : name == "until-lock" ? .untilLock : .once)
                    .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light),
                    size: size, appearance: appearance, to: dir.appendingPathComponent("secrets-approval-" + name + ".png"))
            }
            print(dir.path)
            exit(0)
        } catch {
            print("Secrets preview failed: \(error.localizedDescription)")
            exit(1)
        }
    }

    /// `make snapshots ONLY=login,send`: render only screens whose file name contains one of these (all when empty).
    static let only: [String] = (ProcessInfo.processInfo.environment["ECHO_SNAPSHOT_ONLY"] ?? "")
        .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }

    static func wanted(_ url: URL) -> Bool {
        only.isEmpty || only.contains { url.lastPathComponent.contains($0) }
    }

    /// Door, gate and unlock-opening snapshots document Classic. Other lock screens follow the stored choice or the default.
    private static func withClassicLockScreen(_ body: () -> Void) {
        let saved = UserDefaults.standard.string(forKey: Pref.lockScreen)
        UserDefaults.standard.set(LockScreenStyle.classic.rawValue, forKey: Pref.lockScreen)
        body()
        if let saved {
            UserDefaults.standard.set(saved, forKey: Pref.lockScreen)
        } else {
            UserDefaults.standard.removeObject(forKey: Pref.lockScreen)
        }
    }

    static func runIfRequested() {
        let args = CommandLine.arguments
        guard args.contains("--snapshot") else { return }
        // Sandboxed: write inside our container and print the path. `ECHO_SNAPSHOT_DIR` sends them elsewhere
        // (a folder the sandbox can already write, e.g. build/snapshots) so other tools can read them.
        let dir = ProcessInfo.processInfo.environment["ECHO_SNAPSHOT_DIR"].map { URL(filePath: $0) }
            ?? FileManager.default.temporaryDirectory.appending(path: "snapshots", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let model = AppModel()
        model.serverKind = .selfHosted
        model.serverURL = "https://vault.home.arpa"
        model.email = "alex@example.com"
        model.serverStatus = .reachable(product: "Vaultwarden", version: "2026.6.0")
        model.touchIDEnabled = true

        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(LoginView().environment(model).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 900, height: 600), appearance: appearance,
                   to: dir.appending(path: "login-\(name).png"))
        }
        // The emailed-code step, and the code cells part-typed, full and refused.
        let verifying = AppModel()
        verifying.email = "alex@example.com"
        verifying.phase = .deviceVerification
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(LoginView().environment(verifying).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 900, height: 600), appearance: appearance,
                   to: dir.appending(path: "login-code-\(name).png"))
            render(VStack(alignment: .leading, spacing: 24) {
                CodeEntry(code: .constant("24"))
                CodeEntry(code: .constant("240719"))
                CodeEntry(code: .constant("240718"), rejected: true)
                ResendCodeButton {}
            }.padding(30).background(Color(nsColor: .windowBackgroundColor)),
                   size: CGSize(width: 420, height: 330), appearance: appearance,
                   to: dir.appending(path: "login-code-cells-\(name).png"))
        }
        let custom = AppModel()
        custom.serverKind = .selfHosted
        custom.serverURL = "https://vault.example.com"
        custom.customIdentity = "https://login.example.com"
        custom.customNotifications = "http://push.example.com"
        render(desktop(LoginView().environment(custom).tint(.brand), dark: false),
               size: CGSize(width: 900, height: 760), appearance: .aqua, to: dir.appending(path: "login-custom-light.png"))
        render(desktop(CustomEnvironmentSheet().environment(custom).tint(.brand), dark: false),
               size: CGSize(width: 480, height: 520), appearance: .aqua, to: dir.appending(path: "custom-env-light.png"))
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(UnlockView().environment(model).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 900, height: 600), appearance: appearance,
                   to: dir.appending(path: "unlock-\(name).png"))
        }

        // The vault door at rest, typing, deriving the key, a wrong password, and the unlock sequence's key moments.
        let doorFrames: [(String, VaultDoorFrozen)] = [
            ("0-rest", .init(time: 12, opened: nil)),
            ("1-typing", .init(time: 12, opened: nil, typed: 5)),
            ("2-busy", .init(time: 12.2, opened: nil, typed: 9, busy: true)),
            ("3-wrong", .init(time: 12, opened: nil, alert: 0.9)),
            ("o1-power", .init(time: 12.1, opened: 0.12, typed: 9)),
            ("o2-heaven", .init(time: 12.2, opened: 0.2, typed: 9)),
            ("o3-person", .init(time: 12.3, opened: 0.27, typed: 9)),
            ("o4-keyway", .init(time: 12.4, opened: 0.4, typed: 9)),
            ("o5-unlatch", .init(time: 12.5, opened: 0.46, typed: 9)),
            ("o6-hub", .init(time: 12.6, opened: 0.58, typed: 9)),
            ("o7-pins", .init(time: 12.7, opened: 0.7, typed: 9)),
            ("o8-louvres", .init(time: 12.8, opened: 0.8, typed: 9)),
            ("o9-core", .init(time: 13, opened: 0.92, typed: 9)),
            ("c1-runes-in", .init(time: 12.2, opened: nil, closed: 0.2)),
            ("c2-hub-in", .init(time: 12.5, opened: nil, closed: 0.6)),
            ("c3-keyway", .init(time: 12.9, opened: nil, closed: 0.78)),
            ("c4-scramble", .init(time: 13.1, opened: nil, closed: 0.98)),
            ("c5-sealed", .init(time: 13.4, opened: nil, closed: 1.3)),
        ]
        withClassicLockScreen {
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                for (frame, moment) in doorFrames {
                    render(desktop(UnlockView().environment(model).environment(\.vaultDoorFrozen, moment).tint(.brand), dark: name == "dark"),
                           size: CGSize(width: 900, height: 600), appearance: appearance,
                           to: dir.appending(path: "door-\(frame)-\(name).png"))
                }
            }
        }
        render(desktop(UnlockView().environment(model).tint(.brand), dark: false),
               size: CGSize(width: 380, height: 520), appearance: .aqua, to: dir.appending(path: "unlock-small-light.png"))

        // The unlock animation's open moment, and Settings at its default size.
        let opening = AppModel()
        opening.setPreviewAccounts([SavedAccount(id: "a", email: "alex@example.com", serverKind: "selfHosted",
                                                 serverURL: "https://vault.home.arpa", kdf: .pbkdf2(iterations: 600_000), protectedUserKey: "")])
        opening.unlockOpening = true
        withClassicLockScreen {
            render(desktop(UnlockView().environment(opening).tint(.brand), dark: false),
                   size: CGSize(width: 900, height: 600), appearance: .aqua, to: dir.appending(path: "unlock-opening-light.png"))
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(SettingsView().environment(model).tint(.brand), size: CGSize(width: 820, height: 640),
                   appearance: appearance, to: dir.appending(path: "settings-\(name).png"))
        }

        let multi = AppModel()
        multi.setPreviewAccounts([
            SavedAccount(id: "a", email: "alex@example.com", serverKind: "selfHosted", serverURL: "https://vault.home.arpa",
                         kdf: .pbkdf2(iterations: 600_000), protectedUserKey: ""),
            SavedAccount(id: "b", email: "alex@work.example", serverKind: "bitwardenUS", serverURL: "",
                         kdf: .pbkdf2(iterations: 600_000), protectedUserKey: ""),
        ])
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(UnlockView().environment(multi).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 900, height: 640), appearance: appearance,
                   to: dir.appending(path: "unlock-multi-\(name).png"))
        }

        let unsupportedModel = AppModel()
        unsupportedModel.phase = .vault
        unsupportedModel.previewUnlocked = true
        unsupportedModel.setPreviewAccounts([SavedAccount(id: "demo", email: "alex@example.com", serverKind: "selfHosted",
                                                         serverURL: "https://vault.example.com", kdf: .pbkdf2(iterations: 600_000),
                                                         protectedUserKey: "")])
        let unsupported = VaultItem(id: "future", accountId: "demo", kind: .unsupported, unsupportedType: 99,
                                    name: "Future item", username: nil, host: nil, password: nil, totp: nil, notes: nil,
                                    favorite: false)
        unsupportedModel.items = [unsupported]
        unsupportedModel.selectedID = unsupported.id
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(VaultView().environment(unsupportedModel).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 1180, height: 760), appearance: appearance,
                   to: dir.appending(path: "unsupported-\(name).png"))
        }

        let vault = AppModel()
        vault.phase = .vault
        vault.items = demoItems.map { item in
            var item = item
            item.revised = Date(timeIntervalSince1970: 1_791_123_456) // a fixed moment, so renders don't change
            item.created = Date(timeIntervalSince1970: 1_748_500_000)
            return item
        }
        vault.previewUnlocked = true
        // The demo account only: never the accounts saved on this Mac (renders end up in the README).
        vault.setPreviewAccounts([SavedAccount(id: "demo", email: "alex@example.com", serverKind: "selfHosted",
                                               serverURL: "https://vault.home.arpa", kdf: .pbkdf2(iterations: 600_000),
                                               protectedUserKey: "")])
        // The sidebar's Types group open, with a bank account, a licence and a passport in the vault: they
        // gather under Documents, which is selected. A model of its own, so the README's vault renders stay as they are.
        if wanted(dir.appending(path: "vault-documents-light.png")) || wanted(dir.appending(path: "vault-documents-dark.png")) {
            let documents = AppModel()
            documents.phase = .vault
            documents.items = (vault.items + documentSamples.map { item in
                var item = item
                item.revised = Date(timeIntervalSince1970: 1_791_123_456)
                item.created = Date(timeIntervalSince1970: 1_748_500_000)
                return item
            }).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            documents.previewUnlocked = true
            documents.setPreviewAccounts([SavedAccount(id: "demo", email: "alex@example.com", serverKind: "selfHosted",
                                                       serverURL: "https://vault.home.arpa", kdf: .pbkdf2(iterations: 600_000),
                                                       protectedUserKey: "")])
            let typesKey = "sidebarTypesExpanded"
            let savedTypes = UserDefaults.standard.object(forKey: typesKey)
            UserDefaults.standard.set(true, forKey: typesKey)
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                documents.requestedSection = nil
                documents.selectedID = documentSamples.first { $0.kind == .bankAccount }?.id
                // All Items first (a bank account open), then Documents: a section is picked by a change.
                renderWindow(VaultView().environment(documents).tint(.brand), size: CGSize(width: 1180, height: 900),
                             appearance: appearance, to: dir.appending(path: "vault-documents-all-\(name).png"),
                             thenChange: {
                                 documents.requestedSection = .section(.documents)
                                 documents.selectedID = documentSamples.first { $0.kind == .passport }?.id
                             }, to: dir.appending(path: "vault-documents-\(name).png"))
            }
            UserDefaults.standard.set(savedTypes, forKey: typesKey)
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(VaultView().environment(vault).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 1180, height: 760), appearance: appearance,
                   to: dir.appending(path: "vault-\(name).png"))
            render(desktop(CodesPane().environment(vault).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 900, height: 560), appearance: appearance, to: dir.appending(path: "codes-\(name).png"))
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "window-\(name).png"))
            // A page (left edge under the search field) with the clipboard countdown in the header.
            vault.clipboardClearsAt = .now.addingTimeInterval(22)
            vault.clipboardHoldSeconds = 30
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "window-page-item-\(name).png"))
            vault.clipboardClearsAt = nil // the pages as they usually look (they end up in the README)
            // The header bell with something waiting: its count badge sits over the circle's bright edge, not under it.
            vault.updates.noteAvailableVersion("0.6.0")
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "window-bell-badge-\(name).png"))
            vault.updates.noteAvailableVersion(nil)
            let selected = vault.selectedID
            vault.beginEditing(EditRequest(mode: .create(.sshKey)))
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "window-new-item-\(name).png"))
            vault.closeNewItemForm()
            // The Generator's "Save as SSH Key…": the new item opens with the key filled in.
            let generated = SSHKeyPair.generateEd25519(comment: "you@laptop")
            vault.beginEditing(EditRequest(mode: .create(.sshKey), prefill: EditItemSheet.Prefill(name: "you@laptop", properties: [
                "privateKey": generated.privateKey, "publicKey": generated.publicKey, "keyFingerprint": generated.fingerprint])))
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "window-new-ssh-from-generator-\(name).png"))
            vault.closeNewItemForm()
            vault.selectedID = selected
            for (page, slug) in [(SidebarSelection.codes, "codes"), (.generator, "generator"), (.watchtower, "watchtower")] {
                renderWindow(VaultView(initialSection: page).environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                             appearance: appearance, to: dir.appending(path: "window-page-\(slug)-\(name).png"))
            }
            // Renaming items (the selected one and another) updates their rows in place, under their new letters.
            let beforeRename = vault.items
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760), appearance: appearance,
                         to: dir.appending(path: "window-rename-before-\(name).png"), thenChange: {
                for i in vault.items.indices where ["GitHub", "Proton Mail"].contains(vault.items[i].name) {
                    vault.items[i].name = "Zed " + vault.items[i].name
                    vault.items[i].revised = .now
                }
            }, to: dir.appending(path: "window-rename-after-\(name).png"))
            vault.items = beforeRename
            vault.clipboardClearsAt = nil
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 430, height: 760),
                         resizeFrom: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "window-resized-\(name).png"))
            for (w, d) in [(380, 2), (400, 0), (760, 0), (400, 2)] {
                renderWindow(VaultView(initialDepth: d).environment(vault).tint(.brand), size: CGSize(width: CGFloat(w), height: 760),
                             appearance: appearance, to: dir.appending(path: "window-\(w)-depth\(d)-\(name).png"))
            }
            vault.clipboardClearsAt = .now.addingTimeInterval(22)
            vault.clipboardHoldSeconds = 30
            renderWindow(VaultView(initialDepth: 0).environment(vault).tint(.brand), size: CGSize(width: 400, height: 760),
                         appearance: appearance, to: dir.appending(path: "window-400-clipboard-\(name).png"))
            vault.clipboardClearsAt = nil
            for w in [930, 760, 400, 380] {
                renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: CGFloat(w), height: 760),
                             appearance: appearance, to: dir.appending(path: "window-\(w)-\(name).png"))
            }
            renderWindow(VaultView(initialSidebarVisible: false).environment(vault).tint(.brand),
                         size: CGSize(width: 1120, height: 760), appearance: appearance,
                         to: dir.appending(path: "window-sidebar-hidden-\(name).png"))
            if !only.isEmpty && wanted(dir.appending(path: "window-search-docked-\(name).png")) {
                renderWindow(VaultView().environment(vault).tint(.brand),
                             size: CGSize(width: 1120, height: 760), appearance: appearance,
                             to: dir.appending(path: "window-search-docked-\(name).png"), thenChange: {
                    vault.wantsSearchFocus = true
                }, to: dir.appending(path: "window-search-expanded-\(name).png"))
                vault.wantsSearchFocus = false
            }
            let settingsURL = dir.appending(path: "window-settings-placement-\(name).png")
            if !only.isEmpty && wanted(settingsURL) {
                verifySettingsPlacement(appearance: appearance, to: settingsURL)
            }
            let accountMenuURL = dir.appending(path: "window-account-menu-placement-\(name).png")
            if !only.isEmpty && wanted(accountMenuURL) {
                verifyAccountMenuPlacement(appearance: appearance, to: accountMenuURL)
            }


            // An opaque dark logo, a transparent mark and a letter fallback, all using the same tile renderer.
            let iconVault = AppModel()
            iconVault.setPreviewAccounts(vault.accounts)
            iconVault.phase = .vault
            iconVault.previewUnlocked = true
            iconVault.items = [
                VaultItem(id: "steam", name: "Steam", username: "alex", host: "steamcommunity.com", password: "demo-password", totp: nil, notes: nil, favorite: false),
                VaultItem(id: "v2ex", name: "V2EX", username: "alex", host: "v2ex.com", password: nil, totp: nil, notes: nil, favorite: false),
                VaultItem(id: "local", name: "Local account", username: nil, host: nil, password: nil, totp: nil, notes: nil, favorite: false),
            ]
            renderWindow(VaultView(initialSelection: "steam").environment(iconVault).tint(.brand),
                         size: CGSize(width: 1100, height: 760), appearance: appearance,
                         to: dir.appending(path: "window-icon-edge-\(name).png"))
            let emptyModel = AppModel()
            emptyModel.setPreviewAccounts(vault.accounts)
            emptyModel.phase = .vault
            emptyModel.previewUnlocked = true
            for category in [VaultSection.identities, .cards, .sshKeys, .favorites] {
                renderWindow(VaultView(initialSection: .section(category)).environment(emptyModel).tint(.brand),
                             size: CGSize(width: 1100, height: 640), appearance: appearance,
                             to: dir.appending(path: "window-empty-\(category)-\(name).png"))
            }
            // The gate over the vault, frozen part-way, and the lock screen it hands over to.
            withClassicLockScreen {
                let gateModel = AppModel()
                gateModel.setPreviewAccounts(multi.accounts.prefix(1).map { $0 })
                gateModel.gate = .opening
                gateModel.unlockOpenedAt = .now.addingTimeInterval(-1.05)
                for p in [0.0, 0.3, 0.7] {
                    render(ZStack {
                        desktop(VaultView().environment(vault).tint(.brand), dark: name == "dark")
                        GatePlates(progress: p).environment(gateModel)
                    }, size: CGSize(width: 1100, height: 700), appearance: appearance,
                       to: dir.appending(path: "gate-\(Int(p * 100))-\(name).png"))
                }
                render(ZStack {
                    desktop(VaultView().environment(vault).tint(.brand), dark: name == "dark")
                    UnlockView().environment(gateModel)
                }, size: CGSize(width: 1100, height: 700), appearance: appearance, to: dir.appending(path: "gate-lockscreen-\(name).png"))
                // The default (calm) gate: the door holds still in the plates, opening and closing alike, and the lock
                // screen they hand over to.
                let calmModel = AppModel()
                calmModel.setPreviewAccounts(multi.accounts.prefix(1).map { $0 })
                for (motion, slug) in [(AppModel.GateMotion.opening, "open"), (.closing, "close")] {
                    calmModel.gate = motion
                    for p in [0.0, 0.5] {
                        render(ZStack {
                            desktop(VaultView().environment(vault).tint(.brand), dark: name == "dark")
                            GatePlates(progress: p).environment(calmModel)
                        }, size: CGSize(width: 1100, height: 700), appearance: appearance,
                           to: dir.appending(path: "gate-calm-\(slug)-\(Int(p * 100))-\(name).png"))
                    }
                }
                calmModel.gate = nil
                render(ZStack {
                    desktop(VaultView().environment(vault).tint(.brand), dark: name == "dark")
                    UnlockView().environment(calmModel)
                }, size: CGSize(width: 1100, height: 700), appearance: appearance, to: dir.appending(path: "gate-calm-lockscreen-\(name).png"))
            }
            renderWindow(UnlockView().environment(vault).tint(.brand), size: CGSize(width: 400, height: 640),
                         appearance: appearance, to: dir.appending(path: "unlock-400-\(name).png"))
        }
        // Shared vaults and folders, under their plain names: My Folders in the sidebar, a shared vault's section with
        // its shared folders, an item's Shared vault row, and the move and shared-folder sheets.
        let plainItems = vault.items
        vault.folders = [Grouping(id: "f-personal", name: "Personal"), Grouping(id: "f-work", name: "Work")]
        vault.organizations = [Grouping(id: "org-nw", name: "Northwind", children: [
            Grouping(id: "col-eng", name: "Engineering", canWrite: true),
            Grouping(id: "col-eng-be", name: "Engineering/Backend", canWrite: true),
            Grouping(id: "col-eng-fe", name: "Engineering/Frontend", canWrite: true),
            Grouping(id: "col-ops", name: "Operations", canWrite: true)])]
        vault.items = vault.items.map { item in
            var item = item
            if item.id == "1" { item.organizationId = "org-nw"; item.collectionIds = ["col-eng-fe"] }
            if item.id == "5" { item.organizationId = "org-nw"; item.collectionIds = ["col-eng-be", "col-ops"] }
            if item.id == "2" { item.folderId = "f-work"; item.folderName = "Work" }
            if item.id == "3" { item.folderId = "f-personal"; item.folderName = "Personal" }
            return item
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            renderWindow(VaultView(initialSelection: "1").environment(vault).tint(.brand), size: CGSize(width: 1180, height: 860),
                         appearance: appearance, to: dir.appending(path: "vault-shared-\(name).png"))
            render(desktop(CodesPane().environment(vault).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 900, height: 620), appearance: appearance, to: dir.appending(path: "vault-shared-codes-\(name).png"))
            vault.selectedID = "5" // in two shared folders: each a pill
            renderWindow(VaultView(initialSelection: "5").environment(vault).tint(.brand), size: CGSize(width: 1180, height: 860),
                         appearance: appearance, to: dir.appending(path: "vault-shared-two-\(name).png"))
            vault.selectedID = "1"
            // The vault picker: every vault shown, then My vault and Northwind checked.
            render(VaultSwitcherPicker().environment(vault).tint(.brand).background(Color.windowBase), size: CGSize(width: 300, height: 220),
                   appearance: appearance, to: dir.appending(path: "vault-shared-picker-all-\(name).png"))
            vault.vaultFilter = .organization("org-nw")
            render(VaultSwitcherPicker().environment(vault).tint(.brand).background(Color.windowBase), size: CGSize(width: 300, height: 220),
                   appearance: appearance, to: dir.appending(path: "vault-shared-picker-one-\(name).png"))
            vault.vaultFilter = .all
            // My vault and Northwind together: the switcher and the chip name both.
            vault.vaultFilter = .several([AppModel.VaultFilter.personalKey, "org-nw"])
            renderWindow(VaultView(initialSelection: "1").environment(vault).tint(.brand), size: CGSize(width: 1180, height: 860),
                         appearance: appearance, to: dir.appending(path: "vault-shared-several-\(name).png"))
            vault.vaultFilter = .all
            render(MoveToOrganizationSheet(itemIDs: ["2"]).environment(vault).tint(.brand), size: CGSize(width: 520, height: 600),
                   appearance: appearance, to: dir.appending(path: "vault-shared-move-\(name).png"))
            render(CollectionsSheet(itemID: "1").environment(vault).tint(.brand), size: CGSize(width: 480, height: 420),
                   appearance: appearance, to: dir.appending(path: "vault-shared-folders-\(name).png"))
            // The edit form's own Vault and Shared Folders: a personal item that can move, and a shared item whose
            // vault is read-only and whose shared folders are checked.
            if let personal = vault.items.first(where: { $0.id == "2" }),
               let shared = vault.items.first(where: { $0.id == "5" }) {
                render(EditItemSheet(mode: .edit(personal)).environment(vault).tint(.brand), size: CGSize(width: 580, height: 700),
                       appearance: appearance, to: dir.appending(path: "edit-vault-personal-\(name).png"))
                render(EditItemSheet(mode: .edit(shared)).environment(vault).tint(.brand), size: CGSize(width: 580, height: 760),
                       appearance: appearance, to: dir.appending(path: "edit-vault-shared-\(name).png"))
            }
        }
        // A shared vault with one writable folder: the only choice there is, so it starts checked and Move is ready.
        let manyCollections = vault.organizations
        vault.organizations = [Grouping(id: "org-nw", name: "Northwind", children: [
            Grouping(id: "col-only", name: "Family", canWrite: true),
            Grouping(id: "col-locked", name: "Payroll", canWrite: false)])]
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(MoveToOrganizationSheet(itemIDs: ["2"]).environment(vault).tint(.brand), size: CGSize(width: 520, height: 600),
                   appearance: appearance, to: dir.appending(path: "vault-shared-move-single-\(name).png"))
        }
        vault.organizations = manyCollections
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(NewFolderSheet(parent: "Work").environment(vault).tint(.brand), size: CGSize(width: 440, height: 300),
                   appearance: appearance, to: dir.appending(path: "vault-subfolder-\(name).png"))
            render(RenameFolderSheet(path: "Work").environment(vault).tint(.brand), size: CGSize(width: 440, height: 300),
                   appearance: appearance, to: dir.appending(path: "vault-rename-folder-\(name).png"))
        }
        vault.items = plainItems
        vault.folders = []
        vault.organizations = []

        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(KeyboardShortcutsView().environment(vault).tint(.brand), size: CGSize(width: 1040, height: 760),
                   appearance: appearance, to: dir.appending(path: "shortcuts-\(name).png"))
        }

        // The one-time search tip, as the list shows it (TipKit forced on, in a throwaway store).
        try? Tips.configure([.datastoreLocation(.url(dir.appending(path: "tips", directoryHint: .isDirectory)))])
        Tips.showAllTipsForTesting()
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(TipView(SearchFiltersTip()).tipImageStyle(.secondary).frame(width: 318).padding(20), dark: name == "dark"),
                   size: CGSize(width: 360, height: 200), appearance: appearance,
                   to: dir.appending(path: "vault-search-tip-\(name).png"))
        }

        // Suggestions while a token is typed: types, then folders.
        vault.folders = [Grouping(id: "f-personal", name: "Personal"), Grouping(id: "f-work", name: "Work")]
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for (slug, typed) in [("type", "type:"), ("folder", "#w"), ("is", "has:")] {
                render(desktop(SearchSuggestionList(suggestions: vault.searchSuggestions(for: typed), pick: 0, accept: { _ in })
                    .padding(20), dark: name == "dark"),
                       size: CGSize(width: 320, height: 300), appearance: appearance,
                       to: dir.appending(path: "vault-search-suggest-\(slug)-\(name).png"))
            }
        }
        vault.folders = []

        // An empty vault: Import… right in the list.
        let full = vault.items
        vault.items = []
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "vault-empty-\(name).png"))
        }
        vault.items = full

        // An item with a Watchtower issue: its row leads to Watchtower (chevron).
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            renderWindow(VaultView(initialSelection: "4").environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "vault-watchtower-row-\(name).png"))
        }

        // The list's search with filters on: chips under the field, the filter menu filled; and filters that leave nothing.
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            vault.searchFilters = SearchFilters(type: .login, hasCode: true)
            renderWindow(VaultView(initialQuery: "git").environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "vault-search-\(name).png"))
            vault.searchFilters = SearchFilters(type: .card, favorites: true, hasPasskey: true)
            renderWindow(VaultView().environment(vault).tint(.brand), size: CGSize(width: 1180, height: 760),
                         appearance: appearance, to: dir.appending(path: "vault-search-empty-\(name).png"))
            vault.searchFilters = SearchFilters()
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(CommandPalette(close: {}).environment(vault).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 760, height: 620), appearance: appearance,
                   to: dir.appending(path: "palette-\(name).png"))
            render(MenuBarContent().environment(vault).tint(.brand).background(.regularMaterial),
                   size: CGSize(width: 380, height: 760), appearance: appearance,
                   to: dir.appending(path: "menubar-\(name).png"))
        }
        // The panel with no vault open: nothing signed in on this Mac, then a real locked vault beside it.
        let signedOutPanel = AppModel()
        signedOutPanel.setPreviewAccounts([])
        signedOutPanel.phase = .login
        let lockedPanel = AppModel()
        lockedPanel.setPreviewAccounts(vault.accounts)
        lockedPanel.phase = .locked
        lockedPanel.touchIDEnabled = true // so the snapshot shows the trailing Touch ID glyph beside the centred name
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(MenuBarContent().environment(signedOutPanel).tint(.brand).background(.regularMaterial),
                   size: CGSize(width: 380, height: 270), appearance: appearance,
                   to: dir.appending(path: "menubar-signed-out-\(name).png"))
            render(MenuBarContent().environment(lockedPanel).tint(.brand).background(.regularMaterial),
                   size: CGSize(width: 380, height: 500), appearance: appearance,
                   to: dir.appending(path: "menubar-locked-\(name).png"))
        }
        // The palette's states: ranked and loose matches, an item's actions, the generator, a new login from the query,
        // a type scope, commands only, settings found by name or by another word for them, and a locked vault.
        for (slug, query, actions) in [("query", "git", false), ("fuzzy", "gthb", false), ("actions", "git", true),
                                       ("gen", "gen 24", false), ("create", "acme.com", false), ("scope", "card: ", false),
                                       ("commands", ">account", false), ("setting-pin", "unlock with pin", false),
                                       ("setting-quick-open", "quick open", false)] {
            render(desktop(CommandPalette(close: {}, initialQuery: query, initialActions: actions).environment(vault).tint(.brand), dark: true),
                   size: CGSize(width: 760, height: 720), appearance: .darkAqua,
                   to: dir.appending(path: "palette-\(slug)-dark.png"))
        }
        let lockedPalette = AppModel()
        lockedPalette.setPreviewAccounts(vault.accounts + [
            SavedAccount(id: "work", email: "alex@work.example", serverKind: "bitwardenUS", serverURL: "",
                         kdf: .pbkdf2(iterations: 600_000), protectedUserKey: "")
        ])
        lockedPalette.phase = .locked
        render(desktop(CommandPalette(close: {}).environment(lockedPalette).tint(.brand), dark: true),
               size: CGSize(width: 760, height: 420), appearance: .darkAqua, to: dir.appending(path: "palette-locked-dark.png"))
        // Called over a browser on github.com: that site's login first, in the palette and the menu bar panel.
        let browser = NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == "com.apple.finder" }
        vault.foreground = ForegroundContext(app: "Safari", bundleID: "com.apple.Safari", pid: browser?.processIdentifier ?? 0,
                                             host: "github.com")
        vault.foregroundPinned = true
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(CommandPalette(close: {}).environment(vault).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 760, height: 620), appearance: appearance,
                   to: dir.appending(path: "palette-site-\(name).png"))
            render(MenuBarContent().environment(vault).tint(.brand).background(.regularMaterial),
                   size: CGSize(width: 380, height: 860), appearance: appearance,
                   to: dir.appending(path: "menubar-site-\(name).png"))
        }
        vault.foreground = nil
        vault.foregroundPinned = false
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(EditItemSheet(mode: .edit(demoItems[1])).environment(vault).tint(.brand),
                   size: CGSize(width: 580, height: 700), appearance: appearance,
                   to: dir.appending(path: "edit-\(name).png"))
            // Match detection under each website: the default, and one set to the host only.
            var matched = demoItems[1]
            matched.uris = ["https://github.com", "https://gist.github.com"]
            matched.websiteEntries = [WebsiteEntry(uri: matched.uris[0]), WebsiteEntry(uri: matched.uris[1], match: URIMatch.host.rawValue)]
            render(EditItemSheet(mode: .edit(matched), inPanel: true).environment(vault).tint(.brand),
                   size: CGSize(width: 580, height: 1100), appearance: appearance,
                   to: dir.appending(path: "edit-match-\(name).png"))
            var card = demoItems.first { $0.kind == .card }!
            card.properties = ["cardholderName": "Alex Chen", "brand": "Visa", "number": "4111111111116411", "expMonth": "10", "expYear": "2026", "code": "123"]
            card.customFields = [CustomField(name: "PIN", value: "0420", kind: .hidden), CustomField(name: "Virtual", value: "true", kind: .boolean)]
            render(EditItemSheet(mode: .edit(card)).environment(vault).tint(.brand),
                   size: CGSize(width: 580, height: 700), appearance: appearance,
                   to: dir.appending(path: "edit-card-\(name).png"))
            // A new login prefilled from a browser tab with a long address: the "Site only" button sits beside it.
            render(EditItemSheet(mode: .create(.login), prefill: EditItemSheet.Prefill(name: "example.com",
                       uri: "https://www.example.com/login?redirect=%2Faccount&client_id=web#signin"), inPanel: true).environment(vault).tint(.brand),
                   size: CGSize(width: 580, height: 1100), appearance: appearance,
                   to: dir.appending(path: "edit-new-site-\(name).png"))
            render(EditItemSheet(mode: .create(.identity)).environment(vault).tint(.brand),
                   size: CGSize(width: 580, height: 700), appearance: appearance,
                   to: dir.appending(path: "edit-identity-\(name).png"))
            render(EditItemSheet(mode: .create(.sshKey)).environment(vault).tint(.brand),
                   size: CGSize(width: 580, height: 700), appearance: appearance,
                   to: dir.appending(path: "edit-ssh-\(name).png"))
            // Bitwarden's document types: the edit form (secrets masked) and the detail they make.
            for document in documentSamples {
                let slug = switch document.kind { case .bankAccount: "bank"; case .driversLicense: "license"; default: "passport" }
                // The panel form grows to its content, so every field (and Other details) is in the picture.
                render(EditItemSheet(mode: .edit(document), inPanel: true).environment(vault).tint(.brand),
                       size: CGSize(width: 580, height: 1500), appearance: appearance,
                       to: dir.appending(path: "edit-\(slug)-\(name).png"))
                render(ItemDetail(item: document).environment(vault).tint(.brand).background(Color.windowBase),
                       size: CGSize(width: 560, height: 1700), appearance: appearance,
                       to: dir.appending(path: "detail-\(slug)-\(name).png"))
            }
            render(VStack(spacing: 14) {
                       FolderCascader(folders: vault.folders, selection: .constant(nil), create: { _ in nil }, newFolderIn: .constant(""))
                       FolderCascader(folders: vault.folders, selection: .constant(nil), create: { _ in nil }, newFolderIn: .constant("Work/Dev"))
                   }.padding(20).frame(width: 540).background(Color.windowBase).environment(vault).tint(.brand),
                   size: CGSize(width: 540, height: 200), appearance: appearance,
                   to: dir.appending(path: "edit-new-folder-\(name).png"))
            if vault.generatorHistory.isEmpty {
                vault.rememberGenerated("correct-Horse-battery-staple4", kind: "passphrase")
                vault.rememberGenerated("k#9vR!2mWq$7zLp", kind: "password")
                vault.rememberGenerated("alex+k3x9q2ma@proton.me", kind: "username")
            }
            // Each format, so the sheet's height can be checked to stay the same.
            let savedFormat = UserDefaults.standard.string(forKey: "exportFormat")
            for format in ["encryptedJSON", "kdbx", "json", "csv"] {
                UserDefaults.standard.set(format, forKey: "exportFormat")
                render(ExportSheet().environment(vault).tint(.brand).background(Color(nsColor: .windowBackgroundColor)),
                       size: CGSize(width: 500, height: 600), appearance: appearance, to: dir.appending(path: "export-\(format)-\(name).png"))
            }
            UserDefaults.standard.set(savedFormat, forKey: "exportFormat")
            let savedDestination = UserDefaults.standard.string(forKey: "exportDestination")
            UserDefaults.standard.set("app", forKey: "exportDestination")
            render(ExportSheet().environment(vault).tint(.brand).background(Color(nsColor: .windowBackgroundColor)),
                   size: CGSize(width: 500, height: 600), appearance: appearance, to: dir.appending(path: "export-app-\(name).png"))
            UserDefaults.standard.set(savedDestination, forKey: "exportDestination")
            render(desktop(ImportSheet().environment(vault).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 520, height: 420), appearance: appearance, to: dir.appending(path: "import-\(name).png"))
            for (label, size) in [("", CGSize(width: 1120, height: 760)), ("-narrow", CGSize(width: 680, height: 900))] {
                render(desktop(GeometryReader { geo in
                    ScrollView { GeneratorView().padding(28).frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top) }
                }.environment(vault).tint(.brand), dark: name == "dark"),
                       size: size, appearance: appearance,
                       to: dir.appending(path: "generator\(label)-\(name).png"))
            }
            // PIN and SSH key modes (the mode is the saved choice the page reads).
            let savedMode = UserDefaults.standard.string(forKey: "generatorMode")
            for mode in [GeneratorView.Mode.pin, .ssh] {
                UserDefaults.standard.set(mode.rawValue, forKey: "generatorMode")
                render(desktop(GeometryReader { geo in
                    ScrollView { GeneratorView().padding(28).frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top) }
                }.environment(vault).tint(.brand), dark: name == "dark"),
                       size: CGSize(width: 1120, height: 760), appearance: appearance,
                       to: dir.appending(path: "generator-\(mode.rawValue)-\(name).png"))
            }
            UserDefaults.standard.set(savedMode, forKey: "generatorMode")
        }
        vault.sends = [
            SendItem(id: "s1", accountId: "", accessId: "a1", kind: .text, name: "Wi-Fi for guests", notes: nil,
                     text: "maple-guest / sunny-4821", hideText: true, fileName: nil, sizeName: nil, keyMaterial: Data(count: 16),
                     accessCount: 1, maxAccessCount: 3, hasPassword: true, disabled: false,
                     deletionDate: .now.addingTimeInterval(5 * 86_400), expirationDate: nil),
            SendItem(id: "s2", accountId: "", accessId: "a2", kind: .file, name: "Lease scan", notes: "for the agent",
                     text: nil, hideText: false, fileName: "lease-2026.pdf", sizeName: "1.2 MB", fileId: "f2", keyMaterial: Data(count: 16),
                     accessCount: 0, maxAccessCount: nil, hasPassword: false, disabled: false,
                     deletionDate: .now.addingTimeInterval(86_400), expirationDate: nil),
        ]
        vault.selectedSendID = "s1"
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(SendsPane().environment(vault).tint(.brand).padding(14), dark: name == "dark"),
                   size: CGSize(width: 960, height: 640), appearance: appearance,
                   to: dir.appending(path: "send-\(name).png"))
            vault.composingSend = true
            render(desktop(SendsPane().environment(vault).tint(.brand).padding(14), dark: name == "dark"),
                   size: CGSize(width: 1100, height: 860), appearance: appearance,
                   to: dir.appending(path: "send-compose-\(name).png"))
            vault.composingSend = false
            // A file Send, with its download button.
            vault.selectedSendID = "s2"
            render(desktop(SendsPane().environment(vault).tint(.brand).padding(14), dark: name == "dark"),
                   size: CGSize(width: 960, height: 640), appearance: appearance,
                   to: dir.appending(path: "send-file-\(name).png"))
            vault.selectedSendID = "s1"
            // The dates the Send form can carry (issues #96, #97): the expiry unfolded in a new Send, and the
            // deletion date in Edit Send. Both are the app's own soft date field.
            render(desktop(SendComposer(opensExpiry: true).environment(vault).tint(.brand).padding(14), dark: name == "dark"),
                   size: CGSize(width: 720, height: 1120), appearance: appearance,
                   to: dir.appending(path: "send-compose-expiry-\(name).png"))
            render(desktop(SendComposer(editing: vault.sends[0]).environment(vault).tint(.brand).padding(14), dark: name == "dark"),
                   size: CGSize(width: 720, height: 1000), appearance: appearance,
                   to: dir.appending(path: "send-edit-\(name).png"))
            // The calendar the date field opens, on its own: a popover can't be captured offscreen.
            render(VStack {
                DateCalendar(label: "Expires",
                             date: .constant(.now.addingTimeInterval(3 * 86_400)),
                             range: Date.now...Date.now.addingTimeInterval(7 * 86_400))
                    .background(Color.panelStrong, in: .rect(cornerRadius: 12, style: .continuous))
                    .padding(20)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.windowBase),
                   size: CGSize(width: 320, height: 380), appearance: appearance,
                   to: dir.appending(path: "send-date-calendar-\(name).png"))
            // The folded "Advanced" row: it says what is set without being opened.
            let expiry = Date.now.addingTimeInterval(3 * 86_400)
            render(VStack {
                FormDisclosure(title: "Advanced",
                               summary: String(localized: "Expires \(expiry.formatted(date: .abbreviated, time: .shortened))"),
                               isExpanded: .constant(false)) {
                    EmptyView()
                }
                .padding(18)
                .background(Color.panelStrong, in: .rect(cornerRadius: 18, style: .continuous))
            }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Color.windowBase),
                   size: CGSize(width: 560, height: 130), appearance: appearance,
                   to: dir.appending(path: "send-expiry-summary-\(name).png"))
            // Edit Send with an expiry set: the same disclosure, open, over the deletion date.
            var expiring = vault.sends[0]
            expiring.expirationDate = expiry
            render(desktop(SendComposer(editing: expiring).environment(vault).tint(.brand).padding(14), dark: name == "dark"),
                   size: CGSize(width: 720, height: 1060), appearance: appearance,
                   to: dir.appending(path: "send-edit-expiry-\(name).png"))
        }
        // "Share by Link…" (issue #85): the composer as it opens from an item, name and fields filled in.
        vault.composeNewSend(prefill: SendPrefill(
            name: "GitHub",
            text: "Username: octocat\nPassword: correct-horse-battery\nWebsite: https://github.com\nNotes: work account",
            accountId: nil))
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(SendsPane().environment(vault).tint(.brand).padding(14), dark: name == "dark"),
                   size: CGSize(width: 1100, height: 1180), appearance: appearance,
                   to: dir.appending(path: "send-share-by-link-\(name).png"))
        }
        vault.closeSendComposer()
        // The one-time sheet a Send opens after it's made: its link and the passphrase that opens it.
        let created = AppModel.CreatedSend(
            link: "https://vault.home.arpa/#/send/aBcD3fGh1JkL9mNoP2qR7sT/XrPVubZezJMect7W6bhvjA",
            passphrase: "mule-frost-jumbo-quiet-vex-razor", name: "GitHub")
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(SendCreatedSheet(created: created).environment(vault).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 520, height: 380), appearance: appearance,
                   to: dir.appending(path: "send-created-\(name).png"))
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let locked = AutoFillState()
            locked.domains = ["github.com"]
            locked.email = "alex@example.com"
            locked.touchIDEnabled = true
            locked.pinEnabled = false
            locked.hasAccount = true
            render(AutoFillView(state: locked).background(Color.windowBase), size: CGSize(width: 440, height: 520),
                   appearance: appearance, to: dir.appending(path: "autofill-locked-\(name).png"))
            let lockedPIN = AutoFillState()
            lockedPIN.domains = ["github.com"]
            lockedPIN.email = "alex@example.com"
            lockedPIN.touchIDEnabled = true
            lockedPIN.pinEnabled = true
            lockedPIN.hasAccount = true
            render(AutoFillView(state: lockedPIN).background(Color.windowBase), size: CGSize(width: 440, height: 520),
                   appearance: appearance, to: dir.appending(path: "autofill-locked-pin-\(name).png"))
            let open = AutoFillState()
            open.domains = ["github.com"]
            open.items = demoItems.filter { $0.kind == .login }
            open.unlocked = true
            open.hasAccount = true
            render(AutoFillView(state: open).background(Color.windowBase), size: CGSize(width: 440, height: 520),
                   appearance: appearance, to: dir.appending(path: "autofill-list-\(name).png"))
            let register = AutoFillState()
            register.begin(passkey: .init(rpId: "github.com", clientDataHash: Data(), userName: "alexchen"), registering: true)
            register.items = demoItems.filter { $0.kind == .login }
            register.unlocked = true
            register.hasAccount = true
            render(AutoFillView(state: register).background(Color.windowBase), size: CGSize(width: 440, height: 520),
                   appearance: appearance, to: dir.appending(path: "autofill-passkey-\(name).png"))
        }
        vault.breachCounts = ["4": 1203]
        // The reminders too: a card about to expire, a login saved twice, a password from years ago.
        let demoVault = vault.items
        var expiring = demoItems.first { $0.kind == .card }!
        let soon = Calendar.current.dateComponents([.month, .year], from: .now.addingTimeInterval(30 * 86_400))
        expiring.properties = ["expMonth": "\(soon.month!)", "expYear": "\(soon.year!)"]
        var twice = demoItems[2]
        twice = VaultItem(id: "dup", accountId: twice.accountId, name: twice.name, username: twice.username, host: twice.host,
                          password: twice.password, totp: nil, notes: nil, favorite: false)
        var old = demoItems[0]
        old.created = Calendar.current.date(byAdding: .year, value: -4, to: .now)
        // Reused: the NAS shares its password with a router, kept on the NAS, so the group shows its next step.
        let nas = demoItems.first { $0.id == "4" }!
        var router = VaultItem(id: "reuse-router", accountId: nas.accountId, name: "Home Router", username: "admin",
                               host: "router.example.net", password: nas.password, totp: nil, notes: nil, favorite: false)
        router.reuseCount = 1
        vault.items = vault.items.map { $0.id == expiring.id ? expiring : $0.id == old.id ? old : $0 } + [twice, router]
        vault.reuseKeepers = [nas.id]
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(WatchtowerView(onOpen: { _ in }).environment(vault).tint(.brand), dark: name == "dark"),
                   size: CGSize(width: 820, height: 1400), appearance: appearance,
                   to: dir.appending(path: "watchtower-\(name).png"))
        }
        vault.items = demoVault
        vault.reuseKeepers = []
        vault.breachCounts = nil
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(LargeTypeView(text: "m7Kq#vR2!tLp 0O1lI|"), size: CGSize(width: 1000, height: 420), appearance: appearance,
                   to: dir.appending(path: "largetype-\(name).png"))
        }
        // The Trash on a Bitwarden cloud account: the 30-day note, and when each item goes for good.
        let trash = AppModel()
        trash.setPreviewAccounts([SavedAccount(id: "cloud", email: "alex@example.com", serverKind: "bitwardenUS", serverURL: "",
                                               kdf: .pbkdf2(iterations: 600_000), protectedUserKey: "")])
        trash.previewUnlocked = true
        trash.phase = .vault
        trash.items = demoItems.prefix(4).enumerated().map { i, item in
            var gone = item
            gone.accountId = "cloud"
            gone.isDeleted = true
            gone.deleted = Calendar.current.date(byAdding: .day, value: -[28, 12, 3, 0][i], to: .now)
            return gone
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(desktop(VaultView(initialSelection: trash.items.first?.id, initialSection: .section(.trash)).environment(trash).tint(.brand),
                           dark: name == "dark"),
                   size: CGSize(width: 1180, height: 760), appearance: appearance, to: dir.appending(path: "trash-\(name).png"))
        }
        render(desktop(VaultView(initialSelection: "7").environment(vault).tint(.brand), dark: false),
               size: CGSize(width: 1180, height: 760), appearance: .aqua, to: dir.appending(path: "vault-card-light.png"))
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            render(SettingsView().environment(model).tint(.brand),
                   size: CGSize(width: 600, height: 520), appearance: appearance,
                   to: dir.appending(path: "settings-\(name).png"))
            // Each pane, so its controls can be checked. Demo accounts only: never the Mac's real ones.
            let people = AppModel()
            people.setPreviewAccounts([
                SavedAccount(id: "a", email: "alex@example.com", serverKind: "selfHosted", serverURL: "https://vault.home.arpa",
                             kdf: .pbkdf2(iterations: 600_000), protectedUserKey: ""),
                SavedAccount(id: "b", email: "sam@work.example", serverKind: "bitwardenEU", serverURL: "",
                             kdf: .argon2id(iterations: 3, memoryMiB: 64, parallelism: 4), protectedUserKey: ""),
            ])
            var historic = demoItems[1]
            historic.passwordRevised = Calendar.current.date(byAdding: .day, value: -12, to: .now)
            historic.passwordHistory = [
                .init(password: "7m4Gv%Y6A56NAMPBz#aoTX", date: Calendar.current.date(byAdding: .day, value: -12, to: .now)),
                .init(password: "hunter2-old", date: Calendar.current.date(byAdding: .year, value: -1, to: .now)),
            ]
            render(ItemHistoryCard(item: historic).environment(vault).padding(20).frame(width: 460)
                .background(Color(nsColor: .windowBackgroundColor)),
                   size: CGSize(width: 460, height: 260), appearance: appearance, to: dir.appending(path: "item-history-\(name).png"))
            render(PasswordHistorySheet(item: historic).environment(vault).background(Color(nsColor: .windowBackgroundColor)),
                   size: CGSize(width: 460, height: 330), appearance: appearance, to: dir.appending(path: "item-history-sheet-\(name).png"))
            render(AccountSwitcher(close: {}).environment(people).background(.regularMaterial),
                   size: CGSize(width: 300, height: 420), appearance: appearance,
                   to: dir.appending(path: "account-switcher-\(name).png"))
            if let first = people.accounts.first {
                render(AccountUnlockPane(account: first).environment(people).padding(.vertical, 6)
                    .background(Color(nsColor: .windowBackgroundColor)),
                       size: CGSize(width: 270, height: 520), appearance: appearance,
                       to: dir.appending(path: "account-unlock-\(name).png"))
            }
            let saved = UserDefaults.standard.string(forKey: "settingsPane")
            for pane in ["accounts", "general", "appearance", "shortcuts", "server", "security", "browser", "developer", "about"] {
                UserDefaults.standard.set(pane, forKey: "settingsPane")
                render(SettingsView().environment(people).tint(.controlTint),
                       size: CGSize(width: 820, height: 640), appearance: appearance,
                       to: dir.appending(path: "settings-\(pane.replacingOccurrences(of: ":", with: "-"))-\(name).png"))
            }
            UserDefaults.standard.set(saved, forKey: "settingsPane")
            // The menu bar panel with two accounts: the account button beside search and lock.
            render(MenuBarContent().environment(people).tint(.brand).background(.regularMaterial),
                   size: CGSize(width: 380, height: 360), appearance: appearance,
                   to: dir.appending(path: "menubar-accounts-\(name).png"))
            // An account's details, as the sheet over Settings › Accounts shows them.
            for account in people.accounts {
                render(AccountDetailsSheet(accountId: account.id).environment(people).tint(.controlTint)
                    .background(Color(nsColor: .windowBackgroundColor)),
                       size: CGSize(width: 620, height: 620), appearance: appearance,
                       to: dir.appending(path: "settings-account-\(account.id)-\(name).png"))
            }
            // Sites that share sign-ins: your own groups (one still needs a second site), and the built-in ones.
            let domainRules = DomainRules(custom: [["apple.com", "icloud.com", "me.com"], ["northwind.example", "northwind-login.example"],
                                                   ["intranet.example"]],
                                          builtIn: [
                .init(type: 0, domains: ["google.com", "youtube.com", "gmail.com", "google.co.uk", "google.de"], excluded: false),
                .init(type: 1, domains: ["apple.com", "icloud.com"], excluded: true),
                .init(type: 2, domains: ["microsoft.com", "live.com", "outlook.com", "office.com", "xbox.com", "skype.com"], excluded: false),
                .init(type: 3, domains: ["amazon.com", "amazon.co.uk", "amazon.de"], excluded: false),
            ])
            for tab in [EquivalentDomainsSheet.Tab.own, .builtIn] {
                render(EquivalentDomainsSheet(session: nil, preview: domainRules, tab: tab).environment(people).tint(.controlTint),
                       size: CGSize(width: 560, height: 600), appearance: appearance,
                       to: dir.appending(path: "settings-domains-\(tab == .own ? "own" : "builtin")-\(name).png"))
            }
            render(EquivalentDomainsSheet(session: nil, preview: DomainRules(custom: [], builtIn: [])).environment(people).tint(.controlTint),
                   size: CGSize(width: 560, height: 600), appearance: appearance,
                   to: dir.appending(path: "settings-domains-empty-\(name).png"))
        }
        print(dir.path)
        exit(0)
    }

    /// Paints the window base, which `containerBackground` provides in the real window.
    static func desktop(_ view: some View, dark: Bool) -> some View {
        ZStack {
            WindowBackdrop()
            view
        }
    }

    /// Runs a command-line tool for the self-test.
    /// Runs off the main actor: the SSH agent being tested needs the main actor to answer.
    nonisolated static func tool(_ name: String, _ args: [String], env: [String: String] = [:], stdin: Data? = nil) async -> (status: Int32, output: String) {
        await Task.detached { runTool(name, args, env: env, stdin: stdin) }.value
    }

    nonisolated static func runTool(_ name: String, _ args: [String], env: [String: String], stdin: Data?) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(filePath: name.hasPrefix("/") ? name : "/usr/bin/\(name)")
        p.arguments = args
        p.environment = ProcessInfo.processInfo.environment.merging(env) { $1 }
        let out = Pipe(), input = Pipe()
        p.standardOutput = out; p.standardError = out; p.standardInput = input
        do { try p.run() } catch { return (-1, "\(error)") }
        if let stdin { input.fileHandleForWriting.write(stdin) }
        try? input.fileHandleForWriting.close()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// One of each document type, filled in, for the edit and detail renders (kept out of `demoItems`, which the
    /// README's vault screenshots use).
    static let documentSamples: [VaultItem] = {
        let samples: [(VaultItem.Kind, String, [String: String])] = [
            (.bankAccount, "Everyday checking", ["bankName": "Maple Credit Union", "nameOnAccount": "Alex Chen", "accountType": "Checking",
                                                "accountNumber": "004417720193", "routingNumber": "121000358", "branchNumber": "0042",
                                                "swiftCode": "MCUSUS6S", "iban": "US12 MCUS 0044 1772 0193", "pin": "4821",
                                                "bankContactPhone": "+1 800 555 0199"]),
            (.driversLicense, "Driver's licence", ["firstName": "Alex", "middleName": "J.", "lastName": "Chen", "dateOfBirth": "1990-04-12",
                                                   "licenseNumber": "D4410228", "issuingCountry": "United States", "issuingState": "CA",
                                                   "licenseClass": "C", "issueDate": "2022-05-01", "issuingAuthority": "California DMV",
                                                   "expirationDate": "2027-04-12"]),
            (.passport, "Passport", ["givenName": "Alex", "surname": "Chen", "dateOfBirth": "1990-04-12", "sex": "X",
                                     "birthPlace": "San Francisco", "nationality": "United States", "passportNumber": "X48210093",
                                     "passportType": "P", "issuingCountry": "United States",
                                     "issuingAuthority": "U.S. Department of State", "issueDate": "2021-03-02",
                                     "expirationDate": "2031-03-01", "nationalIdentificationNumber": "123-45-6789",
                                     "visaPages": "52"]),
        ]
        return samples.enumerated().map { index, sample in
            var item = VaultItem(id: "doc\(index)", accountId: "demo", kind: sample.0, name: sample.1, username: nil, host: nil,
                                 password: nil, totp: nil, notes: index == 2 ? "Renew six months before travel." : nil, favorite: false)
            item.setDocumentProperties(sample.2)
            item.folderId = "f-personal"
            item.folderName = "Personal"
            return item
        }
    }()

    static let demoItems: [VaultItem] = [
        VaultItem(id: "1", name: "Cloudflare", username: "ops@northwind.example", host: "dash.cloudflare.com",
                  password: "cf-9xQ!m2Lp#Vt7", totp: TOTP("JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP"), notes: nil, favorite: false),
        VaultItem(id: "2", name: "GitHub", username: "alexchen", host: "github.com", password: "m7Kq#vR2!tLp9wZe$Hu",
                  totp: TOTP("JBSWY3DPEHPK3PXP"), notes: "Recovery codes are in the “GitHub recovery” note.",
                  uri: "https://github.com/login?return_to=%2Fsettings%2Fsecurity", favorite: true,
                  hasPasskey: true,
                  passkeys: [PasskeyCredential(credentialId: "demo", keyValue: "", rpId: "github.com", userName: "alexchen",
                                               creationDate: Date(timeIntervalSince1970: 1_780_000_000))],
                  attachments: [VaultItem.Attachment(id: "a1", fileName: "github-recovery-codes.txt", size: 912, sizeName: "912 bytes",
                                                     fileKey: try! SymmetricKeyPair(combined: Data(count: 64))),
                                VaultItem.Attachment(id: "a2", fileName: "2fa-backup.pdf", size: 48_000, sizeName: "48 KB",
                                                     fileKey: try! SymmetricKeyPair(combined: Data(count: 64)))]),
        VaultItem(id: "3", name: "Proton Mail", username: "alex.chen@proton.me", host: "account.proton.me",
                  password: "pm-4Rt$w8Nq!zK", totp: nil, notes: nil, favorite: false, hasPasskey: true),
        VaultItem(id: "4", name: "Synology NAS", username: "admin", host: "nas.home.arpa", password: "reused-password",
                  totp: nil, notes: nil, favorite: false, reuseCount: 1),
        VaultItem(id: "6", kind: .sshKey, name: "homelab-ed25519", username: nil, host: nil, password: nil,
                  totp: nil, notes: nil, favorite: false),
        {
            var card = VaultItem(id: "7", kind: .card, name: "Travel Visa", username: "•••• 6411", host: nil, password: nil,
                                 totp: nil, notes: nil, favorite: false,
                                 fields: [ItemField(label: "Card number", value: "4111111111116411", secret: true, monospaced: true),
                                          ItemField(label: "Cardholder", value: "Alex Chen"), ItemField(label: "Expires", value: "10/2026"),
                                          ItemField(label: "Security code", value: "123", secret: true, monospaced: true)])
            card.properties = ["brand": "Visa", "number": "4111111111116411", "cardholderName": "Alex Chen",
                               "expMonth": "10", "expYear": "2026", "code": "123"]
            return card
        }(),
        VaultItem(id: "5", name: "Tailscale", username: "alexchen", host: "login.tailscale.com", password: "ts-Lw8!r2Kq$7m",
                  totp: TOTP("JBSWY3DPEHPK3PXQ"), notes: nil, favorite: true),
    ]

    /// Exercise the real account bar and its native popover inside the sidebar's usual panel width.
    private static func verifyAccountMenuPlacement(appearance: NSAppearance.Name, to url: URL) {
        let model = AppModel()
        model.setPreviewAccounts([SavedAccount(id: "popover-demo", email: "alex@example.com", serverKind: "selfHosted",
                                              serverURL: "https://vault.home.arpa", kdf: .pbkdf2(iterations: 600_000), protectedUserKey: "")])
        model.previewUnlocked = true
        model.phase = .vault
        let sidebarWidth = VaultHeaderLayout.idealSidebarWidth
        let root = HStack(spacing: 0) {
            VStack {
                Spacer()
                SidebarAccountCard(popoverWidth: sidebarWidth - 36, popoverHeight: 420, previewShowsMenu: true)
                    .padding(.horizontal, 10).padding(.vertical, 6)
            }
            .frame(width: sidebarWidth - 12)
            .background { SidebarSurface() }
            .clipShape(.rect(cornerRadius: VaultHeaderLayout.sidebarPanelCornerRadius))
            .padding(.leading, 8).padding(.trailing, 4)
            .padding(.top, VaultHeaderLayout.sidebarPanelTopInset).padding(.bottom, 8)
            Spacer()
        }
        .frame(width: 1120, height: 760)
        .background(WindowBackdrop())
        .environment(model)
        let window = NSWindow(contentViewController: NSHostingController(rootView: root))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: appearance)
        window.setContentSize(CGSize(width: 1120, height: 760))
        window.center()
        window.orderFrontRegardless()
        window.makeKey()
        defer { window.orderOut(nil) }
        RunLoop.main.run(until: .now + 0.9)
        guard let popup = NSApp.windows.first(where: {
            $0 !== window && $0.isVisible && (150...310).contains($0.frame.width) && $0.frame.height > 140
        }) else {
            print("ACCOUNT_MENU_PLACEMENT failed: popover did not open")
            exit(1)
        }
        let frame = popup.frame
        let inside = frame.minX >= window.frame.minX && frame.maxX <= window.frame.minX + sidebarWidth
        let centered = abs(frame.midX - (window.frame.minX + sidebarWidth / 2 + 2)) <= 8
        print("ACCOUNT_MENU_PLACEMENT inside=\(inside) centered=\(centered) width=\(frame.width)")
        if let image = Self.capture(popup) { Self.write(image, to: url) }
        guard inside && centered else { exit(1) }
    }

    /// Exercise the actual Settings controller with a synthetic vault window, including the frame on its first show.
    private static func verifySettingsPlacement(appearance: NSAppearance.Name, to url: URL) {
        let model = AppModel()
        model.previewUnlocked = true
        model.phase = .vault
        let key = Pref.settingsWindowOrigin
        let previous = UserDefaults.standard.object(forKey: key)
        defer {
            if let previous { UserDefaults.standard.set(previous, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        UserDefaults.standard.removeObject(forKey: key)
        guard let screen = NSScreen.main else { return }
        let bounds = screen.visibleFrame
        let parentSize = CGSize(width: min(1120, bounds.width), height: min(760, bounds.height))
        let parent = NSWindow(contentRect: NSRect(origin: .zero, size: parentSize),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        parent.setFrameOrigin(CGPoint(x: bounds.midX - parent.frame.width / 2, y: bounds.midY - parent.frame.height / 2))
        parent.appearance = NSAppearance(named: appearance)
        parent.orderFrontRegardless()
        model.mainWindow = parent
        defer { model.closeSettings(); parent.orderOut(nil) }

        model.showSettings()
        guard let settings = NSApp.windows.first(where: { $0.identifier?.rawValue == "echo.settings" && $0.isVisible }) else {
            print("SETTINGS_PLACEMENT failed: window did not open")
            exit(1)
        }
        let first = settings.frame
        let expected = SettingsWindowPlacement.origin(size: first.size, parent: parent.frame,
            fallback: bounds, screens: NSScreen.screens.map(\.visibleFrame), saved: nil)
        RunLoop.main.run(until: .now + 0.6)
        let settled = settings.frame
        let centered = hypot(first.minX - expected.x, first.minY - expected.y) <= 1
        let stable = hypot(settled.minX - first.minX, settled.minY - first.minY) <= 1
        let moved = CGPoint(x: min(bounds.maxX - first.width, first.minX + 30), y: max(bounds.minY, first.minY - 20))
        settings.setFrameOrigin(moved)
        model.closeSettings()
        model.showSettings()
        let remembered = hypot(settings.frame.minX - moved.x, settings.frame.minY - moved.y) <= 1
        print("SETTINGS_PLACEMENT centered=\(centered) stable=\(stable) remembered=\(remembered)")
        if let image = Self.capture(settings) { Self.write(image, to: url) }
        guard centered && stable && remembered else { exit(1) }
    }

    /// A real window with SwiftUI's toolbar bridged in, so toolbar items render as in the app.
    /// `resizeFrom`: open at that size first, then shrink to `size` — like dragging the window edge.
    private static func renderWindow(_ view: some View, size: CGSize, resizeFrom: CGSize? = nil, appearance: NSAppearance.Name, to url: URL,
                                     thenChange change: (() -> Void)? = nil, to changedURL: URL? = nil) {
        guard wanted(url) else { return }
        let controller = NSHostingController(rootView: view.frame(minWidth: 380, maxWidth: .infinity, minHeight: 520, maxHeight: .infinity))
        controller.sceneBridgingOptions = [.toolbars, .title]
        // Laid out at its size from the start: built at its minimum first, the split view keeps a cramped sidebar.
        controller.view.frame = CGRect(origin: .zero, size: resizeFrom ?? size)
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .fullSizeContentView, .closable, .miniaturizable, .resizable]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: appearance)
        window.setContentSize(resizeFrom ?? size)
        window.orderFrontRegardless()
        window.makeKey()
        RunLoop.main.run(until: .now + 0.5)
        // Outside a WindowGroup the split view ignores the sidebar's column width; put the divider where the app has it.
        if size.width >= 900, !url.lastPathComponent.contains("sidebar-hidden"), let split = Self.firstSplitView(in: window.contentView) {
            split.setPosition(220, ofDividerAt: 0)
        }
        RunLoop.main.run(until: .now + 1)
        if resizeFrom != nil {
            window.setContentSize(size)
            RunLoop.main.run(until: .now + 1.5)
        }
        // The window as the screen shows it (glass and all), when the window server lets the app capture its own
        // window; otherwise its views drawn offscreen (glass comes out black).
        if let image = Self.capture(window) {
            Self.write(image, to: url)
        } else if let frame = window.contentView?.superview,
                  let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
            frame.cacheDisplay(in: frame.bounds, to: rep)
            Self.write(rep, to: url)
        }
        // The same live window after a change to the model: what a sync or an edit does to views already on screen.
        if let change, let changedURL {
            change()
            RunLoop.main.run(until: .now + 1)
            if let image = Self.capture(window) {
                Self.write(image, to: changedURL)
            }
        }
        window.orderOut(nil)
    }

    /// Streams the render when a test runner asked for it, else writes it into the app's container.
    private static func write(_ image: CGImage, to url: URL) {
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        write(png, to: url)
    }

    private static func write(_ rep: NSBitmapImageRep, to url: URL) {
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        write(png, to: url)
    }

    private static func write(_ png: Data, to url: URL) {
        // Synthetic renders can be streamed directly to a test runner without reading the app container.
        if ProcessInfo.processInfo.environment["ECHO_SNAPSHOT_STDOUT"] == "1" {
            print("SNAPSHOT \(url.lastPathComponent) \(png.base64EncodedString())")
        } else {
            try? png.write(to: url)
        }
    }

    private static func firstSplitView(in view: NSView?) -> NSSplitView? {
        guard let view else { return nil }
        if let split = view as? NSSplitView { return split }
        for child in view.subviews { if let found = firstSplitView(in: child) { return found } }
        return nil
    }

    /// CGWindowListCreateImage of one of our own windows (no screen-recording permission needed for those). Hidden from
    /// Swift in the current SDK, so it's looked up at run time; debug snapshots only.
    private static func capture(_ window: NSWindow) -> CGImage? {
        typealias Create = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let create = unsafeBitCast(symbol, to: Create.self)
        // .null rect = the window's bounds; 1<<3 = including this window only; 1<<0 | 1<<3 = ignore framing, best resolution.
        return create(.null, 1 << 3, UInt32(window.windowNumber), (1 << 0) | (1 << 3))?.takeRetainedValue()
    }

    static func render(_ view: some View, size: CGSize, appearance: NSAppearance.Name, to url: URL) {
        guard wanted(url) else { return }
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: appearance)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = CGRect(origin: .zero, size: size)
        window.contentView = host
        window.orderFrontRegardless()
        window.makeKey()
        host.layoutSubtreeIfNeeded()
        // Let one run-loop turn pass so async layout and images settle.
        RunLoop.main.run(until: .now + 1.0)
        // Capture the frame view so the window background is included (sidebar vibrancy still isn't).
        let frame = host.superview ?? host
        guard let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { return }
        frame.cacheDisplay(in: frame.bounds, to: rep)
        Self.write(rep, to: url)
        window.orderOut(nil)
    }
}
#endif

#if DEBUG
/// The notch status over a strip of menu bar, with a dummy camera housing so the fit can be checked.
private struct NotchPreview: View {
    let expanded: Bool
    let notch: Bool
    let real: [SecretsProfile]
    var request = false
    @State private var state = NotchStatusState()

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [.indigo.opacity(0.6), .teal.opacity(0.4)], startPoint: .top, endPoint: .bottom)
            Rectangle().fill(.bar).frame(height: 32)
            if notch { UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10).fill(.black).frame(width: 190, height: 32) }
            NotchStatusView(state: state).frame(height: 380, alignment: .top)
        }
        .onAppear {
            state.geometry = .init(notchWidth: notch ? 190 : 0, height: 32, hasNotch: notch)
            state.items = [
                .init(source: .tool(UUID()), symbol: "sparkles", title: real[0].title, detail: "zsh (PID 4120) · 1 key", expires: .now.addingTimeInterval(9 * 60 + 42)),
                .init(source: .ssh("gh"), symbol: "key.fill", title: "Terminal", detail: "GitHub development", expires: .now.addingTimeInterval(4 * 60 + 5)),
                .init(source: .tool(UUID()), symbol: "shippingbox", title: real[2].title, detail: "zsh (PID 3311) · 3 keys", expires: nil)
            ].sorted { ($0.expires ?? .distantFuture) < ($1.expires ?? .distantFuture) }
            state.expanded = expanded; state.present = true
            if request {
                state.request = NotchRequest(id: UUID(), kind: .ssh, symbol: "key.fill", title: "Terminal",
                                             subtitle: "wants to sign with GitHub development", detail: "git",
                                             deadline: .now.addingTimeInterval(42), waiting: 2) { _ in }
            }
        }
    }
}
#endif
