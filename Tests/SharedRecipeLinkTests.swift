import Foundation
import SwiftData
import Testing
import UIKit
@testable import ForkPlan

@MainActor
struct SharedRecipeLinkTests {
    @Test func prefersWebsiteAttachmentAcrossItems() async throws {
        let website = try #require(URL(string: "https://example.com/tomato-soup"))
        let textItem = NSExtensionItem()
        textItem.attachments = [NSItemProvider(object: "Try https://example.org/pasta" as NSString)]
        let urlItem = NSExtensionItem()
        urlItem.attachments = [NSItemProvider(object: website as NSURL)]
        let result = await SharedRecipeItems.website(in: [textItem, urlItem])
        #expect(result == website)
    }

    @Test func skipsInvalidAttachmentsAndExtractsLinkFromText() async throws {
        let invalid = NSExtensionItem()
        invalid.attachments = [NSItemProvider(object: URL(fileURLWithPath: "/recipe.html") as NSURL)]
        let text = NSExtensionItem()
        text.attachments = [
            NSItemProvider(object: "No link in this item." as NSString),
            NSItemProvider(object: "Soup (https://example.com/soup?ref=share)." as NSString)
        ]
        let result = await SharedRecipeItems.website(in: [invalid, text])
        #expect(result?.absoluteString == "https://example.com/soup?ref=share")
        #expect(await SharedRecipeItems.website(in: [invalid]) == nil)
    }

    @Test func rejectsUnsupportedAndNonPublicTextLinks() {
        #expect(SharedRecipeLink.from(text: "example.com") == nil)
        #expect(SharedRecipeLink.from(text: "ftp://example.com/soup") == nil)
        #expect(SharedRecipeLink.from(text: "http://localhost/soup") == nil)
        #expect(SharedRecipeLink.from(text: "https://example.com/soup")?.host == "example.com")
    }

    @Test func handoffClaimsOnlyTheSelectedLink() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let extensionInbox = SharedRecipeInbox(directory: directory)
        let appInbox = SharedRecipeInbox(directory: directory)
        let soup = try #require(URL(string: "https://example.com/soup"))
        let pasta = try #require(URL(string: "https://example.com/pasta"))
        #expect(try appInbox.next() == nil)
        try extensionInbox.stage(soup)
        let nextEntry = try appInbox.next()
        let entry = try #require(nextEntry)
        try extensionInbox.stage(pasta)
        #expect(try appInbox.claim(entry) == soup)
        #expect(throws: CocoaError.self) { try appInbox.claim(entry) }
        let nextRemainingEntry = try appInbox.next()
        let remainingEntry = try #require(nextRemainingEntry)
        #expect(try appInbox.claim(remainingEntry) == pasta)
        #expect(try appInbox.next() == nil)
    }

    @Test func savedSharePersistsOnceWithOriginalSource() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let inbox = SharedRecipeInbox(directory: directory)
        let container = try ForkPlanModelContainer.makeInMemory()
        let source = try #require(URL(string: "https://example.com/soup"))
        let draft = WebsiteRecipeDraft(
            name: "Edited soup", description: "Serve warm.", ingredientLines: ["2 cups tomatoes"],
            dietaryKind: .vegan, imageURL: nil
        )
        try inbox.stageRecipe(draft, sourceURL: source)
        try inbox.stageRecipe(draft, sourceURL: source)

        #expect(AddRecipeCoordinator.importSavedShares(from: inbox, in: container))
        #expect(try inbox.savedRecipeFiles().isEmpty)
        #expect(!AddRecipeCoordinator.importSavedShares(from: inbox, in: container))
        let recipes = try container.mainContext.fetch(FetchDescriptor<Recipe>())
        #expect(recipes.count == 1)
        let recipe = try #require(recipes.first)
        #expect(recipe.name == "Edited soup")
        #expect(recipe.sourceURLString == source.absoluteString)
        #expect(recipe.dietaryKind == .vegan)
        #expect(recipe.ingredients.map(\.name) == ["tomatoes"])
    }

}
