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
#endif

#if DEBUG
/// Focused server-backed attachment lifecycle. It uses an isolated account namespace and one exact item ID, so a
/// prior interrupted run cannot make file-count assertions observe stale test data.
@MainActor
enum AttachmentSelfTest {
    /// `--selftest-attachments <server> <email> <password>`
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--selftest-attachments"), i + 3 < args.count else { return }
        let (server, email, password) = (args[i + 1], args[i + 2], args[i + 3])
        AccountStore.namespace = "AttachmentSelfTestAccounts"
        AutoFillIdentities.isEnabled = false
        Task {
            var failures = 0
            func check(_ ok: Bool, _ what: String) {
                print(ok ? "PASS" : "FAIL", what)
                if !ok { failures += 1 }
            }

            let model = AppModel()
            for account in model.accounts { model.logOut(account.id) }
            model.serverKind = .selfHosted
            model.serverURL = server
            model.email = email
            await model.login(password: password)
            check(model.isUnlocked && !model.items.isEmpty, "login + sync")
            for stale in model.items.filter({ $0.name == "Selftest files" }) { await model.deleteForever(stale) }

            let testName = "Attachment lifecycle \(UUID().uuidString)"
            guard let noteID = await model.createItemID(.secureNote, edit: CipherEdit(name: testName, notes: "live test")),
                  let note = model.items.first(where: { $0.id == noteID }) else {
                check(false, "create attachment test item")
                print("ATTACHMENT SELFTEST FAILED (\(failures))")
                exit(1)
            }
            check(true, "create attachment test item")

            let root = FileManager.default.temporaryDirectory.appending(path: "triwarden-attachment-selftest-\(UUID().uuidString)", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root); AttachmentFiles.wipe() }

            let originalURL = root.appending(path: "source.bin")
            let originalBytes = Data("original attachment ✓\n".utf8) + Data(repeating: 7, count: 200_000)
            try? originalBytes.write(to: originalURL)
            let added = await model.addAttachment(originalURL, named: "original.bin", to: note)
            var current = model.items.first { $0.id == noteID }
            var file = current?.attachments.first { $0.fileName == "original.bin" }
            check(added && current?.attachments.count == 1 && file != nil, "upload attachment from editor path")
            if let item = current, let attachment = file {
                await model.previewAttachment(attachment, of: item)
                check(model.previewURL.flatMap { try? Data(contentsOf: $0) } == originalBytes,
                      "download and decrypt uploaded attachment")
            }

            if let item = current, let attachment = file {
                let renamed = await model.renameAttachment(attachment, of: item, to: "renamed attachment.bin")
                self.refresh(&current, &file, model: model, itemID: noteID, fileName: "renamed attachment.bin")
                check(renamed && current?.attachments.count == 1 && file != nil, "rename attachment without a plaintext temp copy")
                if let renamedItem = current, let renamedAttachment = file {
                    await model.previewAttachment(renamedAttachment, of: renamedItem)
                    check(model.previewURL.flatMap { try? Data(contentsOf: $0) } == originalBytes,
                          "renamed attachment preserves bytes")
                }
            }

            let replacementURL = root.appending(path: "replacement.bin")
            let replacementBytes = Data("replacement attachment ✓\n".utf8) + Data(repeating: 9, count: 120_000)
            try? replacementBytes.write(to: replacementURL)
            if let item = current, let attachment = file {
                let replaced = await model.replaceAttachment(attachment, of: item, with: replacementURL, named: "replacement.bin")
                self.refresh(&current, &file, model: model, itemID: noteID, fileName: "replacement.bin")
                check(replaced && current?.attachments.count == 1 && file != nil, "replace attachment and remove the old encrypted file")
                if let replacedItem = current, let replacedAttachment = file {
                    await model.previewAttachment(replacedAttachment, of: replacedItem)
                    check(model.previewURL.flatMap { try? Data(contentsOf: $0) } == replacementBytes,
                          "replacement attachment decrypts to new bytes")
                }
            }

            if let item = current, let attachment = file {
                let deleted = await model.deleteAttachment(attachment, of: item)
                check(deleted && model.items.first(where: { $0.id == noteID })?.attachments.isEmpty == true,
                      "delete attachment")
            }
            if let item = model.items.first(where: { $0.id == noteID }) { await model.deleteForever(item) }
            check(!model.items.contains(where: { $0.id == noteID }), "clean up attachment test item")
            for account in model.accounts { model.logOut(account.id) }

            print(failures == 0 ? "ATTACHMENT SELFTEST PASSED" : "ATTACHMENT SELFTEST FAILED (\(failures))")
            exit(failures == 0 ? 0 : 1)
        }
    }

    private static func refresh(_ item: inout VaultItem?, _ attachment: inout VaultItem.Attachment?,
                                model: AppModel, itemID: String, fileName: String) {
        item = model.items.first { $0.id == itemID }
        attachment = item?.attachments.first { $0.fileName == fileName }
    }
}

/// Debug-only: `Echo --selftest <server> <email> <password>` runs the account lifecycle inside the
/// real (signed, sandboxed) app: log in → lock → offline unlock from cache → resume session → wrong password → log out.
@MainActor
enum SelfTest {
    /// `--selftest <server> <email> <password> [<second email> <second password>]`
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--selftest"), i + 3 < args.count else { return }
        let (server, email, password) = (args[i + 1], args[i + 2], args[i + 3])
        let second = i + 5 < args.count ? (args[i + 4], args[i + 5]) : nil
        // Isolated storage: the self-test must never see or erase the user's real accounts.
        AccountStore.namespace = "SelfTestAccounts"
        AutoFillIdentities.isEnabled = false
        Task {
            var failures = 0
            func check(_ ok: Bool, _ what: String) { print(ok ? "PASS" : "FAIL", what); if !ok { failures += 1 } }

            let savedFocus = UserDefaults.standard.object(forKey: "accountFocus")
            let savedVaultFilter = UserDefaults.standard.object(forKey: "vaultFilter")
            defer {
                UserDefaults.standard.set(savedFocus, forKey: "accountFocus")
                UserDefaults.standard.set(savedVaultFilter, forKey: "vaultFilter")
            }
            let model = AppModel()
            for account in model.accounts { model.logOut(account.id) }
            model.serverKind = .selfHosted
            model.serverURL = server
            model.email = email
            await model.login(password: password)
            let firstID = SavedAccount.makeID(serverKind: "selfHosted", serverURL: server, email: email)
            check(model.isUnlocked && !model.items.isEmpty, "login + sync (\(model.items.count) items) \(model.errorMessage ?? "")")
            check(AccountStore.load(firstID) != nil && AccountStore.loadCache(firstID) != nil && AccountStore.refreshToken(firstID) != nil,
                  "account, encrypted cache and refresh token persisted")
            check(Keychain.isShared(service: "com.spire.echo.SelfTestAccounts.refresh.\(firstID)"),
                  "refresh token in the App Group keychain (AutoFill can save passkeys)")
            for stale in model.items.filter({ ["Sidebar bulk A", "Sidebar bulk late arrival"].contains($0.name) }) { await model.deleteForever(stale) }
            let count = model.items.count
            let org = model.organizations.first
            let collection = org?.children.first
            check(org != nil && collection != nil, "organization “\(org?.name ?? "-")” with collection “\(collection?.name ?? "-")”")
            if let org, let collection {
                check(model.items.contains { SidebarSelection.organization(org.id).includes($0) }
                      && model.items.contains { SidebarSelection.collection(collection.id).includes($0) },
                      "org and collection filters match their items")
            }

            // Every selectable sidebar destination has purpose-specific actions, scoped to its owner.
            let sidebarDestinations: [SidebarSelection] = VaultSection.allCases.map { .section($0) }
                + [.myVault, .folders, .folder("Selftest"), .sends, .codes, .generator, .watchtower]
            check(sidebarDestinations.allSatisfy { !model.sidebarActions(for: $0).isEmpty }, "context actions cover every sidebar destination")
            if let org, let collection {
                var readOnly = collection
                readOnly.canWrite = false
                let actions = model.sidebarActions(for: .collection(collection.id), organization: org, collection: readOnly)
                check(actions.first?.enabled == false && actions.first?.children.isEmpty == true,
                      "read-only collection cannot offer creation")
                let created = await model.createItem(.secureNote, edit: CipherEdit(name: "Selftest collection creation", notes: "scoped"),
                    accountId: firstID, organizationId: org.id, collectionIds: [collection.id])
                let shared = model.items.first { $0.name == "Selftest collection creation" }
                check(created && shared?.organizationId == org.id && shared?.collectionIds.contains(collection.id) == true && shared?.notes == "scoped",
                      "create directly in writable collection using organization key")
                if let shared { await model.deleteForever(shared) }
            }

            // Watchtower on the seeded vault.
            let report = WatchtowerReport(items: model.items, breaches: nil)
            let names = { (issue: WatchtowerReport.Issue) in Set(report.issues[issue, default: []].map(\.name)) }
            check(names(.weak).contains("Weak example") && names(.reused).isSuperset(of: ["Synology NAS", "Router"])
                  && !names(.insecure).contains("Router"),
                  "watchtower: weak, reused, private-IP http not flagged")
            await model.checkBreaches()
            let breached = Set(WatchtowerReport(items: model.items, breaches: model.breachCounts).issues[.breached, default: []].map(\.name))
            check(breached.contains("Weak example") && !breached.contains("GitHub"), "breach check (k-anonymity) flags 123456 only among known")

            // Folders: nested names, moving items, parent selection includes children, highlighting.
            let parentID = await model.createFolder(name: "Selftest")
            let childID = await model.createFolder(name: "Selftest/Nested")
            _ = await model.createItem(.login, edit: CipherEdit(name: "Folder Test Item", username: "f", password: "x"))
            if let item = model.items.first(where: { $0.name == "Folder Test Item" }), let childID {
                await model.move(itemIDs: [item.id], toFolderIn: [childID])
                let movedItem = model.items.first { $0.id == item.id }
                let tree = FolderNode.tree(model.folders)
                let parentNode = tree.first { $0.path == "Selftest" }
                check(movedItem?.folderId == childID && parentNode?.children.first?.path == "Selftest/Nested",
                      "move item into nested folder; tree nests Selftest › Nested")
                check(movedItem.map { SidebarSelection.folder("Selftest").includes($0) && SidebarSelection.folder("Selftest/Nested").includes($0) } == true,
                      "selecting the parent folder includes items in subfolders")
                let marked = Highlight.marked("Folder Test Item", "test")
                check(marked.runs.contains { $0.backgroundColor != nil }, "search match highlighting")
                if let movedItem { await model.deleteForever(movedItem) }
            } else {
                check(false, "folder setup")
            }
            if let childID { await model.deleteFolder(childID) }
            if let parentID { await model.deleteFolder(parentID) }

            // Editing lifecycle through the app model.
            let created = await model.createItem(.login, edit: CipherEdit(name: "Selftest Item", username: "u", password: "p-old", uri: "https://example.org"))
            let new = model.items.first { $0.name == "Selftest Item" }
            check(created && new != nil && model.selectedID == new?.id, "create login (selected after save)")
            if let new {
                await model.updateItem(new.id, edit: CipherEdit(name: "Selftest Edited", password: "p-new"))
                let edited = model.items.first { $0.id == new.id }
                check(edited?.name == "Selftest Edited" && edited?.password == "p-new" && edited?.username == "u", "edit keeps untouched fields")
                if let edited { await model.toggleFavorite(edited) }
                check(model.items.first { $0.id == new.id }?.favorite == true, "toggle favorite")
                if let starred = model.items.first(where: { $0.id == new.id }) { await model.toggleFavorite(starred) }
                check(model.items.first { $0.id == new.id }?.favorite == false, "toggle favorite off again")
                if let item = model.items.first(where: { $0.id == new.id }) { await model.setArchived(item, true) }
                let archivedItem = model.items.first { $0.id == new.id }
                check(archivedItem?.isArchived == true && archivedItem.map { VaultSection.archive.includes($0) && !VaultSection.all.includes($0) } == true,
                      "archive: in Archive, out of All Items")
                if let archivedItem { await model.setArchived(archivedItem, false) }
                check(model.items.first { $0.id == new.id }?.isArchived == false, "unarchive")
                if let item = model.items.first(where: { $0.id == new.id }) { await model.trash(item) }
                check(model.items.first { $0.id == new.id }?.isDeleted == true, "move to Trash")
                if let item = model.items.first(where: { $0.id == new.id }) { await model.restore(item) }
                check(model.items.first { $0.id == new.id }?.isDeleted == false, "restore from Trash")
                if let item = model.items.first(where: { $0.id == new.id }) { await model.deleteForever(item) }
                check(!model.items.contains { $0.id == new.id }, "delete forever")
            }

            // Watchtower's two-step login list (2fa.directory).
            let directory = await TwoFactorDirectory.load()
            check(directory.count > 500 && WatchtowerReport.guide(for: "gist.github.com", in: directory) != nil
                  && WatchtowerReport.guide(for: "example.invalid", in: directory) == nil,
                  "two-step login directory (\(directory.count) sites)")

                // Change password links: a site with /.well-known/change-password gets it, one without falls back to itself.
                let github = await ChangePasswordLink.url(for: "github.com")
                let example = await ChangePasswordLink.url(for: "example.com")
                let netflix = await ChangePasswordLink.url(for: "www.netflix.com")
                check(github?.path() == "/.well-known/change-password" && example?.absoluteString == "https://example.com"
                      && netflix?.path() == "/.well-known/change-password",
                      "change password links: github.com and netflix (HEAD refused) have one, example.com falls back to the site [\(github?.absoluteString ?? "nil") | \(netflix?.absoluteString ?? "nil") | \(example?.absoluteString ?? "nil")]")

            // Item extras: password history, the master-password re-prompt flag, clone.
            _ = await model.createItem(.login, edit: CipherEdit(name: "Selftest extras", username: "u", password: "first-pass"))
            if let extra = model.items.first(where: { $0.name == "Selftest extras" }) {
                var change = CipherEdit(password: "second-pass")
                change.reprompt = true
                _ = await model.updateItem(extra.id, edit: change)
                let updated = model.items.first { $0.id == extra.id }
                check(updated?.passwordHistory.first?.password == "first-pass" && updated?.reprompt == true,
                      "password history and master-password re-prompt saved")
                var clone = CipherEdit(name: "Selftest extras - Clone", username: "u", password: "second-pass")
                clone.reprompt = true
                _ = await model.createItem(.login, edit: clone)
                let copy = model.items.first { $0.name == "Selftest extras - Clone" }
                check(copy?.password == "second-pass" && copy?.reprompt == true && copy?.id != extra.id, "clone an item")
                for item in model.items where item.name.hasPrefix("Selftest extras") { await model.deleteForever(item) }
            }

            // Equivalent domains come down with sync: a google.com login belongs on youtube.com too.
            let eq = model.equivalentDomains
            check(eq.groups.count > 50 && eq.matches(itemHost: "accounts.google.com", site: "youtube.com")
                  && !eq.matches(itemHost: "github.com", site: "gitlab.com"),
                  "equivalent domains from the server (\(eq.groups.count) groups)")

            // Sites that share sign-ins, saved as Settings saves them: your own group and a turned-off built-in group
            // reach matching (vault, palette, browser extension) as soon as Save returns. Then the rules go back.
            _ = await model.createItem(.login, edit: CipherEdit(name: "Selftest shared sign-in", username: "kurimanju",
                                                                password: "s3cret-shared", uri: "https://login.selftest-shop.example"))
            if let login = model.items.first(where: { $0.name == "Selftest shared sign-in" }),
               let session = model.session(for: login.accountId) {
                var original: DomainRules?
                do {
                    let rules = try await session.domainRules()
                    original = rules
                    let google = rules.builtIn.first { !$0.excluded && $0.domains.contains("google.com") }
                    var edited = rules
                    edited.custom.append(["https://www.Selftest-Shop.example/login", "selftest-market.example"])
                    for i in edited.builtIn.indices where edited.builtIn[i].type == google?.type { edited.builtIn[i].excluded = true }
                    let synced = try await session.saveDomainRules(edited)
                    let own = session.equivalents
                    check(synced && own.matches(itemHost: "login.selftest-shop.example", site: "selftest-market.example")
                          && google != nil && !own.matches(itemHost: "accounts.google.com", site: "youtube.com"),
                          "saved domain rules reach matching at once (own group on, built-in Google group off)")
                    let browser = CLIBridge.logins(for: "www.selftest-market.example", in: model.items, equivalents: model.equivalentDomains)
                    check(browser.contains { $0.id == login.id }
                          && CLIBridge.logins(for: "www.selftest-market.example", in: model.items).allSatisfy { $0.id != login.id },
                          "browser extension offers the login on the other site of a saved group")
                    check(EquivalentDomains.none.matches(itemHost: "selftest-shop.example", site: "selftest-shop.example")
                          && !session.equivalents.matches(itemHost: "selftest-shop.example", site: "unrelated.example"),
                          "saved group doesn't reach unrelated sites")
                    try await session.saveDomainRules(rules)
                    original = nil
                    check(session.equivalents.matches(itemHost: "accounts.google.com", site: "youtube.com")
                          && !session.equivalents.matches(itemHost: "login.selftest-shop.example", site: "selftest-market.example"),
                          "domain rules restored")
                } catch {
                    check(false, "save domain rules: \(error)")
                }
                if let original { _ = try? await session.saveDomainRules(original) }
                await model.deleteForever(login)
            } else {
                check(false, "save domain rules: test login not created")
            }

            // Organizations: move a personal item in (re-encrypted with the organization key), change its collections.
            if let org = model.organizations.first, let collection = org.children.first {
                _ = await model.createItem(.login, edit: CipherEdit(name: "Selftest share", username: "kurimanju", password: "s3cret-share",
                                                                uri: "https://share.example"))
                if let mine = model.items.first(where: { $0.name == "Selftest share" }) {
                    // With an attachment: it must move along, readable with the organization's key.
                    let fileBytes = Data("attached to usagi's login \(UUID().uuidString)".utf8)
                    if let session = model.session(for: mine.accountId) {
                        try? await session.addAttachment(mine.id, name: "share-note.txt", contents: fileBytes)
                    }
                    let ok = await model.share([mine.id], organizationId: org.id, collectionIds: [collection.id])
                    if let moved = model.items.first(where: { $0.id == mine.id }), let attachment = moved.attachments.first,
                       let session = model.session(for: moved.accountId) {
                        let contents = try? await session.attachmentContents(moved.id, attachment)
                        check(contents == fileBytes && attachment.fileName == "share-note.txt",
                              "move to organization keeps an attachment (key re-wrapped, file unchanged)")
                    } else {
                        check(false, "move to organization keeps an attachment: not found after the move")
                    }
                    let moved = model.items.first { $0.id == mine.id }
                    check(ok && moved?.organizationId == org.id && moved?.password == "s3cret-share" && moved?.username == "kurimanju"
                          && moved?.uri == "https://share.example" && moved?.collectionIds == [collection.id],
                          "move to organization: re-encrypted with its key, in \(collection.name)")
                    let collectionsOK = await model.setCollections(moved ?? mine, collectionIds: [collection.id])
                    check(collectionsOK, "set an organization item's collections")
                    if let moved { await model.deleteForever(moved) }
                }
                // Editing and moving in one go (the edit form's Vault field): the fields are written first, then the
                // item is shared. Sharing re-encrypts the server's copy, so the reverse order would lose the edit.
                _ = await model.createItem(.login, edit: CipherEdit(name: "Selftest edit and share", username: "before", password: "before-pass"))
                if let mine = model.items.first(where: { $0.name == "Selftest edit and share" }) {
                    var edit = CipherEdit()
                    edit.name = "Selftest edit and share (edited)"
                    edit.username = "after"
                    edit.password = "after-pass"
                    let edited = await model.updateItem(mine.id, edit: edit)
                    let shared = await model.share([mine.id], organizationId: org.id, collectionIds: [collection.id])
                    let now = model.items.first { $0.id == mine.id }
                    check(edited && shared && now?.organizationId == org.id
                          && now?.name == "Selftest edit and share (edited)" && now?.username == "after" && now?.password == "after-pass"
                          && now?.collectionIds == [collection.id],
                          "edit then move to an organization keeps the edit")
                    if let now { await model.deleteForever(now) }
                }
            } else {
                check(false, "move to organization: no organization with a collection")
            }

            // A shared vault with one writable folder: the form picks it, so Move needs no click that decides nothing.
            let folders = [Grouping(id: "a", name: "Family", canWrite: true), Grouping(id: "b", name: "Payroll", canWrite: false)]
            check(folders.soleWritableCollection == "a", "one writable shared folder is picked automatically")
            check([Grouping(id: "a", name: "Family", canWrite: true), Grouping(id: "c", name: "Team", canWrite: true)]
                    .soleWritableCollection == nil, "two writable shared folders leave the choice to the user")
            check([Grouping(id: "b", name: "Payroll", canWrite: false)].soleWritableCollection == nil,
                  "a read-only shared folder is never picked")

            // Many at once: trash, restore, move to a folder, delete forever — one request each.
            for n in 1...3 { _ = await model.createItem(.secureNote, edit: CipherEdit(name: "Selftest bulk \(n)", notes: "b")) }
            let bulkIDs = model.items.filter { $0.name.hasPrefix("Selftest bulk") }.map(\.id)
            await model.bulk(.trash, bulkIDs)
            check(bulkIDs.count == 3 && bulkIDs.allSatisfy { id in model.items.first { $0.id == id }?.isDeleted == true }, "bulk move to Trash")
            await model.bulk(.restore, bulkIDs)
            check(bulkIDs.allSatisfy { id in model.items.first { $0.id == id }?.isDeleted == false }, "bulk restore")
            if let folderID = await model.createFolder(name: "Selftest bulk folder") {
                await model.bulk(.move(folderId: folderID), bulkIDs)
                check(bulkIDs.allSatisfy { id in model.items.first { $0.id == id }?.folderId == folderID }, "bulk move to a folder")
                await model.bulk(.delete, bulkIDs)
                check(!model.items.contains { bulkIDs.contains($0.id) }, "bulk delete forever")
                await model.deleteFolder(folderID)
            }

            // Cards, identities, SSH keys and custom fields.
            do {
                var cardEdit = CipherEdit(name: "Selftest card")
                cardEdit.properties = ["cardholderName": "Usagi", "number": "4111111111111111", "expMonth": "4", "expYear": "2031"]
                cardEdit.customFields = [CustomField(name: "PIN", value: "0420", kind: .hidden), CustomField(name: "Virtual", value: "true", kind: .boolean)]
                let ok = await model.createItem(.card, edit: cardEdit)
                let card = model.items.first { $0.name == "Selftest card" }
                check(ok && card?.kind == .card && card?.properties["number"] == "4111111111111111"
                      && card?.customFields.count == 2 && card?.fields.contains { $0.label == "PIN" && $0.secret } == true,
                      "create card with custom fields")
                if let card {
                    var edit = CipherEdit()
                    edit.properties = ["code": "123"]
                    edit.customFields = [CustomField(name: "PIN", value: "9999", kind: .hidden)]
                    _ = await model.updateItem(card.id, edit: edit)
                    let after = model.items.first { $0.id == card.id }
                    check(after?.properties["code"] == "123" && after?.properties["cardholderName"] == "Usagi"
                          && after?.customFields == [CustomField(name: "PIN", value: "9999", kind: .hidden)], "edit card keeps other fields")
                    await model.deleteForever(after ?? card)
                }
                var idEdit = CipherEdit(name: "Selftest identity")
                idEdit.properties = ["firstName": "Hachiware", "postalCode": "100-0001", "passportNumber": "X1234567"]
                _ = await model.createItem(.identity, edit: idEdit)
                let identity = model.items.first { $0.name == "Selftest identity" }
                check(identity?.properties["passportNumber"] == "X1234567" && identity?.username == "Hachiware", "create identity")
                if let identity { await model.deleteForever(identity) }

                // Bitwarden's document types (6–8), on servers that store them: created, shown, edited, filtered.
                let documents: [(AppModel.NewItemKind, VaultSection, SearchFilters.ItemType, [String: String], String, String)] = [
                    (.bankAccount, .documents, .bankAccount, ["bankName": "Pochi Bank", "accountNumber": "004417720193", "iban": "GB82 WEST 1234"],
                     "Pochi Bank", "accountNumber"),
                    (.driversLicense, .documents, .driversLicense, ["firstName": "Usagi", "lastName": "Ura", "issuingState": "Tokyo",
                                                                          "licenseNumber": "D4410228"], "Usagi Ura, Tokyo", "licenseNumber"),
                    (.passport, .documents, .passport, ["givenName": "Usagi", "surname": "Ura", "issuingCountry": "Japan",
                                                        "passportNumber": "TR1234567"], "Usagi Ura, Japan", "passportNumber"),
                ]
                for (kind, section, filterType, properties, subtitle, secretKey) in documents {
                    var edit = CipherEdit(name: "Selftest \(kind)")
                    edit.properties = properties
                    let ok = await model.createItem(kind, edit: edit)
                    let made = model.items.first { $0.name == "Selftest \(kind)" }
                    check(ok && made?.kind == kind.itemKind && made?.properties == properties && made?.username == subtitle
                          && made?.fields.contains { $0.value == properties[secretKey] && $0.secret } == true,
                          "create \(kind): fields, subtitle and masked number")
                    guard let made else { continue }
                    check(section.includes(made) && model.showsNavigation(.section(section)) && !VaultSection.identities.includes(made)
                          && VaultItem.Kind(filterType) == made.kind && made.password == nil && made.websites.isEmpty,
                          "\(kind) shows under Documents and in its type filter, never as a login")
                    var change = CipherEdit()
                    change.properties = [secretKey: "CHANGED-1"]
                    _ = await model.updateItem(made.id, edit: change)
                    let after = model.items.first { $0.id == made.id }
                    var expected = properties; expected[secretKey] = "CHANGED-1"
                    check(after?.properties == expected, "edit \(kind) keeps the other fields")
                    await model.deleteForever(after ?? made)
                }

                let pair = SSHKeyPair.generateEd25519(comment: "selftest")
                var sshEdit = CipherEdit(name: "Selftest SSH")
                sshEdit.properties = ["privateKey": pair.privateKey, "publicKey": pair.publicKey, "keyFingerprint": pair.fingerprint]
                _ = await model.createItem(.sshKey, edit: sshEdit)
                let ssh = model.items.first { $0.name == "Selftest SSH" }
                check(ssh?.properties["publicKey"] == pair.publicKey && ssh?.username == pair.fingerprint, "create SSH key")

                // SSH agent: real ssh-add / ssh-keygen talk to it; approvals go through our hook.
                let socket = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AccountStore.appGroup)!
                    .appending(path: "t.sock")
                var asked: [String] = []
                model.sshAgent.approveOverride = { key, program in asked.append("\(program)→\(key)"); return true }
                model.sshAgent.start(at: socket)
                let env = ["SSH_AUTH_SOCK": socket.path]
                let listed = await Snapshot.tool("ssh-add", ["-L"], env: env)
                check(listed.status == 0 && listed.output.contains(pair.publicKey.split(separator: " ")[1]), "ssh-add lists the vault's SSH key")
                let pubFile = FileManager.default.temporaryDirectory.appending(path: "selftest-key.pub")
                try? Data((pair.publicKey + "\n").utf8).write(to: pubFile)
                let message = Data("signed commit\n".utf8)
                let agentSigned = await Snapshot.tool("ssh-keygen", ["-Y", "sign", "-n", "git", "-f", pubFile.path, "-q"], env: env, stdin: message)
                let signers = FileManager.default.temporaryDirectory.appending(path: "selftest-signers")
                let sigFile = FileManager.default.temporaryDirectory.appending(path: "selftest.sig")
                try? Data("usagi \(pair.publicKey)\n".utf8).write(to: signers)
                try? Data(agentSigned.output.utf8).write(to: sigFile)
                let verified = await Snapshot.tool("ssh-keygen", ["-Y", "verify", "-n", "git", "-I", "usagi", "-f", signers.path, "-s", sigFile.path],
                                         stdin: message)
                check(agentSigned.status == 0 && verified.status == 0 && asked == ["ssh-keygen→Selftest SSH"],
                      "git-style signing through the agent asks once and verifies")
                model.sshAgent.approveOverride = { _, _ in false }
                let denied = await Snapshot.tool("ssh-keygen", ["-Y", "sign", "-n", "git", "-f", pubFile.path, "-q"], env: env, stdin: message)
                check(denied.status != 0, "denied approval fails the signature")
                model.sshAgent.stop()
                model.sshAgent.approveOverride = nil
                if let ssh { await model.deleteForever(ssh) }

                // Passkey stored on a login: decoded, signable, published, preserved by edits.
                let hash = Data(repeating: 9, count: 32)
                let reg = try? Passkey.register(rpId: "webauthn.io", userName: "usagi", userHandle: Data("u-1".utf8), clientDataHash: hash)
                var pkEdit = CipherEdit(name: "Selftest passkey", username: "usagi", uri: "https://webauthn.io")
                pkEdit.passkey = reg?.credential
                _ = await model.createItem(.login, edit: pkEdit)
                var login = model.items.first { $0.name == "Selftest passkey" }
                let signed = login?.passkeys.first.flatMap { try? Passkey.assert($0, clientDataHash: hash) }
                check(login?.hasPasskey == true && signed?.credentialID == reg?.credentialID, "passkey saved, synced and signs")
                if let id = login?.id { _ = await model.updateItem(id, edit: CipherEdit(password: "changed")) }
                login = model.items.first { $0.name == "Selftest passkey" }
                check(login?.passkeys.first?.keyValue == reg?.credential.keyValue, "editing a login keeps its passkey")
                if let login { await model.deleteForever(login) }

                // Attachments: add, decrypt/preview, rename, safely replace, then delete.
                for stale in model.items.filter({ $0.name == "Selftest files" }) { await model.deleteForever(stale) }
                if let noteID = await model.createItemID(.secureNote, edit: CipherEdit(name: "Selftest files", notes: "x")),
                   let note = model.items.first(where: { $0.id == noteID }) {
                    let source = FileManager.default.temporaryDirectory.appending(path: "selftest 附件.txt")
                    let contents = Data("chiikawa attachment ✓\n".utf8) + Data(repeating: 7, count: 200_000)
                    try? contents.write(to: source)
                    let added = await model.addAttachments([source], to: note)
                    try? FileManager.default.removeItem(at: source)
                    let withFile = model.items.first { $0.id == note.id }
                    let file = withFile?.attachments.first
                    check(added && file?.fileName == "selftest 附件.txt" && (file?.size ?? 0) >= contents.count, "attach a file")
                    if let withFile, let file {
                        await model.previewAttachment(file, of: withFile)
                        let previewed = model.previewURL.flatMap { try? Data(contentsOf: $0) }
                        check(previewed == contents && model.previewURL?.lastPathComponent == file.fileName,
                              "download and decrypt for Quick Look")
                        let renamed = await model.renameAttachment(file, of: withFile, to: "renamed attachment.txt")
                        let afterRename = model.items.first { $0.id == note.id }
                        let renamedFile = afterRename?.attachments.first { $0.fileName == "renamed attachment.txt" }
                        check(renamed && afterRename?.attachments.count == 1 && renamedFile != nil, "rename attachment")
                        if let afterRename, let renamedFile {
                            await model.previewAttachment(renamedFile, of: afterRename)
                            check(model.previewURL.flatMap { try? Data(contentsOf: $0) } == contents,
                                  "renamed attachment keeps its contents")

                            let replacementURL = FileManager.default.temporaryDirectory.appending(path: "replacement.bin")
                            let replacementContents = Data("replacement ✓\n".utf8) + Data(repeating: 9, count: 120_000)
                            try? replacementContents.write(to: replacementURL)
                            let replaced = await model.replaceAttachment(renamedFile, of: afterRename, with: replacementURL,
                                                                         named: "replacement.bin")
                            try? FileManager.default.removeItem(at: replacementURL)
                            let afterReplace = model.items.first { $0.id == note.id }
                            let replacement = afterReplace?.attachments.first { $0.fileName == "replacement.bin" }
                            check(replaced && afterReplace?.attachments.count == 1 && replacement != nil,
                                  "replace attachment")
                            if let afterReplace, let replacement {
                                await model.previewAttachment(replacement, of: afterReplace)
                                check(model.previewURL.flatMap { try? Data(contentsOf: $0) } == replacementContents,
                                      "replacement attachment decrypts to the new contents")
                                await model.deleteAttachment(replacement, of: afterReplace)
                                check(model.items.first { $0.id == note.id }?.attachments.isEmpty == true,
                                      "delete attachment")
                            }
                        }
                    }
                    if let n = model.items.first(where: { $0.id == note.id }) { await model.deleteForever(n) }
                }

                // tw command line and App Intents.
                var cliEdit = CipherEdit(name: "Selftest cli", username: "cli-user", password: "cli-secret-42", totp: "JBSWY3DPEHPK3PXP")
                cliEdit.customFields = [CustomField(name: "PIN", value: "2468", kind: .hidden)]
                _ = await model.createItem(.login, edit: cliEdit)
                let cliSocket = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AccountStore.appGroup)!
                    .appending(path: "c.sock")
                var approvals: [String] = []
                model.cli.approveOverride = { approvals.append($0); return true }
                model.cli.start(at: cliSocket)
                let tw = CLIBridge.toolPath, cwEnv = ["TW_SOCKET": cliSocket.path]
                let status = await Snapshot.tool(tw, ["status"], env: cwEnv)
                let cwPassword = await Snapshot.tool(tw, ["get", "selftest cli"], env: cwEnv)
                let pin = await Snapshot.tool(tw, ["get", "Selftest cli", "--field", "PIN"], env: cwEnv)
                let cwCode = await Snapshot.tool(tw, ["code", "Selftest cli"], env: cwEnv)
                let generated = await Snapshot.tool(tw, ["generate", "--length", "32"], env: cwEnv)
                let missing = await Snapshot.tool(tw, ["get", "no-such-item-xyz"], env: cwEnv)
                check(status.output.hasPrefix("unlocked") && cwPassword.output == "cli-secret-42" && pin.output == "2468"
                      && cwCode.output.count == 6 && generated.output.count == 32 && missing.status != 0
                      && approvals.count == 3, "tw: status, get, custom field, code, generate, not found")
                model.cli.approveOverride = { _ in false }
                let refused = await Snapshot.tool(tw, ["get", "Selftest cli"], env: cwEnv)
                check(refused.status != 0 && refused.output.contains("Not approved"), "tw: refused approval reveals nothing")

                // Browser extension commands over the same socket (as Safari's handler / Chrome's host send them).
                model.cli.approveOverride = { approvals.append($0); return true }
                _ = await model.createItem(.login, edit: CipherEdit(name: "Selftest web", username: "web-user", password: "web-pass-1",
                                                                    uri: "https://login.chiikawa.test/signin"))
                func bridge(_ r: CLIRequest) async -> CLIResponse {
                    let path = cliSocket.path
                    return await Task.detached { BridgeClient.send(r, socket: path) }.value
                }
                let page = "https://login.chiikawa.test/signin?next=/"
                let matched = await bridge(CLIRequest(command: .match, url: page))
                let elsewhere = await bridge(CLIRequest(command: .match, url: "https://evil.example/login"))
                let webID = matched.rows?.first { $0.name == "Selftest web" }?.id ?? ""
                let filled = await bridge(CLIRequest(command: .fill, query: webID, url: page))
                let wrongSite = await bridge(CLIRequest(command: .fill, query: webID, url: "https://evil.example/login"))
                check(matched.rows?.count == 1 && matched.rows?.first?.detail == "web-user" && elsewhere.rows?.isEmpty == true
                      && filled.username == "web-user" && filled.password == "web-pass-1" && !wrongSite.ok,
                      "browser: suggestions only for the page's site, fill after approval, never on another site")
                // Auto-copy TOTP after fill (#209): same approval, app clipboard; only when the setting is on.
                _ = await model.createItem(.login, edit: CipherEdit(name: "Selftest totp fill", username: "totp-user",
                                                                    password: "totp-pass-1", totp: "JBSWY3DPEHPK3PXP",
                                                                    uri: "https://login.chiikawa.test/signin"))
                let totpID = (await bridge(CLIRequest(command: .match, url: page))).rows?
                    .first { $0.name == "Selftest totp fill" }?.id ?? ""
                UserDefaults.standard.set(true, forKey: Pref.browserCopyTotpAfterFill)
                let pb = NSPasteboard.general
                pb.clearContents()
                let copiedFill = await bridge(CLIRequest(command: .fill, query: totpID, url: page, copyTotp: true))
                let clipboardAfter = pb.string(forType: .string)
                check(copiedFill.ok && copiedFill.totp != nil && copiedFill.totpCopied == true
                      && clipboardAfter == copiedFill.totp,
                      "browser: fill with totp + copyTotp + setting on puts the code on the clipboard once")
                UserDefaults.standard.set(false, forKey: Pref.browserCopyTotpAfterFill)
                pb.clearContents()
                let skippedFill = await bridge(CLIRequest(command: .fill, query: totpID, url: page, copyTotp: true))
                check(skippedFill.ok && skippedFill.totp != nil && skippedFill.totpCopied != true
                      && pb.string(forType: .string) == nil,
                      "browser: setting off skips auto-copy even when copyTotp is requested")
                UserDefaults.standard.set(true, forKey: Pref.browserCopyTotpAfterFill)
                pb.clearContents()
                let impliedFill = await bridge(CLIRequest(command: .fill, query: totpID, url: page))
                check(impliedFill.ok && impliedFill.totpCopied == true && pb.string(forType: .string) == impliedFill.totp,
                      "browser: setting on copies after fill even when the extension omits copyTotp")
                pb.clearContents()
                let otpPageFill = await bridge(CLIRequest(command: .fill, query: totpID, url: page, copyTotp: false))
                check(otpPageFill.ok && otpPageFill.totpCopied != true && pb.string(forType: .string) == nil,
                      "browser: copyTotp false skips auto-copy so an OTP field on the page can take the code")
                for item in model.items where item.name == "Selftest totp fill" { await model.deleteForever(item) }
                UserDefaults.standard.removeObject(forKey: Pref.browserCopyTotpAfterFill)
                // Saving never takes the screen: a submitted login waits in the bell until it's answered.
                let same = await bridge(CLIRequest(command: .save, url: page, username: "web-user", password: "web-pass-1"))
                let changed = await bridge(CLIRequest(command: .save, url: page, username: "web-user", password: "web-pass-2"))
                let reauth = await bridge(CLIRequest(command: .save, url: page, password: "sudo-prompt"))
                let added = await bridge(CLIRequest(command: .save, url: "https://new.chiikawa.test/login", username: "newbie", password: "n-0"))
                let retried = await bridge(CLIRequest(command: .save, url: "https://new.chiikawa.test/login", username: "newbie", password: "n-1"))
                let offered = await bridge(CLIRequest(command: .save, url: "https://other.chiikawa.test/", username: "x", password: "y"))
                let waiting = model.cli.pendingSaves
                let unwritten = model.items.first { $0.id == webID }?.password == "web-pass-1" && !model.items.contains { $0.host == "new.chiikawa.test" }
                for save in waiting { await model.cli.answerSave(save.id, save: save.host != "other.chiikawa.test") }
                let again = await bridge(CLIRequest(command: .save, url: "https://other.chiikawa.test/", username: "x", password: "y"))
                let newItem = model.items.first { $0.host == "new.chiikawa.test" }
                check(same.value == "unchanged" && changed.value == "pending" && reauth.value == "ignored" && added.value == "pending"
                      && retried.value == "pending" && offered.value == "pending" && waiting.count == 3 && unwritten
                      && again.value == "skipped" && model.cli.pendingSaves.isEmpty
                      && model.items.first { $0.id == webID }?.password == "web-pass-2"
                      && newItem?.username == "newbie" && newItem?.password == "n-1" && !model.items.contains { $0.host == "other.chiikawa.test" },
                      "browser: queue new and changed logins without a dialog, ignore re-auth prompts, retry replaces, respect Not Now")
                for item in model.items where item.name == "Selftest web" || item.host == "new.chiikawa.test" { await model.deleteForever(item) }
                model.cli.reset()

                model.cli.stop()
                model.cli.approveOverride = nil

                var gen = GeneratePasswordIntent()
                gen.length = 24
                let intentPassword = (try? await gen.perform())?.value
                let found = try? await VaultItemQuery().entities(matching: "selftest cli")
                var intentCode: String?
                if let entity = found?.first {
                    var codeIntent = GetOneTimeCodeIntent()
                    codeIntent.item = entity
                    intentCode = (try? await codeIntent.perform())?.value
                }
                check(intentPassword?.count == 24 && found?.count == 1 && intentCode?.count == 6,
                      "App Intents: generate, find item, get code (\(found?.count ?? -1) found)")
                if let cliItem = model.items.first(where: { $0.name == "Selftest cli" }) { await model.deleteForever(cliItem) }

                // Send: create, open it as a stranger from the copied link, delete.
                var sendDraft = SendDraft(name: "Selftest send", content: .text("hello from usagi", hidden: false),
                                          deletionDate: .now.addingTimeInterval(3_600))
                sendDraft.password = "pw"
                let sendCreated = await model.createSend(sendDraft, accountId: firstID)
                let copiedLink = NSPasteboard.general.string(forType: .string) ?? ""
                let mySend = model.sends.first { $0.name == "Selftest send" }
                var opened = ""
                if let mySend, let fragment = copiedLink.split(separator: "/").last, let material = Data(base64URL: String(fragment)),
                   let key = try? SendCrypto.key(from: material), let hash = try? SendCrypto.passwordHash("pw", keyMaterial: material) {
                    let stranger = VaultClient(environment: .selfHosted(URL(string: server)!), deviceIdentifier: UUID().uuidString)
                    let response = try? await stranger.accessSend(accessId: mySend.accessId, passwordHash: hash)
                    opened = response?.text?.text.flatMap { try? EncString($0).decryptString(with: key) } ?? ""
                }
                check(sendCreated && mySend?.hasPassword == true && copiedLink.contains("#/send/") && opened == "hello from usagi",
                      "Send: create, copy link, open as recipient")
                // Edit it: new text, password removed; the same link opens the new text without one.
                if let mySend, let fragment = copiedLink.split(separator: "/").last, let material = Data(base64URL: String(fragment)),
                   let key = try? SendCrypto.key(from: material) {
                    var change = SendDraft(name: "Selftest send", content: .text("edited by usagi", hidden: false),
                                           deletionDate: .now.addingTimeInterval(7_200))
                    change.maxAccessCount = 5
                    let edited = await model.updateSend(mySend, draft: change, removePassword: true)
                    let stranger = VaultClient(environment: .selfHosted(URL(string: server)!), deviceIdentifier: UUID().uuidString)
                    let response = try? await stranger.accessSend(accessId: mySend.accessId)
                    let reread = response?.text?.text.flatMap { try? EncString($0).decryptString(with: key) }
                    let after = model.sends.first { $0.id == mySend.id }
                    check(edited && reread == "edited by usagi" && after?.hasPassword == false && after?.maxAccessCount == 5,
                          "Send: edit keeps the link, new text, password removed")
                }
                if let mySend { await model.deleteSend(mySend) }
                check(!model.sends.contains { $0.name == "Selftest send" }, "Send: delete")

                // A file Send: upload, then download and decrypt it as a recipient with no password.
                let fileBytes = Data("file from hachiware \(UUID().uuidString)".utf8)
                let fileDraft = SendDraft(name: "Selftest file send", content: .file(name: "note.txt", contents: fileBytes),
                                          deletionDate: .now.addingTimeInterval(3_600))
                let fileCreated = await model.createSend(fileDraft, accountId: firstID)
                let fileLink = NSPasteboard.general.string(forType: .string) ?? ""
                let fileSend = model.sends.first { $0.name == "Selftest file send" }
                var downloaded: Data?
                var downloadedName = ""
                if let fileSend, let fragment = fileLink.split(separator: "/").last, let material = Data(base64URL: String(fragment)),
                   let key = try? SendCrypto.key(from: material) {
                    let stranger = VaultClient(environment: .selfHosted(URL(string: server)!), deviceIdentifier: UUID().uuidString)
                    if let response = try? await stranger.accessSend(accessId: fileSend.accessId), let fileId = response.file?.id,
                       let blob = try? await stranger.accessSendFile(sendId: response.id, fileId: fileId) {
                        downloaded = try? EncArrayBuffer.decrypt(blob, with: key)
                        downloadedName = response.file?.fileName.flatMap { try? EncString($0).decryptString(with: key) } ?? ""
                    }
                }
                check(fileCreated && downloaded == fileBytes && downloadedName == "note.txt",
                      "Send: file upload, download and decrypt as recipient")
                if let fileSend { await model.deleteSend(fileSend) }
                check(!model.sends.contains { $0.name == "Selftest file send" }, "Send: delete file Send")

                // Updates: Sparkle is embedded with its installer service and pointed at the release appcast.
                let info = Bundle.main.infoDictionary ?? [:]
                let sparkle = Bundle.main.privateFrameworksURL?.appending(path: "Sparkle.framework")
                check(FileManager.default.fileExists(atPath: sparkle?.path ?? "")
                      && (info["SUFeedURL"] as? String)?.hasSuffix("/releases/latest/download/appcast.xml") == true
                      && info["SUEnableInstallerLauncherService"] as? Bool == true
                      && info["SUEnableAutomaticChecks"] as? Bool == false,
                      "updates: Sparkle embedded, appcast feed, installer service, checks opt-in")

                // Auto-type: the bundled helper starts, answers Echo over its socket, and reports whether it
                // may type (Accessibility is the user's to grant, so either answer passes).
                let typing = await AutoType.isAllowed()
                var me: SecCode?
                var staticMe: SecStaticCode?
                var signing: CFDictionary?
                let teamSigned = SecCodeCopySelf([], &me) == errSecSuccess && me.map { SecCodeCopyStaticCode($0, [], &staticMe) } == errSecSuccess
                    && staticMe.map { SecCodeCopySigningInformation($0, SecCSFlags(rawValue: kSecCSSigningInformation), &signing) } == errSecSuccess
                    && (signing as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] != nil
                if typing == nil, !teamSigned {
                    // Unsigned, the helper has no App Group entitlement, so macOS won't let it open its socket.
                    print("SKIP auto-type helper (unsigned build: start it by hand to test)")
                } else {
                    check(typing != nil, "auto-type helper answers the app (Accessibility \(typing == true ? "allowed" : "not allowed yet"))")
                }

                // The AutoFill extension's flow, in-process: register a passkey for a site, then sign in with it.
                let referenceID = AutoFillIdentities.passkeyRecordIdentifier(accountID: firstID, itemID: "item-1")
                let reference = AutoFillIdentities.parsePasskeyRecordIdentifier(referenceID)
                let credentialA = Data([1]), credentialB = Data([2])
                let passkeyIndex = [
                    credentialA.base64EncodedString(): [AutoFillIdentities.PasskeyReference(accountID: firstID, itemID: "item-1")],
                    credentialB.base64EncodedString(): [AutoFillIdentities.PasskeyReference(accountID: "other", itemID: "item-2")]
                ]
                check(reference?.accountID == firstID && reference?.itemID == "item-1"
                      && AutoFillIdentities.parsePasskeyRecordIdentifier("legacy-item-id") == nil,
                      "AutoFill: versioned passkey identities retain their account and accept legacy fallback")
                check(AutoFillIdentities.preferredAccountID(for: [credentialA], index: passkeyIndex) == firstID
                      && AutoFillIdentities.preferredAccountID(for: [credentialA, credentialB], index: passkeyIndex) == nil,
                      "AutoFill: a named passkey selects one account but ambiguous credentials keep the chooser")
                let ext = AutoFillState()
                var registered: ASPasskeyRegistrationCredential?
                var asserted: ASPasskeyAssertionCredential?
                ext.completeRegistration = { registered = $0 }
                ext.completeAssertion = { asserted = $0 }
                ext.begin(passkey: .init(rpId: "passkeys.example", clientDataHash: hash, userName: "usagi",
                                         userHandle: Data("u-2".utf8), algorithms: [-7]), registering: true)
                ext.selectedAccountID = firstID
                await ext.unlock(password: password)
                await ext.register(accountId: firstID, itemId: nil)
                check(registered != nil && ext.error == nil, "AutoFill: unlock and save a new passkey to the server \(ext.error ?? "")")
                let signIn = AutoFillState()
                signIn.completeAssertion = { asserted = $0 }
                signIn.begin(passkey: .init(rpId: "passkeys.example", clientDataHash: hash), registering: false)
                signIn.selectedAccountID = firstID
                await signIn.unlock(password: password)
                check(asserted == nil, "AutoFill: a discoverable passkey request waits for an account choice")
                if let c = signIn.passkeyCandidates.first { await signIn.signIn(c.item, c.passkey) }
                check(asserted != nil && asserted?.credentialID == registered?.credentialID
                      && asserted?.userHandle == Data("u-2".utf8), "AutoFill: sign in with that passkey from the cached vault")
                // The site named this credential: unlocking is the only step, no extra "Sign In" tap.
                var named: ASPasskeyAssertionCredential?
                let byName = AutoFillState()
                byName.completeAssertion = { named = $0 }
                byName.begin(passkey: .init(rpId: "passkeys.example", clientDataHash: hash,
                                            credentialIDs: registered.map { [$0.credentialID] } ?? [],
                                            userVerificationPreference: .required), registering: false,
                             preferredAccountID: firstID)
                check(byName.selectedAccountID == firstID && !byName.verifiedThisRequest && named == nil,
                      "AutoFill: a site-named passkey targets its account but cannot assert before verification")
                byName.selectedAccountID = firstID
                await byName.unlock(password: password)
                check(byName.verifiedThisRequest && byName.asserting,
                      "AutoFill: required UV is recorded before the automatic assertion starts")
                // The sign-in runs in a task started by the unlock; poll only until it completes.
                for _ in 0..<50 where named == nil { try? await Task.sleep(for: .milliseconds(10)) }
                check(named != nil && named?.credentialID == registered?.credentialID && !byName.asserting,
                      "AutoFill: a site-named passkey signs in right after unlock without leaving an actionable list")
                byName.begin(passkey: .init(rpId: "passkeys.example", clientDataHash: hash,
                                            credentialIDs: registered.map { [$0.credentialID] } ?? [],
                                            userVerificationPreference: .required), registering: false)
                check(!byName.unlocked && !byName.verifiedThisRequest && !byName.asserting,
                      "AutoFill: every new request requires fresh user verification")
                try? await model.refresh()
                if let made = model.items.first(where: { $0.passkeys.first?.rpId == "passkeys.example" }) { await model.deleteForever(made) }
            }

            // Second account: merged list, per-account lock and unlock.
            var secondID: String?
            if let (email2, password2) = second {
                model.beginAddAccount()
                model.serverKind = .selfHosted
                model.serverURL = server
                model.email = email2
                await model.login(password: password2)
                let id2 = SavedAccount.makeID(serverKind: "selfHosted", serverURL: server, email: email2)
                for stale in model.items.filter({ $0.accountId == id2 && $0.name == "Sidebar bulk B" }) { await model.deleteForever(stale) }
                secondID = id2
                let fromFirst = model.items.filter { $0.accountId == firstID }.count
                let fromSecond = model.items.filter { $0.accountId == id2 }.count
                check(model.accounts.count == 2 && model.sessions.count == 2 && fromFirst == count && fromSecond > 0,
                      "second account merged (\(fromFirst) + \(fromSecond) items)")
                let created2 = await model.createItem(.secureNote, edit: CipherEdit(name: "Second-account note", notes: "x"), accountId: id2)
                let note = model.items.first { $0.name == "Second-account note" }
                check(created2 && note?.accountId == id2, "new item goes to the chosen account")
                if let note { await model.deleteForever(note) }

                let oldFocus = model.accountFocus
                model.accountFocus = nil
                let favorites = model.sidebarActions(for: .section(.favorites))
                favorites.first?.children.first?.run()
                for _ in 0..<20 where model.newItemForm == nil { try? await Task.sleep(for: .milliseconds(10)) }
                check(model.newItemForm?.prefill?.accountIDs?.count == 2 && model.newItemForm?.prefill?.favorite == true,
                      "favorite creation captures both accounts for an explicit destination choice")
                model.closeNewItemForm(restoringSelection: false)
                model.accountFocus = oldFocus

                let a = await model.createItem(.secureNote, edit: CipherEdit(name: "Sidebar bulk A"), accountId: firstID)
                let b = await model.createItem(.secureNote, edit: CipherEdit(name: "Sidebar bulk B"), accountId: id2)
                let targets = model.items.filter { ["Sidebar bulk A", "Sidebar bulk B"].contains($0.name) }
                for item in targets { await model.trash(item) }
                let frozen = model.items.filter { targets.map(\.id).contains($0.id) }
                let frozenScope = SidebarScope(accountIDs: [firstID, id2], vaultFilter: .personal, destination: .section(.trash))
                model.confirmSidebarBulk(frozen, scope: frozenScope, delete: false)
                let pending = model.confirming
                model.confirming = nil
                _ = await model.createItem(.secureNote, edit: CipherEdit(name: "Sidebar bulk late arrival"), accountId: firstID)
                if let late = model.items.first(where: { $0.name == "Sidebar bulk late arrival" }) { await model.trash(late) }
                // Lock one account and change the visible scope after confirmation was built.
                model.lock(id2)
                model.accountFocus = firstID
                model.vaultFilter = .all
                await pending?.run()
                let restored = model.items.first { $0.name == "Sidebar bulk A" }
                check(a && b && restored?.isDeleted == false && model.sidebarActionError != nil,
                      "scoped restore continues past locked account and reports partial failure")
                let late = model.items.first { $0.name == "Sidebar bulk late arrival" }
                check(late?.isDeleted == true, "bulk restore excludes items arriving after confirmation")
                if let late { await model.deleteForever(late) }
                if let restored { await model.deleteForever(restored) }
                await model.unlock(password: password2, accountId: id2)
                for _ in 0..<100 where model.session(for: id2)?.lastSynced == nil {
                    try? await Task.sleep(for: .milliseconds(50))
                }
                check(model.session(for: id2)?.lastSynced != nil, "reopened account reconnects before online writes")
                if let cleanup = model.items.first(where: { $0.name == "Sidebar bulk B" }) { await model.deleteForever(cleanup) }
                model.sidebarActionError = nil
                model.errorMessage = nil
                model.accountFocus = oldFocus

                // Account security, on the second account (everything put back afterwards).
                if let s2 = model.session(for: id2) {
                    let temporary = password2 + "-changed"
                    do {
                        guard let spki = s2.publicKeySPKI() else { throw AccountSession.SecurityError.wrongPassword }
                        let serverKey = try await s2.client?.publicKey(userId: s2.userId ?? "")
                        check(serverKey == spki.base64EncodedString() && s2.fingerprint().count == 5,
                              "fingerprint phrase from the account's public key (\(s2.fingerprint().joined(separator: "-")))")
                        let devices = try await s2.devices()
                        check(!devices.isEmpty && devices.first?.isCurrent == true,
                              "devices signed in (\(devices.count)), this Mac first as the current session (\(devices.first?.title ?? ""))")

                        // Steps that sign in again (another device, password and KDF changes) use up the server's login
                        // rate limit; they run with `make selftest-security`.
                        let securityRun = ProcessInfo.processInfo.environment["ECHO_SELFTEST_SECURITY"] == "1"
                        if securityRun {
                        // Another device asks to sign in; this Mac approves; that device unwraps the same user key.
                        let asker = VaultClient(environment: .selfHosted(URL(string: server)!), deviceIdentifier: UUID().uuidString.lowercased())
                        _ = try await asker.loginDetailed(email: email2, password: password2)
                        let askerKey = try RSAPrivateKey.generate()
                        let accessCode = String(UUID().uuidString.prefix(20))
                        let requestID = try await asker.requestSignIn(email: email2, publicKeySPKI: askerKey.publicKeySPKI(), accessCode: accessCode)
                        let pending = try await s2.pendingSignIns()
                        if let request = pending.first(where: { $0.id == requestID }) {
                            try await s2.answer(request, approve: true)
                            let response = try await asker.signInResponse(id: requestID, accessCode: accessCode)
                            let unwrapped = try response.key.map { try askerKey.decrypt($0) }
                            let mine = AccountStore.unlock(id2, password: password2)
                            check(response.approved == true && unwrapped == mine.map { $0.combined }
                                  && s2.fingerprint(of: request).count == 5,
                                  "approve a sign-in from another device (it unwraps the same user key)")
                            // …and that device finishes signing in with the approved request (no master password).
                            let finished = try await asker.loginWithApprovedRequest(email: email2, requestId: requestID, accessCode: accessCode)
                            // The master-password-wrapped copy it got opens with the master password, to the same user key.
                            let master = try KDF.masterKey(password: password2, email: email2, config: finished.kdf)
                            let opened = try EncString(finished.protectedUserKey).decrypt(with: SymmetricKeyPair.stretched(masterKey: master))
                            check(finished.refreshToken != nil && opened == mine.map { $0.combined },
                                  "log in with another device: signed in with the approved request")
                        } else {
                            check(false, "approve a sign-in from another device: request not listed")
                        }
                        }

                        // Emergency access: account 1 trusts account 2 (view-only, then takeover).
                        if let s1 = model.session(for: firstID) {
                            for takeover in [false, true] {
                                try await s1.inviteEmergencyContact(email: email2, takeover: takeover, waitDays: 1)
                                guard let listed = try await s1.emergencyContacts(granted: false).first(where: { $0.email == email2 }) else {
                                    check(false, "emergency access: invitation not listed"); break
                                }
                                var invited = listed
                                if invited.status == .invited {
                                    // The server emails the invitation: read it from the dev server's Mailpit and accept.
                                    if let link = await HeadlessIdP.mailpitLink(server: server, to: email2, containing: invited.id) {
                                        try await s2.acceptEmergencyInvite(link: link)
                                        invited = try await s1.emergencyContacts(granted: false).first { $0.id == invited.id } ?? invited
                                    }
                                }
                                guard invited.status == .accepted else {
                                    check(false, "emergency access: invitation not accepted (no Mailpit?)")
                                    try await s1.emergencyAccess("delete", invited); break
                                }
                                let (contactKey, phrase) = try await s1.contactKey(invited)
                                try await s1.confirmEmergencyContact(invited, key: contactKey)
                                let granted = try await s2.emergencyContacts(granted: true).first { $0.email == email }
                                if let granted { try await s2.emergencyAccess("initiate", granted) }
                                if let trusted = try await s1.emergencyContacts(granted: false).first(where: { $0.id == invited.id }) {
                                    try await s1.emergencyAccess("approve", trusted)
                                }
                                if let approved = try await s2.emergencyContacts(granted: true).first(where: { $0.email == email }),
                                   approved.status == .recoveryApproved {
                                    if takeover {
                                        let (_, key) = try await s2.emergencyTakeoverKey(approved)
                                        check(key == AccountStore.unlock(firstID, password: password), "emergency takeover: the other account's key, unwrapped")
                                    } else {
                                        let theirs = try await s2.emergencyView(approved)
                                        let mine = model.items.filter { $0.accountId == firstID && $0.organizationId == nil && !$0.isDeleted }
                                        check(phrase.count == 5 && theirs.count == mine.count
                                              && Set(theirs.map(\.name)) == Set(mine.map(\.name))
                                              && theirs.first { $0.name == "GitHub" }?.password == mine.first { $0.name == "GitHub" }?.password,
                                              "emergency access: invite, confirm, request, approve, view (\(theirs.count) items)")
                                    }
                                } else {
                                    check(false, "emergency access: recovery not approved")
                                }
                                try await s1.emergencyAccess("delete", invited)
                            }
                        }

                        let secret = try await s2.authenticatorSecret(password: password2)
                        let code = TOTP(secret.key)?.code() ?? ""
                        try await s2.enableAuthenticator(key: secret.key, code: code, password: password2)
                        let on = try await s2.twoFactorProviders()[0] == true
                        let recovery = try await s2.recoveryCode(password: password2)
                        try await s2.disableTwoFactor(type: 0, password: password2)
                        let off = try await s2.twoFactorProviders()[0] != true
                        check(on && recovery?.isEmpty == false && off, "authenticator two-step login: turn on with a code, recovery code, turn off")

                        if securityRun {
                        try await s2.changeMasterPassword(current: password2, new: temporary, hint: nil)
                        let opensWithNew = AccountStore.unlock(id2, password: temporary) != nil && AccountStore.unlock(id2, password: password2) == nil
                        try await s2.changeMasterPassword(current: temporary, new: password2, hint: nil)
                        let opensWithOld = AccountStore.unlock(id2, password: password2) != nil
                        let stillSyncs = (try? await s2.refresh()) != nil
                        check(opensWithNew && opensWithOld && stillSyncs, "change the master password (and back), still signed in")

                        let original = s2.account.kdf
                        let stronger: KDFConfig = switch original {
                        case .pbkdf2(let n): .pbkdf2(iterations: n + 10_000)
                        case .argon2id(let t, let m, let p): .argon2id(iterations: t + 1, memoryMiB: m, parallelism: p)
                        }
                        try await s2.changeMasterPassword(current: password2, new: password2, kdf: stronger, hint: nil)
                        let changed = AccountStore.load(id2)?.kdf == stronger && AccountStore.unlock(id2, password: password2) != nil
                        try await s2.changeMasterPassword(current: password2, new: password2, kdf: original, hint: nil)
                        check(changed && AccountStore.load(id2)?.kdf == original, "change the KDF (and back)")
                        }

                        // An organization's event log (empty unless the server keeps events).
                        if let s1 = model.session(for: firstID), let org = s1.organizations.first {
                            let log = try await s1.organizationEvents(org.id, days: 7)
                            check(true, "organization event log readable (\(log.events.count) events, \(log.names.count) names)")
                        }
                    } catch {
                        check(false, "account security: \(error)")
                        // Never leave the test account on the temporary password.
                        if AccountStore.unlock(id2, password: temporary) != nil {
                            try? await s2.changeMasterPassword(current: temporary, new: password2, hint: nil)
                        }
                    }
                }

                // Import / export: account 1's vault, password-protected, imported into account 2; compare; clean up.
                if let s1 = model.session(for: firstID), let s2 = model.session(for: id2) {
                    do {
                        let mine = model.items.filter { $0.accountId == firstID && !$0.isDeleted && $0.organizationId == nil }
                        let file = try s1.export(.encryptedJSON, filePassword: "selftest-file").data
                        check(!String(decoding: file, as: UTF8.self).contains(mine.first?.name ?? "\u{0}"), "protected export hides the vault")
                        let preview = try s2.previewImport(file, password: "selftest-file")
                        let beforeItems = Set(model.items.filter { $0.accountId == id2 }.map(\.id))
                        let beforeFolders = Set(s2.folders.map(\.id))
                        try await s2.importItems(preview.items, folders: preview.folders)
                        let imported = model.items.filter { $0.accountId == id2 && !beforeItems.contains($0.id) }
                        func identical(_ a: VaultItem, _ b: VaultItem) -> Bool {
                            guard a.name == b.name, a.kind == b.kind, a.username == b.username, a.password == b.password else { return false }
                            guard a.notes == b.notes, a.totp?.code() == b.totp?.code() else { return false }
                            // The easy-to-lose parts: favorite, folder, website, passkeys.
                            guard a.favorite == b.favorite, a.folderName == b.folderName, a.uri == b.uri,
                                  a.passkeys.map(\.credentialId) == b.passkeys.map(\.credentialId) else { return false }
                            return a.customFields == b.customFields && a.properties == b.properties
                        }
                        let same = imported.count == mine.count && imported.allSatisfy { copy in mine.contains { identical($0, copy) } }
                        check(same, "export → import round trip: \(imported.count) of \(mine.count) items identical")
                        for item in imported { await model.deleteForever(item) }
                        for folder in s2.folders where !beforeFolders.contains(folder.id) { try? await s2.deleteFolder(folder.id) }

                        // Plain JSON the same way.
                        let plainPreview = try s2.previewImport(try s1.export(.json).data, password: nil)
                        let beforePlain = Set(model.items.filter { $0.accountId == id2 }.map(\.id))
                        let beforePlainFolders = Set(s2.folders.map(\.id))
                        try await s2.importItems(plainPreview.items, folders: plainPreview.folders)
                        let importedPlain = model.items.filter { $0.accountId == id2 && !beforePlain.contains($0.id) }
                        check(importedPlain.count == mine.count && importedPlain.allSatisfy { copy in mine.contains { identical($0, copy) } },
                              "plain JSON export → import: \(importedPlain.count) of \(mine.count) items identical")
                        for item in importedPlain { await model.deleteForever(item) }
                        for folder in s2.folders where !beforePlainFolders.contains(folder.id) { try? await s2.deleteFolder(folder.id) }

                        // Organization vault: export, read back, import a copy into the organization, clean up.
                        if let org = s1.transferVaults().first(where: { $0.id != nil }), let orgId = org.id {
                            let orgItems = model.items.filter { $0.organizationId == orgId && !$0.isDeleted }
                            let orgFile = try s1.export(.encryptedJSON, filePassword: "selftest-file", organizationId: orgId).data
                            let orgPreview = try s1.previewImport(orgFile, password: "selftest-file")
                            check(orgPreview.items.count == orgItems.count && !orgItems.isEmpty,
                                  "organization export: \(orgPreview.items.count) items, \(orgPreview.folders.count) collections")
                            let before = Set(model.items.map(\.id))
                            // Without collections, so repeated runs don't leave duplicate collections behind.
                            let copies = orgPreview.items.map { item -> ImportedItem in var item = item; item.folder = nil; return item }
                            try await s1.importItems(copies, folders: [], organizationId: orgId)
                            let imported = model.items.filter { !before.contains($0.id) }
                            check(imported.count == orgItems.count && imported.allSatisfy { $0.organizationId == orgId }
                                  && imported.allSatisfy { copy in orgItems.contains { $0.name == copy.name && $0.password == copy.password } },
                                  "import into the organization (\(imported.count) items, organization key)")
                            for item in imported { await model.deleteForever(item) }
                        } else {
                            check(false, "organization export: no organization with import/export access")
                        }

                        let csv = try VaultImport.preview(try s1.export(.csv).data)
                        let csvKinds: Set<VaultItem.Kind> = [.login, .note]
                        let expected = mine.filter { csvKinds.contains($0.kind) }.count
                        check(csv.items.count == expected, "CSV export holds every login and note (\(csv.items.count))")
                    } catch {
                        check(false, "export → import round trip: \(error)")
                    }
                }
                model.lock(id2)
                check(model.isUnlocked && model.sessions.count == 1 && !model.items.contains { $0.accountId == id2 },
                      "lock one account, keep the other open")
                await model.unlock(password: password2, accountId: id2)
                check(model.sessions.count == 2 && model.items.contains { $0.accountId == id2 }, "unlock that account again")

                // PIN unlock: set, wrong once (tries left), right; five wrong erase it; a PIN can outlive a restart.
                let pinSet = await model.setPIN("2468", persistent: false, for: id2)
                model.lock(id2)
                await model.unlockWithPIN("1111", accountId: id2)
                let wrongSays = model.errorMessage ?? ""
                await model.unlockWithPIN("2468", accountId: id2)
                check(pinSet && wrongSays.contains("4") && model.isUnlocked(id2) && model.items.contains { $0.accountId == id2 },
                      "PIN unlock: a wrong PIN counts down, the right one opens the account")
                model.lock(id2)
                for _ in 0..<AccountStore.pinAttempts { await model.unlockWithPIN("0000", accountId: id2) }
                check(!model.isUnlocked(id2) && !model.isPINEnabled(id2), "five wrong PINs turn PIN unlock off")
                await model.unlock(password: password2, accountId: id2)
                _ = await model.setPIN("8642", persistent: true, for: id2)
                let onDisk = model.isPINPersistent(id2)
                model.setPINPersistent(false, for: id2)
                check(onDisk && model.isPINEnabled(id2) && !model.isPINPersistent(id2), "a PIN moves between this run and disk")
                model.disablePIN(for: id2)
                model.errorMessage = nil

                // Timeouts per account: only the account whose own time ran out locks.
                let globalMinutes = UserDefaults.standard.object(forKey: Pref.autoLockMinutes)
                UserDefaults.standard.set(0, forKey: Pref.autoLockMinutes)
                model.setOwnAutoLockMinutes(1, id2)
                model.applyTimeouts(idle: 30)
                let stillOpen = model.isUnlocked(id2)
                model.applyTimeouts(idle: 120)
                check(stillOpen && !model.isUnlocked(id2) && model.sessions.count == 1,
                      "an account's own timeout locks it alone, after its own time")
                model.setOwnAutoLockMinutes(nil, id2)
                UserDefaults.standard.set(globalMinutes, forKey: Pref.autoLockMinutes)
                await model.unlock(password: password2, accountId: id2)
            }

            // Custom environment: no server URL, explicit per-service URLs.
            model.beginAddAccount()
            model.serverKind = .selfHosted
            model.serverURL = "http://example.com"
            model.email = email
            await model.login(password: password)
            check(model.errorMessage?.contains("https://") == true, "public http:// server rejected")
            model.serverURL = ""
            model.customAPI = server + "/api"
            model.customIdentity = server + "/identity"
            model.customNotifications = server + "/notifications"
            model.errorMessage = nil
            await model.login(password: password)
            let customAccount = model.accounts.first { $0.customURLs != nil }
            check(customAccount != nil && model.session(for: customAccount!.id)?.items.isEmpty == false
                  && model.session(for: customAccount!.id)?.environment.map { if case .custom = $0 { true } else { false } } == true,
                  "log in through custom API / Identity URLs, saved with the account")
            if let customAccount { model.logOut(customAccount.id) }

            // Single sign-on (dev stack: dex + SSO-enabled Vaultwarden next door on :18881).
            let ssoServer = server.replacingOccurrences(of: ":18880", with: ":18881")
            if ssoServer != server,
               (try? await URLSession.shared.data(from: URL(string: ssoServer + "/identity/sso/prevalidate?domainHint=x")!))
                .map({ ($0.1 as? HTTPURLResponse)?.statusCode == 200 }) == true {
                model.beginAddAccount()
                model.serverKind = .selfHosted
                model.serverURL = ssoServer
                model.ssoAuthenticator = { url in try await HeadlessIdP.signIn(url, login: email, password: password) }
                await model.loginWithSSO(identifier: "triwarden")
                check(model.phase.id == AppModel.Phase.ssoPassword.id && model.email == email,
                      "SSO: identity provider sign-in, then asks for the master password \(model.errorMessage ?? "")")
                await model.completeSSO(password: "wrong")
                check(model.phase.id == AppModel.Phase.ssoPassword.id && model.errorMessage != nil, "SSO: wrong master password refused")
                await model.completeSSO(password: password)
                let ssoAccount = model.accounts.first { $0.serverURL == ssoServer }
                check(ssoAccount != nil && model.session(for: ssoAccount!.id)?.items.isEmpty == false && AccountStore.refreshToken(ssoAccount!.id) != nil,
                      "SSO: vault unlocked, account and session saved")
                if let ssoAccount { model.logOut(ssoAccount.id) }

                // Two-step after single sign-on (momonga has TOTP): the code goes with the SSO exchange, and a
                // mistyped one can be retried without signing in at the identity provider again.
                let twoStepEmail = "momonga@chiikawarden.test"
                let totp = TOTP(ProcessInfo.processInfo.environment["ECHO_DEV_TOTP_SECRET"] ?? "JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP")!
                model.ssoAuthenticator = { url in try await HeadlessIdP.signIn(url, login: twoStepEmail, password: password) }
                model.beginAddAccount()
                model.serverKind = .selfHosted
                model.serverURL = ssoServer
                await model.loginWithSSO(identifier: "triwarden")
                check(model.phase.id == AppModel.Phase.twoFactor(providers: []).id, "SSO two-step: asks for the authenticator code \(model.errorMessage ?? "")")
                await model.login(password: "", code: "000000")
                check(model.phase.id == AppModel.Phase.twoFactor(providers: []).id && model.errorMessage != nil,
                      "SSO two-step: a wrong code is refused and can be retried")
                await model.login(password: "", code: totp.code())
                check(model.phase.id == AppModel.Phase.ssoPassword.id && model.email == twoStepEmail,
                      "SSO two-step: the code completes the same sign-on \(model.errorMessage ?? "")")
                await model.completeSSO(password: password)
                let twoStepSession = model.sessions.first { $0.account.email == twoStepEmail }
                check(model.phase.id == AppModel.Phase.vault.id && twoStepSession != nil, "SSO two-step: vault unlocked")
                if let twoStepSession { model.logOut(twoStepSession.account.id) }

                // Leaving the code step another way (here Add Account) drops that sign-on: a password login's code
                // then goes with the password, not to the abandoned SSO exchange.
                model.beginAddAccount()
                model.serverKind = .selfHosted
                model.serverURL = ssoServer
                await model.loginWithSSO(identifier: "triwarden")
                model.beginAddAccount()
                model.serverKind = .selfHosted
                model.serverURL = ssoServer
                model.email = twoStepEmail
                await model.login(password: password)
                await model.login(password: password, code: totp.code(at: .now.addingTimeInterval(30))) // the next step: this one's code was used
                let passwordSession = model.sessions.first { $0.account.email == twoStepEmail }
                check(model.phase.id == AppModel.Phase.vault.id && passwordSession != nil,
                      "SSO two-step: leaving the code step drops the sign-on; a later password login completes \(model.errorMessage ?? "")")
                if let passwordSession { model.logOut(passwordSession.account.id) }
                model.ssoAuthenticator = WebAuthentication.run
            } else {
                print("SKIP SSO (no SSO server at \(ssoServer))")
            }

            model.lock()
            check(model.phase.id == AppModel.Phase.locked.id && model.items.isEmpty, "lock clears vault, shows unlock")
            check(!FileManager.default.fileExists(atPath: AttachmentFiles.root.path) && model.previewURL == nil,
                  "lock wipes decrypted attachment copies")

            let fresh = AppModel() // simulates relaunch
            check(fresh.phase.id == AppModel.Phase.locked.id && fresh.accounts.count == (second == nil ? 1 : 2),
                  "relaunch starts locked with \(fresh.accounts.count) saved account(s)")
            // Regression: the previously focused account is locked, but the user unlocks another target.
            check(fresh.unlockTargetID == (fresh.focusedAccountID ?? fresh.accounts.first?.id), "relaunch unlock chooser follows the saved account focus")
            fresh.accountFocus = secondID
            fresh.unlockTargetID = firstID
            await fresh.unlock(password: "definitely-wrong")
            check(!fresh.isUnlocked && fresh.errorMessage != nil, "wrong password rejected offline")
            await fresh.unlock(password: password)
            check(fresh.accountFocus == firstID && fresh.accountDoor == nil && fresh.unlockTargetID == firstID,
                  "explicit unlock replaces stale locked account focus")
            fresh.updateAccountDoor()
            check(fresh.phase.id == AppModel.Phase.vault.id && fresh.accountDoor == nil,
                  "unlock stays in vault after account door recomputes")
            check(fresh.isUnlocked && fresh.items.count == count, "offline unlock restores \(fresh.items.count) items from cache")
            try? await Task.sleep(for: .seconds(3))
            check(fresh.lastSynced != nil, "session resumed with refresh token and re-synced")

            // Another device changes the vault → live notification → automatic re-sync.
            let before = fresh.lastSynced ?? .distantPast
            if let url = URL(string: server) {
                let other = VaultClient(environment: .selfHosted(url), deviceIdentifier: UUID().uuidString.lowercased())
                if let key = try? await other.login(email: email, password: password),
                   let folder = try? await other.createFolder(encryptedName: EncString.encrypt(Data("selftest".utf8), with: key).description) {
                    try? await Task.sleep(for: .seconds(4))
                    check((fresh.lastSynced ?? .distantPast) > before, "live sync picked up a change from another device")
                    try? await other.deleteFolder(id: folder)
                } else {
                    check(false, "second device could not change the vault")
                }
            }

            if let secondID {
                // Logged out by its own timeout (action: log out), while the other account has none. Timeouts act on
                // open accounts, so it's unlocked first.
                if let second { await fresh.unlock(password: second.1, accountId: secondID) }
                let globalMinutes = UserDefaults.standard.object(forKey: Pref.autoLockMinutes)
                UserDefaults.standard.set(0, forKey: Pref.autoLockMinutes)
                fresh.setOwnAutoLockMinutes(5, secondID)
                fresh.setOwnTimeoutAction(.logOut, secondID)
                fresh.applyTimeouts(idle: 6 * 60)
                UserDefaults.standard.set(globalMinutes, forKey: Pref.autoLockMinutes)
                fresh.setOwnAutoLockMinutes(nil, secondID)
                fresh.setOwnTimeoutAction(nil, secondID)
                check(fresh.accounts.count == 1 && AccountStore.load(secondID) == nil && fresh.isUnlocked,
                      "log out one account by its timeout, the other stays")
            }
            fresh.logOut(firstID)
            check(AccountStore.load(firstID) == nil && AccountStore.refreshToken(firstID) == nil && fresh.phase.id == AppModel.Phase.login.id,
                  "log out erases account and token")
            for rejection in AppModel.serverRejections { check(false, rejection) }
            print(failures == 0 ? "SELFTEST OK" : "SELFTEST FAILED (\(failures))")
            UserDefaults.standard.set(savedFocus, forKey: "accountFocus")
            UserDefaults.standard.set(savedVaultFilter, forKey: "vaultFilter")
            exit(failures == 0 ? 0 : 1)
        }
    }
}
#endif

/// Plays a browser through dex's password form, for the SSO self-test.
enum HeadlessIdP {
    /// The dev environment's Mailpit (port 18826 on the server's host): the newest link in an email to `to` that
    /// mentions `containing`.
    static func mailpitLink(server: String, to: String, containing: String) async -> String? {
        guard let host = URL(string: server)?.host(),
              let search = URL(string: "http://\(host):18826/api/v1/search?query=to:\(to)&limit=5") else { return nil }
        for _ in 0..<10 {
            if let (data, _) = try? await URLSession.shared.data(from: search),
               let list = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["messages"] as? [[String: Any]] {
                for message in list {
                    guard let id = message["ID"] as? String, let url = URL(string: "http://\(host):18826/api/v1/message/\(id)"),
                          let (body, _) = try? await URLSession.shared.data(from: url),
                          let text = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["Text"] as? String else { continue }
                    if let link = text.split(whereSeparator: \.isWhitespace).map(String.init)
                        .first(where: { $0.contains(containing) && $0.contains("token=") }) { return link }
                }
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        return nil
    }

    final class Browser: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        var callback: URL?
        lazy var session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            if request.url?.scheme == "bitwarden" { callback = request.url; return nil }
            return request
        }
    }

    static func signIn(_ url: URL, login: String, password: String) async throws -> URL {
        let browser = Browser()
        let (pageData, pageResponse) = try await browser.session.data(from: url)
        let page = String(decoding: pageData, as: UTF8.self)
        guard var formURL = pageResponse.url else { throw URLError(.badServerResponse) }
        if let range = page.range(of: #"action="([^"]*)""#, options: .regularExpression) {
            let action = String(page[range]).dropFirst(8).dropLast().replacingOccurrences(of: "&amp;", with: "&")
            formURL = URL(string: action, relativeTo: formURL)?.absoluteURL ?? formURL
        }
        var post = URLRequest(url: formURL)
        post.httpMethod = "POST"
        post.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let allowed = CharacterSet.alphanumerics.union(.init(charactersIn: "-._~"))
        post.httpBody = Data("login=\(login.addingPercentEncoding(withAllowedCharacters: allowed)!)&password=\(password.addingPercentEncoding(withAllowedCharacters: allowed)!)".utf8)
        _ = try? await browser.session.data(for: post)
        guard let callback = browser.callback else { throw URLError(.userAuthenticationRequired) }
        return callback
    }
}
