//
//  MenuGenerator.swift
//  whattomake
//
//  Created by Amish Patel on 16/06/2026.
//

import Foundation

/// Sendable recipe snapshot for non-isolated menu selection.
struct RecipeSelectionInput: Sendable, Equatable {
    let id: UUID
    let name: String
    /// When this recipe was last randomly suggested, if ever.
    let lastSuggestedAt: Date?
    let dietaryKind: RecipeDietaryKind
}

/// One ordered day plus its diet constraint for menu selection.
struct DayMenuRequest: Sendable, Equatable {
    let day: String
    let diet: DayDietConstraint
}

/// Pure menu selection logic — diet-aware pools with suggestion-recency weighting, no duplicates.
struct MenuGenerator {
    /// Selects one recipe per day, preferring stricter diet pools first.
    ///
    /// Assignment order is vegan → vegetarian → any so restricted days are not
    /// starved by unconstrained picks. Within each day, eligible remaining recipes
    /// are weighted by suggestion recency (never / longer-ago suggested preferred) and one
    /// is taken. Results are returned in `requests` order.
    ///
    /// - Parameters:
    ///   - recipes: Available recipe snapshots to choose from.
    ///   - requests: Ordered day + diet pairs; count determines selection size.
    ///   - now: Reference time for recency weights (defaults to `Date()`).
    ///   - randomValue: Supplies values in `0..<1` for weighted picks; defaults to
    ///     `Double.random(in: 0..<1)`. Inject in tests for determinism.
    /// - Returns: Selected recipe snapshots in request order (may be fewer than
    ///   `requests.count` when a pool cannot fill a day).
    static func select(
        from recipes: [RecipeSelectionInput],
        requests: [DayMenuRequest],
        now: Date = Date(),
        randomValue: () -> Double = { Double.random(in: 0..<1) }
    ) -> [RecipeSelectionInput] {
        guard !requests.isEmpty, !recipes.isEmpty else { return [] }

        var remaining = recipes
        var pickedByDay: [String: RecipeSelectionInput] = [:]

        let pickingOrder = requests.sorted { lhs, rhs in
            if lhs.diet.assignmentPriority != rhs.diet.assignmentPriority {
                return lhs.diet.assignmentPriority > rhs.diet.assignmentPriority
            }
            return false
        }

        for request in pickingOrder {
            let pool = remaining.filter { $0.dietaryKind.satisfies(request.diet) }
            guard let chosen = pickWeighted(from: pool, now: now, randomValue: randomValue) else {
                continue
            }
            pickedByDay[request.day] = chosen
            remaining.removeAll { $0.id == chosen.id }
        }

        return requests.compactMap { pickedByDay[$0.day] }
    }

    /// Convenience for unconstrained days (all ``DayDietConstraint/any``).
    static func select(
        from recipes: [RecipeSelectionInput],
        forDays days: [String],
        now: Date = Date(),
        randomValue: () -> Double = { Double.random(in: 0..<1) }
    ) -> [RecipeSelectionInput] {
        select(
            from: recipes,
            requests: days.map { DayMenuRequest(day: $0, diet: .any) },
            now: now,
            randomValue: randomValue
        )
    }

    /// Picks a single recipe for one day, excluding IDs already used elsewhere.
    static func selectOne(
        from recipes: [RecipeSelectionInput],
        diet: DayDietConstraint,
        excluding excludedIDs: Set<UUID>,
        now: Date = Date(),
        randomValue: () -> Double = { Double.random(in: 0..<1) }
    ) -> RecipeSelectionInput? {
        let pool = recipes.filter { recipe in
            !excludedIDs.contains(recipe.id) && recipe.dietaryKind.satisfies(diet)
        }
        return pickWeighted(from: pool, now: now, randomValue: randomValue)
    }

    /// Weights increase linearly from 1 to 4 over 21 days. Missing or invalid
    /// history gets the maximum weight, and future dates are treated as recent.
    static func suggestionRecencyWeight(lastSuggestedAt: Date?, now: Date) -> Double {
        guard let lastSuggestedAt else { return 4 }
        let days = now.timeIntervalSince(lastSuggestedAt) / 86_400
        guard !days.isNaN else { return 4 }
        return 1 + min(max(days, 0), 21) / 7
    }

    /// Weighted pick from `pool`. `randomValue` must be in `0..<1` (values outside are clamped).
    static func pickWeighted(
        from pool: [RecipeSelectionInput],
        now: Date,
        randomValue: () -> Double
    ) -> RecipeSelectionInput? {
        guard !pool.isEmpty else { return nil }
        if pool.count == 1 { return pool[0] }

        let weights = pool.map { suggestionRecencyWeight(lastSuggestedAt: $0.lastSuggestedAt, now: now) }
        let total = weights.reduce(0, +)

        let clamped = min(max(randomValue(), 0), 0.999_999_999)
        var cursor = clamped * total
        for (index, weight) in weights.enumerated() {
            cursor -= weight
            if cursor < 0 {
                return pool[index]
            }
        }
        return pool.last
    }
}
