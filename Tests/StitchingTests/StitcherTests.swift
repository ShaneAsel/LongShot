import CoreGraphics
import XCTest
@testable import Stitching

final class StitcherTests: XCTestCase {
    func testEmptyCaptureFails() {
        XCTAssertThrowsError(try Stitcher.stitch([]))
    }

    private func frame(_ white: CGFloat, width: Int = 4, height: Int = 5) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(gray: white, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    func testMismatchedFrameSizesFailBeforeExport() throws {
        let first = Stitcher.Frame(image: try frame(0), yPx: 0)
        for resized in [try frame(1, width: 6), try frame(1, height: 4)] {
            XCTAssertThrowsError(try Stitcher.stitch([first, .init(image: resized, yPx: 5)]))
        }
    }

    func testMissingOrOutOfOrderRowsFailBeforeExport() throws {
        let image = try frame(0)
        for offsets in [[-1], [1], [0, 6], [0, 5, 4], [0, 0], [0, Int.max]] {
            let frames = offsets.map { Stitcher.Frame(image: image, yPx: $0) }
            XCTAssertThrowsError(try Stitcher.stitch(frames), "Offsets: \(offsets)") { error in
                XCTAssertEqual(error as? Stitcher.StitchError, .inconsistentFrames)
            }
        }
    }

    func testAdjacentFramesNeedNoOverlap() throws {
        let image = try frame(0)
        let result = try Stitcher.stitch([.init(image: image, yPx: 0), .init(image: image, yPx: 5)])
        XCTAssertEqual(result.height, 10)
    }

    func testClampedLastScrollUsesTheActualOffset() throws {
        let image = try Stitcher.stitch([
            .init(image: try frame(0), yPx: 0),
            .init(image: try frame(1), yPx: 3)
        ])
        XCTAssertEqual(image.width, 4)
        XCTAssertEqual(image.height, 8)
        let data = try XCTUnwrap(image.dataProvider?.data)
        let bytes = try XCTUnwrap(CFDataGetBytePtr(data))
        for row in 0..<8 {
            XCTAssertEqual(bytes[row * image.bytesPerRow], row < 3 ? 0 : 255)
        }
    }
}
