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
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: toggle)
            if XCTWaiter.wait(for: [selected], timeout: 2) != .completed {
                toggle.tap()
                let retry = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: toggle)
                XCTAssertEqual(XCTWaiter.wait(for: [retry], timeout: 5), .completed, "\(day) should be selected")
            }
        }
        for day in ["Mon", "Wed"] {
            XCTAssertEqual(app.switches["toggleDay_\(day)"].value as? String, "1")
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
        let mondayBadge = app.staticTexts["menuHighlight_Mon"]
        let recipesTab = app.tabBars.buttons["Recipes"]
        let showsToday = mondayBadge.wait(for: \.label, toEqual: "Today", timeout: 5)
        let tabsAreReady = recipesTab.wait(for: \.isHittable, toEqual: true, timeout: 8)

        // Capture even on a timeout so CI shows what actually rendered.
        captureScreenshot("weekly-menu-after", of: app)
        XCTAssertTrue(showsToday, "Monday should show Today on the seeded test date")
        XCTAssertTrue(tabsAreReady, "The Recipes tab should be tappable after generating the menu")
        for day in ["Tue", "Thu", "Fri", "Sat", "Sun"] {
            XCTAssertFalse(app.staticTexts["menuItem_\(day)"].exists)
        }
    }
}

extension WeeklyMenuUITests {
    func testReviewAndSaveWebsiteRecipe() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-tests-seeded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate() }

        app.tabBars.buttons["Recipes"].tap()
        app.buttons["addRecipeButton"].tap()
        app.buttons["importFromWebsiteButton"].tap()

        let field = app.textFields["websiteRecipeURLField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        captureScreenshot("website-import-entry", of: app)
        let address = "https://example.com/test-recipe?source=ui"
        field.tap()
        field.typeText(address)
        app.buttons["findWebsiteRecipeButton"].tap()

        let name = app.textFields["recipeNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 8))
        XCTAssertEqual(name.value as? String, "Website Tomato Soup")
        XCTAssertEqual(app.staticTexts["importedRecipeSource"].label, address)
        captureScreenshot("website-import-review", of: app)
        name.tap()
        name.typeText("!")
        app.buttons["saveRecipeButton"].tap()

        let saved = app.staticTexts["recipeName_Website Tomato Soup!"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        reveal(saved, in: app)
        saved.tap()
        let link = app.descendants(matching: .any)["viewOriginalRecipeLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        captureScreenshot("website-import-saved-source", of: app)

        let ingredient = app.textFields.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "ingredientNameField_")
        ).firstMatch
        reveal(ingredient, in: app)
        XCTAssertEqual(ingredient.value as? String, "tomatoes")

        let amount = app.textFields.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "ingredientAmountField_")
        ).firstMatch
        reveal(amount, in: app)
        XCTAssertEqual(amount.value as? String, "2")
        captureScreenshot("website-import-saved-ingredients", of: app)
    }
}

extension WeeklyMenuUITests {
    func testWebsiteImportCanStopAndReturnToManualEntry() {
        continueAfterFailure = false
        let app = openWebsiteImport()
        defer { app.terminate() }

        submitWebsite("https://example.com/slow-test-recipe", in: app)
        let stop = app.buttons["stopWebsiteImportButton"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["websiteImportProgress"].exists)
        captureScreenshot("website-import-loading", of: app)
        stop.tap()

        XCTAssertTrue(app.buttons["findWebsiteRecipeButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["websiteRecipeURLField"].isEnabled)
        XCTAssertFalse(app.staticTexts["websiteImportError"].exists)
        app.buttons["cancelWebsiteImportButton"].tap()
        XCTAssertTrue(app.textFields["recipeNameField"].waitForExistence(timeout: 5))
    }

    func testWebsiteImportExplainsMissingMetadataAndManualEntryStillSaves() {
        continueAfterFailure = false
        let app = openWebsiteImport()
        defer { app.terminate() }

        submitWebsite("https://example.com/missing-test-recipe", in: app)
        let error = app.staticTexts["websiteImportError"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(error.label, "No supported recipe metadata was found on that webpage.")
        XCTAssertTrue(app.buttons["findWebsiteRecipeButton"].isEnabled)
        captureScreenshot("website-import-no-metadata", of: app)
        app.buttons["cancelWebsiteImportButton"].tap()

        let name = app.textFields["recipeNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Manual Import Recovery")
        app.buttons["saveRecipeButton"].tap()
        XCTAssertTrue(app.staticTexts["recipeName_Manual Import Recovery"].waitForExistence(timeout: 5))
    }

    private func openWebsiteImport() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-tests-seeded", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.tabBars.buttons["Recipes"].tap()
        app.buttons["addRecipeButton"].tap()
        app.buttons["importFromWebsiteButton"].tap()
        return app
    }

    private func submitWebsite(_ address: String, in app: XCUIApplication) {
        let field = app.textFields["websiteRecipeURLField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(address)
        app.buttons["findWebsiteRecipeButton"].tap()
    }
}

extension WeeklyMenuUITests {
    func testSharedRecipeLinkCanBeReviewedAndCancelled() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-tests-seeded", "-ui-tests-shared-recipe", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }

        let handoff = app.buttons["reviewSharedRecipeLink"]
        XCTAssertTrue(handoff.waitForExistence(timeout: 10))
        handoff.tap()

        let field = app.textFields["websiteRecipeURLField"]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        let address = "https://example.com/test-recipe?source=share"
        captureScreenshot("shared-recipe-url", of: app)
        XCTAssertEqual(field.value as? String, address)
        app.buttons["findWebsiteRecipeButton"].tap()

        let name = app.textFields["recipeNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 8))
        captureScreenshot("shared-recipe-review", of: app)
        XCTAssertEqual(name.value as? String, "Website Tomato Soup")
        XCTAssertEqual(app.staticTexts["importedRecipeSource"].label, address)
        app.buttons["cancelAddRecipeButton"].tap()

        XCTAssertTrue(app.buttons["addRecipeButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(handoff.exists)
        XCTAssertFalse(app.staticTexts["recipeName_Website Tomato Soup"].exists)
    }
}

extension WeeklyMenuUITests {
    func testSafariRecipeCanBeReviewedAndSaved() {
        continueAfterFailure = false
        let app = launchSafariImport()
        defer { app.terminate() }

        let name = app.textFields["safariRecipeName"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Safari Tomato Soup")
        captureScreenshot("shared-recipe-safari-review", of: app)

        let save = app.buttons["saveSafariRecipe"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        let recipe = app.staticTexts["recipeName_Safari Tomato Soup"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 8))
        captureScreenshot("shared-recipe-safari-saved", of: app)
    }

    func testSafariRecipeCancelDoesNotSave() {
        continueAfterFailure = false
        let app = launchSafariImport()
        defer { app.terminate() }

        XCTAssertTrue(app.textFields["safariRecipeName"].waitForExistence(timeout: 10))
        app.buttons["cancelSafariRecipeImport"].tap()
        let recipes = app.tabBars.buttons["Recipes"]
        XCTAssertTrue(recipes.waitForExistence(timeout: 8))
        recipes.tap()
        XCTAssertTrue(app.buttons["addRecipeButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["recipeName_Safari Tomato Soup"].exists)
    }

    private func launchSafariImport() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-tests-seeded", "-ui-tests-safari-import", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        return app
    }
}
