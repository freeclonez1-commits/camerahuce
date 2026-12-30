import SwiftUI
import MetalKit
import CoreImage
import UIKit

final class MetalCameraRenderTarget: NSObject, MTKViewDelegate {
    let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private let ciContext: CIContext
    private let srgbColorSpace: CGColorSpace
    private let frameLock = NSLock()
    private var latestFrame: CIImage?
    private var isActive: Bool = true
    weak var mtkView: MTKView?

    init(lutEngine: LUTEngine = .shared) {
        self.device = lutEngine.metalDevice ?? MTLCreateSystemDefaultDevice()
        self.commandQueue = self.device?.makeCommandQueue()
        self.ciContext = lutEngine.ciContext
        self.srgbColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        super.init()
    }

    func setActive(_ active: Bool) {
        frameLock.lock()
        isActive = active
        if !active {
            latestFrame = nil
        }
        frameLock.unlock()
    }

    func pushFrame(_ image: CIImage) {
        frameLock.lock()
        let currentlyActive = isActive
        if currentlyActive {
            latestFrame = image
        }
        frameLock.unlock()

        guard currentlyActive else { return }
        DispatchQueue.main.async { [weak self] in
            self?.mtkView?.setNeedsDisplay()
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        frameLock.lock()
        let currentlyActive = isActive
        let frame = latestFrame
        frameLock.unlock()

        guard currentlyActive,
              let frame,
              let commandQueue,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        let drawableSize = view.drawableSize
        guard drawableSize.width > 1,
              drawableSize.height > 1,
              frame.extent.width > 1,
              frame.extent.height > 1 else {
            return
        }

        let scaleX = drawableSize.width / frame.extent.width
        let scaleY = drawableSize.height / frame.extent.height
        let scale = max(scaleX, scaleY)

        let scaledWidth = frame.extent.width * scale
        let scaledHeight = frame.extent.height * scale
        let offsetX = (drawableSize.width - scaledWidth) * 0.5 - frame.extent.origin.x * scale
        let offsetY = (drawableSize.height - scaledHeight) * 0.5 - frame.extent.origin.y * scale

        let transformed = frame
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))

        let targetBounds = CGRect(origin: .zero, size: drawableSize)
        ciContext.render(
            transformed,
            to: drawable.texture,
            commandBuffer: commandBuffer,
            bounds: targetBounds,
            colorSpace: srgbColorSpace
        )

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}

struct MetalCameraPreviewView: UIViewRepresentable {
    let renderTarget: MetalCameraRenderTarget
    let aspectRatio: CameraAspectRatio
    let onTapFocus: (_ viewLocation: CGPoint, _ normalizedPoint: CGPoint) -> Void
    let onPinchZoom: (_ scale: CGFloat, _ isBegan: Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTapFocus: onTapFocus, onPinchZoom: onPinchZoom)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderTarget.device)
        view.framebufferOnly = false
        view.colorPixelFormat = .bgra8Unorm
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.backgroundColor = .black
        view.clearColor = MTLClearColorMake(0, 0, 0, 1)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.delegate = renderTarget
        renderTarget.mtkView = view

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        view.addGestureRecognizer(pinch)

        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.onTapFocus = onTapFocus
        context.coordinator.onPinchZoom = onPinchZoom
        if renderTarget.mtkView !== uiView {
            renderTarget.mtkView = uiView
        }
    }

    final class Coordinator: NSObject {
        var onTapFocus: (CGPoint, CGPoint) -> Void
        var onPinchZoom: (CGFloat, Bool) -> Void

        init(
            onTapFocus: @escaping (CGPoint, CGPoint) -> Void,
            onPinchZoom: @escaping (CGFloat, Bool) -> Void
        ) {
            self.onTapFocus = onTapFocus
            self.onPinchZoom = onPinchZoom
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view, view.bounds.width > 0, view.bounds.height > 0 else { return }
            let loc = recognizer.location(in: view)
            let norm = CGPoint(x: loc.x / view.bounds.width, y: loc.y / view.bounds.height)
            onTapFocus(loc, norm)
        }

        @objc func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
            switch recognizer.state {
            case .began:
                onPinchZoom(recognizer.scale, true)
            case .changed:
                onPinchZoom(recognizer.scale, false)
            default:
                break
            }
        }
    }
}
