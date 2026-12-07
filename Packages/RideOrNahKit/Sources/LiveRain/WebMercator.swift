import Foundation
import WeatherData

/// One 256 px Web Mercator map tile.
public struct TileID: Sendable, Hashable, Codable, CustomStringConvertible {
    public var z: Int
    public var x: Int
    public var y: Int

    public init(z: Int, x: Int, y: Int) {
        self.z = z
        self.x = x
        self.y = y
    }

    public var description: String { "\(z)-\(x)-\(y)" }
}

/// A geographic box: north and south latitudes, west and east longitudes, in degrees.
public struct GeoBounds: Sendable, Equatable {
    public var north: Double
    public var south: Double
    public var west: Double
    public var east: Double

    public init(north: Double, south: Double, west: Double, east: Double) {
        self.north = north
        self.south = south
        self.west = west
        self.east = east
    }

    public var northWest: GeoCoordinate { GeoCoordinate(latitude: north, longitude: west) }
    public var southEast: GeoCoordinate { GeoCoordinate(latitude: south, longitude: east) }
}

/// Tile maths for the slippy-map scheme every rain service uses (EPSG:3857, 256 px tiles).
public enum WebMercator {
    public static let tileSize = 256
    /// Half the projected world's width in metres.
    static let originShift = Double.pi * 6_378_137
    /// The most detailed zoom ever requested. At 45°N a zoom-8 pixel is about 0.43 km, already
    /// finer than the 1 km radar, so closer views enlarge these tiles instead.
    public static let maxZoom = 8

    /// The zoom rain is requested at for a ride radius: 8 up to 40 km, 7 to 80 km, 6 beyond.
    public static func zoom(forRadius metres: Double) -> Int {
        switch metres {
        case ..<60_000: 8
        case ..<120_000: 7
        default: 6
        }
    }

    /// The position in tiles (fractional) of a coordinate at a zoom.
    public static func tilePoint(_ coordinate: GeoCoordinate, zoom: Int) -> (x: Double, y: Double) {
        let n = Double(1 << zoom)
        let latitude = min(max(coordinate.latitude, -85.0511), 85.0511) * .pi / 180
        let x = (coordinate.longitude + 180) / 360 * n
        let y = (1 - log(tan(latitude) + 1 / cos(latitude)) / .pi) / 2 * n
        return (x, y)
    }

    public static func tile(containing coordinate: GeoCoordinate, zoom: Int) -> TileID {
        let point = tilePoint(coordinate, zoom: zoom)
        let n = 1 << zoom
        return TileID(z: zoom, x: min(max(Int(point.x), 0), n - 1), y: min(max(Int(point.y), 0), n - 1))
    }

    /// The coordinate at a fractional tile position.
    public static func coordinate(x: Double, y: Double, zoom: Int) -> GeoCoordinate {
        let n = Double(1 << zoom)
        let longitude = x / n * 360 - 180
        let latitude = atan(sinh(.pi * (1 - 2 * y / n))) * 180 / .pi
        return GeoCoordinate(latitude: latitude, longitude: longitude)
    }

    public static func bounds(of tile: TileID) -> GeoBounds {
        let northWest = coordinate(x: Double(tile.x), y: Double(tile.y), zoom: tile.z)
        let southEast = coordinate(x: Double(tile.x + 1), y: Double(tile.y + 1), zoom: tile.z)
        return GeoBounds(
            north: northWest.latitude, south: southEast.latitude, west: northWest.longitude,
            east: southEast.longitude)
    }

    /// The tile's box in projected metres, as WMS and ArcGIS bbox parameters want it.
    public static func projectedBounds(of tile: TileID) -> (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        let size = 2 * originShift / Double(1 << tile.z)
        let minX = -originShift + Double(tile.x) * size
        let maxY = originShift - Double(tile.y) * size
        return (minX, maxY - size, minX + size, maxY)
    }

    /// Every tile at `zoom` that touches the box around `center` reaching `radius` metres each way.
    public static func tiles(covering center: GeoCoordinate, radius: Double, zoom: Int) -> [TileID] {
        let latitudeSpan = radius / 111_320
        let longitudeSpan = radius / (111_320 * max(cos(center.latitude * .pi / 180), 0.01))
        let bounds = GeoBounds(
            north: center.latitude + latitudeSpan, south: center.latitude - latitudeSpan,
            west: center.longitude - longitudeSpan, east: center.longitude + longitudeSpan)
        return tiles(covering: bounds, zoom: zoom)
    }

    public static func tiles(covering bounds: GeoBounds, zoom: Int) -> [TileID] {
        let n = 1 << zoom
        let northWest = tilePoint(bounds.northWest, zoom: zoom)
        let southEast = tilePoint(bounds.southEast, zoom: zoom)
        let xs = max(Int(northWest.x), 0)...min(Int(southEast.x), n - 1)
        let ys = max(Int(northWest.y), 0)...min(Int(southEast.y), n - 1)
        guard !xs.isEmpty, !ys.isEmpty else { return [] }
        return ys.flatMap { y in xs.map { TileID(z: zoom, x: $0, y: y) } }
    }

    /// Metres per pixel at a latitude and zoom.
    public static func metresPerPixel(latitude: Double, zoom: Int) -> Double {
        2 * originShift * cos(latitude * .pi / 180) / Double(tileSize << zoom)
    }
}

extension GeoCoordinate {
    /// Initial bearing to `other`, in degrees clockwise from north.
    public func bearing(to other: GeoCoordinate) -> Double {
        let lat1 = latitude * .pi / 180
        let lat2 = other.latitude * .pi / 180
        let dLon = (other.longitude - longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    /// The point `metres` east and north of this one, on a local flat plane.
    public func offset(east: Double, north: Double) -> GeoCoordinate {
        let metresPerDegree = 111_320.0
        return GeoCoordinate(
            latitude: latitude + north / metresPerDegree,
            longitude: longitude + east / (metresPerDegree * max(cos(latitude * .pi / 180), 0.01)))
    }

    /// Metres east and north of `origin`, on a local flat plane.
    public func planar(from origin: GeoCoordinate) -> (east: Double, north: Double) {
        let metresPerDegree = 111_320.0
        return (
            (longitude - origin.longitude) * metresPerDegree * cos(origin.latitude * .pi / 180),
            (latitude - origin.latitude) * metresPerDegree
        )
    }
}
