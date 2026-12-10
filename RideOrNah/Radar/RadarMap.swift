import LiveRain
import MapKit
import Presentation
import RiderSettings
import SwiftUI
import VerdictEngine
import WeatherData

/// The ride radius on Apple Maps. A canvas over the map draws the areas in their verdict's style
/// (Quick glance) or as outlines (Live radar with ride areas on), the rain, and storm paths;
/// buttons over it name and pick each area and storm cell. North stays up, so each map tile is
/// an upright rectangle and the compass labels stay true.
struct RadarMap: View {
    let mode: RainController.Mode
    let layers: RainController.Layers
    let areas: [SampleArea]
    let points: [SamplePoint]
    /// The hour the areas show: the selected hour in Quick glance, the current one in Live radar.
    let hour: RadarHour?
    let center: GeoCoordinate
    let radiusLabel: String
    @Binding var selected: SamplePosition
    let rain: RainController
    let units: UnitSystem
    @State private var camera: MapCameraPosition = .automatic
    /// Bumped as the camera moves, so the canvas and buttons follow the map.
    @State private var cameraMoves = 0

    var radius: Double { points.map { $0.exact.distance(to: center) }.max() ?? 0 }
    var showsAreas: Bool { mode == .glance || layers.areas }
    var showsCells: Bool { layers.paths || mode == .live }

    var body: some View {
        MapReader { proxy in
            // Pinch to zoom only: a one-finger swipe on this tall map scrolls the screen.
            Map(position: $camera, interactionModes: [.zoom])
                .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
                .onMapCameraChange(frequency: .continuous) { cameraMoves &+= 1 }
                .onMapCameraChange(frequency: .onEnd) { context in
                    // Overlays placed before the map had its size catch up here.
                    cameraMoves &+= 1
                    let region = context.region
                    rain.setVisibleBounds(
                        GeoBounds(
                            north: region.center.latitude + region.span.latitudeDelta / 2,
                            south: region.center.latitude - region.span.latitudeDelta / 2,
                            west: region.center.longitude - region.span.longitudeDelta / 2,
                            east: region.center.longitude + region.span.longitudeDelta / 2))
                }
                .overlay {
                    RadarCanvas(
                        proxy: proxy, cameraMoves: cameraMoves, mode: mode, layers: layers, areas: areas,
                        hour: hour, center: center, radius: radius, selected: selected, rain: rain
                    )
                    .allowsHitTesting(false)
                }
                .onTapGesture { point in
                    guard showsAreas, let coordinate = proxy.convert(point, from: .local),
                        let position = SampleLayout.nearestPosition(to: GeoCoordinate(coordinate), among: points)
                    else { return }
                    selected = position
                }
                .overlay {
                    ZStack {
                        if showsAreas, let hour {
                            AreaButtons(
                                proxy: proxy, spots: labelSpots, hour: hour, cameraMoves: cameraMoves,
                                ringRadius: radius, center: center, selected: $selected)
                        }
                        if showsCells {
                            CellButtons(proxy: proxy, cameraMoves: cameraMoves, rain: rain)
                        }
                        if mode == .live && !layers.areas {
                            YouSpot(proxy: proxy, cameraMoves: cameraMoves, center: center)
                        }
                        MapMarks(proxy: proxy, cameraMoves: cameraMoves, center: center, units: units)
                    }
                }
        }
        .onAppear { camera = fit }
        .task {
            try? await Task.sleep(for: .milliseconds(400))
            cameraMoves &+= 1
        }
        .onChange(of: fitKey) { camera = fit }
        .onChange(of: points.map(\.position)) {
            if !points.contains(where: { $0.position == selected }) { selected = .center }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(mode == .glance ? "Ride areas within \(radiusLabel)" : "Live radar within \(radiusLabel)")
        .accessibilityIdentifier("radar.map")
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

/// Everything drawn in map coordinates: the roads scrim, areas, rain, the radius ring, storm
/// paths and the selected cell's ring.
private struct RadarCanvas: View {
    let proxy: MapProxy
    let cameraMoves: Int
    let mode: RainController.Mode
    let layers: RainController.Layers
    let areas: [SampleArea]
    let hour: RadarHour?
    let center: GeoCoordinate
    let radius: Double
    let selected: SamplePosition
    let rain: RainController

    var body: some View {
        let frame = rain.drawsRain ? rain.drawnFrame : nil
        let tiles = frame.flatMap { rain.tiles[$0] }.map { Array($0.keys) } ?? []
        let images = tiles.compactMap { tile in frame.flatMap { rain.image(frame: $0, tile: tile) }.map { (tile, $0) } }
        let tracks = layers.paths ? rain.nearbyTracks : []
        let selectedTrack = rain.tracks.first { $0.id == rain.selectedCell }
        Canvas { context, size in
            _ = cameraMoves
            if !layers.roads {
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.ground.opacity(0.62)))
            }
            if mode == .glance {
                for area in areas where !area.boundary.isEmpty {
                    let verdict = verdict(area.position)
                    guard let path = path(area.boundary) else { continue }
                    context.fill(path, with: .color(Theme.areaFill(verdict)))
                    context.stroke(path, with: .color(Theme.areaEdge(verdict)), style: Theme.areaEdgeStyle(verdict))
                }
                if radius == 0, let path = path(circle(2_500)) {
                    let verdict = verdict(.center)
                    context.fill(path, with: .color(Theme.areaFill(verdict)))
                    context.stroke(path, with: .color(Theme.areaEdge(verdict)), style: Theme.areaEdgeStyle(verdict))
                }
            }
            for (tile, image) in images {
                let bounds = WebMercator.bounds(of: tile)
                guard let northWest = proxy.convert(bounds.northWest.location, to: .local),
                    let southEast = proxy.convert(bounds.southEast.location, to: .local)
                else { continue }
                context.draw(
                    Image(decorative: image, scale: 1),
                    in: CGRect(
                        x: northWest.x, y: northWest.y, width: southEast.x - northWest.x,
                        height: southEast.y - northWest.y))
            }
            if mode == .live && layers.areas {
                for area in areas where !area.boundary.isEmpty {
                    guard let path = path(area.boundary) else { continue }
                    context.stroke(path, with: .color(Theme.areaEdge(verdict(area.position))), lineWidth: 1.5)
                }
            }
            if mode == .glance || layers.areas, let area = areas.first(where: { $0.position == selected }),
                !area.boundary.isEmpty, let path = path(area.boundary)
            {
                context.stroke(path, with: .color(Theme.areaSelection), lineWidth: 2.5)
            }
            if radius > 0, let ring = path(circle(radius)) {
                context.stroke(
                    ring, with: .color(Theme.ink.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            }
            for track in tracks {
                guard let stormPath = track.path, let cone = path(stormPath.cone),
                    let mark = path(stormPath.mark, closed: false),
                    let start = proxy.convert(stormPath.start.location, to: .local)
                else { continue }
                context.fill(cone, with: .color(.white.opacity(0.1)))
                context.stroke(
                    cone, with: .color(Theme.ink.opacity(0.9)), style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
                context.stroke(mark, with: .color(Theme.ink), lineWidth: 1.5)
                context.fill(
                    Path(ellipseIn: CGRect(x: start.x - 3, y: start.y - 3, width: 6, height: 6)),
                    with: .color(Theme.ink))
            }
            if let selectedTrack {
                let cell = frame.flatMap { selectedTrack.cells[$0] } ?? (mode == .glance ? selectedTrack.newest : nil)
                if let cell, let northWest = proxy.convert(cell.bounds.northWest.location, to: .local),
                    let southEast = proxy.convert(cell.bounds.southEast.location, to: .local)
                {
                    let side = max(abs(southEast.x - northWest.x), abs(southEast.y - northWest.y), 24) + 16
                    let middle = CGPoint(x: (northWest.x + southEast.x) / 2, y: (northWest.y + southEast.y) / 2)
                    context.stroke(
                        Path(
                            ellipseIn: CGRect(x: middle.x - side / 2, y: middle.y - side / 2, width: side, height: side)
                        ),
                        with: .color(Theme.ink), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                }
            }
        }
    }

    func verdict(_ position: SamplePosition) -> Verdict {
        hour?.areas.first { $0.position == position }?.verdict ?? .unknown
    }

    func path(_ coordinates: [GeoCoordinate], closed: Bool = true) -> Path? {
        let points = coordinates.compactMap { proxy.convert($0.location, to: .local) }
        guard points.count == coordinates.count, points.count > 1 else { return nil }
        var path = Path()
        path.addLines(points)
        if closed { path.closeSubpath() }
        return path
    }

    func circle(_ metres: Double) -> [GeoCoordinate] {
        (0..<96).map { step in
            let angle = Double(step) / 96 * 2 * .pi
            return center.offset(east: sin(angle) * metres, north: cos(angle) * metres)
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
                            if let temperature = area.temperature {
                                Text(temperature)
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(Theme.ink)
                                    .shadow(color: .black.opacity(0.9), radius: 2)
                            }
                        }
                        .frame(minWidth: 72, minHeight: 44)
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

/// A 48 pt target on each storm cell, which picks it here and in Near you.
private struct CellButtons: View {
    let proxy: MapProxy
    let cameraMoves: Int
    let rain: RainController

    var body: some View {
        let rows = rain.content?.rows ?? []
        ZStack {
            ForEach(rain.nearbyTracks) { track in
                if let point = proxy.convert(track.newest.centroid.location, to: .local) {
                    let row = rows.first { $0.id == track.id }
                    Button {
                        rain.selectedCell = rain.selectedCell == track.id ? nil : track.id
                    } label: {
                        Color.clear.frame(width: 48, height: 48).contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(row?.spoken ?? "\(track.newest.strength.word) rain")
                    .accessibilityAddTraits(rain.selectedCell == track.id ? .isSelected : [])
                    .accessibilityIdentifier("radar.cell")
                    .position(point)
                }
            }
        }
    }
}

/// The YOU marker on the evaluation location, following the camera.
private struct YouSpot: View {
    let proxy: MapProxy
    let cameraMoves: Int
    let center: GeoCoordinate

    var body: some View {
        ZStack {
            if let point = proxy.convert(center.location, to: .local) {
                // The dot, not the label above it, sits on the place.
                YouMarker().position(point).offset(y: -8)
            }
        }
    }
}

/// The rider's place when ride areas are off: a pulsing dot labelled YOU.
private struct YouMarker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 3) {
            Text("YOU")
                .font(.caption2.weight(.bold))
                .tracking(1)
                .foregroundStyle(Theme.ink)
                .shadow(color: .black.opacity(0.9), radius: 2)
            ZStack {
                Circle().fill(Theme.accent.opacity(0.3)).frame(width: 26, height: 26)
                    .scaleEffect(pulse ? 1.3 : 0.7)
                    .opacity(pulse ? 0 : 1)
                    .animation(
                        reduceMotion ? nil : .easeOut(duration: 1.6).repeatForever(autoreverses: false), value: pulse)
                Circle().fill(Theme.accent).overlay(Circle().strokeBorder(Theme.ink, lineWidth: 2))
                    .frame(width: 14, height: 14)
            }
        }
        .onAppear { pulse = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your place")
        .accessibilityIdentifier("radar.you")
    }
}

/// A north arrow and a 10 mi (or 10 km) scale bar.
private struct MapMarks: View {
    let proxy: MapProxy
    let cameraMoves: Int
    let center: GeoCoordinate
    let units: UnitSystem

    var body: some View {
        let metres = units == .metric ? 10_000.0 : 16_093.44
        let a = proxy.convert(center.location, to: .local)
        let b = proxy.convert(center.offset(east: metres, north: 0).location, to: .local)
        let length = a.flatMap { a in b.map { abs($0.x - a.x) } } ?? 0
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    Image(systemName: "location.north.fill").font(.caption)
                    Text("N").font(.caption2.weight(.bold))
                }
                .foregroundStyle(Theme.ink)
                .frame(width: 32, height: 40)
                .adaptiveSurface(in: .capsule)
                .padding(.top, 60)
                .padding(.trailing, 12)
                .accessibilityHidden(true)
            }
            .overlay(alignment: .topLeading) {
                if length > 8 && length < 300 {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(units == .metric ? "10 km" : "10 mi").font(.caption2.weight(.semibold))
                        Rectangle().frame(width: length, height: 2)
                    }
                    .foregroundStyle(Theme.ink)
                    .shadow(color: .black.opacity(0.8), radius: 2)
                    .padding(.top, 64)
                    .padding(.leading, 14)
                    .accessibilityHidden(true)
                }
            }
            .allowsHitTesting(false)
    }
}

extension GeoCoordinate {
    var location: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    init(_ location: CLLocationCoordinate2D) {
        self.init(latitude: location.latitude, longitude: location.longitude)
    }
}
