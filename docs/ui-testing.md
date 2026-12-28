# UI testing

`UITests/WeeklyMenuUITests.swift` uses Apple XCUITest in the `whattomakeUITests` target. `TestPlans/UITestsPlan.xctestplan` is attached to the shared `whattomake` scheme; unit/snapshot tests remain in `UnitTestsPlan`.

Launch `XCUIApplication` with `-ui-tests-seeded`. Only Debug builds honor it. The app reuses `ForkPlanModelContainer.makeInMemory()`, creates a fresh preferences suite exposed through `defaultAppStorage`, inserts seven recipes named `UI Recipe 1` through `UI Recipe 7`, and saves before rendering. No production store is opened and no installed user preferences are cleared. Every launch starts fresh; this mode does not test disk persistence or relaunch retention. Unit tests continue to use `Tests/Fixtures/TestModelContainer.swift` directly.

The menu view passes a fixed zero through the existing generator randomness seam during UI tests. Its name-sorted query and canonical weekday ordering make Mon/Wed resolve to UI Recipe 1/2. Normal launches retain random selection. Seed recipes have no images and tests do not access image storage. Do not seed an already-generated menu: exercise the actual day selection, generation, persistence and query-driven rendering.

Reuse identifiers such as `toggleDay_Mon` (a switch), `generateMenuButton` and `menuItem_Mon`. Wait for specific elements with bounded `waitForExistence`, assert outcomes, and avoid sleeps and coordinate taps. Keep new flows in this target and add fixtures at the app launch boundary only when needed. Set launch arguments before `launch()` and terminate the app afterward.

On a Mac:

```sh
bundle exec fastlane runUITests
# Or:
xcodebuild -workspace whattomake.xcworkspace -scheme whattomake \
  -testPlan UITestsPlan \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' test
```

Before opening the PR, use `gh workflow run apple-validation.yml --ref <feature-branch> -f lane=runUITests` from the repository checkout. GitHub Actions also offers **Apple validation** with the same branch and lane inputs. The lane reuses the existing toolchain preflight, pinned simulator, unsigned build and result bundle conventions. Download `apple-validation-<SHA>-runUITests` for compiler logs, validation.log, JUnit and xcresult evidence. Inspect failing assertions and XCTest attachments in the result bundle, fix the cause and rerun on the new commit. Also dispatch `runUnitTests` before opening the PR. Report both run links and tested SHAs; a Linux architecture check does not validate an iOS test.

## Visual review

Call `captureScreenshot("flow-state", of: app)` from a UI test after waiting for the expected state. Use a unique, lowercase, hyphenated name. The helper attaches the app screenshot to the test result and keeps it even when the test passes. Keep the behavioral assertions in the test.

The weekly menu test captures the selected days just before tapping Generate Menu, then captures the generated menu after confirming both recipes are displayed. On the Apple validation run, download and unzip `weekly-menu-before` and `weekly-menu-after`. Each GitHub artifact contains one PNG. Artifacts expire after one day. The main validation artifact also contains the original result bundle. To extract screenshots locally, run `python3 scripts/extract-ui-screenshots.py fastlane/test_output /tmp/forkplan-ui-screenshots` on a Mac, using an empty output directory. For a new screenshot that needs its own CI artifact, add an upload step for its named PNG.

Open the actual PNGs and compare the visible states with [UX design](ux-design.md). Record discrepancies and anything the viewport does not show. If either PNG cannot be retrieved or opened, report which review was blocked. A passing XCTest or an uploaded artifact does not establish visual agreement.

## Safari Share Sheet walkthrough on iPhone

Install a signed build with both bundle IDs (`amishpatel.whattomake` and
`amishpatel.whattomake.RecipeShareExtension`) assigned to the
`group.amishpatel.whattomake` App Group. For TestFlight, refresh the existing
`ForkPlan App Store` profile and create the `ForkPlan Share Extension App Store`
profile after assigning both App IDs to the group.

1. With ForkPlan installed on an iOS 27 iPhone, open a recipe webpage with structured
   recipe metadata in Safari. Tap Share and select **What to Make** (look under **More** if needed).
2. Verify the sheet starts finding the recipe and shows the title, notes, ingredients
   and source URL. Edit the name and tap **Save**. Confirm you return to Safari.
3. Open ForkPlan and confirm the edited recipe is listed in Recipes with its original
   source. Share the same link again and verify it does not create a duplicate.
4. Repeat with another recipe, cancel the import, and confirm no recipe was added.
5. Share text containing a public recipe URL and verify the same review opens. Share
   text without a URL and a page without recipe metadata to check the error messages.

The simulator hosts the same SwiftUI import view with a deterministic website fixture
and a temporary inbox. It checks saving to the app library and cancelling without a
save. Download `shared-recipe-import` and inspect `shared-recipe-safari-review.png`
and `shared-recipe-safari-saved.png`. The signed walkthrough covers Safari hosting,
live extraction, and the App Group handoff.
