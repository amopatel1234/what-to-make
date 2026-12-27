//  AddRecipeView.swift
//  whattomake
//
//  Created by Amish Patel on 10/08/2025.
//
import SwiftUI
import PhotosUI
import SwiftData

struct AddRecipeView: View {
    let existingRecipe: Recipe?
    @Bindable var coordinator: AddRecipeCoordinator
    @FocusState private var focusedField: Field?
    private let sharedWebsite: URL?
    private let modelAvailability: () -> AppleIntelligenceAvailability
    /// Cached on appear so body does not re-query model availability every render.
    @State private var appleIntelligence: AppleIntelligenceAvailability
    @State private var showImagePlayground = false
    @State private var showingWebsiteImport = false
    @State private var openedSharedWebsite = false
    @State private var websiteImportAddress = ""
    @State private var confirmingWebsiteOverwrite = false
    @Environment(\.supportsImagePlayground) private var supportsImagePlayground

    init(
        existingRecipe: Recipe?,
        coordinator: AddRecipeCoordinator,
        sharedWebsite: URL? = nil,
        modelAvailability: @escaping () -> AppleIntelligenceAvailability = { .current }
    ) {
        self.existingRecipe = existingRecipe
        self.coordinator = coordinator
        self.sharedWebsite = sharedWebsite
        self.modelAvailability = modelAvailability
        _appleIntelligence = State(initialValue: modelAvailability())
    }

    enum Field: Hashable {
        case paste, name, notes
        case ingredientName(UUID)
        case ingredientAmount(UUID)
        case ingredientCustomUnit(UUID)
    }

    private var isEditing: Bool { existingRecipe != nil }

    private var showsAppleIntelligenceFeatures: Bool {
        appleIntelligence.showsFeatures
    }

    private var appleIntelligenceActionsAllowed: Bool {
        appleIntelligence.allowsActions
    }

    private var imageGenerationRequest: RecipeImageGenerationRequest {
        RecipeImageGenerationRequest(
            recipeName: coordinator.name,
            ingredientNames: coordinator.ingredientDrafts
                .filter { !$0.isBlank }
                .map(\.name),
            notes: coordinator.notes,
            dietaryKind: coordinator.dietaryKind
        )
    }

    private var showsImagePlaygroundControls: Bool {
        supportsImagePlayground && showsAppleIntelligenceFeatures
    }

    private var canOpenImagePlayground: Bool {
        showsImagePlaygroundControls
            && appleIntelligenceActionsAllowed
            && RecipeImagePlaygroundPrompt.canGenerate(from: imageGenerationRequest)
            && !coordinator.isAIBusy
    }

    /// Done dismisses keyboard for every tracked field (including multiline paste/notes).
    private var showsKeyboardDoneButton: Bool {
        focusedField != nil
    }

    private func resignFocus() {
        focusedField = nil
    }

    var body: some View {
        List {
            if !isEditing {
                Section {
                    Button {
                        resignFocus()
                        if coordinator.formHasContentWorthConfirming || coordinator.sourceURL != nil {
                            confirmingWebsiteOverwrite = true
                        } else {
                            showingWebsiteImport = true
                        }
                    } label: {
                        Label("Import from website", systemImage: "link")
                    }
                    .disabled(coordinator.isAIBusy)
                    .accessibilityIdentifier("importFromWebsiteButton")
                }
            }

            if let sourceURL = coordinator.sourceURL {
                Section("Source") {
                    if isEditing {
                        Link(destination: sourceURL) {
                            Label("View original recipe", systemImage: "safari")
                        }
                        .accessibilityIdentifier("viewOriginalRecipeLink")
                    } else {
                        Text(sourceURL.absoluteString)
                            .font(FpTypography.caption)
                            .accessibilityIdentifier("importedRecipeSource")
                    }
                }
            }

            // MARK: Recipe (name first — primary identity for save + AI)
            Section("Recipe") {
                TextField("Recipe Name", text: $coordinator.name)
                    .font(FpTypography.body)
                    .foregroundStyle(Color.fpLabel)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled(false)
                    .submitLabel(.next)
                    .focused($focusedField, equals: .name)
                    .onSubmit { focusedField = .notes }
                    .writingToolsBehavior(.disabled)
                    .accessibilityIdentifier("recipeNameField")

                // TextEditor (UITextView) is required for the full Writing Tools experience.
                // Invoke via select text → edit menu / Writing Tools — not by focus alone.
                // Return inserts a newline; dismiss via tap/scroll only.
                ZStack(alignment: .topLeading) {
                    if coordinator.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Notes")
                            .font(FpTypography.body)
                            .foregroundStyle(Color.fpSecondaryLabel)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $coordinator.notes)
                        .font(FpTypography.body)
                        .foregroundStyle(Color.fpLabel)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 120)
                        .textInputAutocapitalization(.sentences)
                        .autocorrectionDisabled(false)
                        .focused($focusedField, equals: .notes)
                        .writingToolsBehavior(.complete)
                        .accessibilityIdentifier("notesField")
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }

            // MARK: Photo
            Section {
                if let ui = coordinator.previewImage {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding(1) // stay inside stroke
                        .accessibilityIdentifier("recipeImagePreview")
                }

                PhotosPicker(selection: $coordinator.selectedPhotoItem, matching: .images) {
                    Label("Choose Photo", systemImage: "photo.on.rectangle")
                        .font(FpTypography.body)
                }
                .tint(Color.fpAccent)
                .onChange(of: coordinator.selectedPhotoItem, initial: false) {
                    coordinator.loadSelectedImage()
                }
                .accessibilityIdentifier("choosePhotoButton")

                if showsImagePlaygroundControls {
                    Button {
                        resignFocus()
                        showImagePlayground = true
                    } label: {
                        Label("Generate with Image Playground", systemImage: "sparkles")
                            .font(FpTypography.body)
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canOpenImagePlayground)
                    .accessibilityIdentifier("generateRecipeImageButton")

                    if let hint = appleIntelligence.enablementHintMessage {
                        Text(hint)
                            .font(FpTypography.caption)
                            .foregroundStyle(Color.fpSecondaryLabel)
                            .accessibilityIdentifier("imagePlaygroundUnavailableMessage")
                    } else if !RecipeImagePlaygroundPrompt.canGenerate(from: imageGenerationRequest) {
                        Text("Add a recipe name before generating an image.")
                            .font(FpTypography.caption)
                            .foregroundStyle(Color.fpSecondaryLabel)
                            .accessibilityIdentifier("generateRecipeImageNameHint")
                    }
                }
            } header: {
                Text("Photo")
            } footer: {
                if showsImagePlaygroundControls {
                    Text("Image Playground uses Apple Intelligence. Review the image before saving.")
                }
            }
            .listRowSeparator(.hidden)

            // MARK: Paste recipe (Apple Intelligence) — add only; avoid overwriting an edit.
            if !isEditing && showsAppleIntelligenceFeatures {
                Section {
                    TextField("Paste recipe text…", text: $coordinator.pasteText, axis: .vertical)
                        .lineLimit(3...5)
                        .frame(maxHeight: 120, alignment: .topLeading)
                        .font(FpTypography.body)
                        .foregroundStyle(Color.fpLabel)
                        .textInputAutocapitalization(.sentences)
                        .autocorrectionDisabled(false)
                        .writingToolsBehavior(.disabled)
                        .focused($focusedField, equals: .paste)
                        .disabled(coordinator.isAIBusy)
                        .accessibilityIdentifier("pasteRecipeField")

                    Button {
                        resignFocus()
                        coordinator.requestExtractRecipeFromPaste()
                    } label: {
                        HStack(spacing: 8) {
                            if coordinator.isExtractingPaste {
                                ProgressView()
                                Text("Extracting…")
                                    .font(FpTypography.body)
                            } else {
                                Label("Extract Recipe", systemImage: "wand.and.stars")
                                    .font(FpTypography.body)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .disabled(
                        coordinator.isAIBusy
                            || coordinator.pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || !appleIntelligenceActionsAllowed
                    )
                    .accessibilityIdentifier("extractRecipeButton")

                    if coordinator.isExtractingPaste {
                        Text("Apple Intelligence is reading the pasted recipe…")
                            .font(FpTypography.caption)
                            .foregroundStyle(Color.fpSecondaryLabel)
                            .accessibilityIdentifier("extractRecipeProgressMessage")
                    }

                    if let hint = appleIntelligence.enablementHintMessage {
                        Text(hint)
                            .font(FpTypography.caption)
                            .foregroundStyle(Color.fpSecondaryLabel)
                            .accessibilityIdentifier("pasteRecipeUnavailableMessage")
                    }
                } header: {
                    Text("Paste recipe")
                } footer: {
                    Text(RecipeIngredientSuggestor.generatedContentDisclaimer)
                }
            }

            if let error = coordinator.errorMessage {
                Section {
                    Text(error)
                        .font(FpTypography.body)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("errorMessage")
                }
            }

            // MARK: Diet
            Section("Diet") {
                Picker("Diet", selection: $coordinator.dietaryKind) {
                    ForEach(RecipeDietaryKind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("recipeDietaryKindPicker")
            }

            // MARK: Ingredients
            Section {
                ForEach($coordinator.ingredientDrafts) { $draft in
                    IngredientDraftRow(
                        draft: $draft,
                        focusedField: $focusedField,
                        onDelete: { coordinator.removeIngredient(id: draft.id) }
                    )
                }

                Button {
                    coordinator.addIngredient()
                } label: {
                    Label("Add ingredient", systemImage: "plus.circle.fill")
                        .font(FpTypography.body)
                }
                .accessibilityIdentifier("addIngredientButton")

                if showsAppleIntelligenceFeatures {
                    Button {
                        resignFocus()
                        coordinator.suggestMissingIngredients()
                    } label: {
                        HStack(spacing: 8) {
                            if coordinator.isSuggestingIngredients {
                                ProgressView()
                                Text("Suggesting…")
                                    .font(FpTypography.body)
                            } else {
                                Label("Suggest Missing Ingredients", systemImage: "wand.and.stars")
                                    .font(FpTypography.body)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(
                        coordinator.isAIBusy
                            || coordinator.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || !appleIntelligenceActionsAllowed
                    )
                    .accessibilityIdentifier("suggestIngredientsButton")

                    if coordinator.isSuggestingIngredients {
                        Text("Apple Intelligence is suggesting missing ingredients…")
                            .font(FpTypography.caption)
                            .foregroundStyle(Color.fpSecondaryLabel)
                            .accessibilityIdentifier("suggestIngredientsProgressMessage")
                    }

                    if let hint = appleIntelligence.enablementHintMessage {
                        Text(hint)
                            .font(FpTypography.caption)
                            .foregroundStyle(Color.fpSecondaryLabel)
                            .accessibilityIdentifier("suggestIngredientsUnavailableMessage")
                    }
                }
            } header: {
                Text("Ingredients")
            } footer: {
                if showsAppleIntelligenceFeatures {
                    Text(RecipeIngredientSuggestor.generatedContentDisclaimer)
                }
            }

            // MARK: Status
            if let status = coordinator.suggestionStatusMessage {
                Section {
                    Text(status)
                        .font(FpTypography.body)
                        .foregroundStyle(Color.fpSecondaryLabel)
                        .accessibilityIdentifier("suggestionStatusMessage")
                }
            }
        }
        .listStyle(.insetGrouped)
        .task {
            guard let sharedWebsite, !openedSharedWebsite else { return }
            openedSharedWebsite = true
            websiteImportAddress = sharedWebsite.absoluteString
            showingWebsiteImport = true
        }
        .sheet(isPresented: $showingWebsiteImport, onDismiss: { websiteImportAddress = "" }) {
            WebsiteImportView(initialAddress: websiteImportAddress) { draft, sourceURL in
                coordinator.applyWebsiteDraft(draft, sourceURL: sourceURL)
                showingWebsiteImport = false
            }
        }
        .confirmationDialog("Replace recipe fields?", isPresented: $confirmingWebsiteOverwrite) {
            Button("Continue to import") { showingWebsiteImport = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Choosing a website recipe replaces the name, notes, diet, and ingredients in this draft.")
        }
        .navigationTitle(isEditing ? "Edit Recipe" : "Add Recipe")
        .scrollDismissesKeyboard(.interactively)
        .recipeImagePlaygroundSheet(
            isPresented: $showImagePlayground,
            request: imageGenerationRequest,
            onImageData: { data in
                Task { @MainActor in
                    await coordinator.handleLoadedImageData(data)
                }
            },
            onFailure: { message in
                coordinator.errorMessage = message
            }
        )
        .onAppear(perform: refreshModelAvailability)
        .onDisappear {
            coordinator.cancelAIWork()
        }
        .confirmationDialog(
            "Replace recipe fields?",
            isPresented: $coordinator.showingPasteOverwriteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Replace", role: .destructive) {
                resignFocus()
                coordinator.extractRecipeFromPaste()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Extracting from paste will overwrite the name, notes, diet, and ingredients you already entered.")
        }
        .toolbar {
            if showsKeyboardDoneButton {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        resignFocus()
                    }
                    .font(FpTypography.body)
                    .accessibilityIdentifier("dismissKeyboardButton")
                }
            }
        }
    }

    private func refreshModelAvailability() {
        appleIntelligence = modelAvailability()
    }
}

private struct IngredientDraftRow: View {
    @Binding var draft: IngredientDraft
    var focusedField: FocusState<AddRecipeView.Field?>.Binding
    let onDelete: () -> Void

    private var rowID: String { draft.id.uuidString }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                TextField("Ingredient", text: $draft.name)
                    .font(FpTypography.body)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused(focusedField, equals: .ingredientName(draft.id))
                    .onSubmit { focusedField.wrappedValue = nil }
                    .writingToolsBehavior(.disabled)
                    .accessibilityIdentifier("ingredientNameField_\(rowID)")

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .accessibilityIdentifier("deleteIngredientButton_\(rowID)")
            }

            HStack(spacing: 8) {
                TextField("Amount", text: $draft.amountText)
                    .font(FpTypography.body)
                    .keyboardType(.decimalPad)
                    .focused(focusedField, equals: .ingredientAmount(draft.id))
                    .writingToolsBehavior(.disabled)
                    .accessibilityIdentifier("ingredientAmountField_\(rowID)")

                if draft.usesCustomUnit {
                    TextField("Unit", text: $draft.customUnit)
                        .font(FpTypography.body)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .submitLabel(.done)
                        .focused(focusedField, equals: .ingredientCustomUnit(draft.id))
                        .onSubmit { focusedField.wrappedValue = nil }
                        .writingToolsBehavior(.disabled)
                        .accessibilityIdentifier("ingredientUnitField_\(rowID)")
                } else {
                    Picker("Unit", selection: $draft.selectedUnit) {
                        Text("None").tag("")
                        ForEach(IngredientUnitOption.presetUnits, id: \.self) { unit in
                            Text(unit).tag(unit)
                        }
                        Text(IngredientUnitOption.custom.rawValue).tag(IngredientUnitOption.custom.rawValue)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("ingredientUnitField_\(rowID)")
                    .onChange(of: draft.selectedUnit, initial: false) { _, newValue in
                        if newValue == IngredientUnitOption.custom.rawValue {
                            draft.usesCustomUnit = true
                            draft.selectedUnit = ""
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        AddRecipeView(existingRecipe: nil, coordinator: AddRecipeCoordinator())
    }
}
#endif

/// Website entry and selection. The parent form remains the only save point.
struct WebsiteImportView: View {
    let onReview: (WebsiteRecipeDraft, URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var urlFocused: Bool
    @State private var address: String

    init(initialAddress: String = "", onReview: @escaping (WebsiteRecipeDraft, URL) -> Void) {
        _address = State(initialValue: initialAddress)
        self.onReview = onReview
    }

    private struct ImportRequest: Equatable {
        let id = UUID()
        let url: URL
    }

    @State private var request: ImportRequest?
    @State private var extraction: WebsiteRecipeExtraction?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Website link") {
                    TextField("https://example.com/recipe", text: $address)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($urlFocused)
                        .disabled(request != nil)
                        .submitLabel(.go)
                        .onSubmit(startImport)
                        .onChange(of: address) {
                            extraction = nil
                            errorMessage = nil
                        }
                        .accessibilityLabel("Recipe website URL")
                        .accessibilityIdentifier("websiteRecipeURLField")

                    if request != nil {
                        ProgressView("Reading recipe…")
                            .accessibilityIdentifier("websiteImportProgress")
                        Button("Stop import") { request = nil }
                            .accessibilityIdentifier("stopWebsiteImportButton")
                    } else {
                        Button("Find recipe", action: startImport)
                            .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("findWebsiteRecipeButton")
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .accessibilityIdentifier("websiteImportError")
                        Text("Check the link and try again, or go back to enter the recipe manually.")
                            .foregroundStyle(Color.fpSecondaryLabel)
                    }
                }

                if let extraction {
                    Section("Choose a recipe") {
                        ForEach(Array(extraction.recipes.enumerated()), id: \.offset) { _, draft in
                            Button(draft.name) { onReview(draft, extraction.sourceURL) }
                        }
                    }
                }
            }
            .tint(Color.fpAccent)
            .navigationTitle("Import from website")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("cancelWebsiteImportButton")
                }
            }
        }
        .onChange(of: errorMessage) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        .task(id: request) { [request] in
            guard let request, !Task.isCancelled else { return }
            await importRecipe(request)
        }
    }

    private func startImport() {
        guard request == nil else { return }
        errorMessage = nil
        extraction = nil
        urlFocused = false
        do {
            let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: trimmed, encodingInvalidCharacters: false) else {
                throw WebsiteRecipeError.invalidURL
            }
            request = ImportRequest(url: try WebsiteURLPolicy.checkedURL(url))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func importRecipe(_ activeRequest: ImportRequest) async {
        do {
            let result = try await extract(from: activeRequest.url)
            guard !Task.isCancelled, request == activeRequest else { return }
            request = nil
            if let draft = result.recipes.first, result.recipes.count == 1 {
                onReview(draft, result.sourceURL)
            } else {
                extraction = result
            }
        } catch {
            guard !Task.isCancelled, request == activeRequest else { return }
            request = nil
            errorMessage = error.localizedDescription
        }
    }

    private func extract(from url: URL) async throws -> WebsiteRecipeExtraction {
#if DEBUG
        if WeeklyMenuApp.isUITesting, url.host == "example.com" {
            switch url.path {
            case "/slow-test-recipe":
                try await Task.sleep(for: .seconds(30))
                throw WebsiteRecipeError.timedOut
            case "/missing-test-recipe":
                throw WebsiteRecipeError.noRecipeMetadata
            case "/test-recipe": break
            default: throw WebsiteRecipeError.invalidURL
            }

            return try WebsiteRecipeParser.parse(
                html: """
                <script type="application/ld+json">
                {
                  "@context": "https://schema.org",
                  "@type": "Recipe",
                  "name": "Website Tomato Soup",
                  "description": "A quick tomato soup.",
                  "recipeIngredient": ["2 cups tomatoes"]
                }
                </script>
                """,
                sourceURL: url,
                resolvedURL: url
            )
        }
#endif
        return try await WebsiteRecipeExtractor().extract(from: url)
    }
}
