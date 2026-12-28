import SwiftUI

/// Fetches and reviews a shared website recipe inside the share extension.
@MainActor
struct ShareRecipeImportView: View {
    let inbox: SharedRecipeInbox?
    let resolveWebsite: () async -> URL?
    var extract: (URL) async throws -> WebsiteRecipeExtraction = { try await WebsiteRecipeExtractor().extract(from: $0) }
    let onSave: () -> Void
    let onCancel: () -> Void

    @State private var website: URL?
    @State private var phase: Phase = .loading
    @State private var attempt = 0

    private enum Phase {
        case loading
        case choose(WebsiteRecipeExtraction)
        case review(WebsiteRecipeDraft, URL)
        case error(String, canRetry: Bool)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .loading:
                    Form {
                        ProgressView(website == nil ? "Reading shared link…" : "Finding recipe…")
                    }
                case .choose(let result):
                    Form {
                        Section("Choose a recipe") {
                            ForEach(Array(result.recipes.enumerated()), id: \.offset) { _, draft in
                                Button(draft.name) { phase = .review(draft, result.sourceURL) }
                            }
                        }
                    }
                case .review(let draft, let sourceURL):
                    SharedRecipeReviewForm(draft: draft, sourceURL: sourceURL) { reviewed in
                        guard let inbox else { throw CocoaError(.fileWriteNoPermission) }
                        try inbox.stageRecipe(reviewed, sourceURL: sourceURL)
                        onSave()
                    }
                case .error(let message, let canRetry):
                    Form {
                        Text(message)
                        if canRetry {
                            Button("Try Again") {
                                phase = .loading
                                attempt += 1
                            }
                        }
                    }
                }
            }
            .navigationTitle("Import recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .accessibilityIdentifier("cancelSafariRecipeImport")
                }
            }
        }
        .task(id: attempt) { await fetchRecipe() }
    }

    private func fetchRecipe() async {
        if website == nil { website = await resolveWebsite() }
        guard !Task.isCancelled else { return }
        guard let website else {
            phase = .error("No public website link was found in what you shared.", canRetry: false)
            return
        }
        guard inbox != nil else {
            phase = .error("ForkPlan couldn’t access shared storage. Use Import from website in ForkPlan.", canRetry: false)
            return
        }
        do {
            let result = try await extract(website)
            guard !Task.isCancelled else { return }
            if result.recipes.count == 1, let draft = result.recipes.first {
                phase = .review(draft, result.sourceURL)
            } else {
                phase = .choose(result)
            }
        } catch {
            guard !Task.isCancelled else { return }
            phase = .error(error.localizedDescription, canRetry: true)
        }
    }
}

@MainActor
private struct SharedRecipeReviewForm: View {
    @State var draft: WebsiteRecipeDraft
    let sourceURL: URL
    let save: (WebsiteRecipeDraft) throws -> Void

    @State private var saveFailed = false
    @State private var didSave = false

    var body: some View {
        Form {
            Section("Recipe") {
                TextField("Name", text: $draft.name)
                    .accessibilityIdentifier("safariRecipeName")
                Picker("Diet", selection: Binding(
                    get: { draft.dietaryKind ?? .standard },
                    set: { draft.dietaryKind = $0 }
                )) {
                    ForEach(RecipeDietaryKind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                TextField("Notes", text: Binding(
                    get: { draft.description ?? "" },
                    set: { draft.description = $0 }
                ), axis: .vertical)
            }
            Section("Ingredients") {
                TextField("One ingredient per line", text: Binding(
                    get: { draft.ingredientLines.joined(separator: "\n") },
                    set: { draft.ingredientLines = $0.components(separatedBy: .newlines) }
                ), axis: .vertical)
                .lineLimit(3...8)
                .accessibilityIdentifier("safariRecipeIngredients")
            }
            Section("Source") {
                Text(sourceURL.absoluteString)
                    .font(.footnote)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("safariRecipeSource")
            }
            if saveFailed {
                Section {
                    Text("ForkPlan couldn’t save this recipe. Try again.")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: saveRecipe)
                    .disabled(didSave || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("saveSafariRecipe")
            }
        }
    }

    private func saveRecipe() {
        do {
            var reviewed = draft
            reviewed.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            reviewed.ingredientLines = draft.ingredientLines.filter {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            try save(reviewed)
            didSave = true
        } catch {
            saveFailed = true
        }
    }
}
