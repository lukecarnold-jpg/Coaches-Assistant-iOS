import ActivityKit
import Foundation
import SwiftData

/// Starts, updates and ends the Lock Screen / Dynamic Island Live Activity for a
/// live match. Driven from `FixtureDetailView` whenever the match state changes.
@MainActor
enum MatchLiveActivityController {
    /// How long a finished match's final score stays on the Lock Screen.
    static let finalScoreLingers: TimeInterval = 15 * 60

    /// The activity content for a match. Deterministic (no "now") so it can be
    /// used to detect changes: a running clock is expressed as the moment the
    /// period ends, which the widget turns into a system-rendered countdown.
    nonisolated static func state(for fixture: Fixture) -> MatchActivityAttributes.ContentState {
        let periodEndsAt: Date? = {
            guard fixture.clockIsRunning, let startedAt = fixture.clockStartedAt, !fixture.isEnded else { return nil }
            return startedAt.addingTimeInterval(TimeInterval(fixture.periodLengthSeconds - fixture.elapsedSeconds))
        }()
        return MatchActivityAttributes.ContentState(
            teamScore: fixture.teamScore,
            opponentScore: fixture.opponentScore,
            periodLabel: fixture.periodLabel,
            remainingSeconds: fixture.remainingSeconds(at: min(fixture.elapsedSeconds, fixture.periodLengthSeconds)),
            periodEndsAt: periodEndsAt,
            isEnded: fixture.isEnded
        )
    }

    nonisolated static func attributes(for fixture: Fixture) -> MatchActivityAttributes {
        MatchActivityAttributes(
            matchID: fixture.fixtureID.uuidString,
            sportName: fixture.rules.displayName,
            sportSymbol: fixture.rules.systemImage,
            opponentName: fixture.opponentName
        )
    }

    /// Match IDs with a start already queued. Only one start per match can wait, and it
    /// reads the match's state when it runs, so later changes are never lost.
    private static var pendingStarts: Set<String> = []

    /// Brings the Live Activity in line with the match: starts one the first time
    /// the clock runs, updates it on every change, and ends it at full time.
    static func sync(_ fixture: Fixture) {
        let matchID = fixture.fixtureID.uuidString
        let isEnded = fixture.isEnded
        let currentState = state(for: fixture)
        // Once the running period is due to end, the content is out of date until the app next updates it.
        let content = ActivityContent(state: currentState, staleDate: currentState.periodEndsAt)

        if activity(for: matchID) != nil {
            enqueue { await apply(content, toMatch: matchID, ending: isEnded) }
            return
        }

        // Only start once the match is actually underway, and only if the person
        // allows Live Activities for the app.
        guard !isEnded, fixture.clockIsRunning, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard !pendingStarts.contains(matchID) else { return }
        pendingStarts.insert(matchID)
        // Queued behind any pending end or update for this match, so the start can't race them.
        enqueue {
            defer { pendingStarts.remove(matchID) }
            // The fixture may have been deleted while this start waited, so check it's
            // still alive before reading any of its properties.
            guard !fixture.isDeleted, activity(for: matchID) == nil else { return }
            guard !fixture.isEnded, fixture.clockIsRunning else { return }
            let latest = state(for: fixture)
            // Same stale date as updates, so the first activity also goes stale when the period ends.
            let startContent = ActivityContent(state: latest, staleDate: latest.periodEndsAt)
            do {
                _ = try Activity.request(attributes: attributes(for: fixture), content: startContent)
            } catch {
                print("Couldn't start Live Activity: \(error)")
            }
        }
    }

    /// The most recent queued update. Each new update waits for it, so updates reach
    /// the system in the order they were made and an older one can't overwrite a newer one.
    private static var pendingUpdate: Task<Void, Never>?

    private static func enqueue(_ work: @escaping () async -> Void) {
        let previous = pendingUpdate
        pendingUpdate = Task {
            await previous?.value
            await work()
        }
    }

    /// Removes the Live Activity for a match that has been deleted, so it doesn't stay
    /// on the Lock Screen after the match is gone.
    static func end(matchID: String) {
        enqueue { await dismiss(matchID: matchID) }
    }

    nonisolated private static func activity(for matchID: String) -> Activity<MatchActivityAttributes>? {
        Activity<MatchActivityAttributes>.activities.first { $0.attributes.matchID == matchID }
    }

    /// `Activity` isn't Sendable, so it's looked up and updated in one concurrent
    /// context; only the match ID and plain (Sendable) content cross actors.
    @concurrent
    nonisolated private static func apply(_ content: ActivityContent<MatchActivityAttributes.ContentState>, toMatch matchID: String, ending: Bool) async {
        guard let existing = activity(for: matchID) else { return }
        if ending {
            await existing.end(content, dismissalPolicy: .after(.now.addingTimeInterval(finalScoreLingers)))
        } else {
            await existing.update(content)
        }
    }

    @concurrent
    nonisolated private static func dismiss(matchID: String) async {
        guard let existing = activity(for: matchID) else { return }
        await existing.end(nil, dismissalPolicy: .immediate)
    }
}
