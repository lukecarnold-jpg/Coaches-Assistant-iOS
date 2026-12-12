# CLAUDE.md

Project guidance for Claude Code. The iOS app lives in `Coaches Assistant/` and the Xcode project in `Coaches Assistant.xcodeproj/`.

## Post-push Opus review (required)

Every time a commit is pushed to git, the project must be reviewed by the Opus model.

**Trigger:** a `git commit` followed by a successful `git push` (to any branch) in this session.

**Procedure:**

1. Once the push has succeeded, identify the pushed commit(s): the commit SHA(s) and the range pushed (for example `origin/<branch>..HEAD` before the push, or the commit just created).
2. Launch a review using the Agent tool with `model: "opus"` (subagent type `general-purpose`). Give the agent:
   - The commit SHA(s), branch name, and the output of `git show --stat` and `git diff <base>..<sha>` for the pushed range.
   - The instruction to review the change in the context of the whole project (read the surrounding Swift files as needed), not just the diff.
   - The focus areas below.
   - The instruction to be read-only: do not edit, commit, or push anything.
3. Report the Opus review results to the user in the final message of the turn, grouped by severity (bugs, risks, nits). If the review finds nothing, say so explicitly.
4. Do not apply the review's fixes automatically. Wait for the user to ask for them.

**Review focus areas:**

- Correctness bugs and crashes (force unwraps, out-of-range indexes, race conditions, main-actor violations).
- SwiftUI state and data correctness (SwiftData/model mutations, `@State`/`@Observable` misuse, stale views).
- Consistency with the project's conventions (see below).
- Regressions in the tested areas (`Coaches AssistantTests`, `Coaches AssistantUITests`) and whether the change needs new tests.
- Localization: new user-facing strings should be in `Localizable.xcstrings`.
- Security: API keys must stay in the Keychain (`KeychainHelper.swift`, `AIAPIKeyStore.swift`), never in source, logs, or `UserDefaults`.

**Skip the review** only when the push fails, or when the user explicitly says not to review a particular push.

## Project conventions

- Swift naming: PascalCase for types, camelCase for properties and methods.
- SwiftUI: `@State private var` for view state, `let` for constants, UI defined in `body`.
- Use async/await rather than Combine.
- Avoid force unwrapping.
- Tests use the Swift Testing framework for unit tests and XCUIAutomation for UI tests.
- 4-space indentation.
- Keep changes limited to what was requested.

## Xcode tooling

- Build with `BuildProject` from the `xcode-tools` MCP server.
- Check edited Swift files with `XcodeRefreshCodeIssuesInFile` before building.
- Look up Apple APIs with `DocumentationSearch`, especially for Liquid Glass, FoundationModels, and SwiftUI.

## Git

- Commit messages and PR descriptions end with the attribution lines supplied by the harness.
- Do not commit `xcuserdata` changes (`UserInterfaceState.xcuserstate`, `xcschememanagement.plist`).
