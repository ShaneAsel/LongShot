import CoreGraphics
import XCTest
@testable import Stitching

final class StitcherTests: XCTestCase {
    func testEmptyCaptureFails() {
        XCTAssertThrowsError(try Stitcher.stitch([]))
    }

    func testClampedLastScrollUsesTheActualOffset() throws {
        func frame(_ white: CGFloat) throws -> CGImage {
            let context = try XCTUnwrap(CGContext(data: nil, width: 4, height: 5,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(gray: white, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 5))
            return try XCTUnwrap(context.makeImage())
        }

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
