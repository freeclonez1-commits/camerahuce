import Foundation
import AVFoundation
import CoreImage
import ImageIO
import Photos
import UniformTypeIdentifiers
import UIKit

final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
    let uniqueID: Int64
    private let lutEngine: LUTEngine
    private let cube: LUTCubeData?
    private let intensity: Float
    private let aspectRatio: CameraAspectRatio
    private let saveOriginalCopy: Bool
    private let onWillCapture: @Sendable () -> Void
    private let onFinish: @Sendable (Int64, UIImage?, Data?, String?, String?) -> Void

    init(
        uniqueID: Int64,
        lutEngine: LUTEngine,
        cube: LUTCubeData?,
        intensity: Float,
        aspectRatio: CameraAspectRatio,
        saveOriginalCopy: Bool,
        onWillCapture: @escaping @Sendable () -> Void,
        onFinish: @escaping @Sendable (Int64, UIImage?, Data?, String?, String?) -> Void
    ) {
        self.uniqueID = uniqueID
        self.lutEngine = lutEngine
        self.cube = cube
        self.intensity = intensity
        self.aspectRatio = aspectRatio
        self.saveOriginalCopy = saveOriginalCopy
        self.onWillCapture = onWillCapture
        self.onFinish = onFinish
        super.init()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        onWillCapture()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            onFinish(uniqueID, nil, nil, nil, "Lỗi chụp ảnh: \(error.localizedDescription)")
            return
        }

        guard let rawData = photo.fileDataRepresentation(),
              let unorientedCI = CIImage(data: rawData),
              let orientedCI = CIImage(data: rawData, options: [.applyOrientationProperty: true]) else {
            onFinish(uniqueID, nil, nil, nil, "Không thể giải mã dữ liệu ảnh từ cảm biến.")
            return
        }

        let sourceProperties = unorientedCI.properties
        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let crop = aspectRatio.cropRect(for: orientedCI.extent)
        let croppedOriginal = orientedCI
            .cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.origin.x, y: -crop.origin.y))

        let gradedCI = lutEngine.apply(to: croppedOriginal, cube: cube, intensity: intensity)

        guard let gradedJPEG = Self.encodeJPEGPreservingMetadata(
            ciImage: gradedCI,
            properties: sourceProperties,
            ciContext: lutEngine.ciContext,
            colorSpace: srgb,
            quality: 0.95
        ) else {
            onFinish(uniqueID, nil, nil, nil, "Không thể xuất ảnh JPEG sau khi áp màu LUT.")
            return
        }

        let originalJPEG: Data?
        if saveOriginalCopy && cube != nil && intensity > 0.001 {
            originalJPEG = Self.encodeJPEGPreservingMetadata(
                ciImage: croppedOriginal,
                properties: sourceProperties,
                ciContext: lutEngine.ciContext,
                colorSpace: srgb,
                quality: 0.95
            )
        } else {
            originalJPEG = nil
        }

        let previewThumbnail = makePreviewImage(from: gradedCI)
        saveToPhotoLibrary(gradedJPEG: gradedJPEG, originalJPEG: originalJPEG, thumbnail: previewThumbnail)
    }

    static func encodeJPEGPreservingMetadata(
        ciImage: CIImage,
        properties: [String: Any],
        ciContext: CIContext,
        colorSpace: CGColorSpace,
        quality: CGFloat
    ) -> Data? {
        guard let cgImage = ciContext.createCGImage(
            ciImage,
            from: ciImage.extent,
            format: .RGBA8,
            colorSpace: colorSpace
        ) else {
            return nil
        }

        var merged = properties
        merged[kCGImagePropertyOrientation as String] = 1
        if var tiff = merged[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = 1
            merged[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        if var exif = merged[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            exif[kCGImagePropertyExifPixelXDimension as String] = cgImage.width
            exif[kCGImagePropertyExifPixelYDimension as String] = cgImage.height
            merged[kCGImagePropertyExifDictionary as String] = exif
        }
        merged[kCGImageDestinationLossyCompressionQuality as String] = quality

        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }

        CGImageDestinationAddImage(destination, cgImage, merged as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return mutableData as Data
    }

    private func makePreviewImage(from ciImage: CIImage) -> UIImage? {
        let maxSide = max(ciImage.extent.width, ciImage.extent.height)
        guard maxSide > 0 else { return nil }
        let scale = min(1.0, 720.0 / maxSide)
        let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = lutEngine.ciContext.createCGImage(scaled, from: scaled.extent) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }

    private func saveToPhotoLibrary(gradedJPEG: Data, originalJPEG: Data?, thumbnail: UIImage?) {
        let finishCallback = onFinish
        let id = uniqueID

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                finishCallback(id, thumbnail, gradedJPEG, nil, "Chưa cấp quyền lưu vào thư viện Ảnh. Anh vui lòng bật quyền Ảnh trong Cài đặt.")
                return
            }

            var createdAssetID: String?
            PHPhotoLibrary.shared().performChanges({
                let gradedReq = PHAssetCreationRequest.forAsset()
                gradedReq.addResource(with: .photo, data: gradedJPEG, options: nil)
                createdAssetID = gradedReq.placeholderForCreatedAsset?.localIdentifier

                if let originalJPEG {
                    let origReq = PHAssetCreationRequest.forAsset()
                    origReq.addResource(with: .photo, data: originalJPEG, options: nil)
                }
            }, completionHandler: { success, error in
                if success {
                    finishCallback(id, thumbnail, gradedJPEG, createdAssetID, nil)
                } else {
                    let msg = error?.localizedDescription ?? "Không xác định"
                    finishCallback(id, thumbnail, gradedJPEG, nil, "Lưu ảnh thất bại: \(msg)")
                }
            })
        }
    }
}
