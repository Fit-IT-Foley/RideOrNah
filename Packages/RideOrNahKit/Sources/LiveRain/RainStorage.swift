import Foundation

/// Raw tile responses on disk, one folder per service and frame. A frame never changes once
/// observed, so a tile is fetched once and kept until its frame is 2 hours old.
public struct RainTileCache: Sendable {
    public static let lifetime: TimeInterval = 2 * 3600
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `Caches/RainTiles`.
    public static func standard() -> RainTileCache {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return RainTileCache(directory: caches.appending(path: "RainTiles"))
    }

    func folder(_ service: RainService, _ frame: Date) -> URL {
        directory.appending(path: service.rawValue).appending(path: String(Int(frame.timeIntervalSince1970)))
    }

    func file(_ service: RainService, _ frame: Date, _ tile: TileID) -> URL {
        folder(service, frame).appending(path: "\(tile).png")
    }

    public func load(_ service: RainService, frame: Date, tile: TileID) -> Data? {
        try? Data(contentsOf: file(service, frame, tile))
    }

    public func store(_ data: Data, _ service: RainService, frame: Date, tile: TileID) {
        let folder = folder(service, frame)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(service, frame, tile), options: .atomic)
    }

    /// Deletes every frame observed more than 2 hours before `now`.
    public func purge(now: Date) {
        let manager = FileManager.default
        for service in RainService.allCases {
            let serviceFolder = directory.appending(path: service.rawValue)
            guard let frames = try? manager.contentsOfDirectory(atPath: serviceFolder.path()) else { continue }
            for name in frames {
                guard let seconds = Double(name), now.timeIntervalSince1970 - seconds > Self.lifetime else { continue }
                try? manager.removeItem(at: serviceFolder.appending(path: name))
            }
        }
    }

    /// Whether any tile of a frame is on disk, for tests.
    public func contains(_ service: RainService, frame: Date) -> Bool {
        FileManager.default.fileExists(atPath: folder(service, frame).path())
    }
}

/// At most 2,000 rain tiles per device per local day, kept apart from the forecast budget.
public struct RainTileBudget: Sendable {
    public static let dailyLimit = 2_000
    static let dayKey = "rain.tileBudget.day"
    static let countKey = "rain.tileBudget.count"

    /// The suite, or nil for the standard defaults.
    public let suiteName: String?
    public let limit: Int

    public init(suiteName: String?, limit: Int = RainTileBudget.dailyLimit) {
        self.suiteName = suiteName
        self.limit = limit
    }

    /// Grants one tile request for the local day containing `now`, and records it.
    public func reserve(now: Date, calendar: Calendar) -> Bool {
        let defaults = self.defaults
        let day = Self.dayString(now, calendar: calendar)
        let used = defaults.string(forKey: Self.dayKey) == day ? defaults.integer(forKey: Self.countKey) : 0
        guard used < limit else { return false }
        defaults.set(day, forKey: Self.dayKey)
        defaults.set(used + 1, forKey: Self.countKey)
        return true
    }

    public func remaining(now: Date, calendar: Calendar) -> Int {
        let defaults = self.defaults
        let used =
            defaults.string(forKey: Self.dayKey) == Self.dayString(now, calendar: calendar)
            ? defaults.integer(forKey: Self.countKey) : 0
        return max(limit - used, 0)
    }

    /// Spends the rest of today's budget, for the debug `budgetSpent` scenario.
    public func spendAll(now: Date, calendar: Calendar) {
        defaults.set(Self.dayString(now, calendar: calendar), forKey: Self.dayKey)
        defaults.set(limit, forKey: Self.countKey)
    }

    var defaults: UserDefaults { suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard }

    static func dayString(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
