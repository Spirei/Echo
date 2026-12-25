import XCTest
import AppKit

/// Small, deterministic checks of the actual app process using synthetic data.
@MainActor
final class CISmokeTests: XCTestCase {
    /// Keyboard synthesis goes through the user's input method. Paste synthetic text and restore all clipboard formats.
    private func enterText(_ text: String, in field: XCUIElement) {
        let pasteboard = NSPasteboard.general
        let previous: [NSPasteboardItem] = pasteboard.pasteboardItems?.map { source in
            let copy = NSPasteboardItem()
            for type in source.types {
                if let data = source.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        } ?? []
        defer {
            pasteboard.clearContents()
            if !previous.isEmpty { pasteboard.writeObjects(previous) }
        }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeKey("v", modifierFlags: .command)
    }

    // An application-wide snapshot can open the system Apple menu and wait for icons for
    // recent items. Use the vault window for keys. For menu items, click the resolved row
    // directly so XCTest doesn't search the entire menu bar again for "menuAction:".
    private func clickMenuItem(_ item: XCUIElement) {
        guard item.waitForExistence(timeout: 5), item.isEnabled else {
            XCTFail("Expected an enabled menu item")
            return
        }
        item.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    private func startNewItem(_ title: String, in app: XCUIApplication) {
        let add = app.windows.buttons["vault-new-item"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.click()
        let action = app.popovers.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        action.click()
    }

    /// `apiKeyTools`: the API-key pages and menu items, which start hidden for new users.
    private func launchDemo(apiKeyTools: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--drawn-lists", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-ApplePersistenceIgnoreState", "YES"] + (apiKeyTools ? ["--show-api-key-tools"] : [])
        app.launch()
        app.activate()
        // An app can be active before SwiftUI has registered its window in the Window menu.
        // Wait for the actual window. The menu entry also varies by system language and macOS version.
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15), "The demo vault window did not open")
        return app
    }

    func testDemoVaultOpensAndLocks() {
        let app = launchDemo()
        defer { app.terminate() }
        XCTAssertTrue(app.windows.staticTexts["GitHub"].firstMatch.waitForExistence(timeout: 15))
        app.windows.firstMatch.typeKey("l", modifierFlags: [.command, .shift])
        // Demo accounts are in memory only; locking returns to login rather than a saved-account unlock screen.
        XCTAssertTrue(app.windows.staticTexts["Welcome back"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.windows.staticTexts["GitHub"].firstMatch.exists)
    }

    func testDemoItemEditorOpensAndCancels() {
        let app = launchDemo()
        defer { app.terminate() }
        XCTAssertTrue(app.windows.staticTexts["GitHub"].firstMatch.waitForExistence(timeout: 15))
        let item = app.windows.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS %@", "GitHub")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.click()
        app.windows.firstMatch.typeKey("e", modifierFlags: .command)
        let editorName = app.windows.textFields.matching(NSPredicate(format: "value == %@", "GitHub")).firstMatch
        let cancel = app.windows.firstMatch.buttons["Cancel"].firstMatch
        XCTAssertTrue(editorName.waitForExistence(timeout: 5))
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertTrue(app.windows.firstMatch.buttons["Save"].firstMatch.exists)
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
        XCTAssertFalse(editorName.exists)
    }

    func testSecureNoteEditorSurvivesRemovingFocusedField() {
        continueAfterFailure = false
        let app = launchDemo()
        defer { app.terminate() }
        XCTAssertTrue(app.windows.staticTexts["GitHub"].firstMatch.waitForExistence(timeout: 15))
        startNewItem("New Secure Note", in: app)

        let name = app.windows.textFields["itemName"].firstMatch
        let notes = app.windows.textViews["itemNotes"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(notes.waitForExistence(timeout: 5))
        enterText("Incident notes", in: name)
        enterText("First line", in: notes)

        app.windows.buttons["Add Field"].firstMatch.click()
        let fieldName = app.windows.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "customFieldName-")).firstMatch
        let fieldValue = app.windows.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "customFieldValue-")).firstMatch
        let remove = app.windows.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "customFieldRemove-")).firstMatch
        XCTAssertTrue(fieldName.waitForExistence(timeout: 5))
        XCTAssertTrue(fieldValue.waitForExistence(timeout: 5))
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        enterText("Context", in: fieldName)
        enterText("Temporary", in: fieldValue)

        // Remove while AppKit's shared field editor still owns the row, then immediately lay out
        // the note fields again. A stale index binding used to trap during this transition.
        remove.click()
        XCTAssertTrue(fieldName.waitForNonExistence(timeout: 5))
        enterText("First line\nSecond line", in: notes)
        XCTAssertEqual(name.value as? String, "Incident notes")

        app.windows.firstMatch.buttons["Cancel"].firstMatch.click()
        app.windows.sheets.buttons["Discard Changes"].firstMatch.click()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
    }

    func testSecretsSettingsUsesReferences() {
        continueAfterFailure = false
        let app = launchDemo(apiKeyTools: true)
        defer { app.terminate() }
        XCTAssertTrue(app.windows.staticTexts["GitHub"].firstMatch.waitForExistence(timeout: 15))
        app.windows.firstMatch.typeKey(",", modifierFlags: .command)
        let settings = app.windows.matching(NSPredicate(format: "identifier == %@ OR title == %@", "echo.settings", "Settings")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        let secrets = settings.buttons["Secrets"].firstMatch
        XCTAssertTrue(secrets.waitForExistence(timeout: 5))
        secrets.click()
        XCTAssertTrue(app.windows.buttons["Open Secrets"].firstMatch.waitForExistence(timeout: 5))
        app.windows.buttons["Advanced Launch Settings…"].firstMatch.click()
        XCTAssertTrue(app.windows.textFields["secretsProfileName"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.windows.buttons["saveSecretsProfile"].exists)
        XCTAssertTrue(app.windows.descendants(matching: .any)["secretsVaultItem"].firstMatch.exists)
        XCTAssertEqual(app.windows.secureTextFields.count, 0, "The profile editor should select references, not accept a plaintext key")
    }

    func testAPIKeyCreationStartsInTheVault() {
        continueAfterFailure = false
        let app = launchDemo(apiKeyTools: true)
        defer { app.terminate() }
        XCTAssertTrue(app.windows.staticTexts["GitHub"].firstMatch.waitForExistence(timeout: 15))
        startNewItem("New API Key", in: app)
        // The shared header combines title and subtitle for accessibility. Identify the actual form fields.
        XCTAssertTrue(app.windows.textFields["apiKeyService"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.windows.secureTextFields["apiKeyValue"].firstMatch.exists)
        let variable = app.windows.textFields["apiKeyVariable"].firstMatch
        XCTAssertTrue(variable.waitForExistence(timeout: 5))
        XCTAssertEqual(variable.value as? String, "API_KEY")
        XCTAssertFalse(app.windows.textFields["secretsProfileName"].exists)
        app.windows.firstMatch.buttons["Cancel"].firstMatch.click()
        XCTAssertTrue(app.windows.textFields["apiKeyService"].firstMatch.waitForNonExistence(timeout: 5))
    }

    func testSavedAPIKeyStartsGuidedToolSetup() {
        continueAfterFailure = false
        let app = launchDemo(apiKeyTools: true)
        defer { app.terminate() }
        let key = app.windows.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Anthropic development")).firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 15))
        key.click()
        let provide = app.windows.buttons["Provide to Tool…"].firstMatch
        XCTAssertTrue(provide.waitForExistence(timeout: 5))
        provide.click()
        // Setup asks what to run first; the name and variable fields follow the choice.
        let toolType = app.windows.menuButtons["Tool type"].firstMatch
        XCTAssertTrue(toolType.waitForExistence(timeout: 5))
        toolType.click()
        clickMenuItem(app.menuItems["Claude Code"].firstMatch)
        let name = app.windows.textFields["toolLaunchName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertFalse(app.windows.textFields["secretsProfileName"].exists)
        let variable = app.windows.textFields["toolLaunchVariable"].firstMatch
        XCTAssertTrue(variable.exists)
        XCTAssertEqual(variable.value as? String, "ANTHROPIC_API_KEY")
        XCTAssertEqual(app.windows.secureTextFields.count, 0, "Tool setup uses the saved key reference")
        app.windows.buttons["Cancel"].firstMatch.click()
        // Choosing a tool counts as a change, so leaving asks first.
        let discard = app.windows.firstMatch.sheets.buttons["Discard"].firstMatch
        if discard.waitForExistence(timeout: 3) { discard.click() }
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
    }

    func testAPIKeyVariableSuggestionsPreserveCustomNames() {
        continueAfterFailure = false
        let app = launchDemo(apiKeyTools: true)
        defer { app.terminate() }
        XCTAssertTrue(app.windows.staticTexts["GitHub"].firstMatch.waitForExistence(timeout: 15))
        startNewItem("New API Key", in: app)
        let service = app.windows.textFields["apiKeyService"].firstMatch
        let variable = app.windows.textFields["apiKeyVariable"].firstMatch
        XCTAssertTrue(variable.waitForExistence(timeout: 5))
        enterText("Anthropic", in: service)
        XCTAssertEqual(service.value as? String, "Anthropic")
        XCTAssertEqual(variable.value as? String, "ANTHROPIC_API_KEY")
        enterText("PROJECT_API_TOKEN", in: variable)
        enterText("OpenAI", in: service)
        XCTAssertEqual(variable.value as? String, "PROJECT_API_TOKEN", "A service change must preserve the user's explicit name")
        enterText("NODE_OPTIONS", in: variable)
        let problem = app.windows.descendants(matching: .any)["apiKeyVariableError"].firstMatch
        XCTAssertTrue(problem.waitForExistence(timeout: 5))
        enterText("PROJECT_API_TOKEN", in: variable)
        XCTAssertTrue(problem.waitForNonExistence(timeout: 5))
        app.windows.firstMatch.buttons["Cancel"].firstMatch.click()
        app.windows.sheets.buttons["Discard Changes"].firstMatch.click()
        XCTAssertTrue(variable.waitForNonExistence(timeout: 5))
    }

}
