import MapKit
import Presentation
import SwiftUI
import VerdictEngine
import WeatherData

/// The ride radius on Apple Maps: one area per sample point in its verdict's style, and a button
/// on each area that names it and picks it. North stays up, so the compass labels stay true.
struct RadarMap: View {
    let areas: [SampleArea]
    let points: [SamplePoint]
    let hour: RadarHour
    let center: GeoCoordinate
    let radiusLabel: String
    @Binding var selected: SamplePosition
    @State private var camera: MapCameraPosition = .automatic
    /// Bumped as the camera moves, so the buttons follow the areas.
    @State private var cameraMoves = 0

    var radius: Double { points.map { $0.exact.distance(to: center) }.max() ?? 0 }

    var body: some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: [.pan, .zoom]) {
                ForEach(areas.filter { !$0.boundary.isEmpty }, id: \.position) { area in
                    let verdict = verdict(at: area.position)
                    MapPolygon(coordinates: area.boundary.map(\.location))
                        .foregroundStyle(Theme.areaFill(verdict))
                        .stroke(Theme.areaEdge(verdict), style: Theme.areaEdgeStyle(verdict))
                }
                if let area = areas.first(where: { $0.position == selected }), !area.boundary.isEmpty {
                    MapPolygon(coordinates: area.boundary.map(\.location))
                        .foregroundStyle(.clear)
                        .stroke(Theme.areaSelection, lineWidth: 2.5)
                }
                if radius > 0 {
                    MapCircle(center: center.location, radius: radius)
                        .foregroundStyle(.clear)
                        .stroke(Theme.ink.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                } else {
                    let verdict = verdict(at: .center)
                    MapCircle(center: center.location, radius: 2_500)
                        .foregroundStyle(Theme.areaFill(verdict))
                        .stroke(Theme.areaEdge(verdict), style: Theme.areaEdgeStyle(verdict))
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .onMapCameraChange(frequency: .continuous) { cameraMoves &+= 1 }
            .onTapGesture { point in
                guard let coordinate = proxy.convert(point, from: .local),
                    let position = SampleLayout.nearestPosition(to: GeoCoordinate(coordinate), among: points)
                else { return }
                selected = position
            }
            .overlay {
                AreaButtons(
                    proxy: proxy, spots: labelSpots, hour: hour, cameraMoves: cameraMoves, ringRadius: radius,
                    center: center, selected: $selected)
            }
        }
        .frame(height: 360)
        .clipShape(.rect(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Theme.cardEdge))
        .onAppear { camera = fit }
        .onChange(of: fitKey) { camera = fit }
        .onChange(of: points.map(\.position)) {
            if !points.contains(where: { $0.position == selected }) { selected = .center }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ride areas within \(radiusLabel)")
        .accessibilityIdentifier("radar.map")
    }

    func verdict(at position: SamplePosition) -> Verdict {
        hour.areas.first { $0.position == position }?.verdict ?? .unknown
    }

    var fit: MapCameraPosition {
        let span = max(radius, 4_000) * 2.4
        return .region(MKCoordinateRegion(center: center.location, latitudinalMeters: span, longitudinalMeters: span))
    }

    var fitKey: String { "\(center.latitude),\(center.longitude),\(radius)" }

    /// Where each area's button sits: on the center, partway out toward an outer point, and on an
    /// inner point, which is the middle of its area.
    var labelSpots: [(position: SamplePosition, coordinate: GeoCoordinate)] {
        let twoRings = points.contains { $0.position == .ring(.n, .inner) }
        return points.map { point in
            let share: Double =
                switch point.position {
                case .center: 0
                case .ring(_, .inner): 1
                case .ring(_, .outer): twoRings ? 0.88 : 0.775
                }
            return (
                point.position,
                GeoCoordinate(
                    latitude: center.latitude + (point.exact.latitude - center.latitude) * share,
                    longitude: center.longitude + (point.exact.longitude - center.longitude) * share)
            )
        }
    }
}

/// The areas' buttons over the map. Each reads as its area, the hour, its verdict and reasons.
private struct AreaButtons: View {
    let proxy: MapProxy
    let spots: [(position: SamplePosition, coordinate: GeoCoordinate)]
    let hour: RadarHour
    let cameraMoves: Int
    let ringRadius: Double
    let center: GeoCoordinate
    @Binding var selected: SamplePosition

    var body: some View {
        let showsDirections = directionsFit
        ZStack {
            ForEach(spots, id: \.position) { spot in
                if let area = hour.areas.first(where: { $0.position == spot.position }),
                    let point = proxy.convert(spot.coordinate.location, to: .local)
                {
                    Button {
                        selected = spot.position
                    } label: {
                        VStack(spacing: 3) {
                            if showsDirections || spot.position == .center {
                                Text(area.label)
                                    .font(.caption2.weight(.bold))
                                    .tracking(1)
                                    .foregroundStyle(Theme.ink)
                                    .shadow(color: .black.opacity(0.9), radius: 2)
                            }
                            VerdictPill(verdict: area.verdict, compact: true)
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(area.spoken)
                    .accessibilityAddTraits(selected == spot.position ? .isSelected : [])
                    .accessibilityIdentifier(identifier(spot.position))
                    .position(point)
                }
            }
        }
    }

    /// Direction labels only when the ring is wide enough on screen for them not to crowd.
    var directionsFit: Bool {
        guard ringRadius > 0, let middle = proxy.convert(center.location, to: .local),
            let north = proxy.convert(
                GeoCoordinate(latitude: center.latitude + ringRadius / 111_000, longitude: center.longitude).location,
                to: .local)
        else { return false }
        return abs(middle.y - north.y) >= 110
    }

    func identifier(_ position: SamplePosition) -> String {
        switch position {
        case .center: "radar.area.here"
        case .ring(let direction, .outer): "radar.area.\(direction)"
        case .ring(let direction, .inner): "radar.area.\(direction).inner"
        }
    }
}

extension GeoCoordinate {
    var location: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    init(_ location: CLLocationCoordinate2D) {
        self.init(latitude: location.latitude, longitude: location.longitude)
    }
}
