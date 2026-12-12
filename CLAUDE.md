# CLAUDE.md

Project guidance for Claude Code. The git repo root is this directory. The Xcode project lives in `Basketball Rotation/`:

- App sources: `Basketball Rotation/Coaches Assistant/`
- Xcode project: `Basketball Rotation/Coaches Assistant.xcodeproj/`
- Unit tests: `Basketball Rotation/Coaches AssistantTests/`
- UI tests: `Basketball Rotation/Coaches AssistantUITests/`
- Live Activity extension: `Basketball Rotation/MatchLiveActivity/`
- CI workflow: `.github/workflows/ci.yml`

## Post-push Opus review (required)

Every time commits are pushed to git, the pushed changes must be reviewed by the Opus model.

**Trigger:** a `git push` that succeeds, to any branch, in this session. One review covers every commit in the pushed range, not one review per commit.

**Procedure:**

1. Before pushing, record the base of the range to be pushed. The base must belong to the branch being pushed:
   - If the branch already tracks a remote branch, use that branch's remote tip as the base. For the current branch, run `git rev-parse @{u}`. If pushing a different branch, run `git fetch <remote> <branch>` first, then `git rev-parse <remote>/<branch>`.
   - If the branch is new (no upstream yet), or the push is a force-push (history was rewritten, so the old remote tip may not be an ancestor of HEAD), use `git merge-base origin/main HEAD` as the base. Run `git fetch origin main` first so that `origin/main` is current.
2. Push. If the push fails, stop here. No review is run.
3. After the push succeeds, launch a review using the Agent tool with `model: "opus"` (subagent type `general-purpose`). Give the agent:
   - The branch name, the base SHA, and the HEAD SHA.
   - The instruction to run `git log --oneline <base>..HEAD` and `git diff <base>..HEAD` itself, and to read the diff in pieces if it is large. Do not paste the full diff into the prompt.
   - The instruction to review the change in the context of the whole project (read surrounding Swift files as needed), not just the diff.
   - The focus areas below.
   - The instruction to be read-only: do not edit, commit, push, fetch, or check out anything.
4. If the review agent fails, or the Opus model is unavailable, retry once. If it still fails, tell the user explicitly that the review did not run and why. Never skip the review silently.
5. Report the Opus review results to the user in the final message of the turn, grouped by severity (bugs, risks, nits). If the review finds nothing, say so explicitly.
6. Do not apply the review's fixes automatically. Wait for the user to ask for them.

**Review focus areas:**

- Correctness bugs and crashes (force unwraps, out-of-range indexes, race conditions, main-actor violations).
- SwiftUI state and data correctness (SwiftData/model mutations, `@State`/`@Observable` misuse, stale views).
- Consistency with the project conventions below.
- Regressions in the tested areas and whether the change needs new tests.
- Localization: new user-facing strings should be in `Basketball Rotation/Coaches Assistant/Localizable.xcstrings`.
- Security: API keys must stay in the Keychain (`Services/KeychainHelper.swift`, `Services/AIAPIKeyStore.swift`), never in source, logs, or `UserDefaults`.
- CI: changes that would break the build or test jobs in `.github/workflows/ci.yml`.

**Skip the review** only when the push fails, or when the user explicitly says not to review a particular push.

## Project conventions

- Swift naming: PascalCase for types, camelCase for properties and methods.
- SwiftUI: `@State private var` for view state, `let` for constants, UI defined in `body`.
- Use async/await rather than Combine.
- Avoid force unwrapping. Use `guard let` and throw or handle the error instead.
- Unit tests use the Swift Testing framework (`import Testing`).
- UI tests use XCTest (`import XCTest`, `XCTestCase`, XCUIApplication).
- 4-space indentation.
- Keep changes limited to what was requested.

## Xcode tooling

- Build with `BuildProject` from the `xcode-tools` MCP server.
- Check edited Swift files with `XcodeRefreshCodeIssuesInFile` before building.
- Look up Apple APIs with `DocumentationSearch`, especially for Liquid Glass and SwiftUI.

## Git

- Commit messages and PR descriptions end with the attribution lines supplied by the harness.
- Per-user Xcode state (`xcuserdata/`) is ignored by `.gitignore` and must not be committed. Stage files by name rather than with `git add -A`.
