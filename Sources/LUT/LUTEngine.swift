import Foundation
import CoreImage
import Metal
import UIKit

final class LUTEngine: @unchecked Sendable {
    static let shared = LUTEngine()

    let metalDevice: MTLDevice?
    let ciContext: CIContext
    private let srgbColorSpace: CGColorSpace
    private var cachedSampleCard: CIImage?
    private let lock = NSLock()

    init() {
        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        self.srgbColorSpace = srgb
        let device = MTLCreateSystemDefaultDevice()
        self.metalDevice = device

        let options: [CIContextOption: Any] = [
            .workingColorSpace: srgb,
            .outputColorSpace: srgb,
            .cacheIntermediates: false
        ]

        if let device {
            self.ciContext = CIContext(mtlDevice: device, options: options)
        } else {
            self.ciContext = CIContext(options: options)
        }
    }

    func apply(to image: CIImage, cube: LUTCubeData?, intensity: Float) -> CIImage {
        let clampedIntensity = min(max(intensity, 0.0), 1.0)
        guard let cube, clampedIntensity > 0.001 else {
            return image
        }

        guard let cubeFilter = CIFilter(name: "CIColorCubeWithColorSpace") else {
            return image
        }
        cubeFilter.setValue(image, forKey: kCIInputImageKey)
        cubeFilter.setValue(cube.dimension, forKey: "inputCubeDimension")
        cubeFilter.setValue(cube.byteData, forKey: "inputCubeData")
        cubeFilter.setValue(srgbColorSpace, forKey: "inputColorSpace")

        guard let graded = cubeFilter.outputImage else {
            return image
        }

        if clampedIntensity >= 0.999 {
            return graded.cropped(to: image.extent)
        }

        guard let dissolve = CIFilter(name: "CIDissolveTransition") else {
            return graded.cropped(to: image.extent)
        }
        dissolve.setValue(image, forKey: kCIInputImageKey)
        dissolve.setValue(graded, forKey: kCIInputTargetImageKey)
        dissolve.setValue(clampedIntensity, forKey: kCIInputTimeKey)

        return (dissolve.outputImage ?? graded).cropped(to: image.extent)
    }

    func renderThumbnail(
        for cube: LUTCubeData?,
        intensity: Float = 1.0,
        size: CGSize = CGSize(width: 96, height: 96)
    ) -> UIImage? {
        let baseImage = sampleSwatchImage(size: size)
        let graded = apply(to: baseImage, cube: cube, intensity: intensity)
        guard let cgImage = ciContext.createCGImage(graded, from: baseImage.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    private func sampleSwatchImage(size: CGSize) -> CIImage {
        lock.lock()
        defer { lock.unlock() }

        let targetRect = CGRect(origin: .zero, size: CGSize(width: max(32, size.width), height: max(32, size.height)))
        if let cached = cachedSampleCard, cached.extent.size == targetRect.size {
            return cached
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: targetRect.size, format: format)
        let uiImage = renderer.image { ctx in
            let cg = ctx.cgContext
            let w = targetRect.width
            let h = targetRect.height

            // Top sky gradient (deep blue -> soft horizon cyan/warmth)
            let skyColors = [
                UIColor(red: 0.18, green: 0.46, blue: 0.82, alpha: 1.0).cgColor,
                UIColor(red: 0.72, green: 0.86, blue: 0.94, alpha: 1.0).cgColor
            ] as CFArray
            if let skyGrad = CGGradient(colorsSpace: srgbColorSpace, colors: skyColors, locations: [0.0, 1.0]) {
                cg.drawLinearGradient(skyGrad, start: .zero, end: CGPoint(x: 0, y: h * 0.55), options: [])
            }

            // Bottom cafe/foliage ground
            cg.setFillColor(UIColor(red: 0.16, green: 0.24, blue: 0.17, alpha: 1.0).cgColor)
            cg.fill(CGRect(x: 0, y: h * 0.55, width: w * 0.5, height: h * 0.45))

            cg.setFillColor(UIColor(red: 0.34, green: 0.20, blue: 0.13, alpha: 1.0).cgColor)
            cg.fill(CGRect(x: w * 0.5, y: h * 0.55, width: w * 0.5, height: h * 0.45))

            // Center warm portrait skin-tone circle highlight
            cg.setFillColor(UIColor(red: 0.91, green: 0.72, blue: 0.60, alpha: 1.0).cgColor)
            cg.fillEllipse(in: CGRect(x: w * 0.28, y: h * 0.28, width: w * 0.44, height: h * 0.44))
        }

        let ci = CIImage(image: uiImage) ?? CIImage(color: .gray).cropped(to: targetRect)
        cachedSampleCard = ci
        return ci
    }
}
