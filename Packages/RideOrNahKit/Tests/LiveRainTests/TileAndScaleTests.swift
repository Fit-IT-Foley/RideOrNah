import Foundation
import Testing
import WeatherData

@testable import LiveRain

struct TileAndScaleTests {
    @Test func tileMathsMatchTheServicesGrid() {
        #expect(WebMercator.tile(containing: Places.denver, zoom: 7) == TileID(z: 7, x: 26, y: 48))
        let bounds = WebMercator.bounds(of: TileID(z: 7, x: 26, y: 48))
        #expect(bounds.west < Places.denver.longitude && Places.denver.longitude < bounds.east)
        #expect(bounds.south < Places.denver.latitude && Places.denver.latitude < bounds.north)
        // The box GeoMet and MRMS are asked for, as probed on 2026-12-06 for z7 (35, 46).
        let box = WebMercator.projectedBounds(of: TileID(z: 7, x: 35, y: 46))
        #expect(abs(box.minX - -9_079_495.968) < 0.01)
        #expect(abs(box.maxY - 5_635_549.221) < 0.01)
    }

    @Test func aDefaultRadiusNeedsAtMostNineTiles() {
        let center = GeoCoordinate(latitude: 45, longitude: -93)
        let tiles = WebMercator.tiles(covering: center, radius: 40_000 * 1.1, zoom: WebMercator.zoom(forRadius: 40_000))
        #expect(tiles.count <= 9)
        #expect(tiles.allSatisfy { $0.z == 8 })
    }

    // Scenario: live-rain: Zooming in past radar detail
    @Test("Zooming in past radar detail")
    func zoomingInPastRadarDetail() {
        // However small the radius (and however far the rider zooms in), tiles stay at zoom 8 or
        // less, about 0.6 km a pixel or coarser at 45°N, so closer views enlarge them.
        for radius in [0.0, 16_000, 40_000, 80_000, 160_000] {
            #expect(WebMercator.zoom(forRadius: radius) <= WebMercator.maxZoom)
        }
        #expect(WebMercator.maxZoom == 8)
        let metres = WebMercator.metresPerPixel(latitude: 45, zoom: WebMercator.maxZoom)
        #expect(metres > 400 && metres < 650)
    }

    // Scenario: live-rain: Rain key in the rider's units
    @Test("Rain key in the rider's units")
    func rainKeyInTheRidersUnits() {
        let labels = RainScale.edgeLabels(metric: false)
        #expect(labels.map(\.dbz) == [20, 30, 40, 50, 60])
        #expect(labels.map(\.label) == ["0.03", "0.1", "0.5", "2", "8+"])
        #expect(RainScale.rateUnit(metric: false) == "in/h")
    }

    // Scenario: live-rain: Rain key in metric
    @Test("Rain key in metric")
    func rainKeyInMetric() {
        #expect(RainScale.edgeLabels(metric: true).map(\.label) == ["0.6", "3", "12", "50", "200+"])
        #expect(RainScale.rateUnit(metric: true) == "mm/h")
    }

    @Test func bandsAndStrengths() {
        #expect(RainScale.band(dbz: 14.5) == 0)
        #expect(RainScale.band(dbz: 15) == 1)
        #expect(RainScale.band(dbz: 34.5) == 3)
        #expect(RainScale.band(dbz: 35) == 4)
        #expect(RainScale.band(dbz: 61) == 8)
        #expect((1...3).allSatisfy { RainScale.strength(band: UInt8($0)) == .light })
        #expect((4...5).allSatisfy { RainScale.strength(band: UInt8($0)) == .moderate })
        #expect((6...7).allSatisfy { RainScale.strength(band: UInt8($0)) == .heavy })
        #expect(RainScale.strength(band: 8) == .extreme)
    }

    // Scenario: live-rain: One scale for every service
    @Test("One scale for every service")
    func oneScaleForEveryService() {
        // GeoMet draws 40 mm/h (1.6 in/h) in its 32–50 mm/h class color.
        #expect(RainService.geomet.band(red: 0xFF, green: 0x99, blue: 0x00, alpha: 255) == 6)
        #expect(abs(RainScale.dbz(millimetresPerHour: 40) - 48.6) < 0.1)
        // 48 dBZ in IEM's N0Q table is index (48 + 32) / 0.5 + 1 = 161.
        let iem = n0qColors[161]
        let iemBand = RainService.iem.band(
            red: UInt8(iem >> 16 & 0xFF), green: UInt8(iem >> 8 & 0xFF), blue: UInt8(iem & 0xFF), alpha: 255)
        #expect(iemBand == 6)
        #expect(RainScale.strength(band: iemBand) == .heavy)
        // MRMS colors near the N0Q table decode to the same band.
        #expect(
            RainService.mrms.band(
                red: UInt8(iem >> 16 & 0xFF) &- 3, green: UInt8(iem >> 8 & 0xFF), blue: UInt8(iem & 0xFF), alpha: 255)
                == 6)
    }

    @Test func transparentAndForeignPixelsAreNoRain() {
        #expect(RainService.iem.band(red: 0xFF, green: 0x99, blue: 0x00, alpha: 0) == 0)
        #expect(RainService.geomet.band(red: 0x12, green: 0x34, blue: 0x56, alpha: 255) == 0)
        // Clear-air echoes under 15 dBZ (N0Q index 40, about -12.5 dBZ) aren't rain.
        let clearAir = n0qColors[40]
        #expect(
            RainService.mrms.band(
                red: UInt8(clearAir >> 16 & 0xFF), green: UInt8(clearAir >> 8 & 0xFF), blue: UInt8(clearAir & 0xFF),
                alpha: 255) == 0)
    }

    @Test func aTileRendersInThePalette() throws {
        var bands = [UInt8](repeating: 0, count: 256 * 256)
        bands[0] = 1
        bands[1] = 8
        let tile = RainTile(tile: TileID(z: 8, x: 1, y: 1), bands: bands)
        let image = try #require(tile.image(palette: (1...8).map { UInt32($0) << 24 | 0xFF }))
        #expect(image.width == 256 && image.height == 256)
        #expect(tile.strongestBand == 8)
    }
}

struct CoverageTests {
    @Test func servicesByPlace() {
        #expect(RainCoverage.services(at: Places.denver) == [.iem, .geomet, .mrms])
        #expect(RainCoverage.services(at: Places.seattle) == [.iem, .geomet, .mrms])
        #expect(RainCoverage.services(at: Places.buffalo) == [.iem, .geomet, .mrms])
        #expect(RainCoverage.services(at: Places.toronto) == [.geomet, .mrms])
        #expect(RainCoverage.services(at: Places.vancouver) == [.geomet, .mrms])
        #expect(RainCoverage.services(at: Places.montreal) == [.geomet, .mrms])
        #expect(RainCoverage.services(at: Places.anchorage) == [.mrms])
        #expect(RainCoverage.services(at: Places.honolulu) == [.mrms])
        #expect(RainCoverage.services(at: Places.sanJuan) == [.mrms])
        #expect(RainCoverage.services(at: Places.london).isEmpty)
        #expect(RainCoverage.services(at: Places.mexicoCity).isEmpty)
    }
}
