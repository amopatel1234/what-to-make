//
//  RecipeIngredientNormalization.swift
//  whattomake
//
//  Created by Cursor on 26/07/2026.
//

import Foundation

/// Normalized ingredient fields ready for the add-recipe form.
struct NormalizedIngredientFields: Equatable, Sendable {
    var name: String
    var amountText: String
    var unit: String
}

/// Cleans model output so amount is numeric-only, unit is separate, and name has no leading measure.
///
/// Handles common paste messes such as `300g/10½oz` in amount (prefer metric/left side)
/// and names that still start with `1kg/2lb 4oz …`.
func normalizeExtractedIngredient(
    name: String,
    amountText: String,
    unit: String
) -> NormalizedIngredientFields? {
    var cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleanedName.isEmpty else { return nil }

    let rawAmount = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
    var cleanedAmount = primaryQuantitySegment(rawAmount)
    var cleanedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)

    if cleanedAmount.contains(where: \.isLetter) {
        let split = splitLeadingAmountAndUnit(cleanedAmount)
        cleanedAmount = split.amount
        if cleanedUnit.isEmpty {
            cleanedUnit = split.unit
        }
    }

    cleanedUnit = canonicalizeIngredientUnit(cleanedUnit)
    cleanedName = stripLeadingMeasure(
        from: cleanedName,
        rawAmountText: rawAmount,
        normalizedAmount: cleanedAmount,
        unit: cleanedUnit
    )

    if !cleanedAmount.isEmpty, parseIngredientAmount(cleanedAmount) == nil {
        if cleanedUnit.isEmpty {
            cleanedUnit = canonicalizeIngredientUnit(cleanedAmount)
        }
        cleanedAmount = ""
    } else if let parsed = parseIngredientAmount(cleanedAmount) {
        cleanedAmount = formatIngredientAmount(parsed)
    }

    guard !cleanedName.isEmpty else { return nil }
    return NormalizedIngredientFields(
        name: cleanedName,
        amountText: cleanedAmount,
        unit: cleanedUnit
    )
}

/// When `/` separates two unit-bearing quantities, keep the left (usually metric).
func primaryQuantitySegment(_ text: String) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let slash = trimmed.firstIndex(of: "/") else { return trimmed }
    let left = String(trimmed[..<slash]).trimmingCharacters(in: .whitespacesAndNewlines)
    // Dual-unit forms include a unit on the left (`300g/…`, `1kg/…`).
    // Plain fractions (`1/2`) have no letters on the left — keep the full string.
    if left.contains(where: \.isLetter) {
        return left
    }
    return trimmed
}

/// Splits `300g`, `10½oz`, or `2 sprigs` into amount + unit.
func splitLeadingAmountAndUnit(_ text: String) -> (amount: String, unit: String) {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let unitStart = trimmed.firstIndex(where: \.isLetter) else {
        return (trimmed, "")
    }
    let amount = String(trimmed[..<unitStart]).trimmingCharacters(in: .whitespacesAndNewlines)
    let unit = String(trimmed[unitStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
    return (amount, unit)
}

/// Maps common spellings onto preset unit tokens when possible.
func canonicalizeIngredientUnit(_ unit: String) -> String {
    let trimmed = unit.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }

    let lowered = trimmed.lowercased()
    let aliases: [String: String] = [
        "g": "g", "gram": "g", "grams": "g",
        "kg": "kg", "kilo": "kg", "kilos": "kg", "kilogram": "kg", "kilograms": "kg",
        "ml": "ml", "milliliter": "ml", "milliliters": "ml", "millilitre": "ml", "millilitres": "ml",
        "l": "l", "liter": "l", "liters": "l", "litre": "l", "litres": "l",
        "oz": "oz", "ounce": "oz", "ounces": "oz",
        "lb": "lb", "lbs": "lb", "pound": "lb", "pounds": "lb",
        "cup": "cup", "cups": "cup",
        "tbsp": "tbsp", "tablespoon": "tbsp", "tablespoons": "tbsp", "tbs": "tbsp",
        "tsp": "tsp", "teaspoon": "tsp", "teaspoons": "tsp",
        "clove": "clove(s)", "cloves": "clove(s)", "clove(s)": "clove(s)",
        "pinch": "pinch", "pinches": "pinch"
    ]
    if let mapped = aliases[lowered] {
        return mapped
    }
    return trimmed
}

/// Removes a duplicated leading measure from an ingredient name.
func stripLeadingMeasure(
    from name: String,
    rawAmountText: String,
    normalizedAmount: String,
    unit: String
) -> String {
    var result = name.trimmingCharacters(in: .whitespacesAndNewlines)

    let candidates: [String] = [
        rawAmountText,
        primaryQuantitySegment(rawAmountText),
        [normalizedAmount, unit].filter { !$0.isEmpty }.joined(separator: " "),
        [normalizedAmount, unit].filter { !$0.isEmpty }.joined(separator: ""),
        normalizedAmount
    ]
    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    .filter { !$0.isEmpty }

    for candidate in candidates {
        guard result.lowercased().hasPrefix(candidate.lowercased()) else { continue }
        result = String(result.dropFirst(candidate.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while result.hasPrefix("/") {
            result = String(result.dropFirst())
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        break
    }

    // Strip an extra leading measure token still glued on (`2lb 4oz ripe…` after
    // removing only `1kg` from `1kg/2lb 4oz ripe…`).
    result = stripLeadingMeasureTokens(from: result)
    return result
}

/// Drops leading `2lb`, `4oz`, `10½oz`-style tokens until the name starts with a word.
private func stripLeadingMeasureTokens(from name: String) -> String {
    var result = name.trimmingCharacters(in: .whitespacesAndNewlines)
    while true {
        let firstToken = String(result.split(separator: " ", maxSplits: 1).first ?? Substring())
        guard !firstToken.isEmpty else { return result }

        let primary = primaryQuantitySegment(firstToken)
        let split = splitLeadingAmountAndUnit(primary)
        let looksLikeMeasure = !split.amount.isEmpty
            && !split.unit.isEmpty
            && parseIngredientAmount(split.amount) != nil
            && split.unit.contains(where: \.isLetter)

        guard looksLikeMeasure else { return result }

        if result.lowercased().hasPrefix(firstToken.lowercased()) {
            result = String(result.dropFirst(firstToken.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if result.hasPrefix("/") {
                result = String(result.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            continue
        }
        return result
    }
}

/// Splits a website ingredient line when it starts with a supported measure.
/// A slash between two unit-bearing amounts denotes equivalent measures. Keep the first.
func normalizeWebsiteIngredient(_ line: String) -> NormalizedIngredientFields {
    let name = line.trimmingCharacters(in: .whitespacesAndNewlines)
    let original = NormalizedIngredientFields(name: name, amountText: "", unit: "")
    guard let primary = leadingWebsiteMeasure(in: name) else { return original }

    var ingredient = primary.remainder
    if ingredient.hasPrefix("/") {
        let alternate = ingredient.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !primary.unit.isEmpty,
              let equivalent = leadingWebsiteMeasure(in: alternate),
              !equivalent.unit.isEmpty
        else { return original }
        ingredient = equivalent.remainder
    }

    // Keep ranges, compound measures, and incomplete lines intact for manual review.
    guard ingredient.first?.isLetter == true,
          ingredient.range(of: #"^(?:to|or)\s+[0-9]"#, options: [.regularExpression, .caseInsensitive]) == nil
    else { return original }

    if !primary.unit.isEmpty, ingredient.lowercased() == "of" { return original }
    if !primary.unit.isEmpty, ingredient.lowercased().hasPrefix("of ") {
        ingredient = String(ingredient.dropFirst(3))
    }

    return NormalizedIngredientFields(name: ingredient, amountText: primary.amount, unit: primary.unit)
}

private func leadingWebsiteMeasure(in line: String) -> (amount: String, unit: String, remainder: String)? {
    let quantity = #"^(?:[0-9]+\s+[0-9]+/[0-9]+|[0-9]+/[0-9]+|[0-9]*\s*[¼½¾⅓⅔⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞]|[0-9]+(?:\.[0-9]+)?|\.[0-9]+)"#
    guard let range = line.range(of: quantity, options: .regularExpression) else { return nil }
    let normalized = normalizeIngredientAmountText(String(line[range]))
    // Decimal accepts a numeric prefix, so reject malformed amounts left by normalization.
    guard normalized.range(of: #"^[0-9]*\.?[0-9]+$"#, options: .regularExpression) != nil,
          let amount = parseIngredientAmount(normalized), amount > 0
    else { return nil }

    let suffix = line[range.upperBound...]
    let remainder = suffix.trimmingCharacters(in: .whitespacesAndNewlines)
    if let unitRange = remainder.range(of: #"^\p{L}+"#, options: .regularExpression) {
        let unit = canonicalizeIngredientUnit(String(remainder[unitRange]))
        if IngredientUnitOption.presetUnits.contains(unit) {
            let afterUnit = remainder[unitRange.upperBound...]
            guard afterUnit.first?.isWhitespace == true || afterUnit.hasPrefix("/") else { return nil }
            return (formatIngredientAmount(amount), unit, afterUnit.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    // A count needs whitespace before its name, so an unknown attached unit stays intact.
    guard suffix.first?.isWhitespace == true else { return nil }
    return (formatIngredientAmount(amount), "", remainder)
}
