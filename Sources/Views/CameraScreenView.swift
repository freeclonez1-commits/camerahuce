import SwiftUI
import AVFoundation
import UIKit

private enum ActiveBottomDrawer: Equatable {
    case none
    case templates
    case luts
}

struct CameraScreenView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var cameraService = CameraService()
    @StateObject private var motionService = MotionService()
    @StateObject private var lutStore = CustomLUTStore()

    @State private var activeDrawer: ActiveBottomDrawer = .none
    @State private var selectedCategory: TemplateCategory = .portrait
    @State private var selectedTemplate: CompositionTemplate? = TemplateCatalog.templates(in: .portrait).first
    @State private var ghostImage: UIImage?
    @State private var templateOpacity: Double = 0.58
    @State private var isTemplateMirrored: Bool = false
    @State private var spiralQuarterTurns: Int = 0

    @State private var selectedLUTID: String = "kodak_gold"
    @State private var activeTipText: String?
    @State private var tipDismissTask: Task<Void, Never>?

    @State private var focusReticlePoint: CGPoint?
    @State private var focusDismissTask: Task<Void, Never>?
    @State private var isAdjustingEV: Bool = false

    @State private var showQuickSettings = false
    @State private var showRecentPhotoSheet = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 8)

                Spacer(minLength: 0)

                centerViewport

                Spacer(minLength: 0)

                bottomControls
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }
        }
        .onAppear {
            syncMotionAndLUTState()
            cameraService.requestAccessAndStart()
            motionService.start()
            if let initialTip = selectedTemplate?.tip {
                presentTransientTip(initialTip)
            }
        }
        .onDisappear {
            motionService.stop()
            cameraService.stopSession()
        }
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                cameraService.requestAccessAndStart()
                motionService.start()
            case .inactive, .background:
                motionService.stop()
                cameraService.stopSession()
            @unknown default:
                break
            }
        }
        .onChange(of: cameraService.isFrontCamera) { isFront in
            motionService.isFrontCamera = isFront
        }
        .onChange(of: settings.hapticsEnabled) { enabled in
            motionService.hapticsEnabled = enabled
        }
        .sheet(isPresented: $showQuickSettings) {
            quickSettingsSheet
                .presentationDetents([.height(270)])
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showRecentPhotoSheet) {
            recentPhotoSheet
                .preferredColorScheme(.dark)
        }
        .alert("Thông báo", isPresented: Binding(
            get: { cameraService.lastErrorMessage != nil },
            set: { if !$0 { cameraService.lastErrorMessage = nil } }
        )) {
            Button("Đóng", role: .cancel) {
                cameraService.lastErrorMessage = nil
            }
        } message: {
            Text(cameraService.lastErrorMessage ?? "")
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Button(action: cycleFlashMode) {
                Image(systemName: flashIconName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(cameraService.flashMode == .off ? .white : CameraTheme.gold)
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.11))
                    .clipShape(Circle())
            }

            Button(action: cycleAspectRatio) {
                Text(settings.selectedAspectRatio.rawValue)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 9)
                    .frame(height: 32)
                    .background(Color.white.opacity(0.11))
                    .clipShape(Capsule())
            }

            Spacer(minLength: 2)

            LiveAnglePillView(
                reading: motionService.reading,
                hasTemplateTargetPitch: selectedTemplate?.targetPitch != nil,
                isPitchLockEnabled: motionService.isPitchLockEnabled,
                onTogglePitchLock: {
                    if selectedTemplate?.targetPitch != nil {
                        motionService.isPitchLockEnabled.toggle()
                    }
                }
            )

            Spacer(minLength: 2)

            Button(action: cycleTimer) {
                HStack(spacing: 2) {
                    Image(systemName: "timer")
                        .font(.system(size: 14, weight: .semibold))
                    if cameraService.timerSeconds > 0 {
                        Text("\(cameraService.timerSeconds)s")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                }
                .foregroundColor(cameraService.timerSeconds > 0 ? CameraTheme.gold : .white)
                .padding(.horizontal, cameraService.timerSeconds > 0 ? 7 : 0)
                .frame(minWidth: 34, minHeight: 34)
                .background(Color.white.opacity(0.11))
                .clipShape(Capsule())
            }

            Button {
                showQuickSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.11))
                    .clipShape(Circle())
            }
        }
    }

    // MARK: - Center Viewport

    private var centerViewport: some View {
        GeometryReader { geo in
            let viewportSize = computeViewportSize(in: geo.size, ratio: settings.selectedAspectRatio)

            ZStack {
                if cameraService.authorizationStatus == .denied || cameraService.authorizationStatus == .restricted {
                    permissionDeniedCard
                } else {
                    ZStack {
                        MetalCameraPreviewView(
                            renderTarget: cameraService.renderTarget,
                            aspectRatio: settings.selectedAspectRatio,
                            onTapFocus: { viewPt, normPt in
                                handleTapToFocus(viewLocation: viewPt, normalizedPoint: normPt)
                            },
                            onPinchZoom: { scale, isBegan in
                                cameraService.setPinchZoom(scaleDelta: scale, began: isBegan)
                            }
                        )

                        TemplateOverlayView(
                            template: selectedTemplate,
                            ghostImage: ghostImage,
                            opacity: templateOpacity,
                            isMirrored: isTemplateMirrored,
                            spiralQuarterTurns: spiralQuarterTurns
                        )

                        if motionService.reading.isFlatlayMode {
                            FlatlayCrosshairView(reading: motionService.reading)
                        } else {
                            HorizonLevelOverlayView(
                                reading: motionService.reading,
                                targetPitch: selectedTemplate?.targetPitch,
                                isPitchLockEnabled: motionService.isPitchLockEnabled
                            )
                        }

                        if let focusPt = focusReticlePoint {
                            focusAndEVOverlay(at: focusPt, viewportSize: viewportSize)
                        }

                        if let selectedTemplate,
                           (selectedTemplate.kind != .ghostImage || ghostImage != nil) {
                            HStack {
                                Spacer()
                                FloatingTemplateControlsView(
                                    opacity: $templateOpacity,
                                    isMirrored: $isTemplateMirrored,
                                    spiralQuarterTurns: $spiralQuarterTurns,
                                    supportsCornerRotation: selectedTemplate.supportsCornerRotation
                                )
                                .padding(.trailing, 10)
                            }
                        }

                        VStack {
                            if let tip = activeTipText {
                                Text(tip)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.68))
                                    .clipShape(Capsule())
                                    .padding(.top, 12)
                                    .padding(.horizontal, 20)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }

                            Spacer()

                            if !cameraService.isFrontCamera && cameraService.availableLenses.count > 1 {
                                lensSelectorRow
                                    .padding(.bottom, 10)
                            }
                        }

                        if cameraService.countdownRemaining > 0 {
                            Text("\(cameraService.countdownRemaining)")
                                .font(.system(size: 76, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.6), radius: 8)
                        }

                        if cameraService.shutterFlashActive {
                            Color.white.opacity(0.75)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(width: viewportSize.width, height: viewportSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                motionService.reading.isFullyAligned
                                    ? CameraTheme.emerald.opacity(0.65)
                                    : Color.white.opacity(0.12),
                                lineWidth: motionService.reading.isFullyAligned ? 1.8 : 0.8
                            )
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var lensSelectorRow: some View {
        HStack(spacing: 8) {
            ForEach(cameraService.availableLenses) { lens in
                let isCurrent = isLensActive(lens)
                Button {
                    cameraService.selectLens(lens)
                } label: {
                    Text(isCurrent ? String(format: "%.1fx", cameraService.currentDisplayZoom).replacingOccurrences(of: ".0x", with: "x") : lens.label)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(isCurrent ? CameraTheme.gold : .white)
                        .frame(width: 36, height: 36)
                        .background(Color.black.opacity(isCurrent ? 0.72 : 0.45))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(isCurrent ? CameraTheme.gold : Color.white.opacity(0.2), lineWidth: 1.0)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color.black.opacity(0.35))
        .clipShape(Capsule())
    }

    private func focusAndEVOverlay(at point: CGPoint, viewportSize: CGSize) -> some View {
        let halfOverlayW: CGFloat = 52
        let halfOverlayH: CGFloat = 50
        let centerX = min(max(point.x + 16, halfOverlayW), max(halfOverlayW, viewportSize.width - halfOverlayW))
        let centerY = min(max(point.y, halfOverlayH), max(halfOverlayH, viewportSize.height - halfOverlayH))

        return HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(CameraTheme.gold, lineWidth: 1.6)
                .frame(width: 62, height: 62)

            VStack(spacing: 4) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 11))
                    .foregroundColor(CameraTheme.gold)

                Slider(
                    value: Binding(
                        get: { Double(cameraService.exposureBias) },
                        set: { cameraService.setExposureBias(Float($0)) }
                    ),
                    in: -2.0...2.0,
                    onEditingChanged: { editing in
                        isAdjustingEV = editing
                        if editing {
                            focusDismissTask?.cancel()
                        } else {
                            scheduleFocusDismiss()
                        }
                    }
                )
                .tint(CameraTheme.gold)
                .frame(width: 74)
                .rotationEffect(.degrees(-90))
                .frame(width: 24, height: 78)
            }
        }
        .position(x: centerX, y: centerY)
    }

    private var permissionDeniedCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill")
                .font(.system(size: 38))
                .foregroundColor(CameraTheme.gold)

            Text("Chưa cấp quyền Camera")
                .font(.headline)
                .foregroundColor(.white)

            Text("Anh vui lòng mở Cài đặt của iPhone và cho phép CamGuide LUT truy cập Camera để ngắm bố cục & màu LUT.")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("Mở Cài đặt iPhone")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(CameraTheme.gold))
            }
        }
        .padding(24)
    }

    // MARK: - Bottom Controls

    private var bottomControls: some View {
        VStack(spacing: 10) {
            if activeDrawer == .templates {
                TemplateDrawerView(
                    selectedCategory: $selectedCategory,
                    selectedTemplate: $selectedTemplate,
                    ghostImage: $ghostImage,
                    onSelectTemplate: { tpl in
                        selectTemplate(tpl)
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if activeDrawer == .luts {
                LUTDrawerView(
                    lutStore: lutStore,
                    selectedLUTID: $selectedLUTID,
                    intensity: $settings.lutIntensity,
                    lutEngine: .shared,
                    onLUTChanged: {
                        pushActiveLUTToCamera()
                    },
                    onError: { msg in
                        cameraService.lastErrorMessage = msg
                    }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            HStack(spacing: 12) {
                drawerToggleButton(
                    title: selectedTemplate?.title ?? "Bố cục",
                    icon: "viewfinder",
                    target: .templates,
                    isHighlighted: selectedTemplate != nil
                )

                drawerToggleButton(
                    title: activeLUTName,
                    icon: "camera.filters",
                    target: .luts,
                    isHighlighted: selectedLUTID != "original"
                )
            }

            HStack {
                Button {
                    if cameraService.lastCapturedImage != nil {
                        showRecentPhotoSheet = true
                    }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 50, height: 50)

                        if let thumb = cameraService.lastCapturedImage {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 50, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        } else {
                            Image(systemName: "photo")
                                .font(.system(size: 18))
                                .foregroundColor(.white.opacity(0.55))
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    cameraService.triggerCapture(
                        aspectRatio: settings.selectedAspectRatio,
                        holdOrientation: motionService.reading.holdOrientation,
                        saveOriginalCopy: settings.saveOriginalCopy,
                        shutterSoundEnabled: settings.shutterSoundEnabled,
                        hapticsEnabled: settings.hapticsEnabled
                    )
                } label: {
                    ZStack {
                        Circle()
                            .strokeBorder(
                                motionService.reading.isFullyAligned ? CameraTheme.emerald : .white,
                                lineWidth: 4
                            )
                            .frame(width: 74, height: 74)
                            .shadow(
                                color: motionService.reading.isFullyAligned ? CameraTheme.emerald.opacity(0.55) : .clear,
                                radius: 8
                            )

                        Circle()
                            .fill(Color.white)
                            .frame(width: 60, height: 60)
                            .scaleEffect(cameraService.isCapturing ? 0.88 : 1.0)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    cameraService.toggleCameraPosition()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 50, height: 50)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
        }
    }

    private func drawerToggleButton(
        title: String,
        icon: String,
        target: ActiveBottomDrawer,
        isHighlighted: Bool
    ) -> some View {
        let isOpen = (activeDrawer == target)
        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                activeDrawer = isOpen ? .none : target
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: isOpen ? "chevron.down" : "chevron.up")
                    .font(.system(size: 10, weight: .bold))
            }
            .foregroundColor(isOpen ? .black : (isHighlighted ? CameraTheme.gold : .white))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(isOpen ? CameraTheme.gold : Color.white.opacity(0.12))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sheets

    private var quickSettingsSheet: some View {
        NavigationStack {
            List {
                Toggle("Lưu kèm 1 bản ảnh gốc (chưa áp LUT)", isOn: $settings.saveOriginalCopy)
                Toggle("Rung nhẹ khi máy vào chuẩn góc", isOn: $settings.hapticsEnabled)
                Toggle("Âm chụp", isOn: $settings.shutterSoundEnabled)
            }
            .navigationTitle("Cài đặt nhanh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { showQuickSettings = false }
                }
            }
        }
    }

    private var recentPhotoSheet: some View {
        let shareUIImage: UIImage? = {
            if let fullData = cameraService.lastCapturedJPEGData,
               let decoded = UIImage(data: fullData) {
                return decoded
            }
            return cameraService.lastCapturedImage
        }()

        return NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let img = shareUIImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .padding()
                }
            }
            .navigationTitle("Ảnh vừa chụp")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { showRecentPhotoSheet = false }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    if let img = shareUIImage {
                        ShareLink(
                            item: Image(uiImage: img),
                            preview: SharePreview("CamGuide LUT", image: Image(uiImage: img))
                        ) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }

                    Button(role: .destructive) {
                        cameraService.deleteLastCapturedPhoto()
                        showRecentPhotoSheet = false
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(.red)
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private var activeLUTName: String {
        lutStore.allPresets.first(where: { $0.id == selectedLUTID })?.name ?? "Màu LUT"
    }

    private var flashIconName: String {
        switch cameraService.flashMode {
        case .off:
            return "bolt.slash.fill"
        case .auto:
            return "bolt.badge.a.fill"
        case .on:
            return "bolt.fill"
        @unknown default:
            return "bolt.slash.fill"
        }
    }

    private func cycleFlashMode() {
        switch cameraService.flashMode {
        case .off:
            cameraService.flashMode = .auto
        case .auto:
            cameraService.flashMode = .on
        case .on:
            cameraService.flashMode = .off
        @unknown default:
            cameraService.flashMode = .off
        }
    }

    private func cycleAspectRatio() {
        let all = CameraAspectRatio.allCases
        if let idx = all.firstIndex(of: settings.selectedAspectRatio) {
            settings.selectedAspectRatio = all[(idx + 1) % all.count]
        }
    }

    private func cycleTimer() {
        switch cameraService.timerSeconds {
        case 0:
            cameraService.timerSeconds = 3
        case 3:
            cameraService.timerSeconds = 10
        default:
            cameraService.timerSeconds = 0
        }
    }

    private func computeViewportSize(in container: CGSize, ratio: CameraAspectRatio) -> CGSize {
        guard container.width > 0, container.height > 0 else { return container }
        let targetWH = ratio.portraitWidthToHeight
        let containerWH = container.width / container.height
        if containerWH > targetWH {
            let h = container.height
            return CGSize(width: h * targetWH, height: h)
        } else {
            let w = container.width
            return CGSize(width: w, height: w / targetWH)
        }
    }

    private func isLensActive(_ lens: LensOption) -> Bool {
        let lensRatio: CGFloat
        if lens.label == "0.5x" {
            lensRatio = 0.5
        } else if lens.label.hasSuffix("x"), let val = Double(lens.label.dropLast()) {
            lensRatio = CGFloat(val)
        } else {
            lensRatio = 1.0
        }
        return abs(cameraService.currentDisplayZoom - lensRatio) < 0.22
    }

    private func selectTemplate(_ tpl: CompositionTemplate?) {
        selectedTemplate = tpl
        motionService.targetPitch = tpl?.targetPitch
        motionService.isPitchLockEnabled = (tpl?.targetPitch != nil)
        if let tip = tpl?.tip {
            presentTransientTip(tip)
        } else {
            activeTipText = nil
        }
    }

    private func presentTransientTip(_ tip: String) {
        tipDismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) {
            activeTipText = tip
        }
        tipDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if !Task.isCancelled {
                withAnimation(.easeIn(duration: 0.25)) {
                    activeTipText = nil
                }
            }
        }
    }

    private func handleTapToFocus(viewLocation: CGPoint, normalizedPoint: CGPoint) {
        let sensorPt = CameraConfiguration.captureDevicePoint(
            fromNormalizedPortraitPoint: normalizedPoint,
            isFrontCamera: cameraService.isFrontCamera
        )
        cameraService.focusAndExpose(devicePoint: sensorPt)
        focusReticlePoint = viewLocation
        scheduleFocusDismiss()
    }

    private func scheduleFocusDismiss() {
        focusDismissTask?.cancel()
        focusDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled && !isAdjustingEV {
                withAnimation(.easeOut(duration: 0.2)) {
                    focusReticlePoint = nil
                }
            }
        }
    }

    private func syncMotionAndLUTState() {
        motionService.hapticsEnabled = settings.hapticsEnabled
        motionService.isFrontCamera = cameraService.isFrontCamera
        motionService.targetPitch = selectedTemplate?.targetPitch
        pushActiveLUTToCamera()
    }

    private func pushActiveLUTToCamera() {
        let cube = lutStore.cubeData(for: selectedLUTID)
        cameraService.updateLiveLUT(cube: cube, intensity: Float(settings.lutIntensity))
    }
}
