import Foundation

/// The three free radar services, in the order they're tried.
public enum RainService: String, Sendable, CaseIterable, Codable {
    /// The Iowa Environmental Mesonet's NEXRAD base reflectivity mosaic, contiguous US.
    case iem
    /// Environment and Climate Change Canada's MSC GeoMet rain-rate composite.
    case geomet
    /// NOAA's MRMS base reflectivity, through the National Weather Service's map services.
    case mrms

    public var host: String {
        switch self {
        case .iem: "mesonet.agron.iastate.edu"
        case .geomet: "geo.weather.gc.ca"
        case .mrms: "mapservices.weather.noaa.gov"
        }
    }

    var regions: Set<RainCoverage.Region> {
        switch self {
        case .iem: [.contiguousUS]
        case .geomet: [.contiguousUS, .canada]
        case .mrms: Set(RainCoverage.Region.allCases)
        }
    }

    /// The credit shown while this service's frames are on the map.
    public var credit: String {
        switch self {
        case .iem: "Radar: NOAA NEXRAD via the Iowa Environmental Mesonet, Iowa State University"
        case .geomet:
            "Contains information licenced under the Data Server End-use Licence of Environment and Climate Change Canada."
        case .mrms: "Radar: NOAA National Weather Service (MRMS)"
        }
    }

    /// The licence the credit links to, where the licence asks for one.
    public var licenceURL: URL? {
        switch self {
        case .geomet: URL(string: "https://eccc-msc.github.io/open-data/licence/readme_en/")
        case .iem, .mrms: nil
        }
    }

    // MARK: Requests

    static let geometLayer = "RADAR_1KM_RRAI"
    static let geometStyle = "Radar-Rain_Dis-14colors"
    static let mrmsPath = "/eventdriven/rest/services/radar/radar_base_reflectivity_time/ImageServer"

    /// The request that lists the frames on offer.
    public func listingURL() -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        switch self {
        case .iem:
            components.path = "/data/gis/images/4326/USCOMP/n0q_0.json"
        case .geomet:
            components.path = "/geomet"
            components.queryItems = [
                .init(name: "service", value: "WMS"), .init(name: "version", value: "1.3.0"),
                .init(name: "request", value: "GetCapabilities"), .init(name: "layer", value: Self.geometLayer),
            ]
        case .mrms:
            components.path = Self.mrmsPath + "/query"
            components.queryItems = [
                .init(name: "where", value: "1=1"), .init(name: "outFields", value: "idp_validtime"),
                .init(name: "returnGeometry", value: "false"),
                .init(name: "orderByFields", value: "idp_validtime DESC"),
                .init(name: "resultRecordCount", value: "80"), .init(name: "f", value: "json"),
            ]
        }
        return components.url!
    }

    /// One tile of one frame. Only the tile's position, the layer and the frame time go out.
    public func tileURL(_ tile: TileID, frame: Date) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        let box = WebMercator.projectedBounds(of: tile)
        let bbox = [box.minX, box.minY, box.maxX, box.maxY].map { String(format: "%.3f", $0) }.joined(separator: ",")
        switch self {
        case .iem:
            components.path =
                "/cache/tile.py/1.0.0/ridge::USCOMP-N0Q-\(Self.minuteStamp(frame))/\(tile.z)/\(tile.x)/\(tile.y).png"
        case .geomet:
            components.path = "/geomet"
            components.queryItems = [
                .init(name: "service", value: "WMS"), .init(name: "version", value: "1.3.0"),
                .init(name: "request", value: "GetMap"), .init(name: "layers", value: Self.geometLayer),
                .init(name: "styles", value: Self.geometStyle), .init(name: "crs", value: "EPSG:3857"),
                .init(name: "bbox", value: bbox), .init(name: "width", value: "256"),
                .init(name: "height", value: "256"), .init(name: "format", value: "image/png"),
                .init(name: "transparent", value: "true"),
                .init(name: "time", value: Self.iso(frame)),
            ]
        case .mrms:
            components.path = Self.mrmsPath + "/exportImage"
            components.queryItems = [
                .init(name: "bbox", value: bbox), .init(name: "bboxSR", value: "3857"),
                .init(name: "imageSR", value: "3857"), .init(name: "size", value: "256,256"),
                .init(name: "format", value: "png32"), .init(name: "transparent", value: "true"),
                .init(name: "interpolation", value: "RSP_NearestNeighbor"),
                .init(name: "time", value: String(Int64(frame.timeIntervalSince1970 * 1000))),
                .init(name: "f", value: "image"),
            ]
        }
        return components.url!
    }

    // MARK: Listings

    public enum ListingError: Error, Equatable {
        case unreadable
    }

    /// The frame times a listing offers, newest first, at most an hour behind the newest.
    public func frames(fromListing data: Data) throws -> [Date] {
        let times: [Date]
        switch self {
        case .iem: times = try Self.iemFrames(data)
        case .geomet: times = try Self.geometFrames(data)
        case .mrms: times = try Self.mrmsFrames(data)
        }
        guard let newest = times.max() else { throw ListingError.unreadable }
        return times.filter { $0 >= newest.addingTimeInterval(-3_660) }.sorted(by: >)
    }

    /// `meta.valid` is the newest mosaic; mosaics exist at every 5 minutes before it.
    static func iemFrames(_ data: Data) throws -> [Date] {
        struct Listing: Decodable {
            struct Meta: Decodable { var valid: String }
            var meta: Meta
        }
        guard let listing = try? JSONDecoder().decode(Listing.self, from: data),
            let newest = parseISO(listing.meta.valid)
        else { throw ListingError.unreadable }
        return (0...12).map { newest.addingTimeInterval(-Double($0) * 300) }
    }

    /// The layer's time dimension, `start/end/PT6M`.
    static func geometFrames(_ data: Data) throws -> [Date] {
        guard let text = String(data: data, encoding: .utf8),
            let open = text.range(of: "<Dimension name=\"time\""),
            let close = text.range(of: "</Dimension>", range: open.upperBound..<text.endIndex),
            let start = text.range(of: ">", range: open.upperBound..<close.lowerBound)
        else { throw ListingError.unreadable }
        let parts = text[start.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            .split(separator: "/").map(String.init)
        guard parts.count == 3, let first = parseISO(parts[0]),
            let last = parseISO(parts[1]), let step = minutes(ofDuration: parts[2]), step > 0
        else { throw ListingError.unreadable }
        var times: [Date] = []
        var time = last
        while time >= first && times.count < 40 {
            times.append(time)
            time = time.addingTimeInterval(-step * 60)
        }
        return times
    }

    /// Each mosaic time comes once per region, seconds apart: times within 2 minutes are one
    /// frame, named by the latest of them.
    static func mrmsFrames(_ data: Data) throws -> [Date] {
        struct Listing: Decodable {
            struct Feature: Decodable {
                struct Attributes: Decodable {
                    var validTime: Double
                    enum CodingKeys: String, CodingKey { case validTime = "idp_validtime" }
                }
                var attributes: Attributes
            }
            var features: [Feature]
        }
        guard let listing = try? JSONDecoder().decode(Listing.self, from: data), !listing.features.isEmpty else {
            throw ListingError.unreadable
        }
        let times = listing.features.map { Date(timeIntervalSince1970: $0.attributes.validTime / 1000) }
            .sorted(by: >)
        var frames: [Date] = []
        for time in times where frames.last.map({ $0.timeIntervalSince(time) > 120 }) ?? true {
            frames.append(time)
        }
        return frames
    }

    /// `PT6M` → 6.
    static func minutes(ofDuration text: String) -> Double? {
        guard text.hasPrefix("PT"), text.hasSuffix("M") else { return nil }
        return Double(text.dropFirst(2).dropLast())
    }

    static func parseISO(_ text: String) -> Date? { try? Date(text, strategy: .iso8601) }

    /// `2026-12-07T02:36:00Z`.
    static func iso(_ date: Date) -> String { date.formatted(.iso8601) }

    /// `202612070240`, in UTC.
    static func minuteStamp(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(
            format: "%04d%02d%02d%02d%02d", parts.year!, parts.month!, parts.day!, parts.hour!, parts.minute!)
    }

    // MARK: Colors

    /// The band of one pixel of this service's tiles.
    public func band(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8) -> UInt8 {
        guard alpha > 127 else { return 0 }
        let color = UInt32(red) << 16 | UInt32(green) << 8 | UInt32(blue)
        switch self {
        case .iem: return RainPalettes.n0qBand[color] ?? 0
        case .geomet: return RainPalettes.geometBand(color)
        case .mrms: return RainPalettes.nearestN0QBand(color)
        }
    }
}
