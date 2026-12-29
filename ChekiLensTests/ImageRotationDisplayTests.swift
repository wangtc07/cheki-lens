import XCTest
import UIKit
@testable import ChekiLens

/// 驗證裁切畫布連續旋轉後，照片內容仍在、方向跟著轉、像素尺寸不會被螢幕 scale 放大。
final class ImageRotationDisplayTests: XCTestCase {

    func test_rotateTwiceThroughJPEGRoundTrip_keepsVisibleContentAndPixelSize() throws {
        let original = makeMarkedPhoto(width: 1800, height: 1200)
        let originalPixels = try pixelSize(of: original)

        var current = original
        for turn in 1...4 {
            current = current.rotatedQuarterTurnCounterClockwise()
            try assertVisiblePhoto(current, context: "第 \(turn) 次記憶體內旋轉")

            let jpeg = try XCTUnwrap(current.jpegData(compressionQuality: 0.92), "第 \(turn) 次旋轉後應能寫成 JPEG")
            let reloaded = try XCTUnwrap(UIImage(data: jpeg), "第 \(turn) 次旋轉寫回後應能重新載入")
            try assertVisiblePhoto(reloaded, context: "第 \(turn) 次旋轉後重新載入")

            let proxy = reloaded.chekiCropDisplayProxy(maxDimension: 1400)
            try assertVisiblePhoto(proxy, context: "第 \(turn) 次旋轉後裁切顯示代理圖")

            let expected = turn.isMultiple(of: 2)
                ? originalPixels
                : CGSize(width: originalPixels.height, height: originalPixels.width)
            let actual = try pixelSize(of: reloaded)
            XCTAssertEqual(actual.width, expected.width, accuracy: 1, "第 \(turn) 次旋轉後寬度應維持原始像素，不可被螢幕 scale 放大")
            XCTAssertEqual(actual.height, expected.height, accuracy: 1, "第 \(turn) 次旋轉後高度應維持原始像素，不可被螢幕 scale 放大")

            current = reloaded
        }
    }

    func test_rotateOnce_movesTopLeftMarkerCounterClockwise() throws {
        let original = makeMarkedPhoto(width: 80, height: 40)
        let rotated = original.rotatedQuarterTurnCounterClockwise()
        try assertVisiblePhoto(rotated, context: "單次旋轉")

        let size = try pixelSize(of: rotated)
        XCTAssertEqual(size.width, 40, accuracy: 1)
        XCTAssertEqual(size.height, 80, accuracy: 1)

        // 原圖左上紅塊，逆時針 90° 後應落到左下。
        let bottomLeft = try sampleColor(rotated, x: 4, y: Int(size.height) - 5)
        XCTAssertGreaterThan(bottomLeft.r, 0.7, "逆時針旋轉後左上標記應出現在左下")
        XCTAssertLessThan(bottomLeft.g, 0.35)
        XCTAssertLessThan(bottomLeft.b, 0.35)
    }

    func test_rotateMoreThanTwice_doesNotGrowPixelSizeAndKeepsContent() throws {
        let original = makeMarkedPhoto(width: 1800, height: 1200)
        let originalPixels = try pixelSize(of: original)
        var current = original

        for turn in 1...6 {
            current = current.rotatedQuarterTurnCounterClockwise()
            try assertVisiblePhoto(current, context: "第 \(turn) 次連續旋轉")

            let pixels = try pixelSize(of: current)
            XCTAssertLessThanOrEqual(max(pixels.width, pixels.height), max(originalPixels.width, originalPixels.height) + 1)
            let expected = turn.isMultiple(of: 2)
                ? originalPixels
                : CGSize(width: originalPixels.height, height: originalPixels.width)
            XCTAssertEqual(pixels.width, expected.width, accuracy: 1)
            XCTAssertEqual(pixels.height, expected.height, accuracy: 1)

            let jpeg = try XCTUnwrap(current.jpegDataForRotationStorage())
            current = try XCTUnwrap(UIImage(data: jpeg))
            try assertVisiblePhoto(current, context: "第 \(turn) 次旋轉寫回後")
        }
    }

    func test_landscapePhoto_oneCounterClockwiseTurnBecomesPortraitWithContent() throws {
        let landscape = makeMarkedPhoto(width: 1600, height: 1000)
        let portrait = landscape.rotatedQuarterTurnCounterClockwise()
        try assertVisiblePhoto(portrait, context: "橫式轉直式")

        let size = try pixelSize(of: portrait)
        XCTAssertEqual(size.width, 1000, accuracy: 1)
        XCTAssertEqual(size.height, 1600, accuracy: 1)
        XCTAssertGreaterThan(size.height, size.width)

        let proxy = portrait.chekiCropDisplayProxy()
        try assertVisiblePhoto(proxy, context: "橫式轉直式後的顯示代理圖")
    }

    func test_oversizedImage_secondRotationStaysCappedAndVisible() throws {
        let oversized = makeMarkedPhoto(width: 5000, height: 2200)
        var current = oversized
        var previousLongSide = CGFloat.greatestFiniteMagnitude

        for turn in 1...3 {
            current = current.rotatedQuarterTurnCounterClockwise()
            try assertVisiblePhoto(current, context: "超大圖第 \(turn) 次旋轉")
            let pixels = try pixelSize(of: current)
            let longSide = max(pixels.width, pixels.height)
            XCTAssertLessThanOrEqual(longSide, ChekiImageRotation.maxStoredPixelDimension + 1)
            XCTAssertLessThanOrEqual(longSide, previousLongSide + 1)
            previousLongSide = longSide

            let jpeg = try XCTUnwrap(current.jpegDataForRotationStorage())
            current = try XCTUnwrap(UIImage(data: jpeg))
        }
    }

    func test_normalizedCorners_followTwoQuarterTurnsWithoutLeavingFiniteRange() {
        var corners = [
            CGPoint(x: 0.12, y: 0.18),
            CGPoint(x: 0.88, y: 0.18),
            CGPoint(x: 0.88, y: 0.82),
            CGPoint(x: 0.12, y: 0.82)
        ]

        for turn in 1...4 {
            corners = VisionManager.orderPoints(ChekiCornerRotation.rotatedCounterClockwise(corners))
            XCTAssertEqual(corners.count, 4, "第 \(turn) 次旋轉後仍應有四角")
            for point in corners {
                XCTAssertTrue(point.x.isFinite && point.y.isFinite)
                XCTAssertGreaterThanOrEqual(point.x, -0.01)
                XCTAssertLessThanOrEqual(point.x, 1.01)
                XCTAssertGreaterThanOrEqual(point.y, -0.01)
                XCTAssertLessThanOrEqual(point.y, 1.01)
            }
        }
    }

    func test_screenScaleRendererRoundTrip_secondRotationStillHasContent() throws {
        // 模擬舊裁切頁：用螢幕 scale 的 renderer 轉一次並寫回 JPEG，再轉第二次。
        let original = makeMarkedPhoto(width: 640, height: 480)
        let inflated = rotateWithScreenScaleRenderer(original)
        let jpeg = try XCTUnwrap(inflated.jpegData(compressionQuality: 0.92))
        let reloaded = try XCTUnwrap(UIImage(data: jpeg))

        let second = reloaded.rotatedQuarterTurnCounterClockwise()
        try assertVisiblePhoto(second, context: "舊圖寫回後再旋轉")
        let proxy = second.chekiCropDisplayProxy()
        try assertVisiblePhoto(proxy, context: "舊圖寫回後再旋轉的顯示代理圖")

        let pixels = try pixelSize(of: second)
        XCTAssertEqual(pixels.width, 640 * inflated.scale, accuracy: 2)
        XCTAssertEqual(pixels.height, 480 * inflated.scale, accuracy: 2)
    }

    // MARK: - Helpers

    private func makeMarkedPhoto(width: Int, height: Int) -> UIImage {
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(red: 0.15, green: 0.45, blue: 0.85, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))

            UIColor.green.setFill()
            ctx.fill(CGRect(x: CGFloat(width - 16), y: 0, width: 16, height: 16))

            UIColor.yellow.setFill()
            ctx.fill(CGRect(x: CGFloat(width / 2 - 20), y: CGFloat(height / 2 - 12), width: 40, height: 24))
        }
    }

    /// 舊裁切頁旋轉寫法：renderer 使用螢幕 scale，第一次寫回 JPEG 後像素會被放大。
    private func rotateWithScreenScaleRenderer(_ image: UIImage) -> UIImage {
        let newSize = CGSize(width: image.size.height, height: image.size.width)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { ctx in
            ctx.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            ctx.cgContext.rotate(by: -.pi / 2)
            image.draw(in: CGRect(
                x: -image.size.width / 2,
                y: -image.size.height / 2,
                width: image.size.width,
                height: image.size.height
            ))
        }
    }

    private func pixelSize(of image: UIImage) throws -> CGSize {
        let cgImage = try XCTUnwrap(image.cgImage, "影像應有 cgImage")
        return CGSize(width: cgImage.width, height: cgImage.height)
    }

    private func assertVisiblePhoto(_ image: UIImage, context: String) throws {
        let cgImage = try XCTUnwrap(image.cgImage, "\(context)：應有 cgImage")
        XCTAssertGreaterThan(cgImage.width, 1, "\(context)：寬度不可為空")
        XCTAssertGreaterThan(cgImage.height, 1, "\(context)：高度不可為空")

        let stats = try lumaStats(of: image)
        XCTAssertGreaterThan(stats.variance, 8.0, "\(context)：畫面不可變成單色空白，variance=\(stats.variance)")
        XCTAssertGreaterThan(stats.mean, 12.0, "\(context)：畫面不可幾乎全黑，mean=\(stats.mean)")
        XCTAssertLessThan(stats.mean, 245.0, "\(context)：畫面不可幾乎全白，mean=\(stats.mean)")
    }

    private func lumaStats(of image: UIImage) throws -> (mean: Double, variance: Double) {
        let cgImage = try XCTUnwrap(image.cgImage)
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var data = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let drawn = data.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        XCTAssertTrue(drawn, "應能把影像畫進取樣緩衝區")

        var sum = 0.0
        var sumSq = 0.0
        var count = 0.0
        let stepX = max(1, width / 32)
        let stepY = max(1, height / 32)
        for y in stride(from: 0, to: height, by: stepY) {
            for x in stride(from: 0, to: width, by: stepX) {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let r = Double(data[offset])
                let g = Double(data[offset + 1])
                let b = Double(data[offset + 2])
                let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                sum += luma
                sumSq += luma * luma
                count += 1
            }
        }
        let mean = sum / max(count, 1)
        let variance = max(0, sumSq / max(count, 1) - mean * mean)
        return (mean, variance)
    }

    private func sampleColor(_ image: UIImage, x: Int, y: Int) throws -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        let cgImage = try XCTUnwrap(image.cgImage)
        let width = cgImage.width
        let height = cgImage.height
        XCTAssertTrue((0..<width).contains(x) && (0..<height).contains(y))

        var pixel = [UInt8](repeating: 0, count: 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let sampled = pixel.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(
                cgImage,
                in: CGRect(x: -x, y: -(height - 1 - y), width: width, height: height)
            )
            return true
        }
        XCTAssertTrue(sampled)
        return (
            CGFloat(pixel[0]) / 255.0,
            CGFloat(pixel[1]) / 255.0,
            CGFloat(pixel[2]) / 255.0
        )
    }
}
