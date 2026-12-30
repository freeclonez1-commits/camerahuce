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

            // Studio photographic reference card (Leica LUX / Kino swatch style):
            // 1. Golden-blue twilight sky gradient
            let skyColors = [
                UIColor(red: 0.14, green: 0.38, blue: 0.78, alpha: 1.0).cgColor,
                UIColor(red: 0.48, green: 0.72, blue: 0.88, alpha: 1.0).cgColor,
                UIColor(red: 0.95, green: 0.80, blue: 0.64, alpha: 1.0).cgColor
            ] as CFArray
            if let skyGrad = CGGradient(colorsSpace: srgbColorSpace, colors: skyColors, locations: [0.0, 0.58, 1.0]) {
                cg.drawLinearGradient(skyGrad, start: .zero, end: CGPoint(x: 0, y: h * 0.54), options: [])
            }

            // 2. Mid-ground deep foliage & warm espresso wood panels
            cg.setFillColor(UIColor(red: 0.13, green: 0.25, blue: 0.17, alpha: 1.0).cgColor)
            cg.fill(CGRect(x: 0, y: h * 0.54, width: w * 0.50, height: h * 0.34))

            cg.setFillColor(UIColor(red: 0.39, green: 0.22, blue: 0.14, alpha: 1.0).cgColor)
            cg.fill(CGRect(x: w * 0.50, y: h * 0.54, width: w * 0.50, height: h * 0.34))

            // 3. Soft shaded portrait skin-tone sphere (shows highlight roll-off & skin warmth)
            let sphereSize = min(w, h) * 0.46
            let sphereRect = CGRect(x: (w - sphereSize) * 0.5, y: h * 0.24, width: sphereSize, height: sphereSize)
            cg.saveGState()
            cg.addEllipse(in: sphereRect)
            cg.clip()
            let skinColors = [
                UIColor(red: 0.97, green: 0.83, blue: 0.72, alpha: 1.0).cgColor,
                UIColor(red: 0.84, green: 0.61, blue: 0.49, alpha: 1.0).cgColor,
                UIColor(red: 0.48, green: 0.30, blue: 0.24, alpha: 1.0).cgColor
            ] as CFArray
            if let skinGrad = CGGradient(colorsSpace: srgbColorSpace, colors: skinColors, locations: [0.0, 0.52, 1.0]) {
                let center = CGPoint(x: sphereRect.midX - sphereSize * 0.16, y: sphereRect.midY - sphereSize * 0.18)
                cg.drawRadialGradient(skinGrad, startCenter: center, startRadius: 1, endCenter: CGPoint(x: sphereRect.midX, y: sphereRect.midY), endRadius: sphereSize * 0.62, options: [.drawsAfterEndLocation])
            }
            cg.restoreGState()

            // 4. Bottom 5-step neutral grey exposure strip (black point -> white point)
            let rampH = h * 0.12
            let rampY = h - rampH
            let steps: [CGFloat] = [0.06, 0.25, 0.50, 0.76, 0.94]
            let stepW = w / CGFloat(steps.count)
            for (idx, lum) in steps.enumerated() {
                cg.setFillColor(UIColor(red: lum, green: lum, blue: lum, alpha: 1.0).cgColor)
                cg.fill(CGRect(x: CGFloat(idx) * stepW, y: rampY, width: stepW + 0.5, height: rampH))
            }
        }

        let ci = CIImage(image: uiImage) ?? CIImage(color: .gray).cropped(to: targetRect)
        cachedSampleCard = ci
        return ci
    }
}
