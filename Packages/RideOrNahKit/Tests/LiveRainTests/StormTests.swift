import Foundation
import Testing
import WeatherData

@testable import LiveRain

struct StormTests {
    /// A cell `east` metres from Denver at a time, of `band`.
    static func cell(east: Double, north: Double = 0, band: UInt8 = 6) -> StormCell {
        let centroid = Places.denver.offset(east: east, north: north)
        return StormCell(
            centroid: centroid, strongestBand: band, pixelCount: 40,
            bounds: GeoBounds(
                north: centroid.latitude + 0.02, south: centroid.latitude - 0.02, west: centroid.longitude - 0.02,
                east: centroid.longitude + 0.02))
    }

    /// Frames every 5 minutes, newest first, with one cell moving east at `speed` m/s.
    static func frames(count: Int, speed: Double) -> [(time: Date, cells: [StormCell])] {
        (0..<count).map { step in
            let time = Times.at(14, 15).addingTimeInterval(-Double(step) * 300)
            return (time, [cell(east: -speed * Double(step) * 300)])
        }
    }

    @Test func separateBlobsAreSeparateCellsAndSpecksAreNone() {
        var bands = [UInt8](repeating: 0, count: 256 * 256)
        func blob(_ x0: Int, _ y0: Int, _ size: Int, _ band: UInt8) {
            for y in y0..<y0 + size { for x in x0..<x0 + size { bands[y * 256 + x] = band } }
        }
        blob(20, 20, 6, 6)
        blob(120, 120, 5, 4)
        blob(200, 200, 1, 6)
        blob(230, 40, 1, 7)
        blob(231, 41, 1, 7)
        blob(232, 42, 1, 7)
        // Light rain around a cell doesn't join it.
        blob(60, 60, 10, 2)
        let mosaic = RainMosaic(tiles: [RainTile(tile: TileID(z: 8, x: 53, y: 97), bands: bands)])
        let cells = StormCells.find(in: mosaic)
        #expect(cells.count == 2)
        #expect(cells.map(\.strength).sorted() == [.moderate, .heavy])
        #expect(Set(cells.map(\.pixelCount)) == [36, 25])
    }

    // Scenario: live-rain: Storm path for a moving cell
    @Test("Storm path for a moving cell")
    func stormPathForAMovingCell() throws {
        let fifteenMPH = 15 * 0.44704
        let tracks = StormTracker.track(Self.frames(count: 7, speed: fifteenMPH))
        let track = try #require(tracks.first)
        #expect(track.isTracked && !track.isStationary)
        #expect(abs((track.speed ?? 0) - fifteenMPH) < 0.05)
        #expect(abs((track.heading ?? 0) - 90) < 1)
        let path = try #require(track.path)
        // About 7.5 mi (12 km) east of the cell at 30 minutes.
        let reach = track.newest.centroid.distance(to: path.end)
        #expect(abs(reach - 7.5 * 1_609.344) < 150)
        #expect(abs(track.newest.centroid.bearing(to: path.end) - 90) < 1)
        // The 15-minute mark sits halfway along, across the cone.
        let middle = GeoCoordinate(
            latitude: (path.mark[0].latitude + path.mark[1].latitude) / 2,
            longitude: (path.mark[0].longitude + path.mark[1].longitude) / 2)
        #expect(abs(track.newest.centroid.distance(to: middle) - reach / 2) < 150)
        #expect(path.cone.count == 3)
    }

    // Scenario: live-rain: No path for a new cell
    @Test("No path for a new cell")
    func noPathForANewCell() {
        let tracks = StormTracker.track(Self.frames(count: 2, speed: 7))
        #expect(tracks.count == 1)
        #expect(!tracks[0].isTracked)
        #expect(tracks[0].path == nil)
        // Three frames but only 5 minutes apart in total isn't enough either.
        let close = (0..<3).map { step in
            (
                time: Times.at(14, 15).addingTimeInterval(-Double(step) * 150),
                cells: [Self.cell(east: -Double(step) * 1_000)]
            )
        }
        #expect(StormTracker.track(close).first?.path == nil)
    }

    // Scenario: live-rain: No path for a stationary cell
    @Test("No path for a stationary cell")
    func noPathForAStationaryCell() {
        let tracks = StormTracker.track(Self.frames(count: 7, speed: 0.5))
        #expect(tracks[0].isTracked)
        #expect(tracks[0].isStationary)
        #expect(tracks[0].path == nil)
    }

    @Test func aWanderingTrackGetsNoPath() {
        // Speckle matched across frames jumps about instead of moving steadily.
        let jumps: [Double] = [0, 6_000, -4_000, 7_000, -5_000, 6_000, 0]
        let frames = jumps.enumerated().map { step, north in
            (time: Times.at(14, 15).addingTimeInterval(-Double(step) * 300), cells: [Self.cell(east: 0, north: north)])
        }
        let track = StormTracker.track(frames)[0]
        #expect(!track.isTracked)
        #expect(track.path == nil)
    }

    @Test func distantCellsAreNotMatched() {
        let frames: [(time: Date, cells: [StormCell])] = [
            (Times.at(14, 15), [Self.cell(east: 0)]),
            (Times.at(14, 10), [Self.cell(east: -60_000)]),
            (Times.at(14, 5), [Self.cell(east: -120_000)]),
        ]
        #expect(StormTracker.track(frames)[0].cells.count == 1)
    }

    @Test func twoCellsAreTrackedApart() throws {
        let frames = (0..<5).map { step -> (time: Date, cells: [StormCell]) in
            let t = Double(step) * 300
            return (
                Times.at(14, 15).addingTimeInterval(-t),
                [Self.cell(east: -7 * t), Self.cell(east: 30_000, north: 5 * t)]
            )
        }
        let tracks = StormTracker.track(frames)
        #expect(tracks.count == 2)
        let east = try #require(tracks.first { ($0.heading ?? 0) > 45 && ($0.heading ?? 0) < 135 })
        let south = try #require(tracks.first { ($0.heading ?? 0) > 135 && ($0.heading ?? 0) < 225 })
        #expect(east.cells.count == 5 && south.cells.count == 5)
    }

    /// The `storm` fixture, decoded the way live tiles are.
    @Test func theStormFixtureDecodesToLightRainHereAndAHeavyCellNorthwest() async throws {
        let rig = Rig(now: Times.at(14, 20))
        let listing = try #require(await rig.loader.check(at: Places.denver).listing)
        var frames: [(time: Date, cells: [StormCell])] = []
        var newestMosaic: RainMosaic?
        for stop in listing.stops(every: RainListing.frameInterval).suffix(7) {
            let frame = try #require(stop.frame)
            let load = await rig.loader.tiles(Rig.tiles(), frame: frame, service: listing.service)
            let mosaic = RainMosaic(tiles: Array(load.tiles.values))
            if frame == listing.newest { newestMosaic = mosaic }
            frames.append((frame, StormCells.find(in: mosaic)))
        }
        let mosaic = try #require(newestMosaic)
        #expect(RainScale.strength(band: mosaic.strongestBand(within: 1_000, of: Places.denver)) == .light)
        let tracks = StormTracker.track(frames)
        #expect(tracks.count == 2)
        let track = try #require(
            tracks.min {
                Places.denver.distance(to: $0.newest.centroid) < Places.denver.distance(to: $1.newest.centroid)
            })
        #expect(track.newest.strength == .heavy)
        let miles = Places.denver.distance(to: track.newest.centroid) / 1_609.344
        #expect(abs(miles - 13) < 0.5)
        #expect(abs(Places.denver.bearing(to: track.newest.centroid) - 315) < 3)
        #expect(abs((track.speed ?? 0) / 0.44704 - 15) < 1.5)
        #expect(abs((track.heading ?? 0) - 90) < 5)
    }
}
