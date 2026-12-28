//
//  RecipesListView.swift
//  whattomake
//
//  Created by Amish Patel on 10/08/2025.
//
import SwiftUI
import SwiftData

struct RecipesView: View {
    var sharedLink: SharedRecipeInbox.Entry?
    var claimSharedLink: () throws -> URL? = { nil }
    @Query(sort: \Recipe.name) private var recipes: [Recipe]
    @Environment(\.modelContext) private var modelContext
    private struct NewRecipe: Identifiable {
        let id = UUID()
        var website: URL? = nil
    }

    @State private var newRecipe: NewRecipe?
    @State private var selectedRecipe: Recipe?
    @State private var actionErrorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if recipes.isEmpty {
                    VStack(spacing: 16) {
                        ContentUnavailableView(
                            "No Recipes",
                            systemImage: "fork.knife",
                            description: Text("Tap + to add your first recipe.")
                        )
                    }
                    .padding(.horizontal, FpLayout.screenPadding)
                    .accessibilityIdentifier("emptyRecipesView")

                } else {
                    List {
                        ForEach(recipes, id: \.id) { recipe in
                            HStack(spacing: 12) {
                                RecipeThumbView(base64: recipe.thumbnailBase64)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(recipe.name)
                                        .font(FpTypography.body)
                                        .foregroundStyle(Color.fpLabel)
                                        .accessibilityIdentifier("recipeName_\(recipe.name)")

                                    if let notes = recipe.notes, !notes.isEmpty {
                                        Text(notes)
                                            .font(FpTypography.caption)
                                            .foregroundStyle(Color.fpSecondaryLabel)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedRecipe = recipe
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Cooked") {
                                    markCooked(recipe)
                                }
                                .tint(.green)
                                .accessibilityIdentifier("markCookedRecipe_\(recipe.id.uuidString)")
                            }
                            .contextMenu {
                                Button("Mark as cooked") {
                                    markCooked(recipe)
                                }
                                Button("Edit") {
                                    selectedRecipe = recipe
                                }
                            }
                        }
                        .onDelete(perform: deleteRecipes)
                    }
                    .accessibilityIdentifier("recipesList")
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Recipes")
            .tint(Color.fpAccent)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newRecipe = NewRecipe()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("addRecipeButton")
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if sharedLink != nil {
                    Button(action: reviewSharedLink) {
                        Label("Review shared link", systemImage: "link")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .accessibilityIdentifier("reviewSharedRecipeLink")
                    .background(Color.fpBackground)
                }
            }
            .sheet(item: $newRecipe) { request in
                AddRecipeSheetContent(
                    existingRecipe: nil,
                    sharedWebsite: request.website,
                    modelContext: modelContext,
                    onDismiss: { newRecipe = nil }
                )
            }
            .sheet(item: $selectedRecipe) { recipe in
                AddRecipeSheetContent(
                    existingRecipe: recipe,
                    modelContext: modelContext,
                    onDismiss: { selectedRecipe = nil }
                )
            }
            .alert("Couldn't Update", isPresented: actionErrorPresented) {
                Button("OK", role: .cancel) { actionErrorMessage = nil }
            } message: {
                if let actionErrorMessage {
                    Text(actionErrorMessage)
                }
            }
            .background(Color.fpBackground)
        }
    }

    private func reviewSharedLink() {
        do {
            guard let website = try claimSharedLink() else { return }
            newRecipe = NewRecipe(website: website)
        } catch {
            actionErrorMessage = "Couldn't open the shared link. Share it again or paste it into Import from website."
        }
    }

    private var actionErrorPresented: Binding<Bool> {
        Binding(
            get: { actionErrorMessage != nil },
            set: { if !$0 { actionErrorMessage = nil } }
        )
    }

    private func deleteRecipes(at offsets: IndexSet) {
        for index in offsets {
            let recipe = recipes[index]
            if let filename = recipe.imageFilename {
                ImageStore.delete(named: filename)
            }
            modelContext.delete(recipe)
        }
        do {
            try modelContext.save()
            actionErrorMessage = nil
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }

    private func markCooked(_ recipe: Recipe) {
        do {
            try MenuGeneration.markCooked(recipe, in: modelContext)
            actionErrorMessage = nil
        } catch {
            actionErrorMessage = error.localizedDescription
        }
    }
}

private struct AddRecipeSheetContent: View {
    let existingRecipe: Recipe?
    let sharedWebsite: URL?
    /// Parent list context — passed explicitly so sheet saves cannot land in a
    /// disconnected SwiftData environment (sheet would dismiss, list stays empty).
    let modelContext: ModelContext
    let onDismiss: () -> Void
    @State private var coordinator: AddRecipeCoordinator

    init(
        existingRecipe: Recipe?, sharedWebsite: URL? = nil, modelContext: ModelContext,
        onDismiss: @escaping () -> Void
    ) {
        self.existingRecipe = existingRecipe
        self.sharedWebsite = sharedWebsite
        self.modelContext = modelContext
        self.onDismiss = onDismiss
        let coordinator = AddRecipeCoordinator()
        if let existingRecipe {
            coordinator.loadExistingRecipe(from: existingRecipe)
        }
        _coordinator = State(initialValue: coordinator)
    }

    var body: some View {
        NavigationStack {
            AddRecipeView(existingRecipe: existingRecipe, coordinator: coordinator, sharedWebsite: sharedWebsite)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", action: onDismiss)
                            .accessibilityIdentifier("cancelAddRecipeButton")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            // Save synchronously on the parent context before dismiss so the
                            // insert is committed before the sheet tears down.
                            if coordinator.save(existingRecipe: existingRecipe, in: modelContext) {
                                onDismiss()
                            }
                        }
                        .disabled(coordinator.isSaving || coordinator.isAIBusy)
                        .accessibilityIdentifier("saveRecipeButton")
                    }
                }
        }
    }
}

/// Unified thumbnail/placeholder that matches the design system:
/// - 44×44, 8pt radius
/// - fpSurface background + subtle stroke for dark mode
private struct RecipeThumbView: View {
    let base64: String?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.fpSurface)
                .frame(width: 44, height: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.fpSeparator.opacity(0.25), lineWidth: 0.5)
                )

            if let base64, let ui = ImageCodec.image(fromBase64: base64) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(Color.fpSecondaryLabel)
                    .accessibilityHidden(true)
            }
        }
    }
}

#if DEBUG
#Preview("Empty") {
    RecipesView()
        .modelContainer(for: Recipe.self, inMemory: true)
}

#Preview("With Recipes") {
    let container = try! ModelContainer(for: Recipe.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let context = container.mainContext
    context.insert(Recipe(name: "Pasta", notes: "Family favorite"))
    context.insert(Recipe(name: "Tacos", notes: "Tuesday special"))
    return RecipesView()
        .modelContainer(container)
}
#endif
