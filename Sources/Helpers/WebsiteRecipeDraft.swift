//
//  WebsiteRecipeDraft.swift
//  ForkPlan
//

import Foundation

/// Portable, reviewable website metadata. Never a persisted recipe or an AI result.
struct WebsiteRecipeDraft: Codable, Equatable, Hashable, Sendable {
    var name: String
    var description: String?
    var ingredientLines: [String]
    /// Nil means the website did not explicitly specify a supported dietary kind.
    var dietaryKind: RecipeDietaryKind?
    /// Metadata only; extraction does not download images.
    var imageURL: URL?
}

/// Preserves the submitted source separately from the final redirect destination.
struct WebsiteRecipeExtraction: Equatable, Sendable {
    var sourceURL: URL
    var resolvedURL: URL
    var recipes: [WebsiteRecipeDraft]
}
