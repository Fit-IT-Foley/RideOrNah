import Foundation
import WeatherData

/// One storm cell followed back through the frames, with how it has been moving.
public struct StormTrack: Sendable, Equatable, Identifiable {
    /// The newest cell's position, rounded, and the newest frame's time.
    public var id: String
    /// The cell in each frame it was found in, keyed by frame time.
    public var cells: [Date: StormCell]
    /// The newest frame's cell.
    public var newest: StormCell
    /// Metres per second east and north, when tracked.
    public var velocity: (east: Double, north: Double)?

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.cells == rhs.cells && lhs.velocity?.east == rhs.velocity?.east
            && lhs.velocity?.north == rhs.velocity?.north
    }

    /// Tracked across 3 or more frames over 10 minutes or more.
    public var isTracked: Bool { velocity != nil }

    /// Speed in metres per second, when tracked.
    public var speed: Double? { velocity.map { ($0.east * $0.east + $0.north * $0.north).squareRoot() } }

    /// Slower than 5 km/h.
    public var isStationary: Bool { (speed ?? 0) < StormTracker.stationaryBelow }

    /// Heading in degrees clockwise from north, when tracked.
    public var heading: Double? {
        velocity.map { (atan2($0.east, $0.north) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360) }
    }

    /// Where the cell could be over the next 30 minutes, or nil without a path (not tracked, or
    /// stationary). This is an estimate.
    public var path: StormPath? {
        guard let velocity, !isStationary else { return nil }
        let start = newest.centroid
        func point(_ minutes: Double, lateral: Double) -> GeoCoordinate {
            let seconds = minutes * 60
            let speed = (velocity.east * velocity.east + velocity.north * velocity.north).squareRoot()
            // A unit vector to the left of travel.
            let leftEast = -velocity.north / speed
            let leftNorth = velocity.east / speed
            return start.offset(
                east: velocity.east * seconds + leftEast * lateral,
                north: velocity.north * seconds + leftNorth * lateral)
        }
        func spread(_ minutes: Double) -> Double {
            let reach = (velocity.east * velocity.east + velocity.north * velocity.north).squareRoot() * minutes * 60
            return reach * tan(StormTracker.coneHalfAngle * .pi / 180) + StormTracker.coneSpread
        }
        return StormPath(
            start: start, end: point(30, lateral: 0),
            cone: [start, point(30, lateral: spread(30)), point(30, lateral: -spread(30))],
            mark: [point(15, lateral: spread(15)), point(15, lateral: -spread(15))])
    }
}

/// A storm path: a cone from the cell's center to where it could be in 30 minutes, with a mark
/// across it at 15 minutes.
public struct StormPath: Sendable, Equatable {
    public var start: GeoCoordinate
    public var end: GeoCoordinate
    /// The start, then the 30-minute edges.
    public var cone: [GeoCoordinate]
    /// The 15-minute mark's two ends.
    public var mark: [GeoCoordinate]
}

public enum StormTracker {
    /// No cell moves faster than this between frames (about 70 mph).
    static let fastest = 110.0 / 3.6
    static let slack = 3_000.0
    static let minimumFrames = 3
    static let minimumSpan: TimeInterval = 10 * 60
    /// 5 km/h.
    public static let stationaryBelow = 5 / 3.6
    /// A track whose positions stray further than this from a straight line at steady speed
    /// isn't one cell moving: it gets no velocity, so no path.
    static let wobble = 2_500.0
    static let coneHalfAngle = 15.0
    static let coneSpread = 2_000.0

    /// Follows each of the newest frame's cells back through older frames. `frames` are newest
    /// first; frames without cells (or not loaded) can be left out.
    public static func track(_ frames: [(time: Date, cells: [StormCell])]) -> [StormTrack] {
        let frames = frames.sorted { $0.time > $1.time }
        guard let newest = frames.first else { return [] }
        var chains: [[(Date, StormCell)]] = newest.cells.map { [(newest.time, $0)] }
        for frame in frames.dropFirst() {
            var used = Set<Int>()
            // Greedy by distance across all chains, each earlier cell used once.
            var pairs: [(chain: Int, cell: Int, distance: Double)] = []
            for (chainIndex, chain) in chains.enumerated() {
                guard let last = chain.last else { continue }
                let reach = fastest * last.0.timeIntervalSince(frame.time) + slack
                for (cellIndex, cell) in frame.cells.enumerated() {
                    let distance = last.1.centroid.distance(to: cell.centroid)
                    if distance <= reach { pairs.append((chainIndex, cellIndex, distance)) }
                }
            }
            var extended = Set<Int>()
            for pair in pairs.sorted(by: { $0.distance < $1.distance })
            where !used.contains(pair.cell) && !extended.contains(pair.chain) {
                chains[pair.chain].append((frame.time, frame.cells[pair.cell]))
                used.insert(pair.cell)
                extended.insert(pair.chain)
            }
        }
        return chains.map { chain in
            let newestCell = chain[0].1
            let id = String(
                format: "%.3f,%.3f@%d", newestCell.centroid.latitude, newestCell.centroid.longitude,
                Int(chain[0].0.timeIntervalSince1970))
            return StormTrack(
                id: id, cells: Dictionary(chain.map { ($0.0, $0.1) }, uniquingKeysWith: { first, _ in first }),
                newest: newestCell, velocity: velocity(chain))
        }
    }

    /// Least-squares velocity in local metres per second, or nil when the chain is too short.
    static func velocity(_ chain: [(Date, StormCell)]) -> (east: Double, north: Double)? {
        guard chain.count >= minimumFrames, let first = chain.first, let last = chain.last,
            first.0.timeIntervalSince(last.0) >= minimumSpan
        else { return nil }
        let origin = first.1.centroid
        let samples = chain.map { entry -> (t: Double, east: Double, north: Double) in
            let offset = entry.1.centroid.planar(from: origin)
            return (entry.0.timeIntervalSince(first.0), offset.east, offset.north)
        }
        let meanT = samples.map(\.t).reduce(0, +) / Double(samples.count)
        let meanE = samples.map(\.east).reduce(0, +) / Double(samples.count)
        let meanN = samples.map(\.north).reduce(0, +) / Double(samples.count)
        let variance = samples.map { ($0.t - meanT) * ($0.t - meanT) }.reduce(0, +)
        guard variance > 0 else { return nil }
        let east = samples.map { ($0.t - meanT) * ($0.east - meanE) }.reduce(0, +) / variance
        let north = samples.map { ($0.t - meanT) * ($0.north - meanN) }.reduce(0, +) / variance
        guard (east * east + north * north).squareRoot() <= fastest else { return nil }
        let misfit = samples.map { sample -> Double in
            let de = sample.east - (meanE + east * (sample.t - meanT))
            let dn = sample.north - (meanN + north * (sample.t - meanT))
            return de * de + dn * dn
        }
        guard (misfit.reduce(0, +) / Double(samples.count)).squareRoot() <= wobble else { return nil }
        return (east, north)
    }
}
