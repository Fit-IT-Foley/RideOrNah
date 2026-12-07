import Foundation
import Testing
import WeatherData

@testable import LiveRain

/// Listings as the services answered on 2026-12-06, trimmed to what the parsers read.
enum Captured {
    static let iem =
        #"{"meta": {"vcp": null, "product": "N0Q", "site": "USCOMP", "valid": "2026-12-07T02:40:00Z", "processing_time_secs": 113, "radar_quorum": "143/147"}}"#

    static let geomet = """
        <Layer queryable="1" opaque="0" cascaded="0">
            <Name>RADAR_1KM_RRAI</Name>
            <Title>North American radar composite [1 km]</Title>
            <Dimension name="time" units="ISO8601" default="2026-12-07T02:36:00Z" nearestValue="0">2026-12-06T23:36:00Z/2026-12-07T02:36:00Z/PT6M</Dimension>
            <Style><Name>Radar-Rain_14colors</Name></Style>
        </Layer>
        """

    /// Times seconds apart are one mosaic, named per region.
    static let mrms = """
        {"features":[
        {"attributes":{"idp_validtime":1796610658000}},{"attributes":{"idp_validtime":1796610658000}},
        {"attributes":{"idp_validtime":1796610654000}},{"attributes":{"idp_validtime":1796610612000}},
        {"attributes":{"idp_validtime":1796610179000}},{"attributes":{"idp_validtime":1796610178000}},
        {"attributes":{"idp_validtime":1796610126000}},{"attributes":{"idp_validtime":1796609817000}},
        {"attributes":{"idp_validtime":1796609766000}}]}
        """
}

struct ServiceTests {
    @Test func iemOffersThirteenFramesFiveMinutesApart() throws {
        let frames = try RainService.iem.frames(fromListing: Data(Captured.iem.utf8))
        #expect(frames.count == 13)
        #expect(frames.first == RainService.parseISO("2026-12-07T02:40:00Z"))
        #expect(frames.last == RainService.parseISO("2026-12-07T01:40:00Z"))
    }

    @Test func geometOffersSixMinuteFramesFromItsTimeDimension() throws {
        let frames = try RainService.geomet.frames(fromListing: Data(Captured.geomet.utf8))
        #expect(frames.first == RainService.parseISO("2026-12-07T02:36:00Z"))
        #expect(frames[1] == RainService.parseISO("2026-12-07T02:30:00Z"))
        #expect(frames.count == 11)
    }

    @Test func mrmsTimesSecondsApartAreOneFrame() throws {
        let frames = try RainService.mrms.frames(fromListing: Data(Captured.mrms.utf8))
        #expect(frames.count == 3)
        #expect(frames[0] == Date(timeIntervalSince1970: 1_796_610_658))
        #expect(frames[1] == Date(timeIntervalSince1970: 1_796_610_179))
    }

    @Test func anUnreadableListingThrows() {
        for service in RainService.allCases {
            #expect(throws: RainService.ListingError.unreadable) {
                try service.frames(fromListing: Data("<html>maintenance</html>".utf8))
            }
        }
    }

    @Test func tileRequestsCarryOnlyTheTileLayerAndTime() throws {
        let frame = try #require(RainService.parseISO("2026-12-07T02:40:00Z"))
        let tile = TileID(z: 7, x: 26, y: 48)
        #expect(
            RainService.iem.tileURL(tile, frame: frame).absoluteString
                == "https://mesonet.agron.iastate.edu/cache/tile.py/1.0.0/ridge::USCOMP-N0Q-202612070240/7/26/48.png")
        for service in [RainService.geomet, .mrms] {
            let url = service.tileURL(tile, frame: frame)
            #expect(url.host() == service.host)
            let names = Set(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map(\.name) ?? [])
            let allowed: Set<String> = [
                "service", "version", "request", "layers", "styles", "crs", "bbox", "width", "height", "format",
                "transparent", "time", "bboxSR", "imageSR", "size", "interpolation", "f",
            ]
            #expect(names.isSubset(of: allowed))
            #expect(names.contains("bbox") && names.contains("time"))
        }
    }

    @Test func creditsAndLicence() {
        #expect(
            RainService.iem.credit == "Radar: NOAA NEXRAD via the Iowa Environmental Mesonet, Iowa State University")
        #expect(
            RainService.geomet.credit
                == "Contains information licenced under the Data Server End-use Licence of Environment and Climate Change Canada."
        )
        #expect(RainService.geomet.licenceURL?.host() == "eccc-msc.github.io")
        #expect(RainService.mrms.credit == "Radar: NOAA National Weather Service (MRMS)")
    }
}
