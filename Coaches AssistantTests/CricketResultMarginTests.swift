import Testing
import Foundation
@testable import Coaches_Assistant

/// A team-totals-only match (no batting lines) must still use a full 11-player side
/// when working out the wicket margin.
@MainActor
struct CricketResultMarginTests {
    @Test func teamTotalsOnlyChaseUsesFullSide() throws {
        let match = CricketMatch(opponentName: "Rivals", oversPerInnings: 20, weBattedFirst: false)
        match.ourExtras = 100          // our total, no batting lines
        match.theirRuns = 99
        match.theirWickets = 10
        match.isCompleted = true

        let result = try #require(match.result)
        #expect(result.summary == "Won by 10 wickets")
    }
}
