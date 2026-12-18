import Foundation

/// When the app, while on screen, should next refresh under the foreground rule: every 30
/// minutes, timed from the last fetch, or from the last attempt when that attempt brought no
/// fresh forecast (offline, WeatherKit resting, budget spent), so a failing service is asked at
/// most once per interval.
public enum ForegroundCadence {
    /// The same as the foreground reuse interval, so a timed refresh always finds the cache stale.
    public static var interval: TimeInterval { RefreshPurpose.foreground.reuseInterval }

    /// - Parameters:
    ///   - fetchedAt: when the forecast in hand was fetched (its oldest sample), or nil.
    ///   - lastAttempt: when the last refresh started, or nil when none has yet.
    ///   - now: the current time.
    /// - Returns: when the next on-screen refresh is due. With nothing fetched and nothing tried
    ///   yet, one interval from now, because the launch refresh is about to run on its own.
    public static func nextRefresh(fetchedAt: Date?, lastAttempt: Date?, now: Date) -> Date {
        if let fetchedAt {
            let fresh = fetchedAt.addingTimeInterval(interval)
            guard let lastAttempt, lastAttempt >= fresh else { return fresh }
            return lastAttempt.addingTimeInterval(interval)
        }
        return (lastAttempt ?? now).addingTimeInterval(interval)
    }
}
