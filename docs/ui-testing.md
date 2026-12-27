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
2. Verify the extension shows the page URL. Tap **Queue recipe link**, then **Done**.
   Open ForkPlan and select **Review shared link** in Recipes. Verify the URL is filled in.
3. Tap **Find recipe**, check the imported draft and original source, then save.
   Confirm the recipe appears in Recipes.
4. Repeat, choosing **Cancel** in the extension. Confirm no new link appears in ForkPlan.
   Share again, queue the link, then cancel the recipe draft after finding it.
   Confirm the link is cleared and no extra recipe was saved.
5. Share text containing a full website URL from a host that shares plain text and
   confirm the link is offered for review. Share text without a URL and confirm the
   extension explains the problem without queuing anything.

The simulator test seeds a pending link through the same inbox writer and checks the
main-app review and cancellation flow. The signed iPhone walkthrough covers Safari
registration and the App Group boundary.
