import UIKit

enum ChekiImageRotation: Sendable {
    /// 旋轉寫回的像素長邊上限。高於裁切輸出 3840，並擋住舊版螢幕 scale 造成的無上限放大。
    static let maxStoredPixelDimension: CGFloat = 4096
    /// 裁切畫布顯示代理圖長邊。
    static let cropDisplayMaxDimension: CGFloat = 1400
}

extension UIImage {
    /// 修正 EXIF 轉向問題，將圖片的像素資料永久轉正
    nonisolated var normalizedImage: UIImage {
        if imageOrientation == .up { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// 修正 EXIF 轉向並限制最大邊長（大幅加速 12MP 相機原圖在背景執行緒的轉正與 JPEG 編碼速度）
    nonisolated func normalizedImage(maxDimension: CGFloat) -> UIImage {
        let longSide = max(size.width, size.height)
        let ratio = longSide > maxDimension ? (maxDimension / longSide) : 1.0
        if imageOrientation == .up && ratio >= 0.999 {
            return self
        }
        let targetSize = CGSize(
            width: max(1, round(size.width * ratio)),
            height: max(1, round(size.height * ratio))
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    /// 以 cgImage 像素尺寸為準、scale 固定 1.0 的正位圖。
    /// 避免 UIImage.size（點）與螢幕 scale 混用，造成連續旋轉後點陣被放大或畫成空白。
    nonisolated var pixelUprightImage: UIImage {
        let upright = normalizedImage
        guard let cgImage = upright.cgImage else { return upright }
        if upright.imageOrientation == .up,
           abs(upright.scale - 1.0) < 0.001,
           cgImage.width == Int(upright.size.width.rounded()),
           cgImage.height == Int(upright.size.height.rounded()) {
            return upright
        }
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }

    /// 旋轉前先把長邊限制在上限內，避免 48MP 原圖或舊版放大圖在重繪時撐爆記憶體。
    nonisolated func constrainedForRotation(
        maxDimension: CGFloat = ChekiImageRotation.maxStoredPixelDimension
    ) -> UIImage {
        chekiCropDisplayProxy(maxDimension: maxDimension)
    }

    /// 逆時針轉 90°。直式被存成橫式時，用這次旋轉把畫面轉正。
    /// 一律以像素尺寸重繪且 scale = 1，連續旋轉任意次數都不會因螢幕 scale 把圖放大到畫不出來。
    nonisolated func rotatedQuarterTurnCounterClockwise(
        maxDimension: CGFloat = ChekiImageRotation.maxStoredPixelDimension
    ) -> UIImage {
        autoreleasepool {
            let upright = constrainedForRotation(maxDimension: maxDimension)
            guard let cgImage = upright.cgImage else { return upright }
            let pixelSize = CGSize(width: cgImage.width, height: cgImage.height)
            let newSize = CGSize(width: pixelSize.height, height: pixelSize.width)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1.0
            format.opaque = true
            let source = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
            return UIGraphicsImageRenderer(size: newSize, format: format).image { ctx in
                ctx.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
                ctx.cgContext.rotate(by: -.pi / 2)
                source.draw(in: CGRect(
                    x: -pixelSize.width / 2,
                    y: -pixelSize.height / 2,
                    width: pixelSize.width,
                    height: pixelSize.height
                ))
            }
        }
    }

    /// 連續逆時針轉 N 次。先把次數收斂到 0...3，避免無意義重繪。
    nonisolated func rotatedQuarterTurnsCounterClockwise(
        _ turns: Int,
        maxDimension: CGFloat = ChekiImageRotation.maxStoredPixelDimension
    ) -> UIImage {
        let normalizedTurns = ((turns % 4) + 4) % 4
        guard normalizedTurns > 0 else {
            return constrainedForRotation(maxDimension: maxDimension)
        }
        var current = self
        for _ in 0..<normalizedTurns {
            current = current.rotatedQuarterTurnCounterClockwise(maxDimension: maxDimension)
        }
        return current
    }

    /// 裁切畫布用的顯示代理圖。以像素長邊判斷是否縮小，輸出固定 scale 1。
    nonisolated func chekiCropDisplayProxy(
        maxDimension: CGFloat = ChekiImageRotation.cropDisplayMaxDimension
    ) -> UIImage {
        let upright = pixelUprightImage
        guard let cgImage = upright.cgImage else { return upright }
        let pixelWidth = CGFloat(cgImage.width)
        let pixelHeight = CGFloat(cgImage.height)
        let longSide = max(pixelWidth, pixelHeight)
        guard longSide > maxDimension, longSide > 1 else {
            return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        }
        let ratio = maxDimension / longSide
        let newSize = CGSize(
            width: max(1, round(pixelWidth * ratio)),
            height: max(1, round(pixelHeight * ratio))
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let source = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    /// 背景執行緒用的儲存 JPEG。先限制長邊再編碼，避免主執行緒對大圖做無上限壓縮。
    nonisolated func jpegDataForRotationStorage(
        compressionQuality: CGFloat = 0.92,
        maxDimension: CGFloat = ChekiImageRotation.maxStoredPixelDimension
    ) -> Data? {
        constrainedForRotation(maxDimension: maxDimension).jpegData(compressionQuality: compressionQuality)
    }
}

enum ChekiCornerRotation {
    /// 正規化座標逆時針轉 90°：(x, y) -> (y, 1 - x)
    static func rotatedCounterClockwise(_ corners: [CGPoint]) -> [CGPoint] {
        corners.map { pt in
            CGPoint(x: pt.y, y: 1.0 - pt.x)
        }
    }
}
