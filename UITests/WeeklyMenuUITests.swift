import XCTest

@MainActor
final class WeeklyMenuUITests: XCTestCase {
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 {
            if element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable, "Expected element to become tappable after scrolling")
    }

    func testGenerateWeeklyMenuFromSeededRecipes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-tests-seeded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }

        let generate = app.buttons["generateMenuButton"]
        XCTAssertTrue(generate.waitForExistence(timeout: 10))
        XCTAssertFalse(generate.isEnabled)
        for day in ["Mon", "Wed"] {
            let toggle = app.switches["toggleDay_\(day)"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            reveal(toggle, in: app)
            toggle.tap()
        }
        XCTAssertTrue(generate.isEnabled)
        reveal(generate, in: app)
        captureScreenshot("weekly-menu-before", of: app)
        generate.tap()

        let monday = app.staticTexts["menuItem_Mon"]
        let wednesday = app.staticTexts["menuItem_Wed"]
        XCTAssertTrue(monday.waitForExistence(timeout: 10))
        XCTAssertEqual(monday.label, "UI Recipe 1")
        XCTAssertTrue(wednesday.waitForExistence(timeout: 5))
        XCTAssertEqual(wednesday.label, "UI Recipe 2")
        captureScreenshot("weekly-menu-after", of: app)
        for day in ["Tue", "Thu", "Fri", "Sat", "Sun"] {
            XCTAssertFalse(app.staticTexts["menuItem_\(day)"].exists)
        }
    }
}
