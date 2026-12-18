import Foundation
import Testing
import WeatherData

@testable import LiveRain

extension RainCheck {
    var listing: RainListing? {
        if case .frames(let listing, _) = self { return listing }
        return nil
    }

    var isOld: Bool {
        if case .frames(_, let old) = self { return old }
        return false
    }
}

struct LoaderTests {
    // Scenario: live-rain: Live radar in Alaska
    @Test("Live radar in Alaska")
    func liveRadarInAlaska() async {
        let rig = Rig(at: Places.anchorage)
        let check = await rig.loader.check(at: Places.anchorage)
        #expect(check.listing?.service == .mrms)
        #expect(check.listing?.service.credit == "Radar: NOAA National Weather Service (MRMS)")
        #expect(rig.fixture.requests(to: .iem).isEmpty && rig.fixture.requests(to: .geomet).isEmpty)
    }

    // Scenario: live-rain: Live radar in Canada
    @Test("Live radar in Canada")
    func liveRadarInCanada() async {
        let rig = Rig(at: Places.toronto)
        let check = await rig.loader.check(at: Places.toronto)
        #expect(check.listing?.service == .geomet)
        #expect(check.listing?.service.credit.hasPrefix("Contains information licenced under") == true)
        #expect(rig.fixture.requests(to: .iem).isEmpty)
    }

    // Scenario: live-rain: Live radar outside North America
    @Test("Live radar outside North America")
    func liveRadarOutsideNorthAmerica() async {
        let rig = Rig(at: Places.london)
        #expect(await rig.loader.check(at: Places.london) == .notCovered)
        #expect(rig.fixture.requested.isEmpty)
    }

    // Scenario: live-rain: Silent switch in Canada
    @Test("Silent switch in Canada")
    func silentSwitchInCanada() async {
        let rig = Rig(at: Places.toronto)
        rig.fixture.setHealth(.timeout, for: .geomet)
        rig.fixture.setHealth(.up(newestAge: 4 * 60), for: .mrms)
        let check = await rig.loader.check(at: Places.toronto)
        #expect(check.listing?.service == .mrms)
        #expect(!check.isOld)
        let newest = try? #require(check.listing?.newest)
        #expect(newest.map { rig.clock.now.timeIntervalSince($0) <= 10 * 60 } == true)
    }

    // Scenario: live-rain: Late frames in the US
    @Test("Late frames in the US")
    func lateFramesInTheUS() async {
        let rig = Rig(at: Places.denver)
        rig.fixture.setHealth(.up(newestAge: 40 * 60), for: .iem)
        rig.fixture.setHealth(.status(500), for: .geomet)
        rig.fixture.setHealth(.up(newestAge: 4 * 60), for: .mrms)
        let check = await rig.loader.check(at: Places.denver)
        #expect(check.listing?.service == .mrms)
        #expect(!check.isOld)
    }

    // Scenario: live-rain: First rain service back
    @Test("First rain service back")
    func firstRainServiceBack() async {
        let rig = Rig(at: Places.denver, now: Times.at(14, 0))
        rig.fixture.setHealth(.status(503), for: .iem)
        rig.fixture.setHealth(.status(503), for: .geomet)
        #expect(await rig.loader.check(at: Places.denver).listing?.service == .mrms)
        rig.fixture.setHealth(.up(newestAge: 5 * 60), for: .iem)
        rig.clock.set(Times.at(14, 2, 30))
        let check = await rig.loader.check(at: Places.denver)
        #expect(check.listing?.service == .iem)
        let mrmsBefore = rig.fixture.requests(to: .mrms).count
        let newest = check.listing!.newest!
        _ = await rig.loader.tiles(Rig.tiles(), frame: newest, service: .iem)
        #expect(rig.fixture.requests(to: .mrms).count == mrmsBefore)
        #expect(!rig.fixture.requests(to: .iem, tilesOnly: true).isEmpty)
    }

    // Scenario: live-rain: Failed rain service rests
    @Test("Failed rain service rests")
    func failedRainServiceRests() async {
        let rig = Rig(at: Places.denver, now: Times.at(14, 0))
        rig.fixture.setHealth(.status(503), for: .iem)
        _ = await rig.loader.check(at: Places.denver)
        // The 503 was asked twice: the request and its one retry.
        #expect(rig.fixture.requests(to: .iem).count == 2)
        rig.fixture.setHealth(.up(newestAge: 5 * 60), for: .iem)
        for second in [30, 60, 119] {
            rig.clock.set(Times.at(14, 0).addingTimeInterval(TimeInterval(second)))
            #expect(await rig.loader.check(at: Places.denver).listing?.service == .geomet)
        }
        #expect(rig.fixture.requests(to: .iem).count == 2)
        rig.clock.set(Times.at(14, 2))
        #expect(await rig.loader.check(at: Places.denver).listing?.service == .iem)
    }

    // Scenario: live-rain: One slow answer isn't a failure
    @Test("One slow answer isn't a failure")
    func oneSlowAnswerIsntAFailure() async throws {
        let rig = Rig(at: Places.denver)
        rig.fixture.blip(.iem)
        let check = await rig.loader.check(at: Places.denver)
        #expect(check.listing?.service == .iem)
        #expect(!check.isOld)
        #expect(await !rig.loader.isResting(.iem))
        #expect(rig.fixture.requests(to: .geomet).isEmpty)
        // A tile that times out once loads on its retry.
        let newest = try #require(check.listing?.newest)
        rig.fixture.blip(.iem)
        let load = await rig.loader.tiles(Rig.tiles(), frame: newest, service: .iem)
        #expect(load.tiles.count == Rig.tiles().count)
        #expect(!load.failed)
        #expect(await !rig.loader.isResting(.iem))
    }

    // Scenario: live-rain: Rain service limiting the app
    @Test("Rain service limiting the app")
    func rainServiceLimitingTheApp() async {
        let rig = Rig(at: Places.denver, now: Times.at(14, 0))
        rig.fixture.setHealth(.status(429), for: .iem)
        #expect(await rig.loader.check(at: Places.denver).listing?.service == .geomet)
        // A 429 isn't retried.
        #expect(rig.fixture.requests(to: .iem).count == 1)
        rig.fixture.setHealth(.up(newestAge: 5 * 60), for: .iem)
        rig.clock.set(Times.at(14, 14, 59))
        #expect(await rig.loader.check(at: Places.denver).listing?.service == .geomet)
        #expect(rig.fixture.requests(to: .iem).count == 1)
        rig.clock.set(Times.at(14, 15))
        #expect(await rig.loader.check(at: Places.denver).listing?.service == .iem)
    }

    @Test func failingTilesRestTheirService() async throws {
        let rig = Rig(at: Places.denver)
        rig.fixture.setHealth(.tilesFail(newestAge: 5 * 60), for: .iem)
        let check = await rig.loader.check(at: Places.denver)
        let newest = try #require(check.listing?.newest)
        #expect(check.listing?.service == .iem)
        let load = await rig.loader.tiles(Rig.tiles(), frame: newest, service: .iem)
        #expect(load.failed)
        // The first tile and its retry, then no more while the service rests.
        #expect(rig.fixture.requests(to: .iem, tilesOnly: true).count == 2)
        #expect(await rig.loader.check(at: Places.denver).listing?.service == .geomet)
    }

    @Test func retryAfterLongerThanTheRestIsHonoured() async {
        final class RetryLater: RainFetching, @unchecked Sendable {
            func data(from url: URL) async throws -> (Data, HTTPURLResponse) {
                (
                    Data(),
                    HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: ["Retry-After": "1800"])!
                )
            }
        }
        let clock = TestClock(Times.at(14, 0))
        let loader = RainLoader(
            fetcher: RetryLater(), cache: RainTileCache(directory: FileManager.default.temporaryDirectory),
            budget: RainTileBudget(suiteName: "rain-tests-\(UUID().uuidString)"), calendar: Times.utc,
            clock: clock.function)
        #expect(await loader.check(at: Places.anchorage) == .failing)
        clock.set(Times.at(14, 20))
        #expect(await loader.isResting(.mrms))
        clock.set(Times.at(14, 30))
        #expect(await !loader.isResting(.mrms))
    }

    // Scenario: live-rain: Offline is not a rain service failure
    @Test("Offline is not a rain service failure")
    func offlineIsNotARainServiceFailure() async {
        let rig = Rig(.offline, at: Places.denver)
        #expect(await rig.loader.check(at: Places.denver) == .offline)
        for service in RainService.allCases { #expect(await !rig.loader.isResting(service)) }
        for service in RainService.allCases { rig.fixture.setHealth(.up(newestAge: 5 * 60), for: service) }
        rig.clock.advance(minutes: 1)
        #expect(await rig.loader.check(at: Places.denver).listing?.service == .iem)
    }

    // Scenario: live-rain: Every rain service failing
    @Test("Every rain service failing")
    func everyRainServiceFailing() async {
        let rig = Rig(at: Places.toronto)
        rig.fixture.setHealth(.status(500), for: .geomet)
        rig.fixture.setHealth(.timeout, for: .mrms)
        #expect(await rig.loader.check(at: Places.toronto) == .failing)
        // The next check, after the 2-minute rest, tries again.
        rig.fixture.setHealth(.up(newestAge: 5 * 60), for: .geomet)
        rig.clock.advance(minutes: 2)
        #expect(await rig.loader.check(at: Places.toronto).listing?.service == .geomet)
    }

    // Scenario: live-rain: Frame without a known time
    @Test("Frame without a known time")
    func frameWithoutAKnownTime() async {
        final class NoTimes: RainFetching, @unchecked Sendable {
            let inner: RainFixture
            init(_ inner: RainFixture) { self.inner = inner }
            func data(from url: URL) async throws -> (Data, HTTPURLResponse) {
                if url.host() == RainService.iem.host && !RainFixture.isTile(url) {
                    return (Data(#"{"meta": {"product": "N0Q"}}"#.utf8), RainFixture.response(url, 200))
                }
                return try await inner.data(from: url)
            }
        }
        let rig = Rig(at: Places.denver)
        let loader = RainLoader(
            fetcher: NoTimes(rig.fixture), cache: rig.cache, budget: rig.budget, calendar: Times.utc,
            clock: rig.clock.function)
        let check = await loader.check(at: Places.denver)
        #expect(check.listing?.service == .geomet)
        #expect(await loader.isResting(.iem))
        #expect(rig.fixture.requests(to: .iem, tilesOnly: true).isEmpty)
    }

    @Test func oldFramesAreKeptWhileEveryServiceRests() async {
        let rig = Rig(.old, at: Places.denver)
        let first = await rig.loader.check(at: Places.denver)
        #expect(first.isOld)
        let age = first.listing.map { rig.clock.now.timeIntervalSince($0.newest!) }
        #expect(age.map { abs($0 - 45 * 60) < 1 } == true)
        rig.clock.advance(minutes: 1)
        let second = await rig.loader.check(at: Places.denver)
        #expect(second.isOld)
        #expect(second.listing == first.listing)
    }

    // MARK: Tiles

    // Scenario: live-rain: Live radar opens on the newest frame
    @Test("Live radar opens on the newest frame")
    func liveRadarOpensOnTheNewestFrame() async throws {
        let rig = Rig(now: Times.at(14, 20))
        let listing = try #require(await rig.loader.check(at: Places.denver).listing)
        #expect(listing.newest == Times.at(14, 15))
        let load = await rig.loader.tiles(Rig.tiles(), frame: listing.newest!, service: listing.service)
        #expect(!load.tiles.isEmpty)
        let tileURLs = rig.fixture.tileRequests()
        #expect(tileURLs.count == Rig.tiles().count)
        #expect(tileURLs.allSatisfy { $0.path().contains("USCOMP-N0Q-202606081415") })
    }

    // Scenario: live-rain: Playing the last hour
    @Test("Playing the last hour")
    func playingTheLastHour() async throws {
        let rig = Rig(now: Times.at(14, 20))
        let listing = try #require(await rig.loader.check(at: Places.denver).listing)
        // Every 15 minutes, the default step.
        let stops = listing.stops(every: 15 * 60)
        #expect(stops.map(\.time) == [15, 30, 45].map { Times.at(13, $0) } + [Times.at(14, 0), Times.at(14, 15)])
        for stop in stops {
            _ = await rig.loader.tiles(Rig.tiles(), frame: try #require(stop.frame), service: listing.service)
        }
        let stamps = Set(
            rig.fixture.tileRequests().compactMap { url in
                url.path().split(separator: "/").first { $0.hasPrefix("ridge::") }
            })
        #expect(stamps.count == 5)
        #expect(rig.fixture.tileRequests().count == 5 * Rig.tiles().count)
    }

    // Scenario: live-rain: Playing the loop again
    @Test("Playing the loop again")
    func playingTheLoopAgain() async throws {
        let rig = Rig(now: Times.at(14, 20))
        let listing = try #require(await rig.loader.check(at: Places.denver).listing)
        for stop in listing.stops(every: 15 * 60) {
            _ = await rig.loader.tiles(Rig.tiles(), frame: try #require(stop.frame), service: listing.service)
        }
        let before = rig.fixture.tileRequests().count
        var requested = 0
        for stop in listing.stops(every: 15 * 60) {
            requested += await rig.loader.tiles(Rig.tiles(), frame: stop.frame!, service: listing.service).requested
        }
        #expect(requested == 0)
        #expect(rig.fixture.tileRequests().count == before)
        // A new loader over the same cache (a relaunch) reads from disk, not the network.
        let relaunched = RainLoader(
            fetcher: rig.fixture, cache: rig.cache, budget: rig.budget, calendar: Times.utc, clock: rig.clock.function)
        let again = await relaunched.tiles(Rig.tiles(), frame: listing.newest!, service: listing.service)
        #expect(again.requested == 0 && again.tiles.count == Rig.tiles().count)
    }

    // Scenario: live-rain: Rain budget spent
    @Test("Rain budget spent")
    func rainBudgetSpent() async throws {
        let rig = Rig(now: Times.at(14, 20))
        rig.budget.spendAll(now: rig.clock.now, calendar: Times.utc)
        let listing = try #require(await rig.loader.check(at: Places.denver).listing)
        let load = await rig.loader.tiles(Rig.tiles(), frame: listing.newest!, service: listing.service)
        #expect(load.budgetSpent)
        #expect(load.requested == 0)
        #expect(rig.fixture.tileRequests().isEmpty)
        // At midnight the budget renews.
        rig.clock.set(Times.utc.date(byAdding: .day, value: 1, to: Times.at(0, 1))!)
        #expect(rig.budget.remaining(now: rig.clock.now, calendar: Times.utc) == RainTileBudget.dailyLimit)
    }

    @Test func theBudgetStopsAtTwoThousand() {
        let budget = RainTileBudget(suiteName: "rain-tests-\(UUID().uuidString)")
        let now = Times.at(14)
        var granted = 0
        while budget.reserve(now: now, calendar: Times.utc) { granted += 1 }
        #expect(granted == 2_000)
    }

    // Scenario: live-rain: Rain budget and forecasts
    @Test("Rain budget and forecasts")
    func rainBudgetAndForecasts() {
        let suite = "rain-tests-\(UUID().uuidString)"
        let now = Times.at(14)
        RainTileBudget(suiteName: suite).spendAll(now: now, calendar: Times.utc)
        let forecasts = RequestBudget(suiteName: suite)
        #expect(forecasts.remaining(now: now, calendar: Times.utc) == RequestBudget.dailyLimit)
        #expect(forecasts.reserve(3, now: now, calendar: Times.utc) == 3)
    }

    // Scenario: live-rain: Old rain tiles deleted
    @Test("Old rain tiles deleted")
    func oldRainTilesDeleted() {
        let cache = RainTileCache(
            directory: FileManager.default.temporaryDirectory.appending(path: "RainTests-\(UUID().uuidString)"))
        let old = Times.at(12, 5)
        let recent = Times.at(12, 30)
        cache.store(Data([1]), .iem, frame: old, tile: TileID(z: 8, x: 1, y: 1))
        cache.store(Data([2]), .iem, frame: recent, tile: TileID(z: 8, x: 1, y: 1))
        cache.purge(now: Times.at(14, 15))
        #expect(!cache.contains(.iem, frame: old))
        #expect(cache.contains(.iem, frame: recent))
        #expect(cache.load(.iem, frame: recent, tile: TileID(z: 8, x: 1, y: 1)) == Data([2]))
    }

    @Test func offlineTilesComeFromTheCache() async throws {
        let rig = Rig(now: Times.at(14, 20))
        let listing = try #require(await rig.loader.check(at: Places.denver).listing)
        _ = await rig.loader.tiles(Rig.tiles(), frame: listing.newest!, service: listing.service)
        for service in RainService.allCases { rig.fixture.setHealth(.offline, for: service) }
        let relaunched = RainLoader(
            fetcher: rig.fixture, cache: rig.cache, budget: rig.budget, calendar: Times.utc, clock: rig.clock.function)
        #expect(await relaunched.check(at: Places.denver) == .offline)
        let load = await relaunched.tiles(Rig.tiles(), frame: listing.newest!, service: listing.service)
        #expect(load.tiles.count == Rig.tiles().count && !load.offline)
    }
}
