import Foundation
import WeatherData

/// One frame's tiles at one zoom, read as a single grid of bands.
public struct RainMosaic: Sendable {
    public let zoom: Int
    let tiles: [TileID: RainTile]

    public init(tiles: [RainTile]) {
        zoom = tiles.first?.tile.z ?? WebMercator.maxZoom
        self.tiles = Dictionary(tiles.map { ($0.tile, $0) }, uniquingKeysWith: { first, _ in first })
    }

    public var isEmpty: Bool { tiles.isEmpty }

    /// The band at a global pixel of this zoom, or 0 where no tile is loaded.
    func band(px: Int, py: Int) -> UInt8 {
        let size = WebMercator.tileSize
        guard px >= 0, py >= 0 else { return 0 }
        let tile = TileID(z: zoom, x: px / size, y: py / size)
        return tiles[tile]?.band(x: px % size, y: py % size) ?? 0
    }

    func pixel(of coordinate: GeoCoordinate) -> (x: Double, y: Double) {
        let point = WebMercator.tilePoint(coordinate, zoom: zoom)
        let size = Double(WebMercator.tileSize)
        return (point.x * size, point.y * size)
    }

    func coordinate(px: Double, py: Double) -> GeoCoordinate {
        let size = Double(WebMercator.tileSize)
        return WebMercator.coordinate(x: px / size, y: py / size, zoom: zoom)
    }

    public func band(at coordinate: GeoCoordinate) -> UInt8 {
        let pixel = pixel(of: coordinate)
        return band(px: Int(pixel.x), py: Int(pixel.y))
    }

    /// The strongest band within `metres` of `center`.
    public func strongestBand(within metres: Double, of center: GeoCoordinate) -> UInt8 {
        var strongest: UInt8 = 0
        forEachPixel(within: metres, of: center) { band, _, _ in strongest = max(strongest, band) }
        return strongest
    }

    /// The nearest pixel with any rain within `metres` of `center`.
    public func nearestRain(within metres: Double, of center: GeoCoordinate) -> (
        coordinate: GeoCoordinate, distance: Double, band: UInt8
    )? {
        var nearest: (GeoCoordinate, Double, UInt8)?
        forEachPixel(within: metres, of: center) { band, coordinate, distance in
            guard band > 0, distance < (nearest?.1 ?? .infinity) else { return }
            nearest = (coordinate, distance, band)
        }
        return nearest.map { ($0.0, $0.1, $0.2) }
    }

    /// The strongest band anywhere within `metres` of `center`, for the timeline's bars.
    public func strongestBand(inRadius metres: Double, of center: GeoCoordinate) -> UInt8 {
        strongestBand(within: metres, of: center)
    }

    func forEachPixel(
        within metres: Double, of center: GeoCoordinate, _ body: (UInt8, GeoCoordinate, Double) -> Void
    ) {
        let centerPixel = pixel(of: center)
        let reach = Int((metres / WebMercator.metresPerPixel(latitude: center.latitude, zoom: zoom)).rounded(.up))
        for py in Int(centerPixel.y) - reach...Int(centerPixel.y) + reach {
            for px in Int(centerPixel.x) - reach...Int(centerPixel.x) + reach {
                let band = band(px: px, py: py)
                guard band > 0 else { continue }
                let coordinate = coordinate(px: Double(px) + 0.5, py: Double(py) + 0.5)
                let distance = center.distance(to: coordinate)
                if distance <= metres { body(band, coordinate, distance) }
            }
        }
    }
}

/// A connected area of at least moderate rain (35 dBZ) in one frame.
public struct StormCell: Sendable, Equatable {
    /// Weighted by each pixel's reflectivity, so the core pulls it.
    public var centroid: GeoCoordinate
    public var strongestBand: UInt8
    public var pixelCount: Int
    /// The cell's outline box, for hit targets and the selection ring.
    public var bounds: GeoBounds

    public var strength: RainStrength { RainScale.strength(band: strongestBand) }
}

public enum StormCells {
    /// Cells smaller than this many pixels (about 5 km² at zoom 8) are speckle in wider rain.
    public static let minimumPixels = 25

    /// Every cell in the mosaic: 8-connected pixels at band 4 or above, at least 25 of them.
    public static func find(in mosaic: RainMosaic) -> [StormCell] {
        guard let first = mosaic.tiles.keys.first else { return [] }
        let size = WebMercator.tileSize
        let xs = mosaic.tiles.keys.map(\.x)
        let ys = mosaic.tiles.keys.map(\.y)
        let originX = (xs.min() ?? first.x) * size
        let originY = (ys.min() ?? first.y) * size
        let width = ((xs.max() ?? first.x) - (xs.min() ?? first.x) + 1) * size
        let height = ((ys.max() ?? first.y) - (ys.min() ?? first.y) + 1) * size
        var grid = [UInt8](repeating: 0, count: width * height)
        for (id, tile) in mosaic.tiles {
            let left = id.x * size - originX
            let top = id.y * size - originY
            for row in 0..<size {
                let start = (top + row) * width + left
                for column in 0..<size {
                    let band = tile.bands[row * size + column]
                    if band >= RainScale.stormBand { grid[start + column] = band }
                }
            }
        }
        var seen = [Bool](repeating: false, count: width * height)
        var cells: [StormCell] = []
        for start in grid.indices where grid[start] > 0 && !seen[start] {
            var stack = [start]
            seen[start] = true
            var count = 0
            var weight = 0.0
            var sumX = 0.0
            var sumY = 0.0
            var strongest: UInt8 = 0
            var minX = Int.max
            var maxX = Int.min
            var minY = Int.max
            var maxY = Int.min
            while let index = stack.popLast() {
                let x = index % width
                let y = index / width
                let band = grid[index]
                let dbz = RainScale.bandFloors[Int(band) - 1]
                count += 1
                weight += dbz
                sumX += (Double(x) + 0.5) * dbz
                sumY += (Double(y) + 0.5) * dbz
                strongest = max(strongest, band)
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
                for dy in -1...1 {
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx
                        let ny = y + dy
                        guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                        let neighbour = ny * width + nx
                        if grid[neighbour] > 0 && !seen[neighbour] {
                            seen[neighbour] = true
                            stack.append(neighbour)
                        }
                    }
                }
            }
            guard count >= minimumPixels else { continue }
            let centroid = mosaic.coordinate(px: Double(originX) + sumX / weight, py: Double(originY) + sumY / weight)
            let northWest = mosaic.coordinate(px: Double(originX + minX), py: Double(originY + minY))
            let southEast = mosaic.coordinate(px: Double(originX + maxX + 1), py: Double(originY + maxY + 1))
            cells.append(
                StormCell(
                    centroid: centroid, strongestBand: strongest, pixelCount: count,
                    bounds: GeoBounds(
                        north: northWest.latitude, south: southEast.latitude, west: northWest.longitude,
                        east: southEast.longitude)))
        }
        return cells
    }
}
