import CoreGraphics
import Foundation
import ImageIO

/// One tile of one frame, decoded into the shared scale: 256×256 bands, row by row from the
/// top-left, 0 for no rain.
public struct RainTile: Sendable, Equatable {
    public var tile: TileID
    public var bands: [UInt8]

    public init(tile: TileID, bands: [UInt8]) {
        self.tile = tile
        self.bands = bands
    }

    public enum DecodeError: Error {
        case notAnImage
    }

    /// Decodes a service's PNG response. Images of any other size are scaled to 256 px first.
    public init(tile: TileID, png data: Data, service: RainService) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw DecodeError.notAnImage }
        let size = WebMercator.tileSize
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard drawn else { throw DecodeError.notAnImage }
        var bands = [UInt8](repeating: 0, count: size * size)
        for index in bands.indices {
            let offset = index * 4
            let alpha = pixels[offset + 3]
            guard alpha > 127 else { continue }
            // Opaque pixels are unaffected by premultiplication.
            bands[index] = service.band(
                red: pixels[offset], green: pixels[offset + 1], blue: pixels[offset + 2], alpha: alpha)
        }
        self.init(tile: tile, bands: bands)
    }

    public var isEmpty: Bool { !bands.contains { $0 > 0 } }

    public var strongestBand: UInt8 { bands.max() ?? 0 }

    public func band(x: Int, y: Int) -> UInt8 {
        let size = WebMercator.tileSize
        guard (0..<size).contains(x), (0..<size).contains(y) else { return 0 }
        return bands[y * size + x]
    }

    /// The tile drawn in `palette`: 0xRRGGBBAA for bands 1 to 8, transparent where there's no rain.
    public func image(palette: [UInt32]) -> CGImage? {
        let size = WebMercator.tileSize
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        for (index, band) in bands.enumerated() where band > 0 && Int(band) <= palette.count {
            let color = palette[Int(band) - 1]
            let alpha = UInt32(color & 0xFF)
            // Premultiplied, as the context below expects.
            pixels[index * 4] = UInt8((color >> 24 & 0xFF) * alpha / 255)
            pixels[index * 4 + 1] = UInt8((color >> 16 & 0xFF) * alpha / 255)
            pixels[index * 4 + 2] = UInt8((color >> 8 & 0xFF) * alpha / 255)
            pixels[index * 4 + 3] = UInt8(alpha)
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
