//
//  RootTabsView.swift
//  whattomake
//
//  Created by Amish Patel on 16/06/2026.
//

import SwiftUI

struct RootTabsView: View {

    let sharedRecipeInbox: SharedRecipeInbox?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab = 0
    @State private var sharedLink: SharedRecipeInbox.Entry?

    private func refreshSharedLink() {
        sharedLink = try? sharedRecipeInbox?.next()
    }

    private func claimSharedLink() throws -> URL? {
        guard let sharedRecipeInbox, let sharedLink else { return nil }
        defer { refreshSharedLink() }
        return try sharedRecipeInbox.claim(sharedLink)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            GenerateMenuView()
                .tabItem { Label("Menu", systemImage: "calendar") }
                .tag(0)

            RecipesView(sharedLink: sharedLink, claimSharedLink: claimSharedLink)
                .tabItem { Label("Recipes", systemImage: "book") }
                .tag(1)
        }
        .onChange(of: scenePhase, initial: true) {
            guard scenePhase == .active else { return }
            if let sharedRecipeInbox,
               AddRecipeCoordinator.importSavedShares(from: sharedRecipeInbox, in: modelContext.container) {
                selectedTab = 1
            }
            let previousLink = sharedLink
            refreshSharedLink()
            if let sharedLink, sharedLink != previousLink {
                selectedTab = 1
            }
        }
    }
}
