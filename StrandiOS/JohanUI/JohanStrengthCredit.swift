#if os(iOS)
import Foundation
import StrandAnalytics
import WhoopStore

// JohanStrengthCredit.swift — strength sessions count toward the Effort JohanUI DISPLAYS.
//
// Effort is heart-rate load (Edwards TRIMP), and lifting barely raises heart rate, so a hard gym day
// reads like a rest day. This adds a session-RPE credit (Foster: rating x minutes) for every strength
// workout of a day to that day's TRIMP before the log map.
//
// DISPLAY ONLY. Nothing is stored and nothing downstream reads it: `daily.strain`, `workout.strain`,
// recovery, training load, the classic screens, macOS and Android are untouched. `LiftMetrics` rules out
// feeding typed sets into stored Effort, and that still holds.
//
// NOT VALIDATED. `trimpPerRpeMinute` is a judgement that lines the 0-10 rating up with Edwards' 0-5 zone
// weights, and `boostFactor` is a personal, temporary extra weight for the first weeks back at lifting.
// The Strain screen says how much of the day's figure is this credit, so the number never passes as
// measured.
enum JohanStrengthCredit {

    /// TRIMP-equivalent per minute for each RPE point: RPE 10 maps to Edwards' top zone weight (5).
    static let trimpPerRpeMinute = 0.5
    /// Rating assumed for a strength workout that has none (no Lift Log session, or it was not rated).
    static let unratedRpe = 6.0
    /// A single session is credited for at most this long, so a workout left running cannot invent a day.
    static let maxSessionMinutes = 180.0
    /// Extra weight on a strength session inside the comeback window.
    static let boostFactor = 1.5
    /// Length of the comeback window, counted from the first time this code runs.
    static let boostDays = 28
    /// Sessions this long before the window opened are boosted too, so the days that prompted it match.
    static let boostLookbackDays = 14
    /// Unix seconds at which the comeback window ends. Seeded once; delete the key to start a new window,
    /// set it to 0 to end the boost now.
    static let boostUntilKey = "johanStrengthBoostUntil"
    /// How far back strength workouts are read.
    static let windowDays = 120

    /// One strength workout, reduced to what the credit needs.
    struct Session: Equatable {
        let startTs: Int
        let minutes: Double
        /// Session RPE from the Lift Log, nil when unrated.
        let rpe: Double?
    }

    /// The one place a stored or live Effort becomes the figure JohanUI shows.
    struct Resolver: Equatable {
        /// TRIMP-equivalent credit by local day key.
        var creditByDay: [String: Double] = [:]
        var denominator: Double = StrainScorer.strainDenominator
        var boostUntil: Int = 0

        /// Effort (0-100) with the day's strength credit added; unchanged on a day without one.
        func effort(_ effort: Double?, day: String) -> Double? {
            JohanStrengthCredit.adjusted(effort: effort, credit: creditByDay[day] ?? 0, denominator: denominator)
        }

        /// The same on the 0-21 display axis.
        func strain21(_ effort: Double?, day: String) -> Double? {
            self.effort(effort, day: day).map { UnitFormatter.effortValue($0, scale: .whoop) }
        }
    }

    /// The latest resolver. Read synchronously by screens that build from stored rows; refreshed by
    /// `refresh(repo:)` whenever Home or Strain loads. Written on the main actor only.
    static var current = Resolver()

    // MARK: - Pure pieces

    static func isStrength(sport: String, source: String) -> Bool {
        let s = sport.lowercased()
        return s.contains("strength") || s.contains("weightlift") || s.contains("lifting")
            || source.lowercased() == "lifting"
    }

    static func boostWindow(until: Int) -> Range<Int> {
        let from = until - (boostDays + boostLookbackDays) * 86_400
        return from..<max(from, until)
    }

    /// TRIMP-equivalent of one session.
    static func credit(_ session: Session, boostUntil: Int) -> Double {
        let minutes = min(max(session.minutes, 0), maxSessionMinutes)
        let rpe = min(max(session.rpe ?? unratedRpe, 1), 10)
        let boost = boostWindow(until: boostUntil).contains(session.startTs) ? boostFactor : 1.0
        return rpe * trimpPerRpeMinute * minutes * boost
    }

    /// Adds `credit` to the TRIMP behind `effort` and maps the sum back onto the 0-100 axis. The heart-rate
    /// TRIMP of the session itself stays in (it is small for lifting), so the result never drops.
    static func adjusted(effort: Double?, credit: Double, denominator: Double) -> Double? {
        guard credit > 0, denominator > 1 else { return effort }
        let base = max(effort ?? 0, 0)
        let hrTrimp = exp(base / StrainScorer.maxStrain * log(denominator)) - 1
        return min(StrainScorer.trimpToStrain(hrTrimp + credit, denominator: denominator), StrainScorer.maxStrain)
    }

    static func creditByDay(_ sessions: [Session], boostUntil: Int) -> [String: Double] {
        var out: [String: Double] = [:]
        for s in sessions {
            let key = Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(s.startTs)))
            out[key, default: 0] += credit(s, boostUntil: boostUntil)
        }
        return out
    }

    // MARK: - Loading

    /// End of the comeback window, seeding it on first use.
    static func boostUntil(now: Int, defaults: UserDefaults = .standard) -> Int {
        if defaults.object(forKey: boostUntilKey) == nil {
            defaults.set(now + boostDays * 86_400, forKey: boostUntilKey)
        }
        return defaults.integer(forKey: boostUntilKey)
    }

    /// Reads the strength workouts and their Lift Log ratings and replaces `current`.
    @MainActor
    @discardableResult
    static func refresh(repo: Repository) async -> Resolver {
        let now = Int(Date().timeIntervalSince1970)
        let until = boostUntil(now: now)
        let rows = await repo.workoutRows(days: windowDays).filter { isStrength(sport: $0.sport, source: $0.source) }
        var rpeByStart: [Int: Double] = [:]
        if !rows.isEmpty, let store = await repo.storeHandle() {
            let lifts = (try? await store.liftSessions(deviceId: repo.deviceId,
                                                       fromTs: now - windowDays * 86_400, toTs: now + 86_400)) ?? []
            for l in lifts { if let rpe = l.sessionRpe, rpe > 0 { rpeByStart[l.startTs] = rpe } }
        }
        let sessions = rows.map { r in
            Session(startTs: r.startTs,
                    minutes: (r.durationS ?? Double(r.endTs - r.startTs)) / 60.0,
                    rpe: rpeByStart[r.startTs])
        }
        // Same key `ProfileStore.sex` persists under; only Banister's denominator depends on it.
        let sex = UserDefaults.standard.string(forKey: "profile.sex") ?? "male"
        let next = Resolver(creditByDay: creditByDay(sessions, boostUntil: until),
                            denominator: StrainScorer.logMapDenominator(method: PuffinExperiment.effortMethod, sex: sex),
                            boostUntil: until)
        if next != current { current = next }
        return next
    }
}
#endif
