import Testing
import Foundation
import SwiftData
@testable import Coaches_Assistant

/// Covers `Fixture.applyLineup`: tip-off lineups versus lineups set mid-match.
@MainActor
struct FixtureLineupTests {
    private func makeContext() throws -> ModelContext {
        let schema = Schema([
            Player.self, Game.self, GameEvent.self, GameAttendance.self,
            SquadPlayer.self, Fixture.self, FixtureEvent.self, FixtureAttendance.self, FixtureLineupSlot.self,
            CricketMatch.self, CricketPlayerStats.self,
        ])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    @Test func tipOffLineupIsTheStartingLineup() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let a = UUID(), b = UUID()

        fixture.applyLineup(selected: [a.uuidString, b.uuidString], names: [a.uuidString: "Ann", b.uuidString: "Ben"], in: context)
        #expect(Set(fixture.startingLineupIDs) == [a.uuidString, b.uuidString])

        // Starters are credited from tip-off.
        fixture.elapsedSeconds = 120
        #expect(fixture.minutesPlayedSeconds()[a] == 120)
    }

    @Test func midMatchLineupIsNotCreditedFromTipOff() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let a = UUID()
        fixture.currentPeriod = 2
        fixture.elapsedSeconds = 300

        // Lineup set at Q2 5:00: no starting lineup, and the player is logged as coming in now.
        fixture.applyLineup(selected: [a.uuidString], names: [a.uuidString: "Ann"], in: context)
        #expect(fixture.startingLineupIDs.isEmpty)
        #expect(fixture.events.contains { $0.playerID == a && $0.eventKind == .substitutionIn && $0.elapsedSeconds == 300 })
        #expect((fixture.minutesPlayedSeconds()[a] ?? 0) == 0)

        // Credited only from the moment they came in: 60s later is one minute.
        fixture.elapsedSeconds = 360
        #expect(fixture.minutesPlayedSeconds()[a] == 60)
    }

    @Test func existingStartingLineupIsNotOverwritten() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let a = UUID(), b = UUID()
        fixture.startingLineupIDs = [a.uuidString]

        fixture.applyLineup(selected: [b.uuidString], names: [b.uuidString: "Ben"], in: context)
        #expect(fixture.startingLineupIDs == [a.uuidString])
    }

    @Test func unnamedIDsAreIgnored() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let ghost = UUID().uuidString

        fixture.applyLineup(selected: [ghost], names: [:], in: context)
        #expect(fixture.events.isEmpty)
        #expect(fixture.onFieldPlayerIDs.isEmpty)
    }

    @Test func mixedSelectionMidMatchLogsOnlyNamedEntrants() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let a = UUID(), ghost = UUID()
        fixture.currentPeriod = 2
        fixture.elapsedSeconds = 300

        fixture.applyLineup(selected: [a.uuidString, ghost.uuidString], names: [a.uuidString: "Ann"], in: context)

        #expect(fixture.events.contains { $0.playerID == a && $0.eventKind == .substitutionIn })
        #expect(!fixture.events.contains { $0.playerID == ghost })
        #expect(fixture.onFieldPlayerIDs == [a.uuidString])
    }

    @Test func allUnnamedSelectionStillLogsLeavingPlayersOut() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let a = UUID(), ghost = UUID()
        fixture.currentPeriod = 2
        fixture.elapsedSeconds = 300
        fixture.onFieldPlayerIDs = [a.uuidString]

        fixture.applyLineup(selected: [ghost.uuidString], names: [:], in: context)

        #expect(fixture.events.contains { $0.playerID == a && $0.eventKind == .substitutionOut && $0.elapsedSeconds == 300 })
        #expect(fixture.onFieldPlayerIDs.isEmpty)
    }

    @Test func leavingOffRosterPlayerKeepsTheirLastKnownName() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let ghost = UUID(), a = UUID()
        fixture.currentPeriod = 2
        fixture.elapsedSeconds = 300
        fixture.logPlayerEvent(.substitutionIn, playerID: ghost, playerName: "Gus", detail: "", in: context)
        fixture.onFieldPlayerIDs = [ghost.uuidString]

        fixture.applyLineup(selected: [a.uuidString], names: [a.uuidString: "Ann"], in: context)

        #expect(fixture.events.contains { $0.playerID == ghost && $0.eventKind == .substitutionOut && $0.playerName == "Gus" })
    }

    @Test func roundTripSubstitutionAtTipOffDoesNotCreditTheReturningPlayer() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let names = [a: "Ann", b: "Ben", c: "Cy", d: "Dee"].reduce(into: [String: String]()) { $0[$1.key.uuidString] = $1.value }

        fixture.applyLineup(selected: [a.uuidString, b.uuidString], names: names, in: context)

        // Substitution sheet, all at 0:00: A off for C, then C off for A (A is back on).
        fixture.logPlayerEvent(.substitutionOut, playerID: a, playerName: "Ann", detail: "", in: context)
        fixture.logPlayerEvent(.substitutionIn, playerID: c, playerName: "Cy", detail: "", in: context)
        fixture.logPlayerEvent(.substitutionOut, playerID: c, playerName: "Cy", detail: "", in: context)
        fixture.logPlayerEvent(.substitutionIn, playerID: a, playerName: "Ann", detail: "", in: context)
        fixture.onFieldPlayerIDs = [a.uuidString, b.uuidString]

        // Lineup sheet at 0:00 now swaps A for D. Play has already been substituted, so this is not a correction.
        fixture.applyLineup(selected: [b.uuidString, d.uuidString], names: names, in: context)

        fixture.elapsedSeconds = 60
        let totals = fixture.minutesPlayedSeconds()
        #expect((totals[a] ?? 0) == 0)
        #expect(totals[b] == 60)
        #expect(totals[d] == 60)
    }

    @Test func tipOffCorrectionReplacesTheStartingLineup() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let a = UUID(), b = UUID(), c = UUID()

        fixture.applyLineup(selected: [a.uuidString, b.uuidString], names: [a.uuidString: "Ann", b.uuidString: "Ben", c.uuidString: "Cy"], in: context)
        // Coach corrects the lineup before the first whistle: C replaces A.
        fixture.applyLineup(selected: [b.uuidString, c.uuidString], names: [a.uuidString: "Ann", b.uuidString: "Ben", c.uuidString: "Cy"], in: context)

        #expect(Set(fixture.startingLineupIDs) == [b.uuidString, c.uuidString])
        #expect(fixture.events.filter { $0.detail.hasPrefix("Starting lineup:") }.count == 1)
        #expect(fixture.events.contains { $0.detail == "Starting lineup: Ben, Cy" })

        fixture.elapsedSeconds = 60
        #expect(fixture.minutesPlayedSeconds()[c] == 60)
        #expect(fixture.minutesPlayedSeconds()[a] == nil)
    }

    @Test func leavingPlayerNotOnRosterIsStillLoggedOut() throws {
        let context = try makeContext()
        let fixture = Fixture(sport: .basketball, opponentName: "Wildcats", periodFormat: "quarters", periodLengthMinutes: 10)
        context.insert(fixture)
        let ghost = UUID(), a = UUID()
        fixture.currentPeriod = 2
        fixture.elapsedSeconds = 300
        fixture.onFieldPlayerIDs = [ghost.uuidString]

        // The ghost player has been deleted from the roster, so there is no name for them.
        fixture.applyLineup(selected: [a.uuidString], names: [a.uuidString: "Ann"], in: context)

        #expect(fixture.events.contains { $0.playerID == ghost && $0.eventKind == .substitutionOut && $0.elapsedSeconds == 300 })
        #expect(fixture.onFieldPlayerIDs == [a.uuidString])
    }
}
