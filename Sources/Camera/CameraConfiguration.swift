import Foundation
import AVFoundation
import CoreGraphics

struct LensOption: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let deviceZoomFactor: CGFloat
}

enum CameraConfiguration {
    static func clampedQualityPrioritization(
        requested: AVCapturePhotoOutput.QualityPrioritization,
        maxSupported: AVCapturePhotoOutput.QualityPrioritization
    ) -> AVCapturePhotoOutput.QualityPrioritization {
        func rank(_ p: AVCapturePhotoOutput.QualityPrioritization) -> Int {
            switch p {
            case .speed:
                return 1
            case .balanced:
                return 2
            case .quality:
                return 3
            @unknown default:
                return 1
            }
        }
        return rank(requested) <= rank(maxSupported) ? requested : maxSupported
    }

    static func lensOptions(
        constituentCount: Int,
        switchOverFactors: [NSNumber],
        maxZoomFactor: CGFloat,
        hasUltraWide: Bool? = nil
    ) -> (options: [LensOption], defaultZoomFactor: CGFloat) {
        let switches = switchOverFactors.map { CGFloat(truncating: $0) }.filter { $0 > 1.0 }
        let ultraWidePresent = hasUltraWide ?? (constituentCount >= 2 && !switches.isEmpty)

        if constituentCount >= 3, switches.count >= 2 {
            let wideFactor = switches[0]
            let teleFactor = switches[1]
            let teleDisplay = formatZoomLabel(teleFactor / wideFactor)
            let options = [
                LensOption(id: "ultrawide", label: "0.5x", deviceZoomFactor: 1.0),
                LensOption(id: "wide", label: "1x", deviceZoomFactor: wideFactor),
                LensOption(id: "tele", label: teleDisplay, deviceZoomFactor: teleFactor)
            ]
            return (options, wideFactor)
        }

        if constituentCount == 2, let firstSwitch = switches.first {
            if ultraWidePresent {
                var options = [
                    LensOption(id: "ultrawide", label: "0.5x", deviceZoomFactor: 1.0),
                    LensOption(id: "wide", label: "1x", deviceZoomFactor: firstSwitch)
                ]
                let digitalTwoX = firstSwitch * 2.0
                if maxZoomFactor >= digitalTwoX {
                    options.append(LensOption(id: "tele2x", label: "2x", deviceZoomFactor: digitalTwoX))
                }
                return (options, firstSwitch)
            } else {
                let teleDisplay = formatZoomLabel(firstSwitch)
                let options = [
                    LensOption(id: "wide", label: "1x", deviceZoomFactor: 1.0),
                    LensOption(id: "tele", label: teleDisplay, deviceZoomFactor: firstSwitch)
                ]
                return (options, 1.0)
            }
        }

        var singleOptions = [LensOption(id: "wide", label: "1x", deviceZoomFactor: 1.0)]
        if maxZoomFactor >= 2.0 {
            singleOptions.append(LensOption(id: "digital2x", label: "2x", deviceZoomFactor: 2.0))
        }
        return (singleOptions, 1.0)
    }

    static func displayZoom(for deviceZoomFactor: CGFloat, baseWideFactor: CGFloat) -> CGFloat {
        let denom = max(baseWideFactor, 1.0)
        return (deviceZoomFactor / denom * 10.0).rounded() / 10.0
    }

    static func videoOrientation(for hold: CaptureHoldOrientation) -> AVCaptureVideoOrientation {
        switch hold {
        case .portrait:
            return .portrait
        case .portraitUpsideDown:
            return .portraitUpsideDown
        case .landscapeLeft:
            // Device top rotated left corresponds to landscapeRight video orientation
            return .landscapeRight
        case .landscapeRight:
            return .landscapeLeft
        }
    }

    /// Standard EXIF orientation tag (1..8) for a portrait-configured buffer given physical hold.
    static func exifOrientation(for hold: CaptureHoldOrientation, isFrontCamera: Bool) -> Int32 {
        switch hold {
        case .portrait:
            return 1 // Top-left upright
        case .portraitUpsideDown:
            return 3 // Rotated 180°
        case .landscapeLeft:
            return isFrontCamera ? 8 : 6
        case .landscapeRight:
            return isFrontCamera ? 6 : 8
        }
    }

    /// Maps a normalized portrait UI tap `(0..1, 0..1)` to `AVCaptureDevice` sensor space `(0..1, 0..1)`.
    static func captureDevicePoint(fromNormalizedPortraitPoint pt: CGPoint, isFrontCamera: Bool) -> CGPoint {
        let nx = min(max(pt.x, 0.0), 1.0)
        let ny = min(max(pt.y, 0.0), 1.0)
        let sensorX = ny
        let sensorY = isFrontCamera ? nx : (1.0 - nx)
        return CGPoint(x: sensorX, y: sensorY)
    }

    private static func formatZoomLabel(_ ratio: CGFloat) -> String {
        let rounded = (ratio * 10.0).rounded() / 10.0
        if abs(rounded - rounded.rounded()) < 0.05 {
            return "\(Int(rounded.rounded()))x"
        }
        return String(format: "%.1fx", rounded)
    }
}
