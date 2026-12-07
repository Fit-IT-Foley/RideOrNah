import Foundation
import WeatherData

/// Where each rain service has radar, by coarse outlines of the regions the rider chose: the
/// contiguous US, Canada, Alaska, Hawaii, Puerto Rico and the US Virgin Islands.
public enum RainCoverage {
    public enum Region: Sendable, CaseIterable {
        case contiguousUS, canada, alaska, hawaii, caribbean
    }

    /// The services that cover a point, in the order they're tried.
    public static func services(at coordinate: GeoCoordinate) -> [RainService] {
        guard let region = region(of: coordinate) else { return [] }
        return RainService.allCases.filter { $0.regions.contains(region) }
    }

    public static func region(of coordinate: GeoCoordinate) -> Region? {
        let point = (coordinate.longitude, coordinate.latitude)
        if contains(contiguousUS, point) { return .contiguousUS }
        if contains(alaska, point) { return .alaska }
        if contains(canada, point) { return .canada }
        if (18.5...22.6).contains(point.1) && (-160.6 ... -154.5).contains(point.0) { return .hawaii }
        if (17.5...18.7).contains(point.1) && (-67.6 ... -64.4).contains(point.0) { return .caribbean }
        return nil
    }

    /// Even-odd point in polygon, with (longitude, latitude) vertices.
    static func contains(_ polygon: [(Double, Double)], _ point: (Double, Double)) -> Bool {
        var inside = false
        var j = polygon.count - 1
        for i in polygon.indices {
            let (xi, yi) = polygon[i]
            let (xj, yj) = polygon[j]
            if (yi > point.1) != (yj > point.1), point.0 < (xj - xi) * (point.1 - yi) / (yj - yi) + xi {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    /// The lower 48: the 49th parallel west of Lake of the Woods, the Great Lakes and St Lawrence
    /// border to Maine, then the Atlantic, Gulf and Mexican border, and the Pacific.
    static let contiguousUS: [(Double, Double)] = [
        (-124.8, 49.0), (-95.15, 49.0), (-94.8, 49.35), (-89.6, 48.0), (-88.4, 48.3), (-84.8, 46.9),
        (-84.1, 46.5), (-82.4, 45.3), (-82.5, 43.0), (-83.1, 42.1), (-82.4, 41.7), (-79.0, 42.8),
        (-79.2, 43.4), (-76.8, 43.6), (-76.3, 44.2), (-74.7, 45.0), (-71.5, 45.0), (-70.6, 45.7),
        (-69.2, 47.45), (-67.8, 47.1), (-67.8, 45.7), (-66.9, 44.8), (-70.0, 41.2), (-74.0, 39.0),
        (-75.5, 35.2), (-81.0, 31.0), (-80.0, 26.7), (-80.4, 24.9), (-82.0, 24.4), (-82.8, 27.8),
        (-84.3, 29.8), (-89.4, 28.9), (-94.5, 29.3), (-97.2, 25.9), (-99.5, 27.5), (-101.4, 29.8),
        (-103.0, 28.9), (-104.7, 29.8), (-106.5, 31.75), (-108.2, 31.3), (-111.1, 31.3), (-114.8, 32.5),
        (-117.2, 32.5), (-118.6, 33.9), (-120.7, 34.5), (-122.5, 37.0), (-124.4, 40.4), (-124.7, 46.3),
    ]

    /// Alaska, with its panhandle, east to the 141st meridian.
    static let alaska: [(Double, Double)] = [
        (-141.0, 71.0), (-141.0, 60.3), (-137.5, 59.0), (-135.5, 59.8), (-133.4, 58.4), (-130.0, 55.9),
        (-130.0, 54.6), (-133.0, 54.5), (-140.0, 57.5), (-152.0, 56.0), (-170.0, 52.0), (-180.0, 51.0),
        (-180.0, 66.0), (-168.0, 66.0), (-166.0, 69.0), (-156.0, 71.6),
    ]

    /// Canada, south of the Arctic islands: everything in this box that isn't the US or Alaska.
    static let canada: [(Double, Double)] = [
        (-141.0, 70.0), (-52.0, 70.0), (-52.0, 41.6), (-83.5, 41.6), (-124.8, 48.2), (-141.0, 60.3),
    ]
}
