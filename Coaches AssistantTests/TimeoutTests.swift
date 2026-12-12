import Testing
import Foundation
import SwiftData
@testable import Coaches_Assistant

/// Covers per-sport team timeout rules and how `Fixture` counts and logs them.
@MainActor
struct TimeoutTests {
    private func makeContext() throws -> ModelContext {
        let schema = Schema([
            Player.self, Game.self, GameEvent.self, GameAttendance.self,
            SquadPlayer.self, Fixture.self, FixtureEvent.self, FixtureAttendance.self, FixtureLineupSlot.self,
            CricketMatch.self, CricketPlayerStats.self,
        ])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    private func makeFixture(_ sport: Sport, format: String, minutes: Int) -> Fixture {
        Fixture(sport: sport, opponentName: "Wildcats", periodFormat: format, periodLengthMinutes: minutes)
    }

    // MARK: - Sport defaults

    @Test func basketballHasFiveTimeoutsPerMatchOf60Seconds() {
        let rules = Sport.basketball.timeoutRules
        #expect(rules?.durationSeconds == 60)
        #expect(rules?.perMatch == 5)
        #expect(rules?.perPeriod == nil)
    }

    @Test func sportsWithoutTeamTimeoutsHaveNoRules() {
        #expect(Sport.netball.timeoutRules == nil)
        #expect(Sport.soccer.timeoutRules == nil)
        #expect(Sport.cricket.timeoutRules == nil)
    }

    // MARK: - Remaining calculation

    @Test func matchCapCountsDownAcrossPeriods() {
        let rules = TimeoutRules(durationSeconds: 60, perMatch: 5, perPeriod: nil, allowedInOvertime: true)
        #expect(rules.remaining(usedInMatch: 0, usedInPeriod: 0, inOvertime: false) == 5)
        #expect(rules.remaining(usedInMatch: 4, usedInPeriod: 2, inOvertime: false) == 1)
        #expect(rules.remaining(usedInMatch: 5, usedInPeriod: 0, inOvertime: false) == 0)
    }

    @Test func periodCapLimitsEachPeriodSeparately() {
        let rules = TimeoutRules(durationSeconds: 60, perMatch: nil, perPeriod: 1, allowedInOvertime: false)
        #expect(rules.remaining(usedInMatch: 1, usedInPeriod: 0, inOvertime: false) == 1)
        #expect(rules.remaining(usedInMatch: 1, usedInPeriod: 1, inOvertime: false) == 0)
    }

    @Test func overtimeBlockedWhenNotAllowed() {
        let rules = TimeoutRules(durationSeconds: 60, perMatch: nil, perPeriod: 1, allowedInOvertime: false)
        #expect(rules.remaining(usedInMatch: 0, usedInPeriod: 0, inOvertime: true) == 0)
    }

    @Test func noLimitsMeansUnlimited() {
        let rules = TimeoutRules(durationSeconds: 60, perMatch: nil, perPeriod: nil, allowedInOvertime: true)
        #expect(rules.remaining(usedInMatch: 99, usedInPeriod: 99, inOvertime: false) == nil)
    }

    @Test func secondsRemainingCountsDownAndClampsAtZero() {
        let rules = TimeoutRules(durationSeconds: 60, perMatch: 5, perPeriod: nil, allowedInOvertime: true)
        let calledAt = Date(timeIntervalSince1970: 1_000)
        #expect(rules.secondsRemaining(calledAt: calledAt, now: calledAt) == 60)
        #expect(rules.secondsRemaining(calledAt: calledAt, now: calledAt.addingTimeInterval(45)) == 15)
        #expect(rules.secondsRemaining(calledAt: calledAt, now: calledAt.addingTimeInterval(90)) == 0)
    }

    // MARK: - Fixture behaviour

    @Test func teamTimeoutsUseUpAndRefuseWhenEmpty() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)

        for _ in 0..<5 {
            #expect(fixture.callTimeout(by: .team, in: context))
        }
        #expect(fixture.teamTimeoutsUsed() == 5)
        #expect(fixture.teamTimeoutsRemaining() == 0)
        #expect(fixture.callTimeout(by: .team, in: context) == false)
        #expect(fixture.teamTimeoutsUsed() == 5)
    }

    @Test func opponentTimeoutsAreLoggedButNotCounted() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)

        #expect(fixture.callTimeout(by: .opponent, in: context))
        #expect(fixture.callTimeout(by: .opponent, in: context))
        #expect(fixture.teamTimeoutsUsed() == 0)
        #expect(fixture.teamTimeoutsRemaining() == 5)
        #expect(fixture.events.filter { $0.eventKind == .timeout }.count == 2)
    }

    @Test func callingTimeoutStopsTheClock() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        fixture.startClock()
        #expect(fixture.clockIsRunning)

        fixture.callTimeout(by: .team, in: context)
        #expect(!fixture.clockIsRunning)
    }

    @Test func periodCapResetsWhenPeriodAdvances() throws {
        let context = try makeContext()
        let fixture = makeFixture(.teamHandball, format: "halves", minutes: 30)
        context.insert(fixture)

        #expect(fixture.callTimeout(by: .team, in: context))
        #expect(fixture.teamTimeoutsRemaining() == 0)

        fixture.advancePeriod(in: context)
        #expect(fixture.currentPeriod == 2)
        #expect(fixture.teamTimeoutsRemaining() == 1)
    }

    @Test func handballHasNoTimeoutsInOvertime() throws {
        let context = try makeContext()
        let fixture = makeFixture(.teamHandball, format: "halves", minutes: 30)
        context.insert(fixture)
        fixture.currentPeriod = 3

        #expect(fixture.teamTimeoutsRemaining() == 0)
        #expect(fixture.callTimeout(by: .team, in: context) == false)
    }

    @Test func activeTimeoutCountsDownThenClears() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        fixture.callTimeout(by: .team, in: context)
        let calledAt = try #require(fixture.events.first { $0.eventKind == .timeout }?.timestamp)

        #expect(fixture.activeTimeoutSecondsRemaining(now: calledAt.addingTimeInterval(10)) == 50)
        #expect(fixture.activeTimeoutSecondsRemaining(now: calledAt.addingTimeInterval(61)) == nil)
    }

    @Test func noActiveTimeoutForSportWithoutTimeouts() throws {
        let context = try makeContext()
        let fixture = makeFixture(.netball, format: "quarters", minutes: 15)
        context.insert(fixture)
        #expect(fixture.activeTimeoutSecondsRemaining() == nil)
        #expect(fixture.teamTimeoutsRemaining() == nil)
    }

    @Test func countdownClampsWhenDeviceClockMovesBackwards() {
        let rules = TimeoutRules(durationSeconds: 60, perMatch: 5, perPeriod: nil, allowedInOvertime: true)
        let calledAt = Date(timeIntervalSince1970: 1_000)
        #expect(rules.secondsRemaining(calledAt: calledAt, now: calledAt.addingTimeInterval(-30)) == 60)
    }

    @Test func countdownClearsWhenClockRestarts() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        fixture.startClock()
        fixture.callTimeout(by: .team, in: context)
        #expect(fixture.activeTimeoutSecondsRemaining() != nil)

        fixture.startClock()
        #expect(fixture.activeTimeoutSecondsRemaining() == nil)
    }

    @Test func countdownClearsWhenPeriodAdvances() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        fixture.callTimeout(by: .team, in: context)
        #expect(fixture.activeTimeoutSecondsRemaining() != nil)

        fixture.advancePeriod(in: context)
        #expect(fixture.activeTimeoutSecondsRemaining() == nil)
    }

    @Test func countdownStaysClearedWhenPlayResumesAndClockStopsAgain() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        fixture.callTimeout(by: .team, in: context)
        #expect(fixture.activeTimeoutSecondsRemaining() != nil)

        // Play resumes for 20 seconds, then the clock is stopped again (e.g. a foul).
        let resumedAt = Date()
        fixture.startClock(now: resumedAt)
        fixture.stopClock(now: resumedAt.addingTimeInterval(20))
        #expect(fixture.activeTimeoutSecondsRemaining() == nil)
    }

    @Test func clockCorrectionsDuringTimeoutKeepCountdown() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        fixture.callTimeout(by: .team, in: context)

        // Coach sets the clock to match the scoreboard, then resets it.
        fixture.setRemainingTime(minutes: 5, seconds: 0)
        #expect(fixture.activeTimeoutSecondsRemaining() != nil)
        fixture.resetClock()
        #expect(fixture.activeTimeoutSecondsRemaining() != nil)
    }

    @Test func subSecondRunAfterTimeoutStillCountsAsResumed() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        fixture.callTimeout(by: .team, in: context)

        // Start and stop within the same second: elapsed time doesn't change, but play resumed.
        let resumedAt = Date().addingTimeInterval(1)
        fixture.startClock(now: resumedAt)
        fixture.stopClock(now: resumedAt.addingTimeInterval(0.3))
        #expect(fixture.elapsedSeconds == 0)
        #expect(fixture.activeTimeoutSecondsRemaining() == nil)
    }

    @Test func countdownClearsWhenFixtureEnds() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        fixture.callTimeout(by: .team, in: context)
        #expect(fixture.activeTimeoutSecondsRemaining() != nil)

        fixture.endFixture(in: context)
        #expect(fixture.activeTimeoutSecondsRemaining() == nil)
    }

    @Test func opponentTimeoutAcceptedWhenTeamHasNoneLeft() throws {
        let context = try makeContext()
        let fixture = makeFixture(.basketball, format: "quarters", minutes: 10)
        context.insert(fixture)
        for _ in 0..<5 {
            fixture.callTimeout(by: .team, in: context)
        }
        #expect(fixture.teamTimeoutsRemaining() == 0)
        #expect(fixture.callTimeout(by: .team, in: context) == false)

        #expect(fixture.callTimeout(by: .opponent, in: context))
        #expect(fixture.events.filter { $0.eventKind == .timeout && $0.actionCode == TimeoutCaller.opponent.rawValue }.count == 1)
    }

    @Test func timeoutRowTitlesDistinguishTeams() {
        let team = FixtureEvent(fixture: nil, eventType: .timeout, actionCode: TimeoutCaller.team.rawValue)
        let opponent = FixtureEvent(fixture: nil, eventType: .timeout, actionCode: TimeoutCaller.opponent.rawValue)
        #expect(team.displayName(opponentName: "Wildcats", sport: .basketball) == "Team Timeout")
        #expect(opponent.displayName(opponentName: "Wildcats", sport: .basketball) == "Wildcats Timeout")
    }
}
