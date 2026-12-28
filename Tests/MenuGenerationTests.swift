//
//  MenuGenerationTests.swift
//  whattomake
//

@testable import ForkPlan
import Foundation
import SwiftData
import Testing

@MainActor
@Suite
struct MenuGenerationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let selectedDaysKey = AppStorageKey.selectedDays.rawValue
    private let dayDietConstraintsKey = AppStorageKey.dayDietConstraints.rawValue

    private func resetPersistedSelection() {
        UserDefaults.standard.removeObject(forKey: selectedDaysKey)
        UserDefaults.standard.removeObject(forKey: dayDietConstraintsKey)
    }

    @Test
    func validationRejectsFewerThanSevenRecipes() {
        let message = MenuGeneration.validationMessage(
            recipeCount: 6,
            dietaryKinds: Array(repeating: .standard, count: 6),
            days: ["Mon"]
        )
        #expect(message == "You need at least 7 recipes to generate a menu. You currently have 6.")
    }

    @Test
    func validationRejectsEmptyDays() {
        let message = MenuGeneration.validationMessage(
            recipeCount: 7,
            dietaryKinds: Array(repeating: .standard, count: 7),
            days: []
        )
        #expect(message == "Please select at least one day.")
    }

    @Test
    func validationAllowsReadyLibraryAndDays() {
        #expect(
            MenuGeneration.validationMessage(
                recipeCount: 7,
                dietaryKinds: Array(repeating: .standard, count: 7),
                days: ["Wed"]
            ) == nil
        )
    }

    @Test
    func validationRejectsInsufficientVeganRecipes() {
        let kinds: [RecipeDietaryKind] = [
            .standard, .standard, .standard, .standard, .standard, .vegetarian, .vegetarian
        ]
        let message = MenuGeneration.validationMessage(
            recipeCount: 7,
            dietaryKinds: kinds,
            days: ["Mon", "Tue"],
            dietConstraints: ["Mon": .vegan]
        )
        #expect(message == "Need 1 more vegan recipe for the days you marked as vegan.")
    }

    @Test
    func validationRejectsInsufficientVegetarianRecipesAfterVeganDays() {
        let kinds: [RecipeDietaryKind] = [
            .standard, .standard, .standard, .standard, .standard, .vegan, .vegetarian
        ]
        let message = MenuGeneration.validationMessage(
            recipeCount: 7,
            dietaryKinds: kinds,
            days: ["Mon", "Tue", "Wed"],
            dietConstraints: ["Mon": .vegan, "Tue": .vegetarian, "Wed": .vegetarian]
        )
        #expect(message == "Need 1 more vegetarian recipe for the days you marked as veg.")
    }

    @Test
    func validationAllowsVeganToCoverVegetarianDay() {
        let kinds: [RecipeDietaryKind] = [
            .standard, .standard, .standard, .standard, .standard, .vegan, .vegan
        ]
        #expect(
            MenuGeneration.validationMessage(
                recipeCount: 7,
                dietaryKinds: kinds,
                days: ["Mon", "Tue"],
                dietConstraints: ["Mon": .vegan, "Tue": .vegetarian]
            ) == nil
        )
    }

    @Test
    func runPersistsMenuWithoutIncrementingCookStats() throws {
        defer { resetPersistedSelection() }
        resetPersistedSelection()

        let storeURL = try makePersistentTestStoreURL()
        defer { try? FileManager.default.removeItem(at: storeURL.deletingLastPathComponent()) }
        let container = try makePersistentTestContainer(storeURL: storeURL)
        let context = container.mainContext
        let recipes = try seedRecipes(in: context, count: 8, usageCount: 3)
        recipes[0].lastCookedAt = now
        try context.save()
        let days: Set<String> = ["Fri", "Mon", "Wed"]

        try MenuGeneration.run(recipes: recipes, days: days, modelContext: context, now: now, randomValue: { 0 })

        let menus = try context.fetch(FetchDescriptor<Menu>())
        #expect(menus.count == 1)
        #expect(menus.first?.days == ["Mon", "Wed", "Fri"])
        #expect(menus.first?.recipes.count == 3)

        let reader = ModelContext(container)
        let stored = try reader.fetch(FetchDescriptor<Recipe>())
        let picked = Set(recipes.prefix(3).map(\.id))
        #expect(Set(stored.filter { $0.lastSuggestedAt == now }.map(\.id)) == picked)
        #expect(stored.filter { !picked.contains($0.id) }.allSatisfy { $0.lastSuggestedAt == nil })
        #expect(stored.allSatisfy { $0.usageCount == 3 })
        #expect(stored.first { $0.id == recipes[0].id }?.lastCookedAt == now)
        #expect(menus.first?.generatedDate == now)

        let storedDays = UserDefaults.standard.string(forKey: selectedDaysKey)
        #expect(storedDays == "Mon,Wed,Fri")
    }

    @Test
    func markCookedUpdatesCountAndTimestamp() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let recipes = try seedRecipes(in: context, count: 1)
        let cookedAt = Date(timeIntervalSince1970: 1_800_000_000)

        try MenuGeneration.markCooked(recipes[0], at: cookedAt, in: context)

        #expect(recipes[0].usageCount == 1)
        #expect(recipes[0].lastCookedAt == cookedAt)
        #expect(recipes[0].lastSuggestedAt == nil)
    }

    @Test
    func assignRecipeUpdatesDayWithoutTouchingCookStats() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let recipes = try seedRecipes(in: context, count: 3)
        let menu = try seedMenu(in: context, days: ["Mon", "Wed"], recipes: [recipes[0], recipes[1]])

        let message = try MenuGeneration.assignRecipe(
            recipes[2],
            toDay: "Mon",
            on: menu,
            library: recipes,
            modelContext: context
        )

        #expect(message == nil)
        #expect(menu.recipeNames == [recipes[2].name, recipes[1].name])
        #expect(recipes[2].usageCount == 0)
        #expect(recipes[2].lastCookedAt == nil)
        #expect(recipes[2].lastSuggestedAt == nil)
    }

    @Test
    func immediateRerollsFavorUnsuggestedEligibleRecipes() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let recipes = try seedRecipes(in: context, count: 5)
        let previous = now.addingTimeInterval(-1)
        for recipe in recipes.prefix(4) {
            recipe.dietaryKind = .vegan
        }
        recipes[0].lastSuggestedAt = previous
        recipes[1].lastSuggestedAt = now
        let menu = try seedMenu(in: context, days: ["Mon", "Wed"], recipes: [recipes[0], recipes[1]])

        for expected in [recipes[2], recipes[3]] {
            let message = try MenuGeneration.rerollDay(
                "Mon", on: menu, recipes: recipes, diet: .vegan,
                modelContext: context, now: now, randomValue: { 0.25 }
            )
            #expect(message == nil)
            #expect(menu.recipeNames == [expected.name, recipes[1].name])
            #expect(expected.lastSuggestedAt == now)
        }

        let stored = try ModelContext(container).fetch(FetchDescriptor<Recipe>())
        #expect(stored.first { $0.id == recipes[0].id }?.lastSuggestedAt == previous)
        #expect(stored.filter { $0.lastSuggestedAt == now }.count == 3)
        #expect(stored.first { $0.id == recipes[4].id }?.lastSuggestedAt == nil)
    }

    @Test
    func runPersistsDietConstraintsAndHonorsThem() throws {
        defer { resetPersistedSelection() }
        resetPersistedSelection()

        let container = try makeTestContainer()
        let context = container.mainContext
        let recipes = try seedRecipes(in: context, count: 7, usageCount: 0)
        recipes[0].dietaryKind = .vegan
        recipes[1].dietaryKind = .vegetarian
        try context.save()

        try MenuGeneration.run(
            recipes: recipes,
            days: ["Mon", "Wed"],
            dietConstraints: ["Mon": .vegan, "Wed": .vegetarian],
            modelContext: context
        )

        let menu = try context.fetch(FetchDescriptor<Menu>()).first
        #expect(menu?.days == ["Mon", "Wed"])
        // Use ordered ``Menu/recipeNames`` — SwiftData relationship order is not guaranteed.
        let recipesByName = Dictionary(uniqueKeysWithValues: recipes.map { ($0.name, $0) })
        let mondayRecipe = menu.flatMap { recipesByName[$0.recipeNames[0]] }
        let wednesdayRecipe = menu.flatMap { recipesByName[$0.recipeNames[1]] }
        #expect(mondayRecipe?.dietaryKind == .vegan)
        #expect(wednesdayRecipe?.dietaryKind.satisfies(.vegetarian) == true)
        #expect(UserDefaults.standard.string(forKey: dayDietConstraintsKey) == "Mon=vegan,Wed=vegetarian")
    }

    @Test
    func regenerationFavorsAlternativesWhileKeepingPreviousPicksEligible() throws {
        defer { resetPersistedSelection() }
        let container = try makeTestContainer()
        let context = container.mainContext
        let recipes = try seedRecipes(in: context, count: 7)
        let regeneratedAt = now.addingTimeInterval(1)

        try MenuGeneration.run(
            recipes: recipes, days: ["Mon"], modelContext: context, now: now, randomValue: { 0 }
        )
        // The first bucket drops from 1/7 to approximately 1/25 after generation.
        try MenuGeneration.run(
            recipes: recipes, days: ["Mon"], modelContext: context, now: regeneratedAt, randomValue: { 0.1 }
        )
        let menus = try context.fetch(FetchDescriptor<Menu>())
        #expect(menus.map(\.recipeNames) == [[recipes[1].name]])
        #expect(recipes[0].lastSuggestedAt == now)
        #expect(recipes[1].lastSuggestedAt == regeneratedAt)

        try MenuGeneration.run(
            recipes: recipes, days: ["Mon"], modelContext: context, now: regeneratedAt, randomValue: { 0 }
        )
        #expect(try context.fetch(FetchDescriptor<Menu>()).map(\.recipeNames) == [[recipes[0].name]])
        #expect(recipes[0].lastSuggestedAt == regeneratedAt)
    }

    @Test(arguments: [false, true])
    func failedSuggestionSaveRollsBackMenuAndHistory(reroll: Bool) throws {
        let storeURL = try makePersistentTestStoreURL()
        defer { try? FileManager.default.removeItem(at: storeURL.deletingLastPathComponent()) }
        let previous = now.addingTimeInterval(-86_400)
        do {
            let container = try makePersistentTestContainer(storeURL: storeURL)
            let context = container.mainContext
            let recipes = try seedRecipes(in: context, count: 7)
            recipes[0].lastSuggestedAt = previous
            _ = try seedMenu(in: context, days: ["Mon"], recipes: [recipes[0]])
        }

        let configuration = ModelConfiguration(url: storeURL, allowsSave: false)
        let container = try ModelContainer(
            for: Recipe.self, Menu.self, RecipeIngredient.self, configurations: configuration
        )
        let context = container.mainContext
        let recipes = try context.fetch(FetchDescriptor<Recipe>(sortBy: [SortDescriptor(\.name)]))
        let menu = try #require(context.fetch(FetchDescriptor<Menu>()).first)
        let menuID = menu.id

        #expect(throws: (any Error).self) {
            if reroll {
                try MenuGeneration.rerollDay(
                    "Mon", on: menu, recipes: recipes, diet: .any,
                    modelContext: context, now: now, randomValue: { 0 }
                )
            } else {
                try MenuGeneration.run(
                    recipes: recipes, days: ["Tue"], modelContext: context, now: now, randomValue: { 0 }
                )
            }
        }

        #expect(!context.hasChanges)
        let menus = try context.fetch(FetchDescriptor<Menu>())
        #expect(menus.map(\.id) == [menuID])
        #expect(menus.first?.days == ["Mon"])
        #expect(menus.first?.recipeNames == [recipes[0].name])
        #expect(recipes[0].lastSuggestedAt == previous)
        #expect(recipes.dropFirst().allSatisfy { $0.lastSuggestedAt == nil })
    }
}

extension MenuGenerationTests {
    @Test
    func migratesExistingMenuAndRecipesWithNoSuggestionHistory() throws {
        let storeURL = try makePersistentTestStoreURL()
        defer { try? FileManager.default.removeItem(at: storeURL.deletingLastPathComponent()) }
        let recipeID = UUID()
        let configuration = ModelConfiguration(url: storeURL)

        do {
            let container = try ModelContainer(
                for: BeforeSuggestionHistory.Recipe.self,
                BeforeSuggestionHistory.RecipeIngredient.self,
                BeforeSuggestionHistory.Menu.self,
                configurations: configuration
            )
            let recipe = BeforeSuggestionHistory.Recipe(id: recipeID, lastCookedAt: now)
            let ingredient = BeforeSuggestionHistory.RecipeIngredient(recipe: recipe)
            let menu = BeforeSuggestionHistory.Menu(recipe: recipe, generatedDate: now)
            let context = container.mainContext
            context.insert(recipe)
            context.insert(ingredient)
            context.insert(menu)
            try context.save()
        }

        let container = try makePersistentTestContainer(storeURL: storeURL)
        let context = container.mainContext
        let recipe = try #require(context.fetch(FetchDescriptor<Recipe>()).first)
        let menu = try #require(context.fetch(FetchDescriptor<Menu>()).first)
        #expect(recipe.id == recipeID)
        #expect(recipe.name == "Soup")
        #expect(recipe.notes == "Batch cook")
        #expect(recipe.sourceURLString == "https://example.com/soup")
        #expect(recipe.dietaryKind == .vegan)
        #expect(recipe.usageCount == 3)
        #expect(recipe.lastCookedAt == now)
        #expect(recipe.lastSuggestedAt == nil)
        #expect(recipe.ingredients.map(\.name) == ["Lentils"])
        #expect(menu.days == ["Mon"])
        #expect(menu.recipeNames == ["Soup"])
        #expect(menu.recipes.map(\.id) == [recipeID])
    }
}

/// Store schema from before suggestion history. The nested models retain the
/// original SwiftData entity and property names so the current schema can migrate it.
private enum BeforeSuggestionHistory {
    @Model
    final class Recipe {
        @Attribute(.unique) var id: UUID
        var name: String
        var notes: String?
        var sourceURLString: String? = nil
        var usageCount: Int
        var lastCookedAt: Date? = nil
        var thumbnailBase64: String?
        var imageFilename: String?
        var dietaryKindRaw: String = RecipeDietaryKind.standard.rawValue
        @Relationship(deleteRule: .cascade, inverse: \RecipeIngredient.recipe)
        var ingredients: [RecipeIngredient] = []

        init(id: UUID, lastCookedAt: Date) {
            self.id = id
            self.name = "Soup"
            self.notes = "Batch cook"
            self.sourceURLString = "https://example.com/soup"
            self.usageCount = 3
            self.lastCookedAt = lastCookedAt
            self.dietaryKindRaw = RecipeDietaryKind.vegan.rawValue
        }
    }

    @Model
    final class RecipeIngredient {
        var name: String
        var amount: Decimal?
        var unit: String?
        var sortOrder: Int
        var recipe: Recipe?

        init(recipe: Recipe) {
            self.name = "Lentils"
            self.sortOrder = 0
            self.recipe = recipe
        }
    }

    @Model
    final class Menu {
        @Attribute(.unique) var id: UUID
        var generatedDate: Date
        var days: [String]
        var recipeNames: [String] = []
        @Relationship(deleteRule: .nullify)
        var recipes: [Recipe]

        init(recipe: Recipe, generatedDate: Date) {
            self.id = UUID()
            self.generatedDate = generatedDate
            self.days = ["Mon"]
            self.recipeNames = [recipe.name]
            self.recipes = [recipe]
        }
    }
}
