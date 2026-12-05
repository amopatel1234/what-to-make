# UI testing

`UITests/WeeklyMenuUITests.swift` uses Apple XCUITest in the `whattomakeUITests` target. `TestPlans/UITestsPlan.xctestplan` is attached to the shared `whattomake` scheme; unit/snapshot tests remain in `UnitTestsPlan`.

Launch `XCUIApplication` with `-ui-tests-seeded`. Only Debug builds honor it. The app reuses `ForkPlanModelContainer.makeInMemory()`, creates a fresh preferences suite exposed through `defaultAppStorage`, inserts seven recipes named `UI Recipe 1` through `UI Recipe 7`, and saves before rendering. No production store is opened and no installed user preferences are cleared. Every launch starts fresh; this mode does not test disk persistence or relaunch retention. Unit tests continue to use `Tests/Fixtures/TestModelContainer.swift` directly.

The menu view passes a fixed zero through the existing generator randomness seam during UI tests. Its name-sorted query and canonical weekday ordering make Mon/Wed resolve to UI Recipe 1/2. Normal launches retain random selection. Seed recipes have no images and tests do not access image storage. Do not seed an already-generated menu: exercise the actual day selection, generation, persistence and query-driven rendering.

Reuse identifiers such as `toggleDay_Mon` (a switch), `generateMenuButton` and `menuItem_Mon`. Wait for specific elements with bounded `waitForExistence`, assert outcomes, and avoid sleeps, coordinate taps or visual verification. Keep new flows in this target and add fixtures at the app launch boundary only when needed. Set launch arguments before `launch()` and terminate the app afterward.

On a Mac:

```sh
bundle exec fastlane runUITests
# Or:
xcodebuild -workspace whattomake.xcworkspace -scheme whattomake \
  -testPlan UITestsPlan \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' test
```

From GitHub Actions, select **Apple validation**, the feature branch, and `runUITests`. The lane reuses the existing toolchain preflight, pinned simulator, unsigned build and result bundle conventions. Download `apple-validation-<SHA>-runUITests` for compiler logs, validation.log, JUnit and xcresult evidence. Inspect failing assertions and XCTest attachments in the result bundle, fix the cause and rerun on the new commit. Also dispatch `runUnitTests` before handoff. Report both run links and tested SHAs; a Linux architecture check does not validate an iOS test.
