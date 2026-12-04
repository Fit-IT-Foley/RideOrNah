import Foundation

/// Keeps the app and its extensions from asking a failing weather service again too soon, shared
/// through app-group defaults like `RequestBudget`. Each failed refresh in a row doubles the rest,
/// from 15 minutes up to 2 hours, so a long outage costs a request every couple of hours instead
/// of the whole daily budget.
public struct ServiceRest: Sendable {
    public enum Status: Sendable, Equatable {
        /// No recent failure: fetch as usual.
        case ready
        /// Send nothing until `until`, except a single request when the rider asks.
        case resting(until: Date, reason: WeatherSourceError)
        /// The rest is over but nothing has succeeded since: send one request before the others.
        case probeFirst(reason: WeatherSourceError)
    }

    public static let firstRest: TimeInterval = 15 * 60
    public static let longestRest: TimeInterval = 2 * 60 * 60
    /// A rest ending further ahead than this is treated as over, so a clock change can't strand
    /// the app in one.
    static let implausibleRest: TimeInterval = 24 * 60 * 60
    static let untilKey = "weather.rest.until"
    static let reasonKey = "weather.rest.reason"
    static let streakKey = "weather.rest.streak"

    /// The app-group suite, or nil for the standard defaults (tests, previews).
    public let suiteName: String?

    public init(suiteName: String?) {
        self.suiteName = suiteName
    }

    public func status(now: Date) -> Status {
        let defaults = self.defaults
        guard let until = defaults.object(forKey: Self.untilKey) as? Date,
            let reason = defaults.string(forKey: Self.reasonKey).flatMap(Self.error(named:))
        else { return .ready }
        if now < until && until.timeIntervalSince(now) <= Self.implausibleRest {
            return .resting(until: until, reason: reason)
        }
        return .probeFirst(reason: reason)
    }

    public func isResting(now: Date) -> Bool {
        if case .resting = status(now: now) { true } else { false }
    }

    /// Starts the next rest after a refresh that delivered nothing because of `reason`. A later
    /// `retryAfter` from the service wins over the computed rest.
    public func recordFailure(_ reason: WeatherSourceError, now: Date, retryAfter: Date? = nil) {
        let defaults = self.defaults
        let streak = defaults.integer(forKey: Self.streakKey) + 1
        let length = min(Self.firstRest * pow(2, Double(streak - 1)), Self.longestRest)
        let until = max(now.addingTimeInterval(length), retryAfter ?? .distantPast)
        defaults.set(until, forKey: Self.untilKey)
        defaults.set(Self.name(of: reason), forKey: Self.reasonKey)
        defaults.set(streak, forKey: Self.streakKey)
    }

    /// Ends any rest and its doubling.
    public func recordSuccess() {
        let defaults = self.defaults
        for key in [Self.untilKey, Self.reasonKey, Self.streakKey] { defaults.removeObject(forKey: key) }
    }

    var defaults: UserDefaults { suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard }

    static func name(of error: WeatherSourceError) -> String {
        switch error {
        case .offline: "offline"
        case .serviceUnavailable: "serviceUnavailable"
        case .notAuthorized: "notAuthorized"
        }
    }

    static func error(named name: String) -> WeatherSourceError? {
        switch name {
        case "offline": .offline
        case "serviceUnavailable": .serviceUnavailable
        case "notAuthorized": .notAuthorized
        default: nil
        }
    }
}
