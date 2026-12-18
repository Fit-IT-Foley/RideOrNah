import Foundation
import WeatherData

/// Fetches one URL. The app's implementation sends no cookies and the app's User-Agent.
public protocol RainFetching: Sendable {
    func data(from url: URL) async throws -> (Data, HTTPURLResponse)
}

/// The frames one service offers, newest first.
public struct RainListing: Sendable, Equatable {
    public var service: RainService
    public var frames: [Date]

    public init(service: RainService, frames: [Date]) {
        self.service = service
        self.frames = frames
    }

    public var newest: Date? { frames.first }

    /// The newest frame observed at or before `time`, allowing a minute for services whose
    /// frames don't land on the 5-minute marks.
    public func frame(atOrBefore time: Date) -> Date? {
        frames.first { $0 <= time.addingTimeInterval(60) }
    }

    /// How often the services publish a frame.
    public static let frameInterval: TimeInterval = 5 * 60

    /// The stops of the last hour `step` apart, oldest first: the newest frame minus 60 minutes,
    /// then every `step` up to the newest, each mapped to the frame it shows (nil when the
    /// service has none that old). Every 15 minutes gives 5 stops, every hour 2.
    public func stops(every step: TimeInterval) -> [(time: Date, frame: Date?)] {
        guard let newest, step > 0 else { return [] }
        let count = Int((3600 / step).rounded(.down))
        return (0...count).reversed().map { index in
            let time = newest.addingTimeInterval(-Double(index) * step)
            return (time, frame(atOrBefore: time))
        }
    }

    /// The frames storm paths follow cells through: the last 30 minutes, every 5 minutes, newest
    /// first, whatever step the timeline uses.
    public var pathFrames: [Date] {
        stops(every: Self.frameInterval).suffix(7).reversed().compactMap(\.frame)
    }
}

/// What a check for frames found.
public enum RainCheck: Sendable, Equatable {
    /// No service covers the evaluation location.
    case notCovered
    /// A service's frames. `isOld` when even the newest is more than 30 minutes old.
    case frames(RainListing, isOld: Bool)
    /// The device is offline. No service was marked as failing.
    case offline
    /// Every service covering the location is failing or resting.
    case failing
}

/// The tiles of one frame a load could get, and what stopped the rest.
public struct RainTileLoad: Sendable, Equatable {
    public var tiles: [TileID: RainTile] = [:]
    /// Tiles that went to the network (cache hits don't count).
    public var requested = 0
    public var budgetSpent = false
    public var offline = false
    public var failed = false
}

/// Ties the services, cache, budget and rest together. Never fetches on its own: the app calls
/// it while the Radar shows rain.
public actor RainLoader {
    public static let freshFor: TimeInterval = 30 * 60
    /// How long a failed service gets no requests.
    public static let restFor: TimeInterval = 2 * 60
    /// How long a service that limits the app's requests (429) gets none, unless it says longer.
    public static let backOffFor: TimeInterval = 15 * 60

    let fetcher: any RainFetching
    let cache: RainTileCache
    let budget: RainTileBudget
    let calendar: Calendar
    let clock: @Sendable () -> Date
    let coverage: @Sendable (GeoCoordinate) -> [RainService]
    /// When each failed service may be asked again.
    private var restingUntil: [RainService: Date] = [:]
    /// The freshest old listing seen, kept while it's under 2 hours old.
    private var lastOld: RainListing?
    /// Decoded tiles, so playing the loop doesn't decode the same PNG twice.
    private var decoded: [String: RainTile] = [:]

    public init(
        fetcher: any RainFetching, cache: RainTileCache, budget: RainTileBudget, calendar: Calendar,
        clock: @escaping @Sendable () -> Date,
        coverage: @escaping @Sendable (GeoCoordinate) -> [RainService] = RainCoverage.services(at:)
    ) {
        self.fetcher = fetcher
        self.cache = cache
        self.budget = budget
        self.calendar = calendar
        self.clock = clock
        self.coverage = coverage
    }

    public func isResting(_ service: RainService) -> Bool {
        restingUntil[service].map { clock() < $0 } ?? false
    }

    /// Asks each covering service for its frames, in order, and settles on the first with a
    /// frame from the last 30 minutes.
    public func check(at location: GeoCoordinate) async -> RainCheck {
        let services = coverage(location)
        guard !services.isEmpty else { return .notCovered }
        let now = clock()
        cache.purge(now: now)
        prune(now: now)
        var old: [RainListing] = []
        for service in services where !isResting(service) {
            do {
                let (data, response) = try await fetch(service.listingURL())
                guard (200..<300).contains(response.statusCode) else {
                    rest(service, response: response)
                    continue
                }
                let listing = RainListing(service: service, frames: try service.frames(fromListing: data))
                if let newest = listing.newest, now.timeIntervalSince(newest) <= Self.freshFor {
                    restingUntil[service] = nil
                    lastOld = nil
                    return .frames(listing, isOld: false)
                }
                old.append(listing)
                rest(service, response: nil)
            } catch let error as URLError where Self.offlineCodes.contains(error.code) {
                return .offline
            } catch {
                rest(service, response: nil)
            }
        }
        let candidates = (old + [lastOld].compactMap { $0 }).filter { listing in
            listing.newest.map { now.timeIntervalSince($0) <= RainTileCache.lifetime } ?? false
        }
        guard let freshest = candidates.max(by: { ($0.newest ?? .distantPast) < ($1.newest ?? .distantPast) }) else {
            return .failing
        }
        lastOld = freshest
        return .frames(freshest, isOld: true)
    }

    /// One frame's tiles: from the cache first, then the network while the budget lasts.
    public func tiles(_ tiles: [TileID], frame: Date, service: RainService) async -> RainTileLoad {
        var load = RainTileLoad()
        for tile in tiles {
            if Task.isCancelled { break }
            let key = "\(service.rawValue)/\(Int(frame.timeIntervalSince1970))/\(tile)"
            if let tile = decoded[key] {
                load.tiles[tile.tile] = tile
                continue
            }
            if let data = cache.load(service, frame: frame, tile: tile),
                let rain = try? RainTile(tile: tile, png: data, service: service)
            {
                decoded[key] = rain
                load.tiles[tile] = rain
                continue
            }
            if load.offline || load.failed || isResting(service) { continue }
            guard budget.reserve(now: clock(), calendar: calendar) else {
                load.budgetSpent = true
                continue
            }
            load.requested += 1
            do {
                let (data, response) = try await fetch(service.tileURL(tile, frame: frame))
                guard (200..<300).contains(response.statusCode),
                    let rain = try? RainTile(tile: tile, png: data, service: service)
                else {
                    rest(service, response: response)
                    load.failed = true
                    continue
                }
                cache.store(data, service, frame: frame, tile: tile)
                decoded[key] = rain
                load.tiles[tile] = rain
            } catch let error as URLError where Self.offlineCodes.contains(error.code) {
                load.offline = true
            } catch is CancellationError {
                break
            } catch let error as URLError where error.code == .cancelled {
                break
            } catch {
                rest(service, response: nil)
                load.failed = true
            }
        }
        return load
    }

    /// One request, asked a second time when the first times out, can't connect or gets a server
    /// error, so one slow answer doesn't fail a service. Offline and cancelled requests aren't retried.
    func fetch(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await fetcher.data(from: url)
            guard (500..<600).contains(response.statusCode), response.value(forHTTPHeaderField: "Retry-After") == nil
            else { return (data, response) }
        } catch let error as URLError
            where !Self.offlineCodes.contains(error.code) && error.code != .cancelled && !Task.isCancelled
        {}
        return try await fetcher.data(from: url)
    }

    func rest(_ service: RainService, response: HTTPURLResponse?) {
        let retryAfter = response?.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 0
        let rest = response?.statusCode == 429 ? Self.backOffFor : Self.restFor
        restingUntil[service] = clock().addingTimeInterval(max(rest, retryAfter))
    }

    func prune(now: Date) {
        decoded = decoded.filter { key, _ in
            let parts = key.split(separator: "/")
            guard parts.count > 1, let seconds = Double(parts[1]) else { return false }
            return now.timeIntervalSince1970 - seconds <= RainTileCache.lifetime
        }
    }

    static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
    ]
}
