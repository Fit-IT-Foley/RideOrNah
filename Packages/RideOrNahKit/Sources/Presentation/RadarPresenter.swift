import Foundation
import RiderSettings
import VerdictEngine
import WeatherData

/// One area of the ride radius at one hour.
public struct RadarArea: Sendable, Equatable {
    public var position: SamplePosition
    /// `HERE`, or the compass direction such as `NW`.
    public var label: String
    /// `Here`, `Northwest`, or `Northwest, 50 mi` when the direction has two areas.
    public var name: String
    public var verdict: Verdict
    /// `RIDE`, `MAYBE`, `NAH` or `CAN'T TELL`.
    public var word: String
    /// The point's forecast air temperature for the hour, such as `68°`, or nil when there's none.
    public var temperature: String?
    public var reasons: [ReasonRow]
    /// Shown instead of reasons: `Nothing breaks your limits at 5 PM`, or why it can't tell.
    public var note: String?
    /// For VoiceOver: the area, the hour, the verdict in words, and its reasons.
    public var spoken: String
}

/// The sentence over the map. `highlight` is the part shown in the accent color.
public struct RadarClearLine: Sendable, Equatable {
    public var lead: String
    public var highlight: String
    public var tail: String

    public init(lead: String, highlight: String, tail: String) {
        self.lead = lead
        self.highlight = highlight
        self.tail = tail
    }

    public var text: String { lead + highlight + tail }
}

/// One hour on the radar's timeline, with every area's verdict for it.
public struct RadarHour: Sendable, Equatable {
    public var start: Date
    /// `5 PM`.
    public var label: String
    /// `8 AM · now`, `At 5 PM` or `Tomorrow · 7 AM`, over the clear line.
    public var heading: String
    /// `Now · Ride window · After sunset`, or empty.
    public var note: String
    public var rideCount: Int
    public var areaCount: Int
    /// `8 of 9 areas Ride`, or `Ride here` for a local radius.
    public var countText: String
    public var inRideWindow: Bool
    public var beforeSunrise: Bool
    public var afterSunset: Bool
    public var clear: RadarClearLine
    public var areas: [RadarArea]
    /// For VoiceOver on the hour control: `5 PM, ride window, after sunset, 8 of 9 areas Ride`.
    public var spoken: String
}

public struct RadarContent: Sendable, Equatable {
    /// Empty when there's nothing to show, such as offline with no saved forecast.
    public var hours: [RadarHour]
    /// The hour the timeline opens on.
    public var openingIndex: Int
    /// True once today's riding is over and the timeline shows tomorrow.
    public var isTomorrow: Bool
    /// `Tomorrow, Thu 26 Nov`, only when showing tomorrow.
    public var dayLabel: String?
    /// Why tomorrow is shown.
    public var dayNote: String?
    public var sunrise: Date?
    public var sunset: Date?
    public var isLocal: Bool
    /// `25 mi`, `Local`.
    public var radiusLabel: String
    /// `Home · Wed 25 Nov · Updated 12 min ago`.
    public var freshness: String
    public var staleNote: String?
    public var notes: [String]
    public var unknown: UnknownContent?
}

/// Everything the Radar screen says: one engine pass over the hours shown, at every sample point.
public struct RadarPresenter: Sendable {
    public var formatter: DisplayFormatter

    public init(formatter: DisplayFormatter) { self.formatter = formatter }

    public func content(
        outlook: [DayEvaluation]?, snapshot: ForecastSnapshot?, place: ResolvedLocation?, profile: RiderProfile,
        radius: RadiusPreset, now: Date
    ) -> RadarContent {
        let today = TodayPresenter(formatter: formatter)
        var content = RadarContent(
            hours: [], openingIndex: 0, isTomorrow: false, dayLabel: nil, dayNote: nil, sunrise: nil, sunset: nil,
            isLocal: radius == .local, radiusLabel: radius.label(in: formatter.units),
            freshness: today.freshnessLine(place: place, snapshot: snapshot, now: now), staleNote: nil, notes: [],
            unknown: nil)
        content.notes = notes(snapshot: snapshot, today: outlook?.first)

        guard place != nil else { return unknown(.noLocation, into: content) }
        guard let snapshot, let first = outlook?.first,
            let input = snapshot.evaluationInput(profile: profile.snapshot, now: now, calendar: formatter.calendar)
        else {
            return unknown(today.cause(for: snapshot?.outcome), into: content)
        }
        if case .stale = first.freshness { content.staleNote = "Based on an older forecast" }

        let calendar = formatter.calendar
        let showsTomorrow = first.status != .evaluated && (outlook?.count ?? 0) > 1
        let day = showsTomorrow ? outlook![1] : first
        let startOfDay = calendar.startOfDay(for: day.day)
        let firstHour = showsTomorrow ? startOfDay : (calendar.dateInterval(of: .hour, for: now)?.start ?? now)
        var starts: [Date] = []
        var hour = firstHour
        while calendar.isDate(hour, inSameDayAs: startOfDay) {
            starts.append(hour)
            hour = hour.addingTimeInterval(3600)
        }

        let sun = snapshot.sun.first { calendar.isDate($0.day, inSameDayAs: startOfDay) }
        content.sunrise = sun?.sunrise
        content.sunset = sun?.sunset
        let windows = day.hasNoScheduledWindow ? [] : day.windows.map(\.interval)
        if showsTomorrow {
            content.isTomorrow = true
            content.dayLabel = "Tomorrow, \(formatter.shortDate(startOfDay))"
            content.dayNote =
                first.status == .noDaylightRemaining
                ? "There's no daylight left today, so the radar shows tomorrow."
                : "Today's riding is over, so the radar shows tomorrow."
        }

        let grid = VerdictEngine.pointHours(starts, in: input)
        let temperatures = Dictionary(
            uniqueKeysWithValues: snapshot.samples.map { sample in
                (
                    sample.position,
                    Dictionary(sample.hours.compactMap { hour in hour.temperature.map { (hour.start, $0) } }) { a, _ in
                        a
                    }
                )
            })
        content.hours = grid.rows.enumerated().map { index, row in
            hourContent(
                row, at: grid.hours[index], grid: grid, temperatures: temperatures,
                isNow: !showsTomorrow && index == 0, isTomorrow: showsTomorrow, windows: windows, sun: sun,
                radius: radius)
        }
        content.openingIndex = showsTomorrow ? openingIndex(starts, windows: windows, sunrise: sun?.sunrise) : 0

        let everyAreaExpired = grid.rows.allSatisfy { row in row.allSatisfy { $0.unknownReason == .forecastTooOld } }
        if !grid.rows.isEmpty && everyAreaExpired {
            content.unknown = TodayPresenter(formatter: formatter).unknown(.forecastTooOld, into: blankToday).unknown
        }
        return content
    }

    // MARK: Hours

    func hourContent(
        _ row: [PointHour], at start: Date, grid: PointHourGrid, temperatures: [SamplePosition: [Date: Double]] = [:],
        isNow: Bool, isTomorrow: Bool,
        windows: [DateInterval], sun: DaySun?, radius: RadiusPreset
    ) -> RadarHour {
        let label = formatter.time(start)
        let end = start.addingTimeInterval(3600)
        let inRideWindow = windows.contains { $0.start < end && start < $0.end }
        let afterSunset = sun?.sunset.map { start >= $0 } ?? false
        let beforeSunrise = sun?.sunrise.map { end <= $0 } ?? false
        let areas = row.map {
            area(
                $0, label: label, failed: grid.failed.contains($0.position), radius: radius,
                temperature: $0.unknownReason == .forecastTooOld ? nil : temperatures[$0.position]?[start])
        }
        let rideCount = row.filter { $0.verdict == .ride }.count
        let countText =
            radius == .local
            ? "\(VerdictWords.spoken(row.first?.verdict ?? .unknown)) here"
            : "\(rideCount) of \(row.count) areas Ride"

        var notes: [String] = []
        if isNow { notes.append("Now") }
        if inRideWindow { notes.append("Ride window") }
        if beforeSunrise { notes.append("Before sunrise") }
        if afterSunset { notes.append("After sunset") }
        let heading = isTomorrow ? "Tomorrow · \(label)" : isNow ? "\(label) · now" : "At \(label)"
        return RadarHour(
            start: start, label: label, heading: heading, note: notes.joined(separator: " · "),
            rideCount: rideCount, areaCount: row.count, countText: countText, inRideWindow: inRideWindow,
            beforeSunrise: beforeSunrise, afterSunset: afterSunset, clear: clearLine(row, radius: radius),
            areas: areas, spoken: ([label] + notes.map { $0.lowercased() } + [countText]).joined(separator: ", "))
    }

    /// Tomorrow opens on its first ride window, else the sunrise hour, else midnight.
    func openingIndex(_ starts: [Date], windows: [DateInterval], sunrise: Date?) -> Int {
        let target = windows.map(\.start).min() ?? sunrise
        guard let target else { return 0 }
        return starts.lastIndex { $0 <= target } ?? 0
    }

    // MARK: Areas

    func area(
        _ point: PointHour, label hourLabel: String, failed: Bool, radius: RadiusPreset, temperature: Double? = nil
    ) -> RadarArea {
        let name: String
        let label: String
        switch point.position {
        case .center:
            name = "Here"
            label = "HERE"
        case .ring(let direction, let ring):
            let direction = formatter.directionName(direction)
            let twoRings = radius.metres >= SampleLayout.innerRingThreshold
            let distance = twoRings ? ", \(ringDistance(ring, radius: radius))" : ""
            name = direction.prefix(1).uppercased() + direction.dropFirst() + distance
            label = String(describing: point.position.direction!).uppercased()
        }
        let reasons = point.breaches.map {
            ReasonRow(
                severity: $0.severity, title: formatter.reasonTitle($0), limit: formatter.reasonLimit($0),
                detail: formatter.timeRange($0.range))
        }
        var note: String?
        if point.verdict == .unknown {
            note =
                failed
                ? "Couldn't load this area"
                : point.unknownReason == .forecastTooOld
                    ? "The forecast is too old" : "Part of the forecast is missing here"
        } else if reasons.isEmpty {
            note = "Nothing breaks your limits at \(hourLabel)"
        }
        let degrees = temperature.map(formatter.temperature)
        let why = [degrees].compactMap { $0 } + reasons.map(\.title) + (point.verdict == .unknown ? [note ?? ""] : [])
        return RadarArea(
            position: point.position, label: label, name: name, verdict: point.verdict,
            word: VerdictWords.word(point.verdict), temperature: degrees, reasons: reasons, note: note,
            spoken: (["\(name), \(hourLabel): \(VerdictWords.spoken(point.verdict))"] + why).joined(separator: ", "))
    }

    /// How far out a ring is, in the radius chip's terms: `50 mi` or `80 km`.
    func ringDistance(_ ring: SamplePosition.Ring, radius: RadiusPreset) -> String {
        let kilometres = Double(radius.rawValue) / (ring == .inner ? 2 : 1)
        switch formatter.units {
        case .metric: return "\(Int(kilometres)) km"
        case .imperial: return "\(Int((kilometres / 1.609344 / 5).rounded()) * 5) mi"
        }
    }

    // MARK: Clear line

    /// A direction counts only when every area in it is Ride.
    func clearLine(_ row: [PointHour], radius: RadiusPreset) -> RadarClearLine {
        let center = row.first { $0.position == .center }?.verdict ?? .unknown
        if radius == .local {
            return center == .ride
                ? RadarClearLine(lead: "Clear ", highlight: "here", tail: "")
                : RadarClearLine(lead: "\(VerdictWords.spoken(center)) here", highlight: "", tail: "")
        }
        if row.allSatisfy({ $0.verdict == .unknown }) {
            return RadarClearLine(lead: "Can't tell right now", highlight: "", tail: "")
        }
        let directions = Array(Set(row.compactMap(\.position.direction))).sorted()
        let clear = directions.filter { direction in
            row.filter { $0.position.direction == direction }.allSatisfy { $0.verdict == .ride }
        }
        let here = center == .ride
        let label = radius.label(in: formatter.units)
        switch (here, clear.count) {
        case (true, directions.count):
            return RadarClearLine(lead: "Clear ", highlight: "everywhere", tail: " within \(label)")
        case (true, 0): return RadarClearLine(lead: "Clear ", highlight: "only here", tail: "")
        case (false, 0): return RadarClearLine(lead: "Nowhere within \(label) is clear", highlight: "", tail: "")
        case (true, _):
            return RadarClearLine(lead: "Clear here and to the ", highlight: formatter.directionList(clear), tail: "")
        case (false, _):
            return RadarClearLine(lead: "Clear to the ", highlight: formatter.directionList(clear), tail: "")
        }
    }

    // MARK: States

    /// Offline and budget notes as on Today, plus every direction whose point couldn't load.
    func notes(snapshot: ForecastSnapshot?, today: DayEvaluation?) -> [String] {
        var notes: [String] = []
        switch snapshot?.outcome {
        case .budgetLimited where snapshot?.fetchedAt != nil: notes.append("Refreshing is paused until tomorrow")
        case .offline where snapshot?.fetchedAt != nil: notes.append("Offline · showing the last forecast")
        default: break
        }
        let failed = (snapshot?.samples ?? []).filter { $0.hours.isEmpty }.map(\.position)
        if snapshot?.fetchedAt != nil, !failed.isEmpty {
            let directions = Array(Set(failed.compactMap(\.direction))).sorted().map(formatter.directionName)
            let places = (failed.contains(.center) ? ["here"] : []) + directions.map { "the \($0)" }
            notes.append("Couldn't check \(places.joined(separator: ", "))")
        }
        if today?.notChecked.contains(.alert) == true { notes.append("Severe weather alerts aren't available here") }
        return notes
    }

    func unknown(_ cause: UnknownCause, into content: RadarContent) -> RadarContent {
        var content = content
        content.unknown = TodayPresenter(formatter: formatter).unknown(cause, into: blankToday).unknown
        return content
    }

    var blankToday: TodayContent {
        TodayContent(
            verdict: nil, word: "", summary: "", note: nil, tomorrow: nil, windows: [], reasons: [], directions: nil,
            directionText: nil, current: nil, room: [], daylight: nil, freshness: "", staleNote: nil, notes: [],
            unknown: nil)
    }
}
