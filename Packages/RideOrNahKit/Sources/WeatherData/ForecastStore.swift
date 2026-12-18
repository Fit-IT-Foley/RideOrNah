import Foundation
import VerdictEngine

/// Why a forecast is wanted. Each purpose reuses cached data for a different length of time.
public enum RefreshPurpose: String, Sendable, CaseIterable {
    /// The app opening, coming back to the foreground, or staying on screen.
    case foreground
    /// A background refresh, such as before the morning notification.
    case background
    /// A widget building its timeline.
    case widget
    /// The rider asked, for example by pulling to refresh.
    case manual

    /// Cached forecasts younger than this are used instead of fetching.
    public var reuseInterval: TimeInterval {
        switch self {
        case .foreground: 30 * 60
        case .background, .widget: 2 * 60 * 60
        case .manual: 15 * 60
        }
    }
}

public enum ForecastOutcome: Sendable, Equatable {
    case complete
    /// A manual refresh found nothing old enough to refetch.
    case alreadyCurrent
    /// Some points failed; their cached data, if any, is used.
    case partial(failed: [SamplePosition])
    case offline
    case serviceUnavailable
    case notAuthorized
    /// The daily request budget ran out; cached data is used until tomorrow.
    case budgetLimited
}

/// The forecasts for one evaluation location and radius, ready for the verdict engine.
public struct ForecastSnapshot: Sendable, Equatable {
    /// One per sample point; a point with no data at all has no hours.
    public var samples: [SampleForecast]
    public var sun: [DaySun]
    public var alerts: [AlertInfo]
    /// Points with data whose source offers no alerts.
    public var alertsUnavailable: [SamplePosition]
    /// The oldest fetch time among the samples used; nil when there's no data.
    public var fetchedAt: Date?
    public var outcome: ForecastOutcome
    /// Network requests made for this snapshot.
    public var networkRequests: Int

    /// Engine input for this snapshot, or nil when there's no forecast at all.
    public func evaluationInput(profile: ProfileSnapshot, now: Date, calendar: Calendar) -> EvaluationInput? {
        guard let fetchedAt else { return nil }
        return EvaluationInput(
            now: now, calendar: calendar, profile: profile, samples: samples, alerts: alerts,
            alertsAvailable: alertsUnavailable.isEmpty, sun: sun, fetchedAt: fetchedAt)
    }
}

/// Decides between cache and network for every sample point, keeps to the daily budget, backs
/// off from a failing weather service, and fetches what's needed with a few requests in flight.
public actor ForecastStore {
    let provider: any WeatherProviding
    let cache: ForecastCache
    let budget: RequestBudget?
    let rest: ServiceRest?
    let calendar: Calendar
    let clock: @Sendable () -> Date
    let maxConcurrentRequests: Int

    public init(
        provider: any WeatherProviding, cache: ForecastCache, budget: RequestBudget?, rest: ServiceRest? = nil,
        calendar: Calendar, maxConcurrentRequests: Int = 4, clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.provider = provider
        self.cache = cache
        self.budget = budget
        self.rest = rest
        self.calendar = calendar
        self.maxConcurrentRequests = maxConcurrentRequests
        self.clock = clock
    }

    /// Hourly data from 12 hours before today through the end of the sixth day after today, so
    /// rain before the first ride window is known.
    public func requestRange(now: Date) -> (hours: DateInterval, days: DateInterval) {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 7, to: today)!
        return (
            DateInterval(start: today.addingTimeInterval(-12 * 3600), end: end), DateInterval(start: today, end: end)
        )
    }

    public func snapshot(center: GeoCoordinate, radius: Double, purpose: RefreshPurpose) async -> ForecastSnapshot {
        let now = clock()
        await cache.purge(now: now)
        let points = SampleLayout.points(center: center, radius: radius)

        var entries: [SamplePosition: CachedForecast] = [:]
        var stale: [SamplePoint] = []
        for point in points {
            let cached = await cache.read(point.coordinate)
            if let cached { entries[point.position] = cached }
            if cached.map({ now.timeIntervalSince($0.fetchedAt) >= purpose.reuseInterval }) ?? true {
                stale.append(point)
            }
        }

        var outcome = ForecastOutcome.complete
        if stale.isEmpty && purpose == .manual { outcome = .alreadyCurrent }

        // Fixtures make no requests, so they never rest, like they never use the budget.
        let rest = provider.makesNetworkRequests ? self.rest : nil
        let status = rest?.status(now: now) ?? .ready
        if case .resting(_, let reason) = status, purpose != .manual, !stale.isEmpty {
            return snapshot(points: points, entries: entries, outcome: Self.outcome(for: reason), requests: 0)
        }

        // Points are already ordered center first, so the budget and a first request on its own
        // both favour the evaluation location.
        let run = await fetch(stale, range: requestRange(now: now), firstAlone: status != .ready, now: now)
        var failures: [SamplePosition: WeatherSourceError] = [:]
        var delivered = false
        for (point, result) in run.results {
            switch result {
            case .success(let forecast):
                let entry = CachedForecast(fetchedAt: now, forecast: forecast)
                entries[point.position] = entry
                await cache.write(entry, for: point.coordinate)
                delivered = true
            case .failure(let error):
                failures[point.position] = error
            }
        }

        let errors = Set(failures.values)
        if run.budgetRanOut {
            outcome = .budgetLimited
        } else if !failures.isEmpty {
            if delivered {
                outcome = .partial(failed: (Array(failures.keys) + run.unsent.map(\.position)).sorted())
            } else {
                outcome = Self.outcome(for: Self.worst(errors))
            }
        }

        if let rest, !run.results.isEmpty {
            if delivered {
                rest.recordSuccess()
            } else if errors.contains(.notAuthorized) || errors.contains(.serviceUnavailable) {
                rest.recordFailure(Self.worst(errors), now: now)
            }
        }

        return snapshot(points: points, entries: entries, outcome: outcome, requests: run.sent)
    }

    /// What one refresh sent and got back.
    struct FetchRun {
        var results: [(SamplePoint, Result<PointForecast, WeatherSourceError>)] = []
        /// Points the refresh stopped before requesting.
        var unsent: [SamplePoint] = []
        var budgetRanOut = false
        /// Requests that went to the network.
        var sent = 0
    }

    /// Fetches `points` with up to `maxConcurrentRequests` in flight, reserving budget as each
    /// request starts. It starts nothing more after a failure that comes before any success, or
    /// after a failed first request when `firstAlone` sends that one by itself.
    func fetch(
        _ points: [SamplePoint], range: (hours: DateInterval, days: DateInterval), firstAlone: Bool, now: Date
    ) async -> FetchRun {
        let provider = self.provider
        let budget = provider.makesNetworkRequests ? self.budget : nil
        let calendar = self.calendar
        let counts = provider.makesNetworkRequests
        @Sendable func request(_ point: SamplePoint) async -> (SamplePoint, Result<PointForecast, WeatherSourceError>) {
            do throws(WeatherSourceError) {
                let forecast = try await provider.forecast(at: point.coordinate, hours: range.hours, days: range.days)
                return (point, .success(forecast))
            } catch {
                return (point, .failure(error))
            }
        }
        func reserve() -> Bool { (budget?.reserve(1, now: now, calendar: calendar) ?? 1) == 1 }

        var run = FetchRun()
        var pending = points[...]
        if firstAlone, let first = pending.first {
            guard reserve() else {
                run.budgetRanOut = true
                return run
            }
            pending.removeFirst()
            let result = await request(first)
            run.results.append(result)
            if counts { run.sent += 1 }
            if case .failure = result.1 {
                run.unsent = Array(pending)
                return run
            }
        }

        let remaining = pending
        let alreadyDelivered = !run.results.isEmpty
        let parallel = await withTaskGroup(
            of: (SamplePoint, Result<PointForecast, WeatherSourceError>).self
        ) { group in
            var pending = remaining
            var run = FetchRun()
            var delivered = alreadyDelivered
            var stopped = false
            func startNext() {
                guard !stopped, let point = pending.first else { return }
                guard reserve() else {
                    run.budgetRanOut = true
                    stopped = true
                    return
                }
                pending.removeFirst()
                if counts { run.sent += 1 }
                group.addTask { await request(point) }
            }
            for _ in 0..<maxConcurrentRequests { startNext() }
            for await result in group {
                run.results.append(result)
                switch result.1 {
                case .success: delivered = true
                case .failure: if !delivered { stopped = true }
                }
                startNext()
            }
            run.unsent = Array(pending)
            return run
        }
        run.results = (run.results + parallel.results).sorted { $0.0.position < $1.0.position }
        run.unsent = parallel.unsent
        run.budgetRanOut = parallel.budgetRanOut
        run.sent += parallel.sent
        return run
    }

    /// The failure that speaks for a refresh: a refusal outranks an outage, which outranks offline.
    static func worst(_ errors: Set<WeatherSourceError>) -> WeatherSourceError {
        errors.contains(.notAuthorized)
            ? .notAuthorized : errors.contains(.serviceUnavailable) ? .serviceUnavailable : .offline
    }

    static func outcome(for reason: WeatherSourceError) -> ForecastOutcome {
        switch reason {
        case .offline: .offline
        case .serviceUnavailable: .serviceUnavailable
        case .notAuthorized: .notAuthorized
        }
    }

    func snapshot(
        points: [SamplePoint], entries: [SamplePosition: CachedForecast], outcome: ForecastOutcome, requests: Int
    )
        -> ForecastSnapshot
    {
        let samples = points.map {
            SampleForecast(
                position: $0.position, hours: entries[$0.position]?.forecast.hours ?? [],
                now: entries[$0.position]?.forecast.now)
        }

        var alertPositions: [PointAlert: Set<SamplePosition>] = [:]
        var alertOrder: [PointAlert] = []
        var unavailable: [SamplePosition] = []
        for point in points {
            guard let entry = entries[point.position] else { continue }
            guard let alerts = entry.forecast.alerts else {
                unavailable.append(point.position)
                continue
            }
            for alert in alerts {
                if alertPositions[alert] == nil { alertOrder.append(alert) }
                alertPositions[alert, default: []].insert(point.position)
            }
        }
        let alerts = alertOrder.map { alert in
            AlertInfo(
                name: alert.name, severity: alert.severity, positions: alertPositions[alert] ?? [], active: alert.active
            )
        }

        return ForecastSnapshot(
            samples: samples,
            sun: entries[.center]?.forecast.days ?? entries.values.first?.forecast.days ?? [],
            alerts: alerts, alertsUnavailable: unavailable,
            fetchedAt: entries.values.filter { !$0.forecast.hours.isEmpty }.map(\.fetchedAt).min(),
            outcome: outcome, networkRequests: requests)
    }
}
