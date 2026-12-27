//
//  RecipeIngredientPersistenceTests.swift
//  whattomake
//

@testable import ForkPlan
import Foundation
import SwiftData
import Testing

@MainActor
@Suite
struct RecipeIngredientPersistenceTests {
    @Test
    func savesIngredientsInOrderAndDietaryKind() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        let recipe = Recipe(name: "Roast Chicken", dietaryKind: .standard)
        let first = RecipeIngredient(name: "chicken", amount: 1, unit: "kg", sortOrder: 0)
        let second = RecipeIngredient(name: "olive oil", amount: 2, unit: "tbsp", sortOrder: 1)
        first.recipe = recipe
        second.recipe = recipe
        recipe.ingredients = [first, second]
        context.insert(recipe)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<Recipe>()).first
        #expect(fetched?.dietaryKind == .standard)
        let sortedIngredients = fetched?.ingredients.sorted { $0.sortOrder < $1.sortOrder } ?? []
        #expect(sortedIngredients.count == 2)
        #expect(sortedIngredients[0].name == "chicken")
        #expect(sortedIngredients[0].amount == 1)
        #expect(sortedIngredients[0].unit == "kg")
        #expect(sortedIngredients[1].name == "olive oil")
    }

    /// Guards lightweight migration of stores created before `dietaryKindRaw` existed:
    /// a mandatory attribute without a schema default fails to migrate in place.
    @Test
    func dietaryKindRawHasSchemaDefaultForMigration() {
        let schema = Schema([Recipe.self, Menu.self, RecipeIngredient.self])
        let recipeEntity = schema.entities.first { $0.name == "Recipe" }
        let dietaryKindAttribute = recipeEntity?.attributes.first { $0.name == "dietaryKindRaw" }
        #expect(dietaryKindAttribute != nil)
        #expect(dietaryKindAttribute?.defaultValue != nil)
    }

    /// Optional `lastCookedAt` migrates without a schema default — `nil` is already valid.
    /// Guard that the attribute exists so it is not dropped from the model accidentally.
    @Test
    func lastCookedAtAttributeExistsOnRecipeSchema() {
        let schema = Schema([Recipe.self, Menu.self, RecipeIngredient.self])
        let recipeEntity = schema.entities.first { $0.name == "Recipe" }
        let lastCookedAttribute = recipeEntity?.attributes.first { $0.name == "lastCookedAt" }
        #expect(lastCookedAttribute != nil)
        #expect(lastCookedAttribute?.isOptional == true)
    }

    @Test
    func deletingRecipeCascadesToIngredients() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        let recipe = Recipe(name: "Pasta")
        let ingredient = RecipeIngredient(name: "pasta", amount: 400, unit: "g", sortOrder: 0)
        ingredient.recipe = recipe
        recipe.ingredients = [ingredient]
        context.insert(recipe)
        try context.save()

        context.delete(recipe)
        try context.save()

        #expect(try context.fetch(FetchDescriptor<Recipe>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<RecipeIngredient>()).isEmpty)
    }

    @Test
    func ingredientsSurviveSimulatedRelaunch() throws {
        let storeURL = try makePersistentTestStoreURL()
        defer { try? FileManager.default.removeItem(at: storeURL.deletingLastPathComponent()) }

        do {
            let container = try makePersistentTestContainer(storeURL: storeURL)
            let context = container.mainContext
            let recipe = Recipe(name: "Stew", dietaryKind: .standard)
            let ingredient = RecipeIngredient(name: "beef", amount: 500, unit: "g", sortOrder: 0)
            ingredient.recipe = recipe
            recipe.ingredients = [ingredient]
            context.insert(recipe)
            try context.save()
        }

        let relaunchContainer = try makePersistentTestContainer(storeURL: storeURL)
        let relaunchContext = relaunchContainer.mainContext
        let recipe = try relaunchContext.fetch(FetchDescriptor<Recipe>()).first
        #expect(recipe?.dietaryKind == .standard)
        let ingredient = recipe?.ingredients.sorted { $0.sortOrder < $1.sortOrder }.first
        #expect(ingredient?.name == "beef")
        #expect(ingredient?.amount == 500)
        #expect(ingredient?.unit == "g")
    }
}

extension RecipeIngredientPersistenceTests {
    @Test
    func websiteDraftRequiresSaveAndRetainsSourceAcrossRelaunchAndEdit() throws {
        let storeURL = try makePersistentTestStoreURL()
        defer { try? FileManager.default.removeItem(at: storeURL.deletingLastPathComponent()) }
        let source = try #require(URL(string: "https://example.com/recipe?ref=a%2Fb#card"))
        let draft = WebsiteRecipeDraft(
            name: "Tomato soup",
            description: "Weeknight soup",
            ingredientLines: ["250g/9oz tomatoes", "1 tbsp olive oil", "salt, to taste"],
            dietaryKind: .vegan,
            imageURL: nil
        )

        do {
            let container = try makePersistentTestContainer(storeURL: storeURL)
            let context = container.mainContext
            let editor = AddRecipeCoordinator()
            editor.applyWebsiteDraft(draft, sourceURL: source)
            #expect(try context.fetch(FetchDescriptor<Recipe>()).isEmpty)
            #expect(editor.dietaryKind == .vegan)
            editor.name = "My tomato soup"
            #expect(editor.save(existingRecipe: nil, in: context))

            let duplicate = AddRecipeCoordinator()
            duplicate.applyWebsiteDraft(draft, sourceURL: source)
            #expect(!duplicate.save(existingRecipe: nil, in: context))
            #expect(try context.fetchCount(FetchDescriptor<Recipe>()) == 1)
        }

        let container = try makePersistentTestContainer(storeURL: storeURL)
        let context = container.mainContext
        let recipe = try #require(context.fetch(FetchDescriptor<Recipe>()).first)
        #expect(recipe.name == "My tomato soup")
        #expect(recipe.notes == "Weeknight soup")
        #expect(recipe.sourceURLString == source.absoluteString)
        let ingredients = recipe.ingredients.sorted { $0.sortOrder < $1.sortOrder }
        #expect(ingredients.map(\.name) == ["tomatoes", "olive oil", "salt, to taste"])
        #expect(ingredients.map(\.amount) == [250, 1, nil])
        #expect(ingredients.map(\.unit) == ["g", "tbsp", nil])

        let editor = AddRecipeCoordinator()
        editor.loadExistingRecipe(from: recipe)
        #expect(editor.sourceURL == source)
        editor.notes = "Made it again"
        #expect(editor.save(existingRecipe: recipe, in: context))
        #expect(recipe.sourceURLString == source.absoluteString)
    }

    @Test
    func sourceColumnIsOptionalAndManualRecipesStaySourceFree() throws {
        let schema = Schema([Recipe.self, Menu.self, RecipeIngredient.self])
        let entity = schema.entities.first { $0.name == "Recipe" }
        let source = entity?.attributes.first { $0.name == "sourceURLString" }
        #expect(source?.isOptional == true)

        let container = try makeTestContainer()
        let context = container.mainContext
        let editor = AddRecipeCoordinator()
        editor.name = "Manual soup"
        #expect(editor.save(existingRecipe: nil, in: context))
        let recipe = try #require(context.fetch(FetchDescriptor<Recipe>()).first)
        let edit = AddRecipeCoordinator()
        edit.loadExistingRecipe(from: recipe)
        #expect(edit.sourceURL == nil)
        edit.name = "Edited soup"
        #expect(edit.save(existingRecipe: recipe, in: context))
        #expect(recipe.sourceURLString == nil)
    }
}
