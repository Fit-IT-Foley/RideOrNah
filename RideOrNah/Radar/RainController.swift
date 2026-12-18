import CoreGraphics
import Foundation
import LiveRain
import Observation
import Presentation
import RiderSettings
import WeatherData

/// The Radar's two views, their map layers, and everything Live radar loads. Rain is only ever
/// fetched while Radar is on screen in the foreground, and only in Live radar or with storm
/// paths on.
@Observable
final class RainController {
    /// The view on screen: the same two views the rider picks a default from in Settings.
    typealias Mode = RadarSettings.View

    struct Layers: Codable, Equatable {
        var areas: Bool
        var paths: Bool
    }

    static let defaultLayers: [Mode: Layers] = [
        .glance: Layers(areas: true, paths: false),
        .live: Layers(areas: false, paths: true),
    ]
    static let checkEvery: TimeInterval = 5 * 60
    /// While every service is failing: just past their rest, so the next check reaches them.
    static let checkWhileFailing: TimeInterval = RainLoader.restFor + 15
    static let frameStep: Duration = .milliseconds(400)
    static let hourStep: Duration = .milliseconds(650)

    private(set) var mode: Mode
    private(set) var layers: [Mode: Layers]
    private(set) var check: RainCheck?
    private(set) var listing: RainListing?
    /// Tiles loaded for each frame: the radius always, plus what the map shows.
    private(set) var tiles: [Date: [TileID: RainTile]] = [:]
    private(set) var tracks: [StormTrack] = []
    private(set) var placeNames: [String: String] = [:]
    private(set) var budgetSpent = false
    /// Live radar's stop, 0 (60 minutes back) to `latestStop` (newest).
    private(set) var stopIndex: Int
    /// How far apart Live radar's stops are, from Settings.
    private(set) var step: RadarSettings.Step
    /// The view Radar opens on, from Settings.
    private(set) var defaultMode: Mode
    private(set) var playback = RadarPlayback()
    /// The storm cell picked on the map or in Near you, by track id.
    var selectedCell: String?
    /// What Live radar says, rebuilt whenever what's loaded changes.
    private(set) var content: LiveRadarContent?

    private(set) var isOnScreen = false
    private(set) var isActive = true
    private(set) var isLocked = false
    private(set) var place: ResolvedLocation?
    private(set) var radius: RadiusPreset = .km40
    @ObservationIgnored private var visibleBounds: GeoBounds?
    @ObservationIgnored private var lastCheck: Date?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var player: Task<Void, Never>?
    @ObservationIgnored private var images: [String: CGImage] = [:]
    @ObservationIgnored private var loader: RainLoader?
    @ObservationIgnored private var loaderCenter: GeoCoordinate?
    @ObservationIgnored private var namesByPlace: [String: String] = [:]

    let defaults: UserDefaults
    let clock: @Sendable () -> Date
    let calendar: Calendar
    let units: () -> UnitSystem
    let namer: any PlaceNaming
    /// The live loader for every place, or a fixture's loader placed on the evaluation location.
    let makeLoader: (GeoCoordinate) -> RainLoader
    /// Set false by tests that step the controller themselves.
    var runsOnItsOwn = true

    /// Opens on the rider's default view, or on `opening` when a debug launch asks for one.
    init(
        defaults: UserDefaults, clock: @escaping @Sendable () -> Date, calendar: Calendar,
        units: @escaping () -> UnitSystem, namer: any PlaceNaming, settings: RadarSettings = RadarSettings(),
        opening: Mode? = nil, makeLoader: @escaping (GeoCoordinate) -> RainLoader
    ) {
        self.defaults = defaults
        self.clock = clock
        self.calendar = calendar
        self.units = units
        self.namer = namer
        self.makeLoader = makeLoader
        defaultMode = settings.defaultView
        step = settings.liveStep
        stopIndex = LiveRadarPresenter.latestIndex(settings.liveStep)
        mode = opening ?? settings.defaultView
        // The last view used was remembered here until the default moved to Settings.
        defaults.removeObject(forKey: "radar.view")
        var layers = Self.defaultLayers
        for mode in Mode.allCases {
            if let data = defaults.data(forKey: "radar.layers.\(mode.rawValue)"),
                let saved = try? JSONDecoder().decode(Layers.self, from: data)
            {
                layers[mode] = saved
            }
        }
        self.layers = layers
    }

    /// The live controller, or in debug builds the rain fixture from `-rainSource fixture
    /// -rainScenario <name>`.
    static func live(
        defaults: UserDefaults, forecast: ForecastController, settings: RadarSettings = RadarSettings()
    ) -> RainController {
        let calendar = forecast.calendar
        let clock = forecast.clock
        let units = { forecast.formatter.units }
        let cache = RainTileCache.standard()
        let budget = RainTileBudget(suiteName: nil)
        #if DEBUG
            let arguments = UserDefaults.standard
            // `-radarView glance` opens Radar on Quick glance this launch, whatever the default.
            let opening = arguments.string(forKey: "radarView").flatMap(Mode.init(rawValue:))
            if arguments.string(forKey: "rainSource") == "fixture" {
                let scenario =
                    arguments.string(forKey: "rainScenario").flatMap(RainFixture.Scenario.init(rawValue:)) ?? .storm
                let directory = FileManager.default.temporaryDirectory.appending(
                    path: "RainFixture-\(UUID().uuidString)")
                let suite = "rain-fixture-\(UUID().uuidString)"
                let budget = RainTileBudget(suiteName: suite)
                if scenario == .budgetSpent { budget.spendAll(now: clock(), calendar: calendar) }
                return RainController(
                    defaults: defaults, clock: clock, calendar: calendar, units: units, namer: NoPlaceNamer(),
                    settings: settings, opening: opening,
                    makeLoader: { center in
                        let fixture = RainFixture(scenario: scenario, center: center, clock: clock)
                        return RainLoader(
                            fetcher: fixture, cache: RainTileCache(directory: directory), budget: budget,
                            calendar: calendar, clock: clock, coverage: fixture.coverage)
                    })
            }
        #endif
        #if DEBUG
            let openingView = opening
        #else
            let openingView: Mode? = nil
        #endif
        let shared = RainLoader(
            fetcher: URLSessionRainFetcher(), cache: cache, budget: budget, calendar: calendar, clock: clock)
        return RainController(
            defaults: defaults, clock: clock, calendar: calendar, units: units, namer: MapPlaceNamer(),
            settings: settings, opening: openingView, makeLoader: { _ in shared })
    }

    // MARK: Choices

    func layers(for mode: Mode) -> Layers { layers[mode] ?? Self.defaultLayers[mode]! }

    var currentLayers: Layers { layers(for: mode) }

    /// Rain imagery is drawn in Live radar only; Quick glance draws storm paths at most.
    var drawsRain: Bool { mode == .live }

    /// The storm cells the map shows and lets the rider pick: those within the radius, as in
    /// Near you.
    var nearbyTracks: [StormTrack] {
        guard let place else { return [] }
        let reach = LiveRadarPresenter.reach(radius)
        return tracks.filter { place.coordinate.distance(to: $0.newest.centroid) <= reach }
    }

    /// Switches the view on screen. The default view stays as Settings has it.
    func setMode(_ mode: Mode) {
        guard mode != self.mode else { return }
        stopPlayback()
        self.mode = mode
        stopIndex = latestStop
        reconcile()
    }

    /// The rider's Radar choices from Settings: a new default view is shown at once, and a new
    /// step rebuilds the timeline on the newest frame.
    func apply(_ settings: RadarSettings) {
        if settings.liveStep != step {
            stopPlayback()
            step = settings.liveStep
            stopIndex = latestStop
            rebuild()
        }
        if settings.defaultView != defaultMode {
            defaultMode = settings.defaultView
            setMode(settings.defaultView)
        }
    }

    /// The newest frame's stop on Live radar's timeline.
    var latestStop: Int { LiveRadarPresenter.latestIndex(step) }

    func setLayers(_ layers: Layers, for mode: Mode) {
        self.layers[mode] = layers
        if let data = try? JSONEncoder().encode(layers) { defaults.set(data, forKey: "radar.layers.\(mode.rawValue)") }
        reconcile()
    }

    // MARK: What the screen tells us

    /// Radar is the selected tab.
    func setOnScreen(_ onScreen: Bool) {
        guard onScreen != isOnScreen else { return }
        isOnScreen = onScreen
        if !onScreen { stopPlayback() }
        reconcile()
    }

    /// The app is in the foreground.
    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        if !active { stopPlayback() }
        reconcile()
    }

    func update(place: ResolvedLocation?, radius: RadiusPreset, locked: Bool) {
        let moved = place?.coordinate != self.place?.coordinate || radius != self.radius
        isLocked = locked
        self.place = place
        self.radius = radius
        if moved || locked { reset() }
        reconcile()
    }

    /// The map's visible box, so tiles beyond the radius load as the rider pans.
    func setVisibleBounds(_ bounds: GeoBounds) {
        visibleBounds = bounds
        guard wantsRain, runsOnItsOwn, let frame = shownFrame else { return }
        Task { await self.load(frame: frame, display: true) }
    }

    /// Rain is wanted now: on screen, in the foreground, unlocked, somewhere, and showing rain or
    /// storm paths.
    var wantsRain: Bool {
        isOnScreen && isActive && !isLocked && place != nil && (mode == .live || currentLayers.paths)
    }

    func reconcile() {
        if wantsRain {
            if work == nil && runsOnItsOwn {
                work = Task { [weak self] in await self?.run() }
            }
        } else {
            work?.cancel()
            work = nil
            stopPlayback()
        }
    }

    func reset() {
        work?.cancel()
        work = nil
        stopPlayback()
        check = nil
        listing = nil
        tiles = [:]
        tracks = []
        images = [:]
        lastCheck = nil
        selectedCell = nil
        stopIndex = latestStop
        content = nil
    }

    // MARK: Loading

    private func run() async {
        while !Task.isCancelled {
            await step()
            let wait = lastCheck.map { $0.addingTimeInterval(checkInterval).timeIntervalSince(clock()) } ?? 0
            try? await Task.sleep(for: .seconds(max(wait, 5)))
        }
    }

    /// One pass: check for frames when one is due, then load what the screen needs.
    func step() async {
        guard wantsRain, let place else { return }
        let now = clock()
        if lastCheck.map({ now.timeIntervalSince($0) >= checkInterval }) ?? true {
            let loader = loader(for: place.coordinate)
            let result = await loader.check(at: place.coordinate)
            guard !Task.isCancelled, wantsRain else { return }
            lastCheck = now
            check = result
            switch result {
            case .frames(let listing, _):
                if listing != self.listing {
                    self.listing = listing
                    if stopIndex == latestStop || !playback.isPlaying { stopIndex = latestStop }
                }
            case .notCovered:
                listing = nil
            case .offline, .failing:
                break
            }
            rebuild()
        }
        guard let listing, let newest = listing.newest else { return }
        await load(frame: newest, display: true)
        if currentLayers.paths {
            for frame in listing.pathFrames {
                guard !Task.isCancelled, wantsRain else { break }
                await load(frame: frame, display: false)
            }
        }
        if let frame = shownFrame { await load(frame: frame, display: true) }
        await nameCells()
    }

    /// How long after a check the next one is due.
    var checkInterval: TimeInterval { check == .failing ? Self.checkWhileFailing : Self.checkEvery }

    func loader(for center: GeoCoordinate) -> RainLoader {
        if let loader, loaderCenter == center { return loader }
        let made = makeLoader(center)
        loader = made
        loaderCenter = center
        return made
    }

    var zoom: Int { WebMercator.zoom(forRadius: radius.metres) }

    /// The tiles covering the radius (plus 10%), which Near you, the bars and storm cells read.
    var analysisTiles: [TileID] {
        guard let place else { return [] }
        return WebMercator.tiles(
            covering: place.coordinate, radius: LiveRadarPresenter.reach(radius) * 1.1, zoom: zoom)
    }

    /// The analysis tiles and, up to 16 in all, the tiles the map shows beyond them.
    var displayTiles: [TileID] {
        let analysis = analysisTiles
        guard let visibleBounds else { return analysis }
        let visible = WebMercator.tiles(covering: visibleBounds, zoom: zoom).filter { !analysis.contains($0) }
        return analysis + visible.prefix(max(16 - analysis.count, 0))
    }

    func load(frame: Date, display: Bool) async {
        guard let listing, let place else { return }
        let wanted = display ? displayTiles : analysisTiles
        let missing = wanted.filter { tiles[frame]?[$0] == nil }
        guard !missing.isEmpty else { return }
        let result = await loader(for: place.coordinate).tiles(missing, frame: frame, service: listing.service)
        guard listing == self.listing else { return }
        tiles[frame, default: [:]].merge(result.tiles) { _, new in new }
        if result.budgetSpent { budgetSpent = true }
        if result.offline, case .frames = check, tiles[frame]?.isEmpty != false { check = .offline }
        // The service is resting now: check again at once, so the next one takes over.
        if result.failed { lastCheck = nil }
        retrack()
        rebuild()
    }

    /// Follows the newest frame's cells back through every loaded frame.
    func retrack() {
        guard let listing else { return }
        let frames = listing.frames.compactMap { frame -> (time: Date, cells: [StormCell])? in
            guard let loaded = tiles[frame], !loaded.isEmpty else { return nil }
            let analysis = analysisTiles.compactMap { loaded[$0] }
            return (frame, StormCells.find(in: RainMosaic(tiles: analysis)))
        }
        let previous = tracks.first { $0.id == selectedCell }?.newest.centroid
        tracks = StormTracker.track(frames)
        if let previous {
            selectedCell = tracks.min {
                $0.newest.centroid.distance(to: previous) < $1.newest.centroid.distance(to: previous)
            }
            .flatMap { $0.newest.centroid.distance(to: previous) < 5_000 ? $0.id : nil }
        }
    }

    func nameCells() async {
        guard let place else { return }
        let reach = LiveRadarPresenter.reach(radius)
        for track in tracks where place.coordinate.distance(to: track.newest.centroid) <= reach {
            let key = RoundedCoordinate(
                GeoCoordinate(
                    latitude: (track.newest.centroid.latitude * 20).rounded() / 20,
                    longitude: (track.newest.centroid.longitude * 20).rounded() / 20)
            ).key
            if namesByPlace[key] == nil, let name = await namer.name(for: track.newest.centroid) {
                namesByPlace[key] = name
            }
            if let name = namesByPlace[key], placeNames[track.id] != name {
                placeNames[track.id] = name
                rebuild()
            }
        }
    }

    func rebuild() {
        guard let place else {
            content = nil
            return
        }
        let mosaics = tiles.mapValues { RainMosaic(tiles: Array($0.values)) }
        let input = LiveRadarInput(
            check: check, listing: listing, step: step, mosaics: mosaics, tracks: tracks, placeNames: placeNames,
            budgetSpent: budgetSpent, location: place.coordinate, radius: radius, now: clock())
        content = LiveRadarPresenter(formatter: DisplayFormatter(units: units(), calendar: calendar)).content(input)
    }

    // MARK: The timeline

    /// The frame at the selected stop, when it's loaded and can be shown.
    var shownFrame: Date? {
        guard let content, content.isPlayable, content.stops.indices.contains(stopIndex) else { return nil }
        return content.stops[stopIndex].frame
    }

    /// The frame drawn now, nil while it loads.
    var drawnFrame: Date? {
        guard let frame = shownFrame, tiles[frame]?.isEmpty == false else { return nil }
        return frame
    }

    func select(stop: Int) {
        stopPlayback()
        stopIndex = min(max(stop, 0), latestStop)
        if runsOnItsOwn, let frame = shownFrame { Task { await self.load(frame: frame, display: true) } }
    }

    func togglePlay() {
        if playback.isPlaying {
            stopPlayback()
            return
        }
        guard content?.isPlayable == true else { return }
        let count = latestStop + 1
        stopIndex = playback.play(from: stopIndex, count: count)
        guard runsOnItsOwn else { return }
        player = Task { [weak self] in
            await self?.loadLoop()
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.frameStep)
                guard let self, !Task.isCancelled else { return }
                self.stopIndex = self.playback.nextFrame(after: self.stopIndex, count: count)
            }
        }
    }

    /// Loads every stop's frame, newest first, for the loop: only the stops of the chosen step.
    func loadLoop() async {
        guard let listing else { return }
        for stop in listing.stops(every: step.seconds).reversed() {
            guard let frame = stop.frame, !Task.isCancelled, wantsRain else { return }
            await load(frame: frame, display: true)
        }
    }

    func stopPlayback() {
        player?.cancel()
        player = nil
        playback.stop()
    }

    // MARK: Drawing

    /// A tile of a frame drawn in the rain palette, made once.
    func image(frame: Date, tile: TileID) -> CGImage? {
        let key = "\(Int(frame.timeIntervalSince1970))/\(tile)"
        if let image = images[key] { return image }
        guard let rain = tiles[frame]?[tile], !rain.isEmpty, let image = rain.image(palette: Theme.rainPalette)
        else { return nil }
        images[key] = image
        return image
    }
}
