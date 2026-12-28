//
//  MenuGeneratorTests.swift
//  whattomake
//

@testable import ForkPlan
import Foundation
import Testing

@Suite
struct MenuGeneratorTests {
    private func makeInputs(
        count: Int,
        namePrefix: String = "Recipe",
        dietaryKind: RecipeDietaryKind = .standard,
        lastSuggestedAt: Date? = nil
    ) -> [RecipeSelectionInput] {
        (1...count).map {
            RecipeSelectionInput(
                id: UUID(),
                name: "\(namePrefix) \($0)",
                lastSuggestedAt: lastSuggestedAt,
                dietaryKind: dietaryKind
            )
        }
    }

    private func makeInput(
        name: String,
        dietaryKind: RecipeDietaryKind,
        lastSuggestedAt: Date? = nil
    ) -> RecipeSelectionInput {
        RecipeSelectionInput(
            id: UUID(),
            name: name,
            lastSuggestedAt: lastSuggestedAt,
            dietaryKind: dietaryKind
        )
    }

    @Test
    func selectReturnsAtMostDayCount() {
        let recipes = makeInputs(count: 10)
        let days = ["Mon", "Wed", "Fri"]
        let selected = MenuGenerator.select(from: recipes, forDays: days)
        #expect(selected.count == days.count)
    }

    @Test
    func selectReturnsCountMinOfRecipesAndDays() {
        let recipes = makeInputs(count: 3)
        let days = ["Mon", "Tue", "Wed", "Thu", "Fri"]
        let selected = MenuGenerator.select(from: recipes, forDays: days)
        #expect(selected.count == recipes.count)
    }

    @Test
    func selectReturnsMembersOfInputArray() {
        let recipes = makeInputs(count: 5)
        let days = ["Mon", "Wed"]
        let selected = MenuGenerator.select(from: recipes, forDays: days)
        let inputNames = Set(recipes.map(\.name))
        for recipe in selected {
            #expect(inputNames.contains(recipe.name))
        }
    }

    @Test
    func selectReturnsNoDuplicateRecipes() {
        let recipes = makeInputs(count: 10)
        let days = ["Mon", "Tue", "Wed", "Thu", "Fri"]
        let selected = MenuGenerator.select(from: recipes, forDays: days)
        let names = selected.map(\.name)
        #expect(Set(names).count == names.count)
    }

    @Test
    func selectWithEmptyDaysReturnsEmpty() {
        let recipes = [makeInput(name: "Recipe 1", dietaryKind: .standard)]
        let selected = MenuGenerator.select(from: recipes, forDays: [])
        #expect(selected.isEmpty)
    }

    @Test
    func selectWithEmptyRecipesReturnsEmpty() {
        let selected = MenuGenerator.select(from: [], forDays: ["Mon", "Wed"])
        #expect(selected.isEmpty)
    }

    @Test
    func selectWithMoreDaysThanRecipesReturnsAllRecipes() {
        let recipes = makeInputs(count: 3)
        let days = ["Mon", "Tue", "Wed", "Thu", "Fri"]
        let selected = MenuGenerator.select(from: recipes, forDays: days)
        #expect(selected.count == recipes.count)
    }

    @Test
    func selectAssignsVeganRecipeToVeganDay() {
        let vegan = makeInput(name: "Vegan Bowl", dietaryKind: .vegan)
        let standard = makeInput(name: "Steak", dietaryKind: .standard)
        let vegetarian = makeInput(name: "Pasta", dietaryKind: .vegetarian)
        let requests = [
            DayMenuRequest(day: "Mon", diet: .vegan),
            DayMenuRequest(day: "Tue", diet: .any)
        ]

        let selected = MenuGenerator.select(
            from: [standard, vegetarian, vegan],
            requests: requests
        )

        #expect(selected.count == 2)
        #expect(selected[0].name == "Vegan Bowl")
        #expect(selected[0].dietaryKind == .vegan)
        #expect(selected[1].name != "Vegan Bowl")
    }

    @Test
    func selectAllowsVeganOnVegetarianDay() {
        let vegan = makeInput(name: "Tofu", dietaryKind: .vegan)
        let standard = makeInput(name: "Chicken", dietaryKind: .standard)
        let requests = [
            DayMenuRequest(day: "Wed", diet: .vegetarian),
            DayMenuRequest(day: "Thu", diet: .any)
        ]

        let selected = MenuGenerator.select(from: [standard, vegan], requests: requests)
        #expect(selected.count == 2)
        #expect(selected[0].dietaryKind == .vegan)
        #expect(selected[1].dietaryKind == .standard)
    }

    @Test
    func selectSkipsRestrictedDayWhenPoolEmpty() {
        let recipes = makeInputs(count: 5, dietaryKind: .standard)
        let requests = [
            DayMenuRequest(day: "Mon", diet: .vegan),
            DayMenuRequest(day: "Tue", diet: .any)
        ]

        let selected = MenuGenerator.select(from: recipes, requests: requests)
        #expect(selected.count == 1)
        #expect(selected[0].dietaryKind == .standard)
    }

    @Test
    func selectPrefersFillingVeganDaysBeforeAnyDays() {
        let veganA = makeInput(name: "Vegan A", dietaryKind: .vegan)
        let veganB = makeInput(name: "Vegan B", dietaryKind: .vegan)
        let requests = [
            DayMenuRequest(day: "Mon", diet: .any),
            DayMenuRequest(day: "Tue", diet: .vegan),
            DayMenuRequest(day: "Wed", diet: .vegan)
        ]

        let selected = MenuGenerator.select(from: [veganA, veganB], requests: requests)
        #expect(selected.count == 2)
        let selectedNames = Set(selected.map(\.name))
        #expect(selectedNames == ["Vegan A", "Vegan B"])
        #expect(selected.allSatisfy { $0.dietaryKind == .vegan })
    }

    @Test
    func suggestionWeightsAreBoundedAndIncreaseContinuously() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        for (days, weight) in [(-1.0, 1.0), (0, 1), (3.5, 1.5), (7, 2), (14, 3), (21, 4), (3650, 4)] {
            let suggested = now.addingTimeInterval(-days * 86_400)
            #expect(MenuGenerator.suggestionRecencyWeight(lastSuggestedAt: suggested, now: now) == weight)
        }
        #expect(MenuGenerator.suggestionRecencyWeight(lastSuggestedAt: nil, now: now) == 4)
        let invalid = Date(timeIntervalSinceReferenceDate: .nan)
        #expect(MenuGenerator.suggestionRecencyWeight(lastSuggestedAt: invalid, now: now) == 4)
    }

    @Test
    func weightedSamplingMatchesExpectedProportions() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let recipes = [
            makeInput(name: "Today", dietaryKind: .vegan, lastSuggestedAt: now),
            makeInput(name: "Last week", dietaryKind: .vegan, lastSuggestedAt: now.addingTimeInterval(-7 * 86_400)),
            makeInput(name: "Never", dietaryKind: .vegan)
        ]
        var counts: [UUID: Int] = [:]
        let sampleCount = 7_000

        // Sample the entire unit interval at evenly spaced midpoints.
        for index in 0..<sampleCount {
            let picked = MenuGenerator.selectOne(from: recipes, diet: .vegan, excluding: [], now: now) {
                (Double(index) + 0.5) / Double(sampleCount)
            }
            if let picked {
                counts[picked.id, default: 0] += 1
            }
        }

        for (recipe, weight) in zip(recipes, [1.0, 2, 4]) {
            let proportion = Double(counts[recipe.id, default: 0]) / Double(sampleCount)
            #expect(abs(proportion - weight / 7) < 0.002)
        }
    }

    @Test
    func selectOneExcludesUsedIDs() {
        let a = makeInput(name: "A", dietaryKind: .standard)
        let b = makeInput(name: "B", dietaryKind: .standard)
        let picked = MenuGenerator.selectOne(
            from: [a, b],
            diet: .any,
            excluding: [a.id],
            randomValue: { 0 }
        )
        #expect(picked?.id == b.id)
    }
}
