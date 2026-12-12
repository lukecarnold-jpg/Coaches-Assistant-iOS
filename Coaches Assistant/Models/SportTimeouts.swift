import Foundation
import SwiftData

/// Who called a timeout. Stored as the `actionCode` of a `.timeout` event, so the
/// raw values must never change.
nonisolated enum TimeoutCaller: String {
    case team
    case opponent
}

/// How a sport's team timeouts work. Only our team's timeouts are limited;
/// opponent timeouts are logged but not counted.
nonisolated struct TimeoutRules: Equatable {
    /// Length of one timeout, in seconds.
    let durationSeconds: Int
    /// Maximum timeouts per team for the whole match, or nil for no match cap.
    let perMatch: Int?
    /// Maximum timeouts per team in each regulation period (half or quarter), or nil for no cap.
    let perPeriod: Int?
    /// Whether timeouts can be called in overtime periods.
    let allowedInOvertime: Bool

    /// Timeouts the team can still call, or nil if unlimited.
    func remaining(usedInMatch: Int, usedInPeriod: Int, inOvertime: Bool) -> Int? {
        if inOvertime && !allowedInOvertime { return 0 }
        let matchLeft = perMatch.map { $0 - usedInMatch }
        let periodLeft = perPeriod.map { $0 - usedInPeriod }
        switch (matchLeft, periodLeft) {
        case let (match?, period?): return max(0, min(match, period))
        case let (match?, nil): return max(0, match)
        case let (nil, period?): return max(0, period)
        case (nil, nil): return nil
        }
    }

    /// Seconds left in a timeout called at `calledAt`. Clamped to 0...durationSeconds,
    /// so a device clock that moves backwards can't make the countdown exceed the length.
    func secondsRemaining(calledAt: Date, now: Date) -> Int {
        let elapsed = min(max(0, Int(now.timeIntervalSince(calledAt))), durationSeconds)
        return durationSeconds - elapsed
    }
}

nonisolated extension Sport {
    /// Team timeout rules, or nil if the sport has no team timeouts in this app.
    ///
    /// These are defaults for the most common rulebook. Leagues vary, so check the
    /// governing rulebook before relying on the numbers. Basketball uses 5 per game
    /// with no per-period cap, since its periods are quarters. Lacrosse varies too
    /// much by league to set a default, and Volleyball counts timeouts per set, which
    /// doesn't map onto this app's periods, so both are left nil.
    var timeoutRules: TimeoutRules? {
        switch self {
        case .basketball:
            return TimeoutRules(durationSeconds: 60, perMatch: 5, perPeriod: nil, allowedInOvertime: true)
        case .iceHockey:
            return TimeoutRules(durationSeconds: 30, perMatch: 1, perPeriod: nil, allowedInOvertime: true)
        case .teamHandball:
            return TimeoutRules(durationSeconds: 60, perMatch: nil, perPeriod: 1, allowedInOvertime: false)
        case .waterPolo:
            return TimeoutRules(durationSeconds: 60, perMatch: 2, perPeriod: nil, allowedInOvertime: true)
        case .futsal:
            return TimeoutRules(durationSeconds: 60, perMatch: nil, perPeriod: 1, allowedInOvertime: false)
        case .flagFootball:
            return TimeoutRules(durationSeconds: 60, perMatch: nil, perPeriod: 2, allowedInOvertime: false)
        case .netball, .soccer, .afl, .rugbyUnion, .rugbyLeague, .fieldHockey,
             .lacrosse, .volleyball, .touchFootball, .cricket:
            return nil
        }
    }
}

// MARK: - Fixture timeouts

extension Fixture {
    /// Our team's timeout events. Derived from the event log rather than stored, so
    /// deleting an event in history gives the timeout back.
    private var teamTimeoutEvents: [FixtureEvent] {
        events.filter { $0.eventKind == .timeout && $0.actionCode == TimeoutCaller.team.rawValue }
    }

    /// Our team's timeouts used so far, in the whole match or in one period.
    func teamTimeoutsUsed(inPeriod period: Int? = nil) -> Int {
        guard let period else { return teamTimeoutEvents.count }
        return teamTimeoutEvents.filter { $0.periodNumber == period }.count
    }

    /// Our team's timeouts still available now, or nil if the sport doesn't limit them.
    func teamTimeoutsRemaining() -> Int? {
        guard let rules = sportValue.timeoutRules else { return nil }
        return rules.remaining(
            usedInMatch: teamTimeoutsUsed(),
            usedInPeriod: teamTimeoutsUsed(inPeriod: currentPeriod),
            inOvertime: isInOvertime
        )
    }

    /// Stops the clock and logs a timeout. Returns false, logging nothing, if our
    /// team has no timeouts left. Opponent timeouts are never refused.
    @discardableResult
    func callTimeout(by caller: TimeoutCaller, in context: ModelContext) -> Bool {
        if caller == .team, let remaining = teamTimeoutsRemaining(), remaining <= 0 {
            return false
        }
        stopClock()
        logEvent(.timeout, actionCode: caller.rawValue, in: context)
        return true
    }

    /// Seconds left in the most recent timeout, or nil when no timeout is running.
    /// A timeout stops running when its time is up, when the clock is started
    /// (play resumes), when the period advances, or when the fixture ends. Clock
    /// corrections, such as setting the time or resetting it, don't end a timeout.
    /// Derived from the event log, so it survives the app being backgrounded.
    func activeTimeoutSecondsRemaining(now: Date = Date()) -> Int? {
        guard let rules = sportValue.timeoutRules,
              !isEnded,
              !clockIsRunning,
              let latest = events.filter({ $0.eventKind == .timeout }).max(by: { $0.timestamp < $1.timestamp }),
              latest.periodNumber == currentPeriod,
              // Play resumed if the clock was started after the timeout was called.
              clockLastStartedAt.map({ $0 <= latest.timestamp }) ?? true
        else { return nil }
        let left = rules.secondsRemaining(calledAt: latest.timestamp, now: now)
        return left > 0 ? left : nil
    }
}
