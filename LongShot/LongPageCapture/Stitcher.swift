import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum Stitcher {
    struct Frame {
        let image: CGImage
        /// Vertical position of this frame in the final image, in physical pixels.
        let yPx: Int
    }

    enum StitchError: LocalizedError {
        case noFrames, inconsistentFrames, contextFailed, writeFailed

        var errorDescription: String? {
            switch self {
            case .noFrames: return "No frames were captured."
            case .inconsistentFrames:
                return "The captured frames don't line up. Keep the window size and zoom fixed and try again."
            case .contextFailed: return "Could not compose the stitched image."
            case .writeFailed: return "Could not write the stitched PNG."
            }
        }
    }

    static func stitch(_ frames: [Frame]) throws -> CGImage {
        guard let first = frames.first, let last = frames.last else {
            throw StitchError.noFrames
        }
        let width = first.image.width
        let height = first.image.height
        guard first.yPx == 0 else { throw StitchError.inconsistentFrames }
        // The last scroll can overlap the preceding frame, but no rows may be missing.
        for (previous, next) in zip(frames, frames.dropFirst()) {
            guard next.image.width == width, next.image.height == height,
                  next.yPx > previous.yPx, next.yPx - previous.yPx <= height else {
                throw StitchError.inconsistentFrames
            }
        }
        let totalHeight = last.yPx + height
        guard let context = CGContext(
            data: nil,
            width: width,
            height: totalHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw StitchError.contextFailed
        }
        // CGContext is bottom-left origin; frames overlap at the seam and later
        // frames (with fixed/sticky elements hidden) win.
        for frame in frames {
            let rect = CGRect(
                x: 0,
                y: totalHeight - frame.yPx - frame.image.height,
                width: frame.image.width,
                height: frame.image.height)
            context.draw(frame.image, in: rect)
        }
        guard let image = context.makeImage() else { throw StitchError.contextFailed }
        return image
    }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil
        ) else {
            throw StitchError.writeFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw StitchError.writeFailed }
    }

    static func loadPNG(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
