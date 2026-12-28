import Testing
import XCUIAutomation

@MainActor
struct SnapDeskUITests {

    @Test func aboutWindowShowsAppTitleAndCredit() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitest-about"]
        app.launch()

        let title = app.staticTexts["SnapDesk"]
        #expect(title.waitForExistence(timeout: 10))

        let credit = app.staticTexts["Created by Prem"]
        #expect(credit.exists)
        app.terminate()
    }

    @Test func settingsWindowShowsAllTabs() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitest-settings"]
        app.launch()

        #expect(app.tabs["General"].waitForExistence(timeout: 5) || app.radioButtons["General"].waitForExistence(timeout: 5))
        #expect(app.tabs["Export"].exists || app.radioButtons["Export"].exists)
        #expect(app.tabs["Hotkeys"].exists || app.radioButtons["Hotkeys"].exists)
        #expect(app.tabs["Permissions"].exists || app.radioButtons["Permissions"].exists)
        #expect(app.tabs["Security"].exists || app.radioButtons["Security"].exists)

        if app.tabs["Export"].exists {
            app.tabs["Export"].click()
        } else if app.radioButtons["Export"].exists {
            app.radioButtons["Export"].click()
        }
        #expect(app.buttons["Choose Folder…"].waitForExistence(timeout: 3))

        if app.tabs["Hotkeys"].exists {
            app.tabs["Hotkeys"].click()
        } else if app.radioButtons["Hotkeys"].exists {
            app.radioButtons["Hotkeys"].click()
        }
        #expect(app.buttons["Reset to Defaults"].waitForExistence(timeout: 3))
        app.terminate()
    }

    @Test func permissionsWindowExplainsScreenRecording() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitest-permissions"]
        app.launch()

        #expect(app.staticTexts["Screen Recording"].waitForExistence(timeout: 5))
        #expect(app.staticTexts["User-Selected Folder Access"].exists)
        #expect(app.staticTexts["Login Item (Optional)"].exists)
        app.terminate()
    }

    @Test func editorWindowShowsToolsAndBackgroundControls() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitest-editor"]
        app.launch()

        #expect(app.buttons["Undo"].waitForExistence(timeout: 5))
        #expect(app.buttons["Redo"].exists)
        #expect(app.buttons["OCR"].exists)
        #expect(app.buttons["QR"].exists)
        #expect(app.buttons["Pin"].exists)
        #expect(app.buttons["Copy"].exists)
        #expect(app.buttons["Save…"].exists)
        #expect(app.buttons["Clipboard History"].exists)
        #expect(app.buttons["editor-tool-arrow"].exists)
        #expect(app.buttons["editor-tool-stepNumber"].exists)
        #expect(app.buttons["editor-tool-blur"].exists)
        #expect(app.buttons["editor-tool-pixelate"].exists)
        #expect(app.buttons["editor-tool-crop"].exists)
        #expect(app.checkBoxes["Wallpaper & Frame"].exists || app.switches["Wallpaper & Frame"].exists)

        app.buttons["editor-tool-stepNumber"].click()
        #expect(app.staticTexts["Tool: Step Number"].waitForExistence(timeout: 3))

        app.buttons["editor-tool-blur"].click()
        #expect(app.staticTexts["Tool: Blur"].waitForExistence(timeout: 3))

        app.terminate()
    }

    @Test func clipboardHistoryWindowShowsOfflineLimitsAndControls() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitest-clipboard"]
        app.launch()

        #expect(app.staticTexts["Clipboard History"].waitForExistence(timeout: 5))
        #expect(app.buttons["Clear Recent"].exists)
        #expect(app.staticTexts["Offline · Sandboxed · Password managers ignored"].exists)

        app.terminate()
    }

    @Test func colorAndContrastWindowShowsWCAGBadges() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitest-pixeltools"]
        app.launch()

        #expect(app.staticTexts["Color Picker"].waitForExistence(timeout: 5))
        #expect(app.staticTexts["WCAG Contrast Checker"].exists)
        #expect(app.buttons["color-screen-pick"].exists)
        #expect(app.staticTexts["AA Normal"].exists)
        #expect(app.staticTexts["AAA Normal"].exists)

        app.terminate()
    }
}
