import Foundation
import Combine
import AVFoundation
import CoreImage
import Photos
import UIKit

@MainActor
final class CameraService: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var availableLenses: [LensOption] = [LensOption(id: "wide", label: "1x", deviceZoomFactor: 1.0)]
    @Published private(set) var currentDisplayZoom: CGFloat = 1.0
    @Published private(set) var isFrontCamera: Bool = false
    @Published var flashMode: AVCaptureDevice.FlashMode = .off
    @Published var timerSeconds: Int = 0
    @Published private(set) var countdownRemaining: Int = 0
    @Published private(set) var exposureBias: Float = 0.0
    @Published private(set) var lastCapturedImage: UIImage?
    @Published private(set) var lastCapturedJPEGData: Data?
    @Published private(set) var lastCapturedAssetID: String?
    @Published private(set) var isCapturing: Bool = false
    @Published private(set) var shutterFlashActive: Bool = false
    @Published var lastErrorMessage: String?

    let renderTarget: MetalCameraRenderTarget
    private let worker: CaptureSessionWorker
    private var countdownTask: Task<Void, Never>?
    private let shutterHaptic = UIImpactFeedbackGenerator(style: .medium)

    init(lutEngine: LUTEngine = .shared) {
        let target = MetalCameraRenderTarget(lutEngine: lutEngine)
        self.renderTarget = target
        self.worker = CaptureSessionWorker(lutEngine: lutEngine, renderTarget: target)
        super.init()

        self.worker.onStateUpdate = { [weak self] lenses, displayZoom in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let lenses {
                    self.availableLenses = lenses
                }
                self.currentDisplayZoom = displayZoom
            }
        }

        self.worker.onError = { [weak self] message in
            Task { @MainActor [weak self] in
                self?.lastErrorMessage = message
            }
        }
    }

    func requestAccessAndStart() {
        renderTarget.setActive(true)
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        authorizationStatus = status

        switch status {
        case .authorized:
            worker.start(preferFront: isFrontCamera)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
                    if granted {
                        self.worker.start(preferFront: self.isFrontCamera)
                    }
                }
            }
        case .denied, .restricted:
            break
        @unknown default:
            break
        }
    }

    func stopSession() {
        countdownTask?.cancel()
        countdownRemaining = 0
        renderTarget.setActive(false)
        worker.stop()
    }

    func toggleCameraPosition() {
        countdownTask?.cancel()
        countdownRemaining = 0
        let targetFront = !isFrontCamera
        isFrontCamera = targetFront
        exposureBias = 0.0
        worker.switchCamera(preferFront: targetFront)
    }

    func selectLens(_ lens: LensOption) {
        worker.selectLens(lens)
    }

    func setPinchZoom(scaleDelta: CGFloat, began: Bool) {
        worker.setPinchZoom(scaleDelta: scaleDelta, began: began)
    }

    func focusAndExpose(devicePoint: CGPoint) {
        exposureBias = 0.0
        worker.focusAndExpose(devicePoint: devicePoint)
    }

    func setExposureBias(_ bias: Float) {
        let clampedUI = min(max(bias, -2.0), 2.0)
        exposureBias = clampedUI
        worker.setExposureBias(clampedUI)
    }

    func updateLiveLUT(cube: LUTCubeData?, intensity: Float) {
        worker.updateLiveLUT(cube: cube, intensity: intensity)
    }

    func deleteLastCapturedPhoto() {
        guard let assetID = lastCapturedAssetID else {
            lastCapturedImage = nil
            lastCapturedJPEGData = nil
            return
        }

        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor [weak self] in
                    self?.lastErrorMessage = "Cần quyền truy cập đầy đủ thư viện Ảnh để xóa ảnh từ trong app."
                }
                return
            }

            let assets = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil)
            guard assets.count > 0 else {
                Task { @MainActor [weak self] in
                    self?.lastCapturedImage = nil
                    self?.lastCapturedJPEGData = nil
                    self?.lastCapturedAssetID = nil
                }
                return
            }

            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assets)
            }, completionHandler: { success, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if success {
                        self.lastCapturedImage = nil
                        self.lastCapturedJPEGData = nil
                        self.lastCapturedAssetID = nil
                    } else if let error {
                        self.lastErrorMessage = "Không thể xóa ảnh: \(error.localizedDescription)"
                    }
                }
            })
        }
    }

    func triggerCapture(
        aspectRatio: CameraAspectRatio,
        holdOrientation: CaptureHoldOrientation,
        saveOriginalCopy: Bool,
        shutterSoundEnabled: Bool,
        hapticsEnabled: Bool = true
    ) {
        guard !isCapturing else { return }

        if countdownRemaining > 0 {
            countdownTask?.cancel()
            countdownRemaining = 0
            return
        }

        if timerSeconds > 0 {
            countdownRemaining = timerSeconds
            countdownTask?.cancel()
            countdownTask = Task { @MainActor [weak self] in
                guard let self else { return }
                while self.countdownRemaining > 0 {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if Task.isCancelled { return }
                    self.countdownRemaining -= 1
                }
                self.performImmediateCapture(
                    aspectRatio: aspectRatio,
                    holdOrientation: holdOrientation,
                    saveOriginalCopy: saveOriginalCopy,
                    shutterSoundEnabled: shutterSoundEnabled,
                    hapticsEnabled: hapticsEnabled
                )
            }
        } else {
            performImmediateCapture(
                aspectRatio: aspectRatio,
                holdOrientation: holdOrientation,
                saveOriginalCopy: saveOriginalCopy,
                shutterSoundEnabled: shutterSoundEnabled,
                hapticsEnabled: hapticsEnabled
            )
        }
    }

    private func performImmediateCapture(
        aspectRatio: CameraAspectRatio,
        holdOrientation: CaptureHoldOrientation,
        saveOriginalCopy: Bool,
        shutterSoundEnabled: Bool,
        hapticsEnabled: Bool
    ) {
        isCapturing = true
        if hapticsEnabled {
            shutterHaptic.prepare()
        }

        worker.capturePhoto(
            flashMode: flashMode,
            isFrontCamera: isFrontCamera,
            aspectRatio: aspectRatio,
            holdOrientation: holdOrientation,
            saveOriginalCopy: saveOriginalCopy,
            shutterSoundEnabled: shutterSoundEnabled,
            onWillCapture: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if hapticsEnabled {
                        self.shutterHaptic.impactOccurred()
                    }
                    self.shutterFlashActive = true
                    try? await Task.sleep(nanoseconds: 110_000_000)
                    self.shutterFlashActive = false
                }
            },
            onFinish: { [weak self] thumbnail, jpegData, assetID, errorMsg in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isCapturing = false
                    if let thumbnail {
                        self.lastCapturedImage = thumbnail
                    }
                    if let jpegData {
                        self.lastCapturedJPEGData = jpegData
                    }
                    if let assetID {
                        self.lastCapturedAssetID = assetID
                    }
                    if let errorMsg {
                        self.lastErrorMessage = errorMsg
                    }
                }
            }
        )
    }
}

private final class CaptureSessionWorker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lutEngine: LUTEngine
    private let renderTarget: MetalCameraRenderTarget
    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "com.personal.camguidelut.session", qos: .userInitiated)
    private let videoOutputQueue = DispatchQueue(label: "com.personal.camguidelut.video", qos: .userInteractive)

    private var activeVideoInput: AVCaptureDeviceInput?
    private var subjectAreaObserver: NSObjectProtocol?
    private var baseWideZoomFactor: CGFloat = 1.0
    private var pinchStartZoomFactor: CGFloat = 1.0
    private var isConfigured = false

    private let lutLock = NSLock()
    private var activeCube: LUTCubeData?
    private var activeIntensity: Float = 0.80

    private let processorLock = NSLock()
    private var inFlightProcessors: [Int64: PhotoCaptureProcessor] = [:]

    var onStateUpdate: (@Sendable ([LensOption]?, CGFloat) -> Void)?
    var onError: (@Sendable (String) -> Void)?

    init(lutEngine: LUTEngine, renderTarget: MetalCameraRenderTarget) {
        self.lutEngine = lutEngine
        self.renderTarget = renderTarget
        super.init()

        self.subjectAreaObserver = NotificationCenter.default.addObserver(
            forName: .AVCaptureDeviceSubjectAreaDidChange,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.restoreContinuousFocusAndExposure()
        }
    }

    deinit {
        if let subjectAreaObserver {
            NotificationCenter.default.removeObserver(subjectAreaObserver)
        }
    }

    func updateLiveLUT(cube: LUTCubeData?, intensity: Float) {
        lutLock.lock()
        activeCube = cube
        activeIntensity = min(max(intensity, 0.0), 1.0)
        lutLock.unlock()
    }

    func start(preferFront: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configureSession(preferFront: preferFront)
            }
            if self.isConfigured && !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    func switchCamera(preferFront: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard let newDevice = Self.discoverDevice(preferFront: preferFront),
                  let newInput = try? AVCaptureDeviceInput(device: newDevice) else {
                self.onError?("Không thể chuyển đổi Camera.")
                return
            }

            let previousInputs = self.session.inputs
            self.session.beginConfiguration()
            for existing in previousInputs {
                self.session.removeInput(existing)
            }

            guard self.session.canAddInput(newInput) else {
                for existing in previousInputs where self.session.canAddInput(existing) {
                    self.session.addInput(existing)
                }
                self.session.commitConfiguration()
                self.onError?("Thiết bị không hỗ trợ cấu hình Camera này.")
                return
            }

            self.session.addInput(newInput)
            self.activeVideoInput = newInput
            Self.configureMaxPhotoDimensions(for: newDevice, photoOutput: self.photoOutput)
            Self.configureVideoConnection(output: self.videoDataOutput, isFront: preferFront)
            let lensSetup = Self.configureInitialZoomAndLenses(for: newDevice, isFront: preferFront)
            self.baseWideZoomFactor = lensSetup.defaultZoom
            self.session.commitConfiguration()

            self.onStateUpdate?(lensSetup.options, 1.0)
        }
    }

    func selectLens(_ lens: LensOption) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeVideoInput?.device else { return }
            do {
                try device.lockForConfiguration()
                let clamped = min(max(lens.deviceZoomFactor, device.minAvailableVideoZoomFactor), min(device.maxAvailableVideoZoomFactor, 15.0))
                device.ramp(toVideoZoomFactor: clamped, withRate: 12.0)
                device.unlockForConfiguration()
                let display = CameraConfiguration.displayZoom(for: clamped, baseWideFactor: self.baseWideZoomFactor)
                self.onStateUpdate?(nil, display)
            } catch {
                self.onError?("Không thể chuyển ống kính: \(error.localizedDescription)")
            }
        }
    }

    func setPinchZoom(scaleDelta: CGFloat, began: Bool) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeVideoInput?.device else { return }
            if began {
                self.pinchStartZoomFactor = device.videoZoomFactor
            }
            let maxZoom = min(device.maxAvailableVideoZoomFactor, 12.0 * self.baseWideZoomFactor)
            let desired = min(max(self.pinchStartZoomFactor * scaleDelta, device.minAvailableVideoZoomFactor), maxZoom)
            do {
                try device.lockForConfiguration()
                device.cancelVideoZoomRamp()
                device.videoZoomFactor = desired
                device.unlockForConfiguration()
                let display = CameraConfiguration.displayZoom(for: desired, baseWideFactor: self.baseWideZoomFactor)
                self.onStateUpdate?(nil, display)
            } catch {}
        }
    }

    func focusAndExpose(devicePoint: CGPoint) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeVideoInput?.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported && device.isExposureModeSupported(.autoExpose) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.setExposureTargetBias(0.0, completionHandler: nil)
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {}
        }
    }

    private func restoreContinuousFocusAndExposure() {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeVideoInput?.device else { return }
            let center = CGPoint(x: 0.5, y: 0.5)
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusPointOfInterest = center
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposurePointOfInterestSupported && device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposurePointOfInterest = center
                    device.exposureMode = .continuousAutoExposure
                }
                device.setExposureTargetBias(0.0, completionHandler: nil)
                device.isSubjectAreaChangeMonitoringEnabled = false
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func setExposureBias(_ bias: Float) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.activeVideoInput?.device else { return }
            let target = min(max(bias, device.minExposureTargetBias), device.maxExposureTargetBias)
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(target, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func capturePhoto(
        flashMode: AVCaptureDevice.FlashMode,
        isFrontCamera: Bool,
        aspectRatio: CameraAspectRatio,
        holdOrientation: CaptureHoldOrientation,
        saveOriginalCopy: Bool,
        shutterSoundEnabled: Bool,
        onWillCapture: @escaping @Sendable () -> Void,
        onFinish: @escaping @Sendable (UIImage?, Data?, String?, String?) -> Void
    ) {
        lutLock.lock()
        let cubeSnapshot = activeCube
        let intensitySnapshot = activeIntensity
        lutLock.unlock()

        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.isConfigured, self.session.isRunning else {
                onFinish(nil, nil, nil, "Camera chưa sẵn sàng để chụp.")
                return
            }

            let settings: AVCapturePhotoSettings
            if self.photoOutput.availablePhotoCodecTypes.contains(.jpeg) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            } else {
                settings = AVCapturePhotoSettings()
            }

            let maxDim = self.photoOutput.maxPhotoDimensions
            if maxDim.width > 0 && maxDim.height > 0 {
                settings.maxPhotoDimensions = maxDim
            }

            settings.photoQualityPrioritization = CameraConfiguration.clampedQualityPrioritization(
                requested: .quality,
                maxSupported: self.photoOutput.maxPhotoQualityPrioritization
            )

            if let device = self.activeVideoInput?.device,
               device.isFlashAvailable,
               self.photoOutput.supportedFlashModes.contains(flashMode) {
                settings.flashMode = flashMode
            }

            #if compiler(>=6.0)
            if #available(iOS 18.0, *) {
                if !shutterSoundEnabled && self.photoOutput.isShutterSoundSuppressionSupported {
                    settings.isShutterSoundSuppressionEnabled = true
                }
            }
            #endif

            if let photoConnection = self.photoOutput.connection(with: .video) {
                let videoOri = CameraConfiguration.videoOrientation(for: holdOrientation)
                if photoConnection.isVideoOrientationSupported {
                    photoConnection.videoOrientation = videoOri
                }
                if photoConnection.isVideoMirroringSupported {
                    photoConnection.automaticallyAdjustsVideoMirroring = false
                    photoConnection.isVideoMirrored = isFrontCamera
                }
            }

            let uid = settings.uniqueID
            let processor = PhotoCaptureProcessor(
                uniqueID: uid,
                lutEngine: self.lutEngine,
                cube: cubeSnapshot,
                intensity: intensitySnapshot,
                aspectRatio: aspectRatio,
                saveOriginalCopy: saveOriginalCopy,
                onWillCapture: onWillCapture,
                onFinish: { [weak self] finishedID, thumbnail, jpegData, assetID, err in
                    self?.processorLock.lock()
                    self?.inFlightProcessors.removeValue(forKey: finishedID)
                    self?.processorLock.unlock()
                    onFinish(thumbnail, jpegData, assetID, err)
                }
            )

            self.processorLock.lock()
            self.inFlightProcessors[uid] = processor
            self.processorLock.unlock()

            self.photoOutput.capturePhoto(with: settings, delegate: processor)
        }
    }

    private func configureSession(preferFront: Bool) {
        session.beginConfiguration()
        session.sessionPreset = .photo

        guard let device = Self.discoverDevice(preferFront: preferFront),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            onError?("Không tìm thấy phần cứng Camera trên thiết bị.")
            return
        }

        session.addInput(input)
        activeVideoInput = input

        videoDataOutput.alwaysDiscardsLateVideoFrames = true
        videoDataOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        videoDataOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)
        if session.canAddOutput(videoDataOutput) {
            session.addOutput(videoDataOutput)
        }

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality
            Self.configureMaxPhotoDimensions(for: device, photoOutput: photoOutput)
        }

        Self.configureVideoConnection(output: videoDataOutput, isFront: preferFront)
        let lensSetup = Self.configureInitialZoomAndLenses(for: device, isFront: preferFront)
        baseWideZoomFactor = lensSetup.defaultZoom
        isConfigured = session.outputs.contains(photoOutput)

        session.commitConfiguration()
        if isConfigured {
            onStateUpdate?(lensSetup.options, 1.0)
        } else {
            onError?("Không thể khởi tạo đầu ra chụp ảnh trên thiết bị.")
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let baseImage = CIImage(cvPixelBuffer: pixelBuffer)

        lutLock.lock()
        let cube = activeCube
        let intensity = activeIntensity
        lutLock.unlock()

        let graded = lutEngine.apply(to: baseImage, cube: cube, intensity: intensity)
        renderTarget.pushFrame(graded)
    }

    private static func discoverDevice(preferFront: Bool) -> AVCaptureDevice? {
        if preferFront {
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }
        let preferredTypes: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera,
            .builtInDualWideCamera,
            .builtInDualCamera,
            .builtInWideAngleCamera
        ]
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: preferredTypes,
            mediaType: .video,
            position: .back
        )
        for type in preferredTypes {
            if let match = discovery.devices.first(where: { $0.deviceType == type }) {
                return match
            }
        }
        return discovery.devices.first
    }

    private static func configureMaxPhotoDimensions(
        for device: AVCaptureDevice,
        photoOutput: AVCapturePhotoOutput
    ) {
        let supported = device.activeFormat.supportedMaxPhotoDimensions
        if let largest = supported.max(by: { Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height) }),
           largest.width > 0,
           largest.height > 0 {
            photoOutput.maxPhotoDimensions = largest
        }
    }

    private static func configureVideoConnection(
        output: AVCaptureVideoDataOutput,
        isFront: Bool
    ) {
        guard let conn = output.connection(with: .video) else { return }
        if conn.isVideoOrientationSupported {
            conn.videoOrientation = .portrait
        }
        if conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = isFront
        }
    }

    private static func configureInitialZoomAndLenses(
        for device: AVCaptureDevice,
        isFront: Bool
    ) -> (options: [LensOption], defaultZoom: CGFloat) {
        if isFront {
            return ([LensOption(id: "front1x", label: "1x", deviceZoomFactor: 1.0)], 1.0)
        }

        let constituentCount = max(1, device.constituentDevices.count)
        let hasUltraWide = device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera
        let result = CameraConfiguration.lensOptions(
            constituentCount: constituentCount,
            switchOverFactors: device.virtualDeviceSwitchOverVideoZoomFactors,
            maxZoomFactor: device.maxAvailableVideoZoomFactor,
            hasUltraWide: hasUltraWide
        )

        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = min(max(result.defaultZoomFactor, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
        } catch {}

        return (result.options, result.defaultZoomFactor)
    }
}
