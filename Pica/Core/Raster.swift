import Compression
import Darwin
import CoreGraphics
import Foundation
import ImageIO

enum PictureError: LocalizedError {
    case invalid
    case tooLarge
    case allocation
    case outOfSpace
    case differentScale

    var errorDescription: String? {
        switch self {
        case .invalid: "This image could not be read. Try a PNG, JPEG, TIFF or HEIC file."
        case .tooLarge: "The image exceeds 40 megapixels. Crop it before importing to keep the original pixels intact."
        case .outOfSpace: "Close an image to make space in the 384 MB workspace."
        case .allocation: "There is not enough memory for this image. Close another image and try again."
        case .differentScale: "The display changed size during capture. Capture it again so Pica can verify its scale."
        }
    }
}

/// A single immutable, top-to-bottom RGBA buffer feeds both the lens and the edge detector.
/// The image provider retains the bytes. No window screenshot or UI layer is sampled again.
final class Raster: @unchecked Sendable {
    let width: Int
    let height: Int
    let image: CGImage
    private let storage: CFData
    var size: CGSize { CGSize(width: width, height: height) }
    var byteCount: Int { width * height * 4 }

    static func checkSize(width: Int, height: Int) throws {
        guard width > 0, height > 0 else { throw PictureError.invalid }
        guard width <= 40_000_000 / height, width <= 65_536, height <= 65_536 else {
            throw PictureError.tooLarge
        }
    }

    convenience init(_ original: CGImage) throws {
        try self.init(width: original.width, height: original.height) { context in
            context.interpolationQuality = .none
            context.setBlendMode(.copy)
            context.draw(original, in: CGRect(x: 0, y: 0, width: original.width, height: original.height))
        }
    }

    convenience init(width: Int, height: Int, render: (CGContext) -> Void) throws {
        try Raster.checkSize(width: width, height: height)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))
        let rowBytes = width * 4
        var bytes = try Self.buffer(count: rowBytes * height)
        try bytes.withUnsafeMutableBytes { (pixels: UnsafeMutableRawBufferPointer) in
            guard let context = CGContext(data: pixels.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: rowBytes, space: space, bitmapInfo: info.rawValue) else {
                throw PictureError.allocation
            }
            render(context)
            context.flush()
        }
        try self.init(width: width, height: height, bytes: bytes as CFData)
    }

    /// An anonymous mapping is zero-filled and has no backing file. Releasing
    /// the last image provider immediately returns large buffers to the OS
    /// instead of growing malloc's cache on every switch between screens.
    private static func buffer(count: Int) throws -> Data {
        guard count >= 1024 * 1024 else { return Data(count: count) }
        guard let address = mmap(nil, count, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0),
              address != MAP_FAILED else { throw PictureError.allocation }
        return Data(bytesNoCopy: address, count: count, deallocator: .unmap)
    }

    private init(width: Int, height: Int, bytes: CFData) throws {
        try Raster.checkSize(width: width, height: height)
        let rowBytes = width * 4
        guard CFDataGetLength(bytes) == rowBytes * height else { throw PictureError.invalid }
        self.width = width
        self.height = height
        storage = bytes
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGBitmapInfo.byteOrder32Big.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))
        guard let provider = CGDataProvider(data: bytes),
              let result = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                   bytesPerRow: rowBytes, space: space, bitmapInfo: info, provider: provider,
                                   decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            throw PictureError.allocation
        }
        image = result
    }

    /// LZ4 keeps every premultiplied channel byte, including translucent
    /// antialiasing. No resolution change, image transcoding or temporary file.
    struct Packed: Sendable {
        let width: Int
        let height: Int
        let data: Data

        init(_ raster: Raster) throws {
            width = raster.width
            height = raster.height
            let count = raster.byteCount
            var buffer = try Raster.buffer(count: count)
            let written = buffer.withUnsafeMutableBytes { (output: UnsafeMutableRawBufferPointer) in
                raster.withPixels { input in
                    compression_encode_buffer(output.bindMemory(to: UInt8.self).baseAddress!, count,
                                              input.bytes, count, nil, COMPRESSION_LZ4)
                }
            }
            // An incompressible frame stays as raw bytes. The size identifies
            // the encoding because compressed output must be strictly smaller.
            data = written > 0 && written < count ? buffer.prefix(written) : raster.storage as Data
        }

        func unpack() throws -> Raster {
            let count = width * height * 4
            if data.count == count { return try Raster(width: width, height: height, bytes: data as CFData) }
            var buffer = try Raster.buffer(count: count)
            let decoded = buffer.withUnsafeMutableBytes { (output: UnsafeMutableRawBufferPointer) in
                data.withUnsafeBytes { (input: UnsafeRawBufferPointer) in
                    compression_decode_buffer(output.bindMemory(to: UInt8.self).baseAddress!, count,
                                              input.bindMemory(to: UInt8.self).baseAddress!, input.count,
                                              nil, COMPRESSION_LZ4)
                }
            }
            guard decoded == count else { throw PictureError.invalid }
            return try Raster(width: width, height: height, bytes: buffer as CFData)
        }
    }

    func withPixels<T>(_ body: (PixelPlane) throws -> T) rethrows -> T {
        try withExtendedLifetime(storage) {
            try body(PixelPlane(width: width, height: height, bytesPerRow: width * 4, bytes: CFDataGetBytePtr(storage)!))
        }
    }

    /// Only identical source pixels can share a saved capture. A new frame
    /// of the same size may contain a web animation or a one-pixel edit.
    func matches(_ other: Raster) -> Bool {
        self === other || (size == other.size && CFEqual(storage, other.storage))
    }

    /// sRGB at the cell immediately below and to the right of a boundary.
    func hex(at point: CGPoint) -> String {
        let x = min(width - 1, max(0, Int(point.x)))
        let y = min(height - 1, max(0, Int(point.y)))
        return withPixels { pixels in
            let base = (y * width + x) * 4
            let alpha = Int(pixels.bytes[base + 3])
            guard alpha != 0 else { return "Clear" }
            let channel = { (index: Int) in
                min(255, (Int(pixels.bytes[base + index]) * 255 + alpha / 2) / alpha)
            }
            let rgb = String(format: "#%02X%02X%02X", channel(0), channel(1), channel(2))
            return alpha == 255 ? rgb : rgb + String(format: "%02X", alpha)
        }
    }
}

/// Contrast uses the largest channel difference. It is invariant under a
/// permutation of RGBA, so the same search works on locked BGRA stream rows.
protocol PixelSource {
    var size: CGSize { get }
    func withPixels<T>(_ body: (PixelPlane) throws -> T) rethrows -> T
}

extension Raster: PixelSource {}

struct PixelPlane: PixelSource {
    let width: Int
    let height: Int
    let bytesPerRow: Int
    var size: CGSize { CGSize(width: width, height: height) }

    func withPixels<T>(_ body: (PixelPlane) throws -> T) rethrows -> T { try body(self) }
    let bytes: UnsafePointer<UInt8>

    @inline(__always)
    func contrast(_ i: Int, _ j: Int) -> Int {
        let r = abs(Int(bytes[i]) - Int(bytes[j]))
        let g = abs(Int(bytes[i + 1]) - Int(bytes[j + 1]))
        let b = abs(Int(bytes[i + 2]) - Int(bytes[j + 2]))
        let a = abs(Int(bytes[i + 3]) - Int(bytes[j + 3]))
        return max(max(r, g), max(b, a))
    }
}

struct ImportedImage: Sendable {
    let raster: Raster
    let scale: CGFloat
    let scaleHint: String

    static func decode(_ data: Data, name: String, remaining: Int = .max) throws -> Self {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { throw PictureError.invalid }
        try Raster.checkSize(width: width, height: height)
        guard width * height * 4 <= remaining else { throw PictureError.outOfSpace }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let image: CGImage?
        if orientation == 1 {
            image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        } else {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(width, height)
            ]
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        guard let image else { throw PictureError.invalid }
        let swapsAxes = (5...8).contains(orientation)
        guard image.width == (swapsAxes ? height : width),
              image.height == (swapsAxes ? width : height) else { throw PictureError.invalid }
        let hint = inferScale(name: name, dpi: properties[kCGImagePropertyDPIWidth] as? Double)
        return ImportedImage(raster: try Raster(image), scale: hint.scale, scaleHint: hint.reason)
    }

    /// File DPI is often a print or export setting. Treat it as a hint, never as display PPI.
    static func inferScale(name: String, dpi: Double?) -> (scale: CGFloat, reason: String) {
        let stem = (name as NSString).deletingPathExtension.lowercased()
        for n in 1...4 where stem.hasSuffix("@" + String(n) + "x") {
            return (CGFloat(n), "From the filename")
        }
        if let dpi {
            for n in 1...4 where abs(dpi - 72 * Double(n)) < 0.2 {
                return (CGFloat(n), "From image metadata · verify scale")
            }
        }
        return (1, "Assumed · verify scale")
    }
}
