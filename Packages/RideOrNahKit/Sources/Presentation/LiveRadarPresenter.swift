import Foundation
import LiveRain
import RiderSettings
import VerdictEngine
import WeatherData

/// What the rain side of the Radar knows: the controller's state, read by the presenter.
public struct LiveRadarInput: Sendable {
    /// The last check's result, nil before the first.
    public var check: RainCheck?
    /// The listing in use. Kept while offline or failing, so frames already loaded stay.
    public var listing: RainListing?
    /// 0 (60 minutes back) to the newest frame's stop. Past the end means the newest.
    public var stopIndex: Int
    /// How far apart the stops over the last hour are, as the rider chose.
    public var step: RadarSettings.Step
    /// Each loaded frame's tiles around the evaluation location, by frame time.
    public var mosaics: [Date: RainMosaic]
    /// The newest frame's cells, followed back through the loaded frames.
    public var tracks: [StormTrack]
    /// Place names by track id, where known.
    public var placeNames: [String: String]
    public var budgetSpent: Bool
    public var location: GeoCoordinate
    public var radius: RadiusPreset
    public var now: Date

    public init(
        check: RainCheck?, listing: RainListing?, stopIndex: Int = .max, step: RadarSettings.Step = .minutes15,
        mosaics: [Date: RainMosaic] = [:],
        tracks: [StormTrack] = [], placeNames: [String: String] = [:], budgetSpent: Bool = false,
        location: GeoCoordinate, radius: RadiusPreset, now: Date
    ) {
        self.check = check
        self.listing = listing
        self.stopIndex = stopIndex
        self.step = step
        self.mosaics = mosaics
        self.tracks = tracks
        self.placeNames = placeNames
        self.budgetSpent = budgetSpent
        self.location = location
        self.radius = radius
        self.now = now
    }
}

/// One stop on Live radar's timeline.
public struct LiveRadarStop: Sendable, Equatable {
    /// `−60m`, `−45` … `Latest`, where the strip has a tick, else nil.
    public var tick: String?
    /// The frame this stop shows, nil when the service has none that old.
    public var frame: Date?
    /// `7:45 AM`.
    public var timeLabel: String
    /// `Observed 35 min ago`, `Observed 5 min ago · latest`.
    public var note: String
    /// The strongest band within the radius in this frame, nil until it's loaded.
    public var band: UInt8?
    /// `7:45 AM, 35 minutes ago` or `8:15 AM, 5 minutes ago, latest`.
    public var spoken: String
}

/// One row of Near you, and one storm cell on the map.
public struct NearYouRow: Sendable, Equatable, Identifiable {
    public var id: String
    /// `Heavy rain · 13 mi NW, Burbank`.
    public var title: String
    /// `Moving east at 15 mph`, `Not moving`, or `Just appeared`.
    public var detail: String
    public var strength: RainStrength
    public var band: UInt8
    public var coordinate: GeoCoordinate
    public var hasPath: Bool
    /// `Heavy rain, 13 miles northwest, moving east at 15 miles per hour. Storm path shown, an estimate.`
    public var spoken: String
}

public struct RainKeyRow: Sendable, Equatable {
    public var strength: RainStrength
    /// The bands this strength spans, 1-based.
    public var bands: ClosedRange<UInt8>
    public var meaning: String
}

public struct RainKeyContent: Sendable, Equatable {
    public var rows: [RainKeyRow]
    /// Labels at 20, 30, 40, 50 and 60 dBZ.
    public var edges: [String]
    /// `in/h` or `mm/h`.
    public var unit: String
    public var stormPath: String
}

public struct LiveRadarContent: Sendable, Equatable {
    /// `Latest · observed 8:15 AM`, or `Live radar` without data.
    public var eyebrow: String
    public var answer: RadarClearLine
    /// The amber chip: `45 min old. Rain may have moved.` or the daily limit.
    public var status: String?
    /// The card over the map when no frame can be shown.
    public var noData: (title: String, body: String)?
    /// The frame drawn at the selected stop, nil when none can be shown (or it's still loading).
    public var frame: Date?
    public var service: RainService?
    public var credit: String?
    public var creditLink: URL?
    public var stops: [LiveRadarStop]
    /// `Here: light rain`.
    public var summary: String
    /// Play and the timeline work.
    public var isPlayable: Bool
    public var rows: [NearYouRow]
    /// Shown instead of rows: `No rain near you`. Nil when Near you is hidden.
    public var emptyNearYou: String?
    public var showsNearYou: Bool
    public var key: RainKeyContent
    /// For VoiceOver on the message: the answer, or why there's no radar.
    public var spoken: String

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.eyebrow == rhs.eyebrow && lhs.answer == rhs.answer && lhs.status == rhs.status
            && lhs.noData?.title == rhs.noData?.title && lhs.noData?.body == rhs.noData?.body && lhs.frame == rhs.frame
            && lhs.service == rhs.service && lhs.stops == rhs.stops && lhs.rows == rhs.rows
            && lhs.summary == rhs.summary && lhs.isPlayable == rhs.isPlayable && lhs.showsNearYou == rhs.showsNearYou
    }
}

/// Everything Live radar says, in the rider's units.
public struct LiveRadarPresenter: Sendable {
    public var formatter: DisplayFormatter

    public init(formatter: DisplayFormatter) { self.formatter = formatter }

    var metric: Bool { formatter.units == .metric }

    /// How far Near you and the answer line look: the radius, or 10 mi (16 km) when local.
    public static func reach(_ radius: RadiusPreset) -> Double { radius == .local ? 16_000 : radius.metres }

    public func content(_ input: LiveRadarInput) -> LiveRadarContent {
        let newest = input.listing?.newest.flatMap { newest in
            input.now.timeIntervalSince(newest) <= RainTileCache.lifetime ? newest : nil
        }
        let stops = stops(input, newest: newest)
        let index = min(max(input.stopIndex, 0), Self.latestIndex(input.step))
        var content = LiveRadarContent(
            eyebrow: "Live radar", answer: RadarClearLine(lead: "", highlight: "", tail: ""), status: nil, noData: nil,
            frame: nil, service: nil, credit: nil, creditLink: nil, stops: stops, summary: "", isPlayable: false,
            rows: [], emptyNearYou: nil, showsNearYou: false, key: key, spoken: "")

        guard let newest, let listing = input.listing else {
            let (title, body, line) = noData(input)
            content.noData = (title, body)
            content.answer = RadarClearLine(lead: line, highlight: "", tail: " The ride areas still work.")
            content.spoken = content.answer.text
            content.stops = stops.map { stop in
                var stop = stop
                stop.band = nil
                return stop
            }
            return content
        }

        content.eyebrow = "Latest · observed \(formatter.time(newest))"
        content.isPlayable = true
        content.service = listing.service
        content.credit = listing.service.credit
        content.creditLink = listing.service.licenceURL
        let selected = stops.indices.contains(index) ? stops[index] : nil
        if let frame = selected?.frame, input.mosaics[frame] != nil {
            content.frame = frame
        }

        let age = input.now.timeIntervalSince(newest)
        if input.budgetSpent {
            content.status = "Paused until tomorrow. Daily radar limit reached."
        } else if age > RainLoader.freshFor {
            content.status = "\(ageText(age)) old. Rain may have moved."
        }

        let mosaic = input.mosaics[newest]
        let reach = Self.reach(input.radius)
        let hereBand = mosaic?.strongestBand(within: 1_000, of: input.location) ?? 0
        let here = RainScale.strength(band: hereBand)
        content.summary = here == .none ? "Here: dry" : "Here: \(here.word.lowercased()) rain"

        let rows = rows(input, reach: reach)
        content.rows = Array(rows.prefix(3))
        content.showsNearYou = mosaic != nil
        content.answer = answer(here: here, rows: rows, mosaic: mosaic, input: input, reach: reach)
        if content.rows.isEmpty, mosaic != nil {
            content.emptyNearYou =
                mosaic?.nearestRain(within: reach, of: input.location) == nil
                ? "No rain near you" : "No storms near you, only light rain"
        }
        content.spoken = "\(content.eyebrow). \(content.answer.text)"
        return content
    }

    // MARK: Timeline

    /// The newest frame's stop: the last of the past hour's stops. Stops after it, such as
    /// forecast hours, would follow it on the same timeline.
    public static func latestIndex(_ step: RadarSettings.Step) -> Int { Int(3600 / step.seconds) }

    /// `−60m` on the first stop, `Latest` on the newest, and minutes back on the rest: `−45`,
    /// `−30` and `−15` every 15 minutes, `−30` every 30, none every hour.
    static func tick(_ index: Int, step: RadarSettings.Step) -> String {
        let latest = latestIndex(step)
        if index == latest { return "Latest" }
        let minutes = (latest - index) * step.rawValue
        return index == 0 ? "−\(minutes)m" : "−\(minutes)"
    }

    func stops(_ input: LiveRadarInput, newest: Date?) -> [LiveRadarStop] {
        let step = input.step
        guard let listing = input.listing, newest != nil else {
            return (0...Self.latestIndex(step)).map { index in
                LiveRadarStop(
                    tick: Self.tick(index, step: step), frame: nil, timeLabel: "No radar", note: "", band: nil,
                    spoken: "No radar")
            }
        }
        let reach = Self.reach(input.radius)
        return listing.stops(every: step.seconds).enumerated().map { index, stop in
            let isLatest = index == Self.latestIndex(step)
            guard let frame = stop.frame else {
                return LiveRadarStop(
                    tick: Self.tick(index, step: step), frame: nil, timeLabel: formatter.time(stop.time),
                    note: "No frame this far back", band: nil, spoken: "\(formatter.time(stop.time)), no frame")
            }
            let minutes = max(Int((input.now.timeIntervalSince(frame) / 60).rounded(.down)), 0)
            let note = "Observed \(minutes) min ago" + (isLatest ? " · latest" : "")
            let spoken =
                "\(formatter.time(frame)), \(minutes) \(minutes == 1 ? "minute" : "minutes") ago"
                + (isLatest ? ", latest" : "")
            let band = input.mosaics[frame].map { $0.strongestBand(inRadius: reach, of: input.location) }
            return LiveRadarStop(
                tick: Self.tick(index, step: step), frame: frame, timeLabel: formatter.time(frame), note: note,
                band: band,
                spoken: spoken)
        }
    }

    /// `45 min`, `1 hr 10 min`.
    func ageText(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        guard minutes >= 60 else { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) hr" : "\(minutes / 60) hr \(minutes % 60) min"
    }

    // MARK: No data

    func noData(_ input: LiveRadarInput) -> (title: String, body: String, line: String) {
        switch input.check {
        case .notCovered:
            return (
                "Not available here", "Live radar covers the US, Puerto Rico, the US Virgin Islands and Canada.",
                "Live radar isn't available here."
            )
        case .offline:
            return (
                "No connection",
                "Ride or Nah can’t load the radar without a connection. It fills in when you’re back online.",
                "No connection."
            )
        case .frames where input.budgetSpent:
            return (
                "Paused until tomorrow", "Today's radar limit is reached. Live radar picks up again tomorrow.",
                "Live radar is paused until tomorrow."
            )
        case .failing, .frames:
            return (
                "Radar not loading",
                "The radar services aren't responding. Ride or Nah will try again in a minute or two.",
                "The radar isn't loading right now."
            )
        case nil:
            return ("Loading the radar", "Getting the latest frame.", "Loading the radar.")
        }
    }

    // MARK: Near you

    func rows(_ input: LiveRadarInput, reach: Double) -> [NearYouRow] {
        input.tracks.compactMap { track -> (Double, NearYouRow)? in
            let distance = input.location.distance(to: track.newest.centroid)
            guard distance <= reach else { return nil }
            let direction = compass(input.location.bearing(to: track.newest.centroid))
            let strength = track.newest.strength
            let place = input.placeNames[track.id].map { ", \($0)" } ?? ""
            let title = "\(strength.word) rain · \(wholeDistance(distance)) \(direction.short)\(place)"
            let path = track.path != nil
            var detail = "Just appeared"
            var spokenMove = "movement not known yet"
            if let speed = track.speed, let heading = track.heading {
                if track.isStationary {
                    detail = "Not moving"
                    spokenMove = "not moving"
                } else {
                    let toward = formatter.directionName(compass(heading).direction)
                    detail = "Moving \(toward) at \(roundedSpeed(speed)) \(speedUnit)"
                    spokenMove = "moving \(toward) at \(roundedSpeed(speed)) \(speedUnitSpoken)"
                }
            }
            let spoken =
                "\(strength.word) rain, \(wholeDistanceValue(distance)) \(distanceUnitSpoken) "
                + "\(formatter.directionName(direction.direction))\(place), \(spokenMove)"
                + (path ? ". Storm path shown, an estimate." : ".")
            return (
                distance,
                NearYouRow(
                    id: track.id, title: title, detail: detail, strength: strength, band: track.newest.strongestBand,
                    coordinate: track.newest.centroid, hasPath: path, spoken: spoken)
            )
        }
        .sorted { $0.0 < $1.0 }
        .map(\.1)
    }

    func answer(
        here: RainStrength, rows: [NearYouRow], mosaic: RainMosaic?, input: LiveRadarInput, reach: Double
    ) -> RadarClearLine {
        guard mosaic != nil else {
            return RadarClearLine(lead: "Loading the latest frame.", highlight: "", tail: "")
        }
        let lead = here == .none ? "No rain here. " : "\(here.word) rain here. "
        if let nearest = rows.first, let track = input.tracks.first(where: { $0.id == nearest.id }) {
            let distance = input.location.distance(to: track.newest.centroid)
            let direction = compass(input.location.bearing(to: track.newest.centroid))
            let highlight = "\(nearest.strength.word) \(wholeDistance(distance)) \(direction.short)"
            var tail = "."
            if let heading = track.heading, !track.isStationary {
                tail = ", moving \(formatter.directionName(compass(heading).direction))."
            }
            return RadarClearLine(lead: lead, highlight: highlight, tail: tail)
        }
        if here != .none {
            return RadarClearLine(lead: lead.trimmingCharacters(in: .whitespaces), highlight: "", tail: "")
        }
        if let rain = mosaic?.nearestRain(within: reach, of: input.location) {
            let direction = compass(input.location.bearing(to: rain.coordinate))
            let strength = RainScale.strength(band: rain.band)
            return RadarClearLine(
                lead: lead, highlight: "\(strength.word) rain \(wholeDistance(rain.distance)) \(direction.short)",
                tail: ".")
        }
        return RadarClearLine(
            lead:
                "No rain within \(input.radius == .local ? wholeDistance(reach) : input.radius.label(in: formatter.units)).",
            highlight: "", tail: "")
    }

    func compass(_ bearing: Double) -> (direction: CompassDirection, short: String) {
        let direction = CompassDirection(rawValue: Int(((bearing + 22.5) / 45).rounded(.down)) % 8) ?? .n
        return (direction, String(describing: direction).uppercased())
    }

    func wholeDistanceValue(_ metres: Double) -> Int {
        Int((metric ? metres / 1_000 : metres / 1_609.344).rounded())
    }

    /// `13 mi`, `21 km`.
    func wholeDistance(_ metres: Double) -> String { "\(wholeDistanceValue(metres)) \(metric ? "km" : "mi")" }

    var distanceUnitSpoken: String { metric ? "kilometres" : "miles" }

    /// To the nearest 5 mph or 5 km/h, at least 5.
    func roundedSpeed(_ metresPerSecond: Double) -> Int {
        let value = metric ? metresPerSecond * 3.6 : metresPerSecond / 0.44704
        return max(Int((value / 5).rounded()) * 5, 5)
    }

    var speedUnit: String { metric ? "km/h" : "mph" }
    var speedUnitSpoken: String { metric ? "kilometres per hour" : "miles per hour" }

    // MARK: Key

    public var key: RainKeyContent {
        RainKeyContent(
            rows: [
                RainKeyRow(strength: .light, bands: 1...3, meaning: RainScale.meaning(.light)),
                RainKeyRow(strength: .moderate, bands: 4...5, meaning: RainScale.meaning(.moderate)),
                RainKeyRow(strength: .heavy, bands: 6...7, meaning: RainScale.meaning(.heavy)),
                RainKeyRow(strength: .extreme, bands: 8...8, meaning: RainScale.meaning(.extreme)),
            ],
            edges: RainScale.edgeLabels(metric: metric).map(\.label), unit: RainScale.rateUnit(metric: metric),
            stormPath:
                "Where a storm could be in the next 30 minutes, going by how it has been moving. The tick marks 15 minutes. It's an estimate, not a forecast."
        )
    }
}

/// Play on either timeline: Quick glance steps an hour at a time and wraps; Live radar loops the
/// last hour, holding the newest frame for two extra steps.
public struct RadarPlayback: Sendable, Equatable {
    public private(set) var isPlaying = false
    private var hold = 0

    public init() {}

    /// Starts playing. From the last stop, playback starts over from the first.
    public mutating func play(from index: Int, count: Int) -> Int {
        isPlaying = true
        hold = 0
        return index >= count - 1 ? 0 : index
    }

    public mutating func stop() {
        isPlaying = false
        hold = 0
    }

    /// The hour after `index`, wrapping to the first.
    public func nextHour(after index: Int, count: Int) -> Int { count > 0 ? (index + 1) % count : 0 }

    /// The stop after `index`: the newest is held for two extra steps before starting over.
    public mutating func nextFrame(after index: Int, count: Int) -> Int {
        if index >= count - 1 && hold < 2 {
            hold += 1
            return index
        }
        hold = 0
        return index >= count - 1 ? 0 : index + 1
    }
}
