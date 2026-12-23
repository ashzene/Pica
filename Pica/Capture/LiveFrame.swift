import Accelerate
import CoreGraphics
import CoreVideo
import Foundation

struct LiveLens {
    let raster: Raster
    let source: SnapResult
    let local: SnapResult
    let screen: LiveScreen

    var color: String { raster.hex(at: local.point) }
}

/// ScreenCaptureKit owns this surface. Read it only while locked and never
/// give a pointer into its row storage to SwiftUI or to a saved measurement.
final class LiveFrame: @unchecked Sendable {
    private let buffer: CVPixelBuffer
    let screen: LiveScreen

    init(_ buffer: CVPixelBuffer, on screen: LiveScreen) throws {
        let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        guard screen.pixels == size,
              CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA,
              CVPixelBufferGetBytesPerRow(buffer) >= 4 * Int(size.width) else { throw PictureError.differentScale }
        self.buffer = buffer
        self.screen = screen
    }

    private func read<T>(_ body: (PixelPlane) throws -> T) throws -> T {
        guard CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { throw PictureError.invalid }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let address = CVPixelBufferGetBaseAddress(buffer) else { throw PictureError.invalid }
        return try body(PixelPlane(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer),
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   bytes: UnsafeRawPointer(address).assumingMemoryBound(to: UInt8.self)))
    }

    /// Search the whole grid, but copy only enough pixels to fill the loupe.
    /// A long gap or pair of dividers must not stop at an artificial crop edge.
    func sample(_ locate: (PixelPlane) -> SnapResult) throws -> LiveLens {
        try read { plane in
            let hit = locate(plane)
            let tile = CGRect(origin: hit.point, size: .zero).insetBy(dx: -96, dy: -96)
                .integral.intersection(CGRect(origin: .zero, size: plane.size))
            var local = hit
            local.point.x -= tile.minX
            local.point.y -= tile.minY
            return LiveLens(raster: try copy(plane, rect: tile), source: hit, local: local, screen: screen)
        }
    }

    @MainActor private weak var copied: Raster?

    @MainActor func snapshot() throws -> Raster {
        if let copied { return copied }
        let next = try read { try copy($0, rect: CGRect(origin: .zero, size: $0.size)) }
        copied = next
        return next
    }

    private func copy(_ plane: PixelPlane, rect: CGRect) throws -> Raster {
        guard !rect.isEmpty, CGRect(origin: .zero, size: plane.size).contains(rect) else { throw PictureError.invalid }
        let base = plane.bytes + Int(rect.minY) * plane.bytesPerRow + Int(rect.minX) * 4
        var input = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: base),
                                  height: vImagePixelCount(rect.height), width: vImagePixelCount(rect.width),
                                  rowBytes: plane.bytesPerRow)
        var status = vImage_Error(kvImageInvalidParameter)
        let result = try Raster(width: Int(rect.width), height: Int(rect.height)) { context in
            var output = vImage_Buffer(data: context.data, height: input.height, width: input.width,
                                       rowBytes: context.bytesPerRow)
            status = vImagePermuteChannels_ARGB8888(&input, &output, [2, 1, 0, 3], vImage_Flags(kvImageNoFlags))
        }
        guard status == kvImageNoError else { throw PictureError.invalid }
        return result
    }
}
