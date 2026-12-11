#if DEBUG
    import CoreGraphics
    import Foundation
    import ImageIO
    import WeatherData

    /// Stands in for the three rain services: answers the real listing and tile URLs with
    /// synthetic frames, drawn in each service's own colors so decoding runs as it does live.
    /// Storms are placed relative to `center`, so any location works.
    public final class RainFixture: RainFetching, @unchecked Sendable {
        public enum Scenario: String, Sendable, CaseIterable {
            /// Light rain here, a heavy cell 13 mi (21 km) NW and another 20 mi (32 km) NE, both
            /// moving east at 15 mph (24 km/h).
            case storm
            case dry
            /// Dry here; the nearest rain is light, 8 mi (13 km) south.
            case lightOnly
            /// The storm, but every service's newest frame is 45 minutes old.
            case old
            case offline
            /// No service covers the location.
            case unavailable
            /// The Iowa Environmental Mesonet answers 503.
            case iemDown
            /// The Iowa Environmental Mesonet lists fresh frames, but its tiles answer 500.
            case iemTilesDown
            /// The storm, with today's tile budget already spent.
            case budgetSpent
        }

        /// How one service answers.
        public enum Health: Sendable, Equatable {
            /// Up, with its newest frame about this old.
            case up(newestAge: TimeInterval)
            case status(Int)
            case timeout
            case offline
            /// Lists frames this old, but every tile answers 500.
            case tilesFail(newestAge: TimeInterval)
        }

        public let scenario: Scenario
        public let center: GeoCoordinate
        let clock: @Sendable () -> Date
        private let lock = NSLock()
        private var health: [RainService: Health]
        private var requests: [URL] = []
        /// Requests each service fails (timing out) before its health applies again.
        private var blips: [RainService: Int] = [:]

        public init(scenario: Scenario, center: GeoCoordinate, clock: @escaping @Sendable () -> Date) {
            self.scenario = scenario
            self.center = center
            self.clock = clock
            let age: TimeInterval = scenario == .old ? 45 * 60 : 5 * 60
            var health = Dictionary(uniqueKeysWithValues: RainService.allCases.map { ($0, Health.up(newestAge: age)) })
            if scenario == .iemDown { health[.iem] = .status(503) }
            if scenario == .iemTilesDown { health[.iem] = .tilesFail(newestAge: age) }
            if scenario == .offline { health = health.mapValues { _ in .offline } }
            self.health = health
        }

        /// The coverage this scenario reports: none for `unavailable`, the real outlines otherwise.
        public var coverage: @Sendable (GeoCoordinate) -> [RainService] {
            if scenario == .unavailable {
                return { (_: GeoCoordinate) -> [RainService] in [] }
            }
            return { (coordinate: GeoCoordinate) -> [RainService] in RainCoverage.services(at: coordinate) }
        }

        public func setHealth(_ health: Health, for service: RainService) {
            lock.withLock { self.health[service] = health }
        }

        /// Makes the service's next `count` requests time out, then answer as its health says.
        public func blip(_ service: RainService, count: Int = 1) {
            lock.withLock { blips[service, default: 0] += count }
        }

        /// Every URL asked for so far.
        public var requested: [URL] { lock.withLock { requests } }

        public func requests(to service: RainService, tilesOnly: Bool = false) -> [URL] {
            requested.filter { url in
                url.host() == service.host && (!tilesOnly || Self.isTile(url))
            }
        }

        public func tileRequests() -> [URL] { requested.filter(Self.isTile) }

        public static func isTile(_ url: URL) -> Bool {
            url.path().contains("/cache/tile.py/") || url.path().hasSuffix("/exportImage")
                || (url.query()?.contains("GetMap") ?? false)
        }

        public func data(from url: URL) async throws -> (Data, HTTPURLResponse) {
            let service = RainService.allCases.first { $0.host == url.host() }
            let health = lock.withLock { () -> Health? in
                requests.append(url)
                if let service, let left = blips[service], left > 0 {
                    blips[service] = left - 1
                    return .timeout
                }
                return service.flatMap { self.health[$0] }
            }
            guard let service, let health else { throw URLError(.badURL) }
            switch health {
            case .offline: throw URLError(.notConnectedToInternet)
            case .timeout: throw URLError(.timedOut)
            case .status(let code): return (Data(), Self.response(url, code))
            case .tilesFail(let age):
                if Self.isTile(url) { return (Data(), Self.response(url, 500)) }
                let newest = Self.newestFrame(service, now: clock(), age: age)
                return (listing(service, newest: newest), Self.response(url, 200))
            case .up(let age):
                let newest = Self.newestFrame(service, now: clock(), age: age)
                if Self.isTile(url) {
                    guard let (tile, frame) = Self.parseTile(url, service: service) else {
                        return (Data(), Self.response(url, 404))
                    }
                    return (png(tile: tile, frame: frame, service: service), Self.response(url, 200))
                }
                return (listing(service, newest: newest), Self.response(url, 200))
            }
        }

        static func response(_ url: URL, _ code: Int) -> HTTPURLResponse {
            HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1", headerFields: [:])!
        }

        /// IEM every 5 minutes; GeoMet and MRMS every 6, as live.
        static func newestFrame(_ service: RainService, now: Date, age: TimeInterval) -> Date {
            let step: TimeInterval = service == .iem ? 300 : 360
            let target = now.addingTimeInterval(-age).timeIntervalSince1970
            return Date(timeIntervalSince1970: (target / step).rounded(.down) * step)
        }

        func listing(_ service: RainService, newest: Date) -> Data {
            switch service {
            case .iem:
                return Data(
                    #"{"meta": {"product": "N0Q", "site": "USCOMP", "valid": "\#(RainService.iso(newest))"}}"#.utf8)
            case .geomet:
                let start = RainService.iso(newest.addingTimeInterval(-3 * 3600))
                let end = RainService.iso(newest)
                return Data(
                    """
                    <Layer><Name>RADAR_1KM_RRAI</Name>
                    <Dimension name="time" units="ISO8601" default="\(end)" nearestValue="0">\(start)/\(end)/PT6M</Dimension>
                    </Layer>
                    """.utf8)
            case .mrms:
                let features = (0..<20).flatMap { step -> [String] in
                    let time = Int64(newest.addingTimeInterval(-Double(step) * 360).timeIntervalSince1970 * 1000)
                    return [time, time - 4_000].map { #"{"attributes":{"idp_validtime":\#($0)}}"# }
                }
                return Data(#"{"features":[\#(features.joined(separator: ","))]}"#.utf8)
            }
        }

        static func parseTile(_ url: URL, service: RainService) -> (TileID, Date)? {
            if service == .iem {
                let parts = url.path().split(separator: "/").map(String.init)
                guard parts.count >= 4, let stamp = parts[parts.count - 4].split(separator: "-").last,
                    let z = Int(parts[parts.count - 3]), let x = Int(parts[parts.count - 2]),
                    let y = Int(parts[parts.count - 1].replacingOccurrences(of: ".png", with: "")),
                    let frame = Self.parseStamp(String(stamp))
                else { return nil }
                return (TileID(z: z, x: x, y: y), frame)
            }
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
            guard let bbox = value("bbox")?.split(separator: ",").compactMap({ Double($0) }), bbox.count == 4,
                let time = value("time")
            else { return nil }
            let frame =
                service == .geomet
                ? RainService.parseISO(time) : Double(time).map { Date(timeIntervalSince1970: $0 / 1000) }
            guard let frame else { return nil }
            let size = bbox[2] - bbox[0]
            let z = Int(log2(2 * WebMercator.originShift / size).rounded())
            let x = Int(((bbox[0] + WebMercator.originShift) / size).rounded())
            let y = Int(((WebMercator.originShift - bbox[3]) / size).rounded())
            return (TileID(z: z, x: x, y: y), frame)
        }

        static func parseStamp(_ text: String) -> Date? {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            guard text.count == 12, let value = Int(text) else { return nil }
            return calendar.date(
                from: DateComponents(
                    year: value / 100_000_000, month: value / 1_000_000 % 100, day: value / 10_000 % 100,
                    hour: value / 100 % 100, minute: value % 100))
        }

        // MARK: Weather

        /// Where the scenario's heavy cell is at the reference time, and how fast it moves east.
        static let cellDistance = 13 * 1_609.344
        static let cellSpeed = 15 * 0.44704

        /// The band the scenario puts at a coordinate at a frame time.
        public func band(at coordinate: GeoCoordinate, time: Date) -> UInt8 {
            switch scenario {
            case .dry, .unavailable, .offline: return 0
            case .lightOnly:
                let rain = center.offset(east: 0, north: -(8 * 1_609.344 + 1_500))
                return coordinate.distance(to: rain) <= 1_500 ? 2 : 0
            case .storm, .old, .iemDown, .iemTilesDown, .budgetSpent:
                let reference = Self.newestFrame(.iem, now: clock(), age: scenario == .old ? 45 * 60 : 5 * 60)
                let diagonal = Self.cellDistance / 2.0.squareRoot()
                let farDiagonal = 20 * 1_609.344 / 2.0.squareRoot()
                let drift = Self.cellSpeed * time.timeIntervalSince(reference)
                let cells = [
                    center.offset(east: -diagonal + drift, north: diagonal),
                    center.offset(east: farDiagonal + drift, north: farDiagonal),
                ]
                let distance = cells.map { coordinate.distance(to: $0) }.min() ?? .infinity
                if distance <= 2_000 { return 6 }
                if distance <= 3_500 { return 4 }
                return coordinate.distance(to: center) <= 4_000 ? 2 : 0
            }
        }

        func png(tile: TileID, frame: Date, service: RainService) -> Data {
            let size = WebMercator.tileSize
            var pixels = [UInt8](repeating: 0, count: size * size * 4)
            for py in 0..<size {
                for px in 0..<size {
                    let coordinate = WebMercator.coordinate(
                        x: Double(tile.x) + (Double(px) + 0.5) / Double(size),
                        y: Double(tile.y) + (Double(py) + 0.5) / Double(size), zoom: tile.z)
                    let band = band(at: coordinate, time: frame)
                    guard band > 0 else { continue }
                    let color = Self.color(band: band, service: service)
                    let offset = (py * size + px) * 4
                    pixels[offset] = UInt8(color >> 16 & 0xFF)
                    pixels[offset + 1] = UInt8(color >> 8 & 0xFF)
                    pixels[offset + 2] = UInt8(color & 0xFF)
                    pixels[offset + 3] = 255
                }
            }
            let output = NSMutableData()
            guard let provider = CGDataProvider(data: Data(pixels) as CFData),
                let image = CGImage(
                    width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
                let destination = CGImageDestinationCreateWithData(output, "public.png" as CFString, 1, nil)
            else { return Data() }
            CGImageDestinationAddImage(destination, image, nil)
            CGImageDestinationFinalize(destination)
            return output as Data
        }

        /// A color in the service's palette that decodes to `band`.
        static func color(band: UInt8, service: RainService) -> UInt32 {
            let floor = RainScale.bandFloors[Int(band) - 1]
            switch service {
            case .iem, .mrms:
                let index = Int((floor + 2.5 + 32) / 0.5) + 1
                return n0qColors[min(index, n0qColors.count - 1)]
            case .geomet:
                return RainPalettes.geometClasses.first { entry in
                    RainScale.band(dbz: RainScale.dbz(millimetresPerHour: (entry.low * entry.high).squareRoot()))
                        == band
                }?.color ?? 0x99CCFF
            }
        }
    }
#endif
