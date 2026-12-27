//
//  WeeklyMenuApp.swift
//  whattomake
//
//  Created by Amish Patel on 10/08/2025.
//


import AppIntents
import SwiftUI
import SwiftData

@main
struct WeeklyMenuApp: App {
    private static let isRunningUnderTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// Dependency key shared with App Intents (`@Dependency(key:)`).
    static let modelContainerDependencyKey = "ModelContainer"

    private let modelContainer: ModelContainer
    private let defaults: UserDefaults
    private let sharedRecipeInbox: SharedRecipeInbox?

    /// Explicit opt-in; Release builds always use production storage and randomness.
    static var isUITesting: Bool {
#if DEBUG
        ProcessInfo.processInfo.arguments.contains("-ui-tests-seeded")
#else
        false
#endif
    }

    init() {
        if Self.isUITesting {
            // A fresh suite per process avoids touching the installed app's preferences.
            defaults = UserDefaults(suiteName: "ForkPlan.UITests.\(UUID().uuidString)")!
            defaults.register(defaults: [
                AppStorageKey.selectedDays.rawValue: DaySelectionStorage.defaultValue,
                AppStorageKey.dayDietConstraints.rawValue: DayDietConstraintStorage.defaultValue
            ])
        } else {
            defaults = .standard
            DaySelectionStorage.registerDefaults()
        }

        if Self.isRunningUnderTests || Self.isUITesting {
            do {
                modelContainer = try ForkPlanModelContainer.makeInMemory()
            } catch {
                fatalError("Failed to create in-memory ModelContainer for tests: \(error)")
            }
        } else {
            modelContainer = ForkPlanModelContainer.shared
        }

        if Self.isUITesting {
            do {
                for index in 1...7 {
                    modelContainer.mainContext.insert(Recipe(name: "UI Recipe \(index)"))
                }
                try modelContainer.mainContext.save()
            } catch {
                fatalError("Failed to seed UI test recipes: \(error)")
            }
        }

        sharedRecipeInbox = Self.makeSharedRecipeInbox()

        let container = modelContainer
        let asyncDependency: @Sendable () async -> ModelContainer = { @MainActor in
            container
        }
        AppDependencyManager.shared.add(
            key: Self.modelContainerDependencyKey,
            dependency: asyncDependency
        )
        ForkPlanShortcuts.updateAppShortcutParameters()
    }

    private static func makeSharedRecipeInbox() -> SharedRecipeInbox? {
        if Self.isUITesting {
#if DEBUG
            guard ProcessInfo.processInfo.arguments.contains("-ui-tests-shared-recipe"),
                  let website = URL(string: "https://example.com/test-recipe?source=share")
            else { return nil }
            let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            let inbox = SharedRecipeInbox(directory: directory)
            do {
                try inbox.stage(website)
                return inbox
            } catch {
                preconditionFailure("Could not stage UI-test recipe link: \(error)")
            }
#else
            return nil
#endif
        }
        return Self.isRunningUnderTests ? nil : SharedRecipeInbox.appGroup()
    }

    private static func seededUITestMonday() -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        guard let monday = calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 12)) else {
            preconditionFailure("Could not construct the UI-test Monday")
        }
        return monday
    }

    var body: some Scene {
        WindowGroup {
            RootTabsView(sharedRecipeInbox: sharedRecipeInbox)
                .fpAppTheme()
                .defaultAppStorage(defaults)
                .transformEnvironment(\.menuReferenceDate) { referenceDate in
                    if Self.isUITesting {
                        referenceDate = Self.seededUITestMonday()
                    }
                }
        }
        .modelContainer(modelContainer)
    }
}

