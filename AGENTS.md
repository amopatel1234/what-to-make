# Agent instructions

This file is a **map**. Read only what the task needs; do not treat it as the full rulebook.

## Start here

1. **Product & implementation rules:** [`docs/project-context.md`](docs/project-context.md) (canonical)
2. **UX & visual design:** [`docs/ux-design.md`](docs/ux-design.md) (screens, flows, tokens, UX-DR)
3. **Architecture boundaries:** [`docs/architecture.md`](docs/architecture.md)
4. **When something fails:** [`docs/agent-playbook.md`](docs/agent-playbook.md)
5. **Harness steering log:** [`docs/harness-log.md`](docs/harness-log.md)
6. **Platform & CI:** [`docs/apple-toolchain.md`](docs/apple-toolchain.md) — latest-major iOS only (currently 27.0); verify runner inventory before choosing toolchains or simulators.

## Build & verify

- Open **`whattomake.xcworkspace`** (not the `.xcodeproj` alone). Scheme: **`whattomake`**. Product: **`ForkPlan.app`**.
- Module import in tests: `@testable import ForkPlan`.
- Unit + snapshots (pinned simulator):

```bash
xcodebuild -workspace whattomake.xcworkspace -scheme whattomake \
  -testPlan UnitTestsPlan \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' test
```

- CI-equivalent: `bundle exec fastlane runUnitTests` (see [`README.md`](README.md)).
- **Required remote validation:** For changes to Swift/iOS code, tests, build settings, dependencies, Fastlane or Apple workflows, push the feature branch and obtain a passing **Apple validation** run before reporting the work as validated. Follow the pre-review sequence below. See [`docs/apple-toolchain.md`](docs/apple-toolchain.md#required-validation-before-handoff).
- Linux checks alone do not validate an iOS implementation. Report the tested commit, run link, lane and outcome in the handoff. If remote access is blocked, report the precise blocker and remaining validation instead of claiming success. Documentation-only edits need no additional Mac run when the implementation and validation configuration are unchanged.
- Architecture sensor (cheap; run before finishing):

```bash
./scripts/check-architecture.sh
```

### Pre-review verification from Cloud

- Read the issue and its dependencies, implement on a feature branch, and push the commit you want to verify.
- Dispatch the applicable Apple validation lanes yourself with GitHub CLI. Use `runUnitTests` for unit and snapshot coverage and `runUITests` for end-to-end UI coverage. Follow the [dispatch commands](docs/apple-toolchain.md#required-validation-before-handoff). If the Cloud command sandbox blocks the GitHub proxy connection, retry using the command approval flow.
- Match the runs to the pushed commit. Open the test results and required screenshots, fix failures within scope, and dispatch again on the corrected commit. Once verification passes, open a ready-for-review PR with the run links. Report a blocker only when it prevents further progress. Verify PR runs the unit and snapshot checks again on ready PRs.

## Required UI verification before handoff

For changes to user-facing UI or interactions, verify the affected flow on the implementation commit before calling the work ready for review.

1. Reuse or add a focused XCUITest that exercises the changed behavior. Dispatch **Apple validation** on the feature branch with `lane=runUITests` (`UITestsPlan`); confirm the tested SHA and inspect the result. Run `runUnitTests` separately for unit and snapshot regressions.
2. Download and open the actual screenshots of the affected states. Compare them with the task’s design or [UX design](docs/ux-design.md); fix discrepancies in scope and rerun the relevant checks. A passing test or an uploaded image alone is not visual verification.
3. In the PR handoff, link the run and screenshot evidence, and say what matched, differed, or could not be checked. If the test cannot run or the images cannot be opened, name the exact blocker and mark that part **not verified**.

See [UI testing](docs/ui-testing.md) for launch, capture, and artifact instructions.

## Hard “never” (also enforced by sensor / hooks)

- Do **not** recreate `Sources/UseCases`, `Sources/Repositories`, or `Sources/ViewModels`.
- Do **not** use `@Published`, `@StateObject`, or `@ObservedObject` under `Sources/`.
- Prefer: `Helpers/` for pure logic; thin `@Observable` coordinators under `Views/` for transient UI; `@Query` / `@State` / `@AppStorage` / `@Bindable` in views.

Details: [`docs/architecture.md`](docs/architecture.md).

## Local hooks

```bash
git config core.hooksPath hooks
```

- `hooks/commit-msg` — Conventional Commits
- `hooks/pre-push` — runs `./scripts/check-architecture.sh`

## Commits & PRs

```text
<type>[optional scope][optional !]: <description>
```

Allowed types: `build`, `ci`, `docs`, `fix`, `feat`, `chore`, `style`, `refactor`, `perf`, `test`.

**TestFlight What to Test:** before opening a PR, update [`fastlane/testing_notes.txt`](fastlane/testing_notes.txt) with a short human-readable sentence describing what testers should verify. The `uploadTestFlight` Fastlane lane reads that file for App Store Connect / TestFlight testing notes.

PR body: short prose only (no test-plan checklist). CI: harness sensors run on **all** PRs (including drafts); draft PRs compile app and test targets; full simulator tests run when the PR is **ready for review**. On-demand Apple validation is described in [`docs/apple-toolchain.md`](docs/apple-toolchain.md).

## Steering the harness

When the same agent mistake happens twice, **encode a guide or sensor in the repo** in the same change (do not only fix the symptom). Log it in [`docs/harness-log.md`](docs/harness-log.md).

## Human setup

See [`README.md`](README.md).

