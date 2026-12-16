import LiveRain
import Presentation
import RiderSettings
import SwiftUI
import VerdictEngine

/// Where to ride, as the "Radar — Quick glance, Live radar, Velocity" board draws it: a view
/// switch, a line that answers for the view, the map with its layers and time panel inside it,
/// then the view's key and details.
struct RadarView: View {
    @Environment(AppModel.self) private var model
    @Environment(ForecastController.self) private var forecast
    @Environment(RainController.self) private var rain
    @State private var showsSettings = false
    /// Nil follows the content's opening hour.
    @State private var hourIndex: Int?
    @State private var selected: SamplePosition = .center
    @State private var hourPlayback = RadarPlayback()
    @State private var hourPlayer: Task<Void, Never>?

    static let mapHeight: CGFloat = 600
    /// Room at the map's top for the layer chips and the verdict key, the same in both views so
    /// the map never moves when the key comes and goes.
    static let mapTopInset: CGFloat = 92

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("WHERE TO RIDE")
                    Text(".").foregroundStyle(Theme.accent)
                }
                .font(Theme.display(.largeTitle))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                if let preferences = model.preferences {
                    PlaceChips(preferences: preferences, identifierPrefix: "radar")
                }
                if forecast.isLocked {
                    LockedCard(title: "Radar")
                } else if let radar = forecast.radar {
                    RadarModePicker(mode: Binding(get: { rain.mode }, set: { setMode($0) }))
                    freshness(radar)
                    if let unknown = radar.unknown { unknownCard(unknown) }
                    content(radar)
                }
                WeatherAttributionView(info: forecast.attribution).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .refreshable { await forecast.refresh(.manual) }
        .background(Theme.ground)
        .accessibilityIdentifier("radar.screen")
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .overlay(alignment: .top) {
            if let message = forecast.message {
                Text(message)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .foregroundStyle(Theme.ink)
                    .adaptiveSurface(in: .capsule)
                    .accessibilityIdentifier("radar.message")
            }
        }
        .task { await forecast.refresh(.foreground) }
        .task(id: forecast.radar?.hours.first?.start) { await rebuildAtTheNextHour() }
        .task(id: rainKey) { updateRain() }
        .onChange(of: forecast.radar?.hours.first?.start) { hourIndex = nil }
        .onDisappear { stopHours() }
    }

    /// What the rain side depends on: the place, today's radius and access.
    var rainKey: String {
        let place = forecast.place.map { "\($0.coordinate.latitude),\($0.coordinate.longitude)" } ?? "none"
        return "\(place)|\(radius.rawValue)|\(forecast.isLocked)"
    }

    var radius: RadiusPreset {
        model.preferences?.radius(on: forecast.clock(), calendar: forecast.calendar) ?? .km40
    }

    func updateRain() {
        rain.update(place: forecast.place, radius: radius, locked: forecast.isLocked)
    }

    func setMode(_ mode: RainController.Mode) {
        stopHours()
        rain.setMode(mode)
    }

    /// Keeps the timeline starting at the current hour while the screen is open.
    func rebuildAtTheNextHour() async {
        let now = forecast.clock()
        guard let hour = forecast.calendar.dateInterval(of: .hour, for: now) else { return }
        try? await Task.sleep(for: .seconds(hour.end.timeIntervalSince(now) + 1))
        if !Task.isCancelled { forecast.evaluate() }
    }

    var header: some View {
        HStack {
            Wordmark()
            Spacer()
            Button {
                showsSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .foregroundStyle(Theme.ink)
                    .adaptiveSurface(in: .circle)
            }
            .accessibilityLabel("Settings")
        }
    }

    func freshness(_ radar: RadarContent) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(radar.freshness).font(.footnote).foregroundStyle(Theme.inkSecondary)
                .accessibilityIdentifier("radar.freshness")
            if let stale = radar.staleNote {
                Label(stale, systemImage: "clock.arrow.circlepath").font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.reasonWarm)
            }
            ForEach(radar.notes, id: \.self) { note in
                Label(note, systemImage: "info.circle").font(.footnote).foregroundStyle(Theme.inkTertiary)
                    .accessibilityIdentifier("radar.note")
            }
        }
    }

    func unknownCard(_ unknown: UnknownContent) -> some View {
        Card {
            Text(unknown.title).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
                .accessibilityIdentifier("radar.unknown.title")
            Text(unknown.detail).foregroundStyle(Theme.inkSecondary)
            if let action = unknown.action {
                Button(action) {
                    if unknown.cause == .noLocation {
                        showsSettings = true
                    } else {
                        Task { await forecast.refresh(.manual) }
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("radar.unknown.action")
            }
        }
    }

    // MARK: The view's content

    @ViewBuilder
    func content(_ radar: RadarContent) -> some View {
        let index = radar.hours.isEmpty ? 0 : min(max(hourIndex ?? radar.openingIndex, 0), radar.hours.count - 1)
        let hour = radar.hours.isEmpty ? nil : radar.hours[index]
        switch rain.mode {
        case .glance:
            if let hour {
                if let label = radar.dayLabel {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionLabel(text: label)
                        if let note = radar.dayNote {
                            Text(note).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("radar.tomorrow")
                }
                clearLine(hour)
                map(radar, hour: hour, index: index)
                HourKeyCard()
                let area = hour.areas.first { $0.position == selected } ?? hour.areas[0]
                reasons(area, at: hour)
                if rain.currentLayers.paths, let credit = rain.content?.credit {
                    RainCreditLine(credit: credit, link: rain.content?.creditLink)
                }
            }
        case .live:
            let current = radar.isTomorrow ? nil : radar.hours.first
            liveAnswer
            map(radar, hour: current, index: index)
            if rain.currentLayers.areas, let current {
                let area = current.areas.first { $0.position == selected } ?? current.areas[0]
                reasons(area, at: current)
            }
            if let live = rain.content {
                RainKeyCard(key: live.key)
                if live.showsNearYou {
                    NearYouCard(
                        rows: live.rows, empty: live.emptyNearYou,
                        selected: Binding(get: { rain.selectedCell }, set: { rain.selectedCell = $0 }))
                }
                if let credit = live.credit {
                    RainCreditLine(credit: credit, link: live.creditLink)
                }
            }
        }
    }

    func clearLine(_ hour: RadarHour) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Rectangle().fill(Theme.inkSecondary).frame(width: 28, height: 1)
                SectionLabel(text: hour.heading)
            }
            Text(
                "\(Text(hour.clear.lead))\(Text(hour.clear.highlight).foregroundStyle(Theme.accent))\(Text(hour.clear.tail))"
            )
            .font(Theme.display(.title, weight: .bold))
            .foregroundStyle(Theme.ink)
            .accessibilityLabel("\(hour.heading): \(hour.clear.text)")
            .accessibilityIdentifier("radar.clear")
        }
    }

    /// Live radar's line: what's raining here and the nearest storm, or why there's no radar.
    @ViewBuilder var liveAnswer: some View {
        let live = rain.content
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Rectangle().fill(Theme.inkSecondary).frame(width: 28, height: 1)
                SectionLabel(text: live?.eyebrow ?? "Live radar")
            }
            let answer = live?.answer ?? RadarClearLine(lead: "Loading the radar.", highlight: "", tail: "")
            Text(
                "\(Text(answer.lead))\(Text(answer.highlight).foregroundStyle(Theme.rainBand(6)))\(Text(answer.tail))"
            )
            .font(Theme.display(.title, weight: .bold))
            .foregroundStyle(Theme.ink)
            .accessibilityLabel(live?.spoken ?? answer.text)
            .accessibilityIdentifier("radar.answer")
        }
    }

    // MARK: The map

    func map(_ radar: RadarContent, hour: RadarHour?, index: Int) -> some View {
        let layers = rain.currentLayers
        let live = rain.content
        return ZStack {
            if let place = forecast.place {
                RadarMap(
                    mode: rain.mode, layers: layers, areas: forecast.radarAreas, points: forecast.radarPoints,
                    hour: hour, center: place.coordinate, radiusLabel: radar.radiusLabel, selected: $selected,
                    rain: rain, units: forecast.formatter.units
                )
                .safeAreaPadding(.top, Self.mapTopInset)
                .safeAreaPadding(.bottom, 176)
            } else {
                Theme.card
            }
        }
        .frame(height: Self.mapHeight)
        .overlay(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                MapLayerChips(
                    mode: rain.mode,
                    layers: Binding(get: { layers }, set: { rain.setLayers($0, for: rain.mode) }))
                if rain.mode == .glance || layers.areas {
                    VerdictKey()
                }
                if rain.mode == .live, let status = live?.status {
                    RadarStatusChip(text: status)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        }
        .overlay {
            if rain.mode == .live, let noData = live?.noData {
                RadarNoDataCard(title: noData.title, detail: noData.body)
            }
        }
        .overlay(alignment: .bottom) {
            timePanel(radar, index: index).padding(10)
        }
        .padding(.horizontal, -20)
    }

    @ViewBuilder
    func timePanel(_ radar: RadarContent, index: Int) -> some View {
        switch rain.mode {
        case .glance:
            let hour = radar.hours[index]
            RadarTimePanel(
                time: hour.label, note: hour.note.isEmpty ? "Forecast" : hour.note,
                noteColor: hour.note.isEmpty ? Theme.inkQuiet : Theme.accent, summary: hour.countText,
                isPlaying: hourPlayback.isPlaying, isEnabled: radar.hours.count > 1, play: { toggleHours(radar) },
                strip: {
                    HourScrubber(
                        hours: radar.hours, sunrise: radar.sunrise, sunset: radar.sunset,
                        index: Binding(
                            get: { index },
                            set: {
                                stopHours()
                                hourIndex = $0
                            }), showsLegend: false)
                })
        case .live:
            let live = rain.content
            let stop = live.flatMap { $0.stops.indices.contains(rain.stopIndex) ? $0.stops[rain.stopIndex] : nil }
            let playable = live?.isPlayable == true
            RadarTimePanel(
                time: playable ? stop?.timeLabel ?? "" : "No radar",
                note: playable ? stop?.note ?? "" : live?.noData?.title ?? "Loading",
                noteColor: live?.status != nil ? Theme.stale : Theme.inkSecondary,
                summary: playable ? live?.summary ?? "" : "",
                isPlaying: rain.playback.isPlaying, isEnabled: playable, play: { rain.togglePlay() },
                strip: {
                    FrameScrubber(
                        stops: live?.stops ?? [],
                        index: Binding(get: { rain.stopIndex }, set: { rain.select(stop: $0) }), isEnabled: playable)
                })
        }
    }

    // MARK: Quick glance playback

    func toggleHours(_ radar: RadarContent) {
        if hourPlayback.isPlaying {
            stopHours()
            return
        }
        let count = radar.hours.count
        let start = min(max(hourIndex ?? radar.openingIndex, 0), count - 1)
        hourIndex = hourPlayback.play(from: start, count: count)
        hourPlayer = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: RainController.hourStep)
                guard !Task.isCancelled, let hours = forecast.radar?.hours, !hours.isEmpty else { return }
                hourIndex = hourPlayback.nextHour(after: hourIndex ?? 0, count: hours.count)
            }
        }
    }

    func stopHours() {
        hourPlayer?.cancel()
        hourPlayer = nil
        hourPlayback.stop()
    }

    func reasons(_ area: RadarArea, at hour: RadarHour) -> some View {
        Card {
            HStack {
                SectionLabel(text: "\(area.name) · \(hour.label)")
                Spacer()
                VerdictPill(verdict: area.verdict)
            }
            ForEach(Array(area.reasons.enumerated()), id: \.offset) { _, reason in
                HStack(alignment: .top, spacing: 12) {
                    SeverityTag(severity: reason.severity)
                    Text(
                        "\(Text(reason.title).fontWeight(.semibold))\(Text(reason.limit.map { " \($0)" } ?? "").foregroundStyle(Theme.inkTertiary))"
                    )
                    .foregroundStyle(Theme.ink)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("radar.reason")
            }
            if let note = area.note { Text(note).foregroundStyle(Theme.inkSecondary) }
            Text("Tap an area on the map to see its reasons.").font(.footnote).foregroundStyle(Theme.inkTertiary)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("radar.reasons")
    }
}
