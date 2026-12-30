import Foundation
import CoreGraphics

enum CameraAspectRatio: String, CaseIterable, Codable, Identifiable, Sendable {
    case fourThree = "4:3"
    case sixteenNine = "16:9"
    case square = "1:1"

    var id: String { rawValue }

    /// Width divided by height when framed vertically (Portrait UI viewport).
    var portraitWidthToHeight: CGFloat {
        switch self {
        case .fourThree:
            return 3.0 / 4.0
        case .sixteenNine:
            return 9.0 / 16.0
        case .square:
            return 1.0
        }
    }

    /// Computes an integral center-cropped rectangle inside `imageExtent`,
    /// automatically orienting the aspect ratio along `imageExtent`'s major axis
    /// (portrait vs. landscape post-EXIF photo extent).
    func cropRect(for imageExtent: CGRect) -> CGRect {
        guard imageExtent.width > 0, imageExtent.height > 0 else {
            return imageExtent
        }

        let isLandscape = imageExtent.width > imageExtent.height
        let targetRatio: CGFloat = isLandscape
            ? (1.0 / portraitWidthToHeight)
            : portraitWidthToHeight

        let currentRatio = imageExtent.width / imageExtent.height
        if abs(currentRatio - targetRatio) < 0.0005 {
            return imageExtent.integral
        }

        let cropWidth: CGFloat
        let cropHeight: CGFloat

        if currentRatio > targetRatio {
            // Source is wider than target -> keep full height, trim width
            cropHeight = floor(imageExtent.height)
            cropWidth = min(floor(imageExtent.width), floor(cropHeight * targetRatio))
        } else {
            // Source is taller than target -> keep full width, trim height
            cropWidth = floor(imageExtent.width)
            cropHeight = min(floor(imageExtent.height), floor(cropWidth / targetRatio))
        }

        let originX = floor(imageExtent.origin.x + (imageExtent.width - cropWidth) / 2.0)
        let originY = floor(imageExtent.origin.y + (imageExtent.height - cropHeight) / 2.0)

        let candidate = CGRect(x: originX, y: originY, width: cropWidth, height: cropHeight)
        return candidate.intersection(imageExtent)
    }
}
