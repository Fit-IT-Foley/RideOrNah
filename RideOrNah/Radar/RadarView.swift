import Presentation
import SwiftUI
import VerdictEngine

/// Where to ride, hour by hour, as the "Radar — today" design board draws it: the ride radius
/// split into one area per forecast point, a timeline to move through the day, and the reasons
/// for the area picked.
struct RadarView: View {
    @Environment(AppModel.self) private var model
    @Environment(ForecastController.self) private var forecast
    @State private var showsSettings = false
    /// Nil follows the content's opening hour.
    @State private var hourIndex: Int?
    @State private var selected: SamplePosition = .center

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
                    freshness(radar)
                    if let unknown = radar.unknown { unknownCard(unknown) }
                    if !radar.hours.isEmpty { hours(radar) }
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
        .onChange(of: forecast.radar?.hours.first?.start) { hourIndex = nil }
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

    @ViewBuilder
    func hours(_ radar: RadarContent) -> some View {
        let index = min(max(hourIndex ?? radar.openingIndex, 0), radar.hours.count - 1)
        let hour = radar.hours[index]
        let area = hour.areas.first { $0.position == selected } ?? hour.areas[0]
        if let label = radar.dayLabel {
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(text: label)
                if let note = radar.dayNote { Text(note).font(.subheadline).foregroundStyle(Theme.inkSecondary) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("radar.tomorrow")
        }
        clearLine(hour)
        if let place = forecast.place {
            RadarMap(
                areas: forecast.radarAreas, points: forecast.radarPoints, hour: hour, center: place.coordinate,
                radiusLabel: radar.radiusLabel, selected: $selected)
            legend
        }
        Card {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(hour.label).font(Theme.display(.largeTitle, weight: .semibold)).foregroundStyle(Theme.ink)
                    Text(hour.note).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                Spacer()
                Text(hour.countText).font(.footnote).foregroundStyle(Theme.inkSecondary)
                    .multilineTextAlignment(.trailing)
            }
            .accessibilityHidden(true)
            HourScrubber(
                hours: radar.hours, sunrise: radar.sunrise, sunset: radar.sunset,
                index: Binding(get: { index }, set: { hourIndex = $0 }))
        }
        reasons(area, at: hour)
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

    var legend: some View {
        ViewThatFits {
            HStack(spacing: 16) { legendItems }
            VStack(alignment: .leading, spacing: 6) { legendItems }
        }
        .font(.caption)
        .foregroundStyle(Theme.inkSecondary)
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }

    @ViewBuilder var legendItems: some View {
        ForEach([Verdict.ride, .maybe, .nah, .unknown], id: \.self) { verdict in
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.areaFill(verdict))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2).stroke(
                            Theme.areaEdge(verdict), style: Theme.areaEdgeStyle(verdict))
                    )
                    .frame(width: 12, height: 12)
                Text(VerdictPill.spoken(verdict))
            }
        }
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
