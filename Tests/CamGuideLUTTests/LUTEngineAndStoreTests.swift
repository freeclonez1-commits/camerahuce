import XCTest
import CoreImage
import AVFoundation
@testable import CamGuideLUT

final class LUTEngineAndStoreTests: XCTestCase {
    func testIntensityZeroReturnsUnmodifiedPixelAndMidpointBlendsLinearly() {
        let engine = LUTEngine()
        var floats = [Float]()
        for _ in 0..<(2 * 2 * 2) {
            floats.append(contentsOf: [1.0, 1.0, 1.0, 1.0])
        }
        let whiteCube = LUTCubeData(dimension: 2, rgbaFloats: floats)
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let color = CIColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1.0, colorSpace: srgb)
            ?? CIColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1.0)
        let base = CIImage(color: color)
            .cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))

        let zeroOut = engine.apply(to: base, cube: whiteCube, intensity: 0.0)
        let halfOut = engine.apply(to: base, cube: whiteCube, intensity: 0.5)
        let fullOut = engine.apply(to: base, cube: whiteCube, intensity: 1.0)

        var pixel = [UInt8](repeating: 0, count: 4)
        engine.ciContext.render(
            zeroOut,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: srgb
        )
        XCTAssertEqual(Double(pixel[0]) / 255.0, 0.2, accuracy: 0.03)

        engine.ciContext.render(
            fullOut,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: srgb
        )
        XCTAssertEqual(Double(pixel[0]) / 255.0, 1.0, accuracy: 0.02)

        engine.ciContext.render(
            halfOut,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: srgb
        )
        XCTAssertEqual(Double(pixel[0]) / 255.0, 0.6, accuracy: 0.05)
    }

    @MainActor
    func testCustomLUTStorePersistsAcrossReloadAndDeduplicatesNames() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cubeURL = tempDir.appendingPathComponent("CineLook.cube")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        var lines = ["TITLE \"CineLook\"", "LUT_3D_SIZE 2"]
        for b in 0..<2 {
            for g in 0..<2 {
                for r in 0..<2 {
                    lines.append("\(r) \(g) \(b)")
                }
            }
        }
        try lines.joined(separator: "\n").write(to: cubeURL, atomically: true, encoding: .utf8)

        let store = CustomLUTStore(storageDirectory: tempDir.appendingPathComponent("CustomLUTs"))
        let first = try store.importCubeFile(from: cubeURL)
        let second = try store.importCubeFile(from: cubeURL)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first.name, "CineLook")
        XCTAssertEqual(second.name, "CineLook (2)")

        let reloaded = CustomLUTStore(storageDirectory: tempDir.appendingPathComponent("CustomLUTs"))
        XCTAssertEqual(reloaded.customPresets.count, 2)
        XCTAssertNotNil(reloaded.cubeData(for: first.id))

        reloaded.renamePreset(id: first.id, newName: "Phim Đêm")
        XCTAssertEqual(reloaded.customPresets.first(where: { $0.id == first.id })?.name, "Phim Đêm")
        reloaded.deletePreset(id: second.id)
        XCTAssertEqual(reloaded.customPresets.count, 1)
    }

    func testClampedQualityPrioritizationNeverExceedsDeviceMaximum() {
        XCTAssertEqual(
            CameraConfiguration.clampedQualityPrioritization(requested: .quality, maxSupported: .balanced),
            .balanced
        )
        XCTAssertEqual(
            CameraConfiguration.clampedQualityPrioritization(requested: .quality, maxSupported: .speed),
            .speed
        )
        XCTAssertEqual(
            CameraConfiguration.clampedQualityPrioritization(requested: .quality, maxSupported: .quality),
            .quality
        )
    }

    func testLensOptionsMapsTripleDualWideAndSingleCameraZoomFactors() {
        let triple = CameraConfiguration.lensOptions(constituentCount: 3, switchOverFactors: [2.0, 6.0], maxZoomFactor: 15.0)
        XCTAssertEqual(triple.options.map(\.label), ["0.5x", "1x", "3x"])
        XCTAssertEqual(triple.defaultZoomFactor, 2.0)

        let single = CameraConfiguration.lensOptions(constituentCount: 1, switchOverFactors: [], maxZoomFactor: 5.0)
        XCTAssertEqual(single.options.map(\.label), ["1x", "2x"])
        XCTAssertEqual(single.defaultZoomFactor, 1.0)
    }

    func testSwatchThumbnailCacheProducesConsistent1xPixelDimensions() {
        let engine = LUTEngine()
        let thumb1 = engine.renderThumbnail(for: nil, intensity: 1.0, size: CGSize(width: 96, height: 72))
        let thumb2 = engine.renderThumbnail(for: nil, intensity: 1.0, size: CGSize(width: 96, height: 72))
        XCTAssertNotNil(thumb1)
        XCTAssertNotNil(thumb2)
        XCTAssertEqual(thumb1?.cgImage?.width, 96)
        XCTAssertEqual(thumb1?.cgImage?.height, 72)
    }

    func testExifOrientationMappingForAllHoldsAndCameras() {
        XCTAssertEqual(CameraConfiguration.exifOrientation(for: .portrait, isFrontCamera: false), 1)
        XCTAssertEqual(CameraConfiguration.exifOrientation(for: .portraitUpsideDown, isFrontCamera: false), 3)
        XCTAssertEqual(CameraConfiguration.exifOrientation(for: .landscapeLeft, isFrontCamera: false), 6)
        XCTAssertEqual(CameraConfiguration.exifOrientation(for: .landscapeRight, isFrontCamera: false), 8)
        XCTAssertEqual(CameraConfiguration.exifOrientation(for: .landscapeLeft, isFrontCamera: true), 8)
        XCTAssertEqual(CameraConfiguration.exifOrientation(for: .landscapeRight, isFrontCamera: true), 6)
    }

    func testJPEGMetadataEncoderPreservesEXIFDictionary() throws {
        let engine = LUTEngine()
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let img = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 1.0))
            .cropped(to: CGRect(x: 0, y: 0, width: 16, height: 16))
        let sampleProps: [String: Any] = [
            kCGImagePropertyExifDictionary as String: [
                kCGImagePropertyExifISOSpeedRatings as String: [200],
                kCGImagePropertyExifLensModel as String: "iPhone Main Camera"
            ]
        ]
        let jpegData = PhotoCaptureProcessor.encodeJPEGPreservingMetadata(
            ciImage: img,
            properties: sampleProps,
            ciContext: engine.ciContext,
            colorSpace: srgb,
            quality: 0.95
        )
        XCTAssertNotNil(jpegData)
        let decoded = CIImage(data: jpegData!)
        let exif = decoded?.properties[kCGImagePropertyExifDictionary as String] as? [String: Any]
        XCTAssertEqual(exif?[kCGImagePropertyExifLensModel as String] as? String, "iPhone Main Camera")
    }
}
