import Foundation

/// Turns each service's pixel colors back into the shared scale's bands.
enum RainPalettes {
    /// The dBZ of N0Q palette index `i`.
    static func n0qDBZ(index: Int) -> Double { -32 + 0.5 * Double(index - 1) }

    /// Exact IEM colors to bands. Index 0 (missing) and anything under 15 dBZ is band 0.
    static let n0qBand: [UInt32: UInt8] = {
        var table: [UInt32: UInt8] = [:]
        for index in 1..<n0qColors.count where table[n0qColors[index]] == nil {
            table[n0qColors[index]] = RainScale.band(dbz: n0qDBZ(index: index))
        }
        return table
    }()

    /// MRMS draws close to the N0Q colors but not exactly on them: the band of the nearest N0Q
    /// color, or none when no N0Q color is near (anything that isn't radar color).
    static func nearestN0QBand(_ color: UInt32) -> UInt8 {
        if let exact = n0qBand[color] { return exact }
        let (r, g, b) = components(color)
        var best = Int.max
        var bestIndex = 0
        for index in 1..<n0qColors.count {
            let (r2, g2, b2) = components(n0qColors[index])
            let distance = (r - r2) * (r - r2) + (g - g2) * (g - g2) + (b - b2) * (b - b2)
            if distance < best {
                best = distance
                bestIndex = index
            }
        }
        return best <= 40 * 40 ? RainScale.band(dbz: n0qDBZ(index: bestIndex)) : 0
    }

    /// GeoMet's `Radar-Rain_Dis-14colors` legend: each color's rain-rate class in mm/h.
    static let geometClasses: [(color: UInt32, low: Double, high: Double)] = [
        (0x99CCFF, 0.1, 1), (0x0099FF, 1, 2), (0x00FF66, 2, 4), (0x00CC00, 4, 8), (0x009900, 8, 12),
        (0x006600, 12, 16), (0xFFFF00, 16, 24), (0xFFCC00, 24, 32), (0xFF9900, 32, 50), (0xFF6600, 50, 64),
        (0xFF0000, 64, 100), (0xFF0099, 100, 125), (0x9933CC, 125, 200), (0x660099, 200, 400),
    ]

    /// Each class at its geometric middle, converted with Z = 200R^1.6. The lightest class
    /// (0.1–1 mm/h) is the lightest band. Colors off the legend by a step or two (as the legend
    /// image draws them) still match.
    static func geometBand(_ color: UInt32) -> UInt8 {
        let (r, g, b) = components(color)
        for entry in geometClasses {
            let (r2, g2, b2) = components(entry.color)
            guard abs(r - r2) <= 3, abs(g - g2) <= 3, abs(b - b2) <= 3 else { continue }
            let middle = (entry.low * entry.high).squareRoot()
            return max(RainScale.band(dbz: RainScale.dbz(millimetresPerHour: middle)), 1)
        }
        return 0
    }

    static func components(_ color: UInt32) -> (Int, Int, Int) {
        (Int(color >> 16 & 0xFF), Int(color >> 8 & 0xFF), Int(color & 0xFF))
    }
}
