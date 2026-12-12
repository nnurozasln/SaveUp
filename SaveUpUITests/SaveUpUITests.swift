//
//  SaveUpUITests.swift
//  SaveUpUITests
//
//  End-to-end checks of the main screens. The app is launched with
//  -UITestFreshData so it starts from empty storage and never touches
//  real data.
//

import XCTest

final class SaveUpUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-UITestFreshData", "-UITestSkipOnboarding", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    @MainActor
    func testHomeShowsNetWorthAndTabs() {
        XCTAssertTrue(app.staticTexts["TOTAL NET WORTH"].waitForExistence(timeout: 10))
        for tab in ["Home", "Activity", "Plan", "Insights"] {
            XCTAssertTrue(app.tabBars.buttons[tab].exists, "Missing tab \(tab)")
        }
    }

    @MainActor
    func testEveryTabOpens() {
        let tabs = app.tabBars
        XCTAssertTrue(tabs.buttons["Activity"].waitForExistence(timeout: 10))
        tabs.buttons["Activity"].tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 15) || app.staticTexts.firstMatch.exists)
        tabs.buttons["Plan"].tap()
        XCTAssertTrue(app.buttons["Create new goal"].waitForExistence(timeout: 15))
        tabs.buttons["Insights"].tap()
        tabs.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["TOTAL NET WORTH"].waitForExistence(timeout: 15))
    }

    @MainActor
    func testSettingsOpensAndCloses() {
        let settings = app.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 15))
        done.tap()
        XCTAssertTrue(app.staticTexts["TOTAL NET WORTH"].waitForExistence(timeout: 15))
    }

    @MainActor
    func testAddExpenseAppearsInActivity() {
        let expense = app.buttons["Expense"]
        XCTAssertTrue(expense.waitForExistence(timeout: 10))
        expense.tap()

        let amount = app.textFields["0"]
        XCTAssertTrue(amount.waitForExistence(timeout: 15))
        amount.tap()
        amount.typeText("42.50")

        let name = app.textFields["Transaction name"]
        name.tap()
        name.typeText("UI test coffee")

        let save = app.buttons["Save"]
        XCTAssertTrue(save.isEnabled, "Save should be enabled after entering amount and name")
        save.tap()

        XCTAssertTrue(app.staticTexts["TOTAL NET WORTH"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts["UI test coffee"].waitForExistence(timeout: 15))
    }

    @MainActor
    func testRecurringIncomeHasReminderOption() {
        app.buttons["Income"].tap()
        let amount = app.textFields["0"]
        XCTAssertTrue(amount.waitForExistence(timeout: 15))
        // The reminder section appears once a repeat is chosen.
        XCTAssertFalse(app.switches["reminderToggle"].exists)
        let form = app.collectionViews.firstMatch
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Frequency'")).firstMatch.tap()
        let monthly = app.buttons["Monthly"].firstMatch
        XCTAssertTrue(monthly.waitForExistence(timeout: 10))
        monthly.tap()
        form.swipeUp()
        XCTAssertTrue(app.switches["reminderToggle"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}

/// The guided tour on the real screens: shown on a fresh install,
/// skippable, not shown again, and replayable from Settings.
final class OnboardingUITests: XCTestCase {

    @MainActor
    func launch(fresh: Bool, language: String = "en") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "tr" ? "tr_TR" : "en_US"]
        app.launchArguments.append(fresh ? "-UITestFreshData" : "-UITestKeepData")
        app.launch()
        return app
    }

    func snapshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testTourShowsOnFirstLaunchAndCanBeSkipped() {
        continueAfterFailure = false
        let app = launch(fresh: true)
        XCTAssertTrue(app.staticTexts["Welcome to SaveUp"].waitForExistence(timeout: 15))
        app.buttons["tourSkip"].tap()
        XCTAssertTrue(app.staticTexts["TOTAL NET WORTH"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["tourNext"].exists)

        // Not shown again on the next launch (same data).
        app.terminate()
        let again = launch(fresh: false)
        XCTAssertTrue(again.staticTexts["TOTAL NET WORTH"].waitForExistence(timeout: 15))
        sleep(2)
        XCTAssertFalse(again.buttons["tourNext"].exists)
    }

    @MainActor
    func testTourWalksThroughEveryScreen() {
        continueAfterFailure = false
        let app = launch(fresh: true)
        let next = app.buttons["tourNext"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))

        // title on the callout → screen the tour must be on
        let expected: [(String, String?)] = [
            ("Welcome to SaveUp", nil),
            ("Total net worth", "Home"), ("Add income", "Home"), ("Add expense", "Home"),
            ("Transfer and refund", "Home"), ("Choose a month", "Home"), ("Settings", "Home"),
            ("Activity", "Activity"), ("Period", "Activity"), ("Recurring payments", "Activity"),
            ("Transactions", "Activity"),
            ("Plan", "Plan"), ("Savings goal", "Plan"), ("Track a debt", "Plan"),
            ("Budget", "Plan"), ("Calculators", "Plan"),
            ("Insights", "Insights"),
            ("You're all set!", nil),
        ]
        for (n, step) in expected.enumerated() {
            let title = app.staticTexts.matching(identifier: "tourTitle").firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 10))
            XCTAssertEqual(title.label, step.0, "Step \(n + 1)")
            if let tab = step.1 {
                XCTAssertTrue(app.tabBars.buttons[tab].isSelected, "Step \(n + 1) should be on \(tab)")
            }
            sleep(1)
            snapshot(String(format: "tour-%02d", n + 1))
            if n < expected.count - 1 { next.tap() }
        }

        // Last step: allow reminders, then finish.
        app.buttons["tourAllowReminders"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // The system alert follows the simulator's language.
        let allow = springboard.buttons.matching(
            NSPredicate(format: "label IN %@", ["Allow", "İzin Ver"])
        ).firstMatch
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(app.buttons["Reminders are on"].waitForExistence(timeout: 10))
        next.tap()
        XCTAssertFalse(app.buttons["tourNext"].waitForExistence(timeout: 2))

        // Replay from Settings.
        app.buttons["Settings"].tap()
        let toggle = app.switches["notificationsToggle"]
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 15))
        for _ in 0..<4 where !toggle.exists { app.swipeUp() }
        XCTAssertEqual(toggle.value as? String, "1")
        let guide = app.buttons["showGuide"]
        for _ in 0..<6 where !guide.isHittable { app.swipeUp() }
        guide.tap()
        XCTAssertTrue(app.staticTexts["Welcome to SaveUp"].waitForExistence(timeout: 10))
        app.buttons["tourSkip"].tap()
        XCTAssertTrue(app.staticTexts["TOTAL NET WORTH"].waitForExistence(timeout: 10))
    }

    /// Screenshots of the tour in Turkish (for review only).
    @MainActor
    func testTourInTurkish() {
        let app = launch(fresh: true, language: "tr")
        let next = app.buttons["tourNext"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["SaveUp'a hoş geldin"].exists)
        for n in 0..<18 {
            sleep(1)
            snapshot(String(format: "tr-tour-%02d", n + 1))
            if n < 17 { next.tap() }
        }
    }
}

/// Weekly day choice and dark mode.
final class WeekdayAndAppearanceUITests: XCTestCase {

    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-UITestFreshData", "-UITestSkipOnboarding", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    func snapshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testWeeklyIncomeCanPickWeekday() {
        app.buttons["Income"].tap()
        XCTAssertTrue(app.textFields["0"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["weekdayPicker"].exists)

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Frequency'")).firstMatch.tap()
        let weekly = app.buttons["Weekly"].firstMatch
        XCTAssertTrue(weekly.waitForExistence(timeout: 10))
        weekly.tap()

        let day = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day'")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 10))
        day.tap()
        let friday = app.buttons["Every Friday"].firstMatch
        XCTAssertTrue(friday.waitForExistence(timeout: 10))
        friday.tap()

        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Every Friday'")).firstMatch.waitForExistence(timeout: 10))
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'First payment' AND label CONTAINS 'Friday'")).firstMatch.waitForExistence(timeout: 10))
        snapshot("weekly-friday")
    }

    @MainActor
    func testDarkModeCanBeChosenInSettings() {
        app.buttons["Settings"].tap()
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Appearance'")).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 15))
        picker.tap()
        let dark = app.buttons["Dark"].firstMatch
        XCTAssertTrue(dark.waitForExistence(timeout: 10))
        dark.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Dark'")).firstMatch.waitForExistence(timeout: 10))
        snapshot("dark-settings")
        app.buttons["Done"].tap()

        // Walk every screen in dark mode.
        XCTAssertTrue(app.staticTexts["TOTAL NET WORTH"].waitForExistence(timeout: 15))
        snapshot("dark-home")
        app.buttons["Expense"].tap()
        XCTAssertTrue(app.textFields["0"].waitForExistence(timeout: 15))
        snapshot("dark-expense-form")
        app.buttons["Cancel"].tap()
        for tab in ["Activity", "Plan", "Insights"] {
            app.tabBars.buttons[tab].tap()
            sleep(2)
            snapshot("dark-\(tab.lowercased())")
        }

        // The choice is kept after a restart.
        app.terminate()
        let again = XCUIApplication()
        again.launchArguments += ["-UITestKeepData", "-UITestSkipOnboarding", "-AppleLanguages", "(en)"]
        again.launch()
        again.buttons["Settings"].tap()
        XCTAssertTrue(again.buttons.matching(NSPredicate(format: "label CONTAINS 'Dark'")).firstMatch.waitForExistence(timeout: 15))
    }
}
