import Foundation
import VerdictEngine

/// The part of the ride radius closer to one sample point than to any other. The radar shows each
/// area with its own point's verdict and never blends between points.
public struct SampleArea: Sendable, Equatable {
    public var position: SamplePosition
    /// The sample point, before rounding.
    public var point: GeoCoordinate
    /// The outline, clockwise from the north, without repeating the first vertex. Empty for a
    /// local radius, which has no area to draw.
    public var boundary: [GeoCoordinate]
}

extension SampleLayout {
    /// Sides of the polygon that stands in for the radius circle.
    static let circleSides = 128

    /// One area per sample point from `points(center:radius:)`, in the same order. For the fixed
    /// layout these are an octagon around the center and ring segments around it.
    public static func areas(center: GeoCoordinate, radius: Double) -> [SampleArea] {
        let points = points(center: center, radius: radius)
        guard radius > 0 else { return [SampleArea(position: .center, point: center, boundary: [])] }
        let plane = LocalPlane(origin: center)
        let circle = (0..<circleSides).map { side in
            plane.project(
                destination(from: center, bearing: Double(side) * 360 / Double(circleSides), distance: radius))
        }
        let projected = points.map { plane.project($0.exact) }
        return points.indices.map { index in
            var outline = circle
            for other in projected.indices where other != index {
                outline = clip(outline, closerTo: projected[index], than: projected[other])
            }
            return SampleArea(
                position: points[index].position, point: points[index].exact, boundary: outline.map(plane.unproject))
        }
    }

    /// The sample point whose area holds `coordinate`, which is the nearest one, or nil when it's
    /// farther from the center than the farthest point, outside the radius.
    public static func nearestPosition(to coordinate: GeoCoordinate, among points: [SamplePoint]) -> SamplePosition? {
        guard let center = points.first(where: { $0.position == .center })?.exact else { return nil }
        let radius = points.map { $0.exact.distance(to: center) }.max() ?? 0
        guard coordinate.distance(to: center) <= radius else { return nil }
        return points.min { $0.exact.distance(to: coordinate) < $1.exact.distance(to: coordinate) }?.position
    }

    /// Keeps the part of `polygon` closer to `own` than to `other` (Sutherland–Hodgman against
    /// their perpendicular bisector).
    static func clip(_ polygon: [PlanePoint], closerTo own: PlanePoint, than other: PlanePoint) -> [PlanePoint] {
        let normal = PlanePoint(x: other.x - own.x, y: other.y - own.y)
        let middle = PlanePoint(x: (own.x + other.x) / 2, y: (own.y + other.y) / 2)
        func side(_ point: PlanePoint) -> Double { (point.x - middle.x) * normal.x + (point.y - middle.y) * normal.y }
        var kept: [PlanePoint] = []
        for index in polygon.indices {
            let current = polygon[index]
            let next = polygon[(index + 1) % polygon.count]
            let currentSide = side(current)
            let nextSide = side(next)
            if currentSide <= 0 { kept.append(current) }
            if (currentSide <= 0) != (nextSide <= 0) {
                let t = currentSide / (currentSide - nextSide)
                kept.append(
                    PlanePoint(x: current.x + t * (next.x - current.x), y: current.y + t * (next.y - current.y)))
            }
        }
        return kept
    }
}

/// Metres east (x) and north (y) of a local origin.
struct PlanePoint: Equatable {
    var x: Double
    var y: Double
}

/// A flat projection around one point, accurate enough at ride-radius distances. The origin's
/// latitude is clamped to ±85° so the projection stays defined near the poles.
struct LocalPlane {
    let origin: GeoCoordinate
    let metresPerDegreeLatitude = SampleLayout.earthRadius * .pi / 180
    let metresPerDegreeLongitude: Double

    init(origin: GeoCoordinate) {
        self.origin = origin
        let latitude = min(max(origin.latitude, -85), 85)
        metresPerDegreeLongitude = metresPerDegreeLatitude * cos(latitude * .pi / 180)
    }

    func project(_ coordinate: GeoCoordinate) -> PlanePoint {
        var longitudeDelta = coordinate.longitude - origin.longitude
        longitudeDelta = (longitudeDelta + 540).truncatingRemainder(dividingBy: 360) - 180
        return PlanePoint(
            x: longitudeDelta * metresPerDegreeLongitude,
            y: (coordinate.latitude - origin.latitude) * metresPerDegreeLatitude)
    }

    func unproject(_ point: PlanePoint) -> GeoCoordinate {
        var longitude = origin.longitude + point.x / metresPerDegreeLongitude
        longitude = (longitude + 540).truncatingRemainder(dividingBy: 360) - 180
        return GeoCoordinate(latitude: origin.latitude + point.y / metresPerDegreeLatitude, longitude: longitude)
    }
}
