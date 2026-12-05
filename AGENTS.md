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
- **Required remote validation:** For changes to Swift/iOS code, tests, build settings, dependencies, Fastlane or Apple workflows, push the feature branch and obtain a passing **Apple validation** run before reporting the work as validated. Use `buildForTesting` for compile-only checks; use `runUnitTests` for behavior, persistence, UI or test changes and before marking implementation ready for review. Draft status is not a reason to skip full tests: dispatch them on demand. Inspect the tested SHA, logs and results, fix failures and rerun. See [`docs/apple-toolchain.md`](docs/apple-toolchain.md#required-validation-before-handoff).
- Linux checks alone do not validate an iOS implementation. Report the tested commit, run link, lane and outcome in the handoff. If remote access is blocked, report the precise blocker and remaining validation instead of claiming success. Documentation-only edits need no additional Mac run when the implementation and validation configuration are unchanged.
- Architecture sensor (cheap; run before finishing):

```bash
./scripts/check-architecture.sh
```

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

**TestFlight What to Test:** before opening a PR, update [`fastlane/testing_notes.txt`](fastlane/testing_notes.txt) with a short human-readable sentence describing what testers should verify. The `deploy` Fastlane lane reads that file for App Store Connect / TestFlight testing notes.

PR body: short prose only (no test-plan checklist). CI: harness sensors run on **all** PRs (including drafts); draft PRs compile app and test targets; full simulator tests run when the PR is **ready for review**. On-demand Apple validation is described in [`docs/apple-toolchain.md`](docs/apple-toolchain.md).

## Steering the harness

When the same agent mistake happens twice, **encode a guide or sensor in the repo** in the same change (do not only fix the symptom). Log it in [`docs/harness-log.md`](docs/harness-log.md).

## Human setup

See [`README.md`](README.md).


UI end-to-end validation: `bundle exec fastlane runUITests` uses `UITestsPlan`. Dispatch Apple validation with `lane=runUITests` on the feature branch, inspect the tested SHA and result bundle, and fix failures before claiming UI validation. Continue to run `runUnitTests` for unit/snapshot regressions. See [UI testing](docs/ui-testing.md).
