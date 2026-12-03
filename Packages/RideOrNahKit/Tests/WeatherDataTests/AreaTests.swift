import Foundation
import Testing
import VerdictEngine

@testable import WeatherData

/// The radar's areas: each the part of the radius closest to its own sample point.
struct AreaTests {
    static let plane = LocalPlane(origin: TestTime.newYork)

    static func projected(_ area: SampleArea) -> [PlanePoint] { area.boundary.map(plane.project) }

    static func surface(_ outline: [PlanePoint]) -> Double {
        abs(
            outline.indices.reduce(0) { sum, index in
                let next = outline[(index + 1) % outline.count]
                return sum + outline[index].x * next.y - next.x * outline[index].y
            }) / 2
    }

    static func contains(_ outline: [PlanePoint], _ point: PlanePoint) -> Bool {
        var inside = false
        for index in outline.indices {
            let a = outline[index]
            let b = outline[(index + 1) % outline.count]
            if (a.y > point.y) != (b.y > point.y), point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
        }
        return inside
    }

    /// Outer ring points sit on the radius edge, so check a spot just inside each point.
    static func holdsItsPoint(_ area: SampleArea, plane: LocalPlane = AreaTests.plane) -> Bool {
        let point = plane.project(area.point)
        return contains(area.boundary.map(plane.project), PlanePoint(x: point.x * 0.97, y: point.y * 0.97))
    }

    static func distances(_ area: SampleArea) -> [Double] { area.boundary.map { $0.distance(to: TestTime.newYork) } }

    static func near(_ value: Double, _ expected: Double) -> Bool { abs(value - expected) <= expected * 0.01 }

    static func area(_ areas: [SampleArea], _ position: SamplePosition) -> SampleArea {
        areas.first { $0.position == position }!
    }

    static func fillTheRadius(_ areas: [SampleArea], radius: Double) -> Bool {
        let total = areas.map { surface(projected($0)) }.reduce(0, +)
        return abs(total - .pi * radius * radius) <= .pi * radius * radius * 0.01
    }

    // Scenario: ride-radar: Nine areas at the default radius
    @Test("Nine areas at the default radius")
    func nineAreasAtTheDefaultRadius() {
        let areas = SampleLayout.areas(center: TestTime.newYork, radius: 40_000)
        #expect(areas.map(\.position) == [.center] + CompassDirection.allCases.map { .ring($0, .outer) })
        #expect(areas.allSatisfy { Self.holdsItsPoint($0) })
        #expect(Self.fillTheRadius(areas, radius: 40_000))
        // The center is an octagon whose sides sit halfway to the ring points.
        let center = Self.area(areas, .center)
        #expect(center.boundary.count == 8)
        #expect(Self.distances(center).allSatisfy { Self.near($0, 20_000 / cos(.pi / 8)) })
        #expect(Self.near(Self.distances(Self.area(areas, .ring(.n, .outer))).max()!, 40_000))
    }

    // Scenario: ride-radar: Seventeen areas at a large radius
    @Test("Seventeen areas at a large radius")
    func seventeenAreasAtALargeRadius() {
        let areas = SampleLayout.areas(center: TestTime.newYork, radius: 160_000)
        #expect(areas.count == 17)
        #expect(areas.allSatisfy { Self.holdsItsPoint($0) })
        #expect(Self.fillTheRadius(areas, radius: 160_000))
        // Inner-ring areas run from a quarter to three quarters of the radius, outer ones to the edge.
        let inner = Self.distances(Self.area(areas, .ring(.n, .inner)))
        #expect(Self.near(inner.min()!, 40_000 / cos(.pi / 8)))
        #expect(Self.near(inner.max()!, 120_000 / cos(.pi / 8)))
        let outer = Self.distances(Self.area(areas, .ring(.n, .outer)))
        #expect(Self.near(outer.min()!, 120_000 / cos(.pi / 8)))
        #expect(Self.near(outer.max()!, 160_000))
    }

    @Test func localRadiusHasOnlyTheCenterAndNothingToDraw() {
        let areas = SampleLayout.areas(center: TestTime.newYork, radius: 0)
        #expect(areas.map(\.position) == [.center])
        #expect(areas[0].boundary.isEmpty)
    }

    @Test func aTapFindsTheAreaItFallsIn() {
        let points = SampleLayout.points(center: TestTime.newYork, radius: 40_000)
        let westish = SampleLayout.destination(from: TestTime.newYork, bearing: 270, distance: 30_000)
        #expect(SampleLayout.nearestPosition(to: westish, among: points) == .ring(.w, .outer))
        let nearby = SampleLayout.destination(from: TestTime.newYork, bearing: 100, distance: 5_000)
        #expect(SampleLayout.nearestPosition(to: nearby, among: points) == .center)
        let beyond = SampleLayout.destination(from: TestTime.newYork, bearing: 270, distance: 45_000)
        #expect(SampleLayout.nearestPosition(to: beyond, among: points) == nil)
    }

    @Test func areasNearTheDatelineStayClosed() {
        let fiji = GeoCoordinate(latitude: -17.7, longitude: 179.9)
        let areas = SampleLayout.areas(center: fiji, radius: 40_000)
        #expect(areas.count == 9)
        #expect(areas.allSatisfy { Self.holdsItsPoint($0, plane: LocalPlane(origin: fiji)) })
    }
}
