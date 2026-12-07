import Foundation

/// How strong rain is, in the four words the key and Near you use.
public enum RainStrength: Int, Sendable, Comparable, CaseIterable {
    case none, light, moderate, heavy, extreme

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// `Light`, `Moderate`, `Heavy`, `Extreme`, or `No` for none.
    public var word: String {
        switch self {
        case .none: "No"
        case .light: "Light"
        case .moderate: "Moderate"
        case .heavy: "Heavy"
        case .extreme: "Extreme"
        }
    }
}

/// The one scale every service is drawn on: 8 bands of reflectivity, 1 the weakest. Band 0 is
/// no rain worth drawing (under 15 dBZ, or no data).
public enum RainScale {
    /// The lower edge of each band, in dBZ, for bands 1 to 8.
    public static let bandFloors: [Double] = [15, 20, 30, 35, 40, 45, 50, 60]
    /// Storm cells are made of pixels at this band or above (35 dBZ).
    public static let stormBand: UInt8 = 4

    public static func band(dbz: Double) -> UInt8 {
        var band: UInt8 = 0
        for (index, floor) in bandFloors.enumerated() where dbz >= floor { band = UInt8(index + 1) }
        return band
    }

    public static func strength(band: UInt8) -> RainStrength {
        switch band {
        case 0: .none
        case 1...3: .light
        case 4...5: .moderate
        case 6...7: .heavy
        default: .extreme
        }
    }

    /// Reflectivity for a rain rate, by Marshall–Palmer (Z = 200 R^1.6).
    public static func dbz(millimetresPerHour rate: Double) -> Double {
        10 * log10(200) + 16 * log10(max(rate, 0.000_001))
    }

    /// The rain rate for a reflectivity, by Marshall–Palmer.
    public static func millimetresPerHour(dbz: Double) -> Double {
        pow(pow(10, dbz / 10) / 200, 1 / 1.6)
    }

    /// The key's labels at 20, 30, 40, 50 and 60 dBZ: `0.03 … 8+` in/h, or `0.6 … 200+` mm/h.
    public static func edgeLabels(metric: Bool) -> [(dbz: Double, label: String)] {
        let edges: [Double] = [20, 30, 40, 50, 60]
        return edges.map { dbz in
            let rate = millimetresPerHour(dbz: dbz)
            let text = metric ? metricLabel(rate) : imperialLabel(rate / 25.4)
            return (dbz, dbz == edges.last ? text + "+" : text)
        }
    }

    /// `in/h` or `mm/h`.
    public static func rateUnit(metric: Bool) -> String { metric ? "mm/h" : "in/h" }

    /// One or two significant figures, as a rider reads them: 0.03, 0.1, 0.5, 2, 8.
    static func imperialLabel(_ inches: Double) -> String {
        switch inches {
        case ..<0.05: String(format: "%.2f", (inches * 100).rounded() / 100)
        case ..<1: String(format: "%.1f", (inches * 10).rounded() / 10)
        default: "\(Int(inches.rounded()))"
        }
    }

    static func metricLabel(_ millimetres: Double) -> String {
        switch millimetres {
        case ..<1: String(format: "%.1f", (millimetres * 10).rounded() / 10)
        case ..<20: "\(Int(millimetres.rounded()))"
        case ..<100: "\(Int((millimetres / 10).rounded()) * 10)"
        default: "\(Int((millimetres / 100).rounded()) * 100)"
        }
    }

    /// What each strength means for a rider, as the key says it.
    public static func meaning(_ strength: RainStrength) -> String {
        switch strength {
        case .none: ""
        case .light: "Wet roads. Brake early and stay off the paint."
        case .moderate: "Spray and a fogging visor. Slow down, lights on."
        case .heavy: "Standing water and almost no visibility. Pull over."
        case .extreme: "Hail is likely. Get under cover."
        }
    }
}
