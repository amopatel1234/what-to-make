//
//  RecipeSnapshotTests.swift
//  whattomake
//

@testable import ForkPlan
import Foundation
import SnapshotTesting
import SwiftData
import SwiftUI
import Testing

@MainActor
@Suite(.serialized)
struct RecipeSnapshotTests {
    @Test
    func emptyRecipesList() throws {
        let container = try makeTestContainer()
        let view = SnapshotTestConfiguration.applyBaselineEnvironment(
            to: SnapshotTestConfiguration.queryReady(
                RecipesView()
                    .modelContainer(container)
            )
        )
        SnapshotTestConfiguration.assertBaselineSnapshot(
            of: view,
            named: "recipes-empty"
        )
    }

    @Test
    func recipesListWithData() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        _ = try seedRecipes(in: context, count: 4)

        let view = SnapshotTestConfiguration.applyBaselineEnvironment(
            to: SnapshotTestConfiguration.queryReady(
                RecipesView()
                    .modelContainer(container)
            )
        )
        SnapshotTestConfiguration.assertBaselineSnapshot(
            of: view,
            named: "recipes-with-data"
        )
    }
}

extension RecipeSnapshotTests {
    @Test
    func websiteImportEntry() {
        let view = SnapshotTestConfiguration.applyBaselineEnvironment(
            to: WebsiteImportView { _, _ in }
        )
        SnapshotTestConfiguration.assertBaselineSnapshot(of: view, named: "website-import-entry")
    }

    @Test
    func websiteImportReview() {
        let coordinator = AddRecipeCoordinator()
        coordinator.applyWebsiteDraft(
            WebsiteRecipeDraft(
                name: "Tomato soup",
                description: "A quick tomato soup.",
                ingredientLines: ["2 cups tomatoes"],
                dietaryKind: .vegan,
                imageURL: nil
            ),
            sourceURL: URL(string: "https://example.com/recipe")!
        )
        let view = SnapshotTestConfiguration.applyBaselineEnvironment(
            to: NavigationStack {
                AddRecipeView(existingRecipe: nil, coordinator: coordinator) { .unavailable }
            }
        )
        SnapshotTestConfiguration.assertBaselineSnapshot(of: view, named: "website-import-review")
    }
}
