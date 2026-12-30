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
    @State private var templateOpacity: Double = 0.56
    @State private var isTemplateMirrored: Bool = false
    @State private var spiralQuarterTurns: Int = 0
    @State private var isOverlayTemporarilyHidden: Bool = false
    @State private var isComparingOriginalLUT: Bool = false

    @State private var selectedLUTID: String = "kodak_gold"
    @State private var activeTipText: String?
    @State private var tipDismissTask: Task<Void, Never>?

    @State private var focusReticlePoint: CGPoint?
    @State private var focusDismissTask: Task<Void, Never>?
    @State private var isAdjustingEV: Bool = false
    @State private var evDragStartBias: Float = 0.0

    @State private var flipButtonRotation: Double = 0
    @State private var showQuickSettings = false
    @State private var showRecentPhotoSheet = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                    .padding(.bottom, 8)

                Spacer(minLength: 0)

                centerViewport

                Spacer(minLength: 0)

                bottomControls
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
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
        .onChange(of: isComparingOriginalLUT) { comparing in
            if comparing {
                cameraService.updateLiveLUT(cube: nil, intensity: 0.0)
            } else {
                pushActiveLUTToCamera()
            }
        }
        .sheet(isPresented: $showQuickSettings) {
            quickSettingsSheet
                .presentationDetents([.height(260)])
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

    // MARK: - Top Control Strip (Apple iOS Camera HIG)

    private var topBar: some View {
        HStack(spacing: 8) {
            // Flash (turns solid #FFD60A with black icon when active)
            Button(action: cycleFlashMode) {
                Image(systemName: flashIconName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(cameraService.flashMode == .off ? .white : .black)
                    .frame(width: 34, height: 34)
                    .background(cameraService.flashMode == .off ? CameraTheme.controlFill : CameraTheme.accent)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(cameraService.flashMode == .off ? CameraTheme.hairlineBorder : CameraTheme.accent, lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)

            // Timer
            Button(action: cycleTimer) {
                HStack(spacing: 3) {
                    Image(systemName: "timer")
                        .font(.system(size: 13.5, weight: .semibold))
                    if cameraService.timerSeconds > 0 {
                        Text("\(cameraService.timerSeconds)s")
                            .font(.system(size: 11, weight: .bold))
                            .monospacedDigit()
                    }
                }
                .foregroundColor(cameraService.timerSeconds > 0 ? .black : .white)
                .padding(.horizontal, cameraService.timerSeconds > 0 ? 8 : 0)
                .frame(minWidth: 34, minHeight: 34)
                .background(cameraService.timerSeconds > 0 ? CameraTheme.accent : CameraTheme.controlFill)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(cameraService.timerSeconds > 0 ? CameraTheme.accent : CameraTheme.hairlineBorder, lineWidth: 0.5)
                )
            }
            .buttonStyle(.plain)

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

            // Aspect Ratio Badge
            Button(action: cycleAspectRatio) {
                Text(settings.selectedAspectRatio.rawValue)
                    .font(.system(size: 11, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(settings.selectedAspectRatio == .fourThree ? .white : CameraTheme.accent)
                    .padding(.horizontal, 9)
                    .frame(height: 30)
                    .background(CameraTheme.controlFill)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                settings.selectedAspectRatio == .fourThree ? CameraTheme.hairlineBorder : CameraTheme.accent.opacity(0.75),
                                lineWidth: settings.selectedAspectRatio == .fourThree ? 0.5 : 0.9
                            )
                    )
            }
            .buttonStyle(.plain)

            // Quick Pro Settings
            Button {
                showQuickSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(CameraTheme.controlFill)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(CameraTheme.hairlineBorder, lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)
        }
        .frame(height: 40)
    }

    // MARK: - Center Optical Viewfinder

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

                        if !isOverlayTemporarilyHidden {
                            TemplateOverlayView(
                                template: selectedTemplate,
                                ghostImage: ghostImage,
                                opacity: templateOpacity,
                                isMirrored: isTemplateMirrored,
                                spiralQuarterTurns: spiralQuarterTurns
                            )
                        }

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

                        // Subtle optical corner L-brackets (replaces neon green border)
                        ViewfinderCornerBracketsView(isAligned: motionService.reading.isFullyAligned)

                        // Right-edge frosted tool rail
                        HStack {
                            Spacer()
                            FloatingTemplateControlsView(
                                opacity: $templateOpacity,
                                isMirrored: $isTemplateMirrored,
                                spiralQuarterTurns: $spiralQuarterTurns,
                                supportsCornerRotation: selectedTemplate?.supportsCornerRotation ?? false,
                                isOverlayHidden: $isOverlayTemporarilyHidden,
                                isComparingOriginal: $isComparingOriginalLUT
                            )
                            .padding(.trailing, 10)
                        }

                        VStack {
                            HStack {
                                if isComparingOriginalLUT {
                                    Text("GỐC · BEFORE")
                                        .font(.system(size: 10, weight: .bold))
                                        .tracking(0.8)
                                        .foregroundColor(.black)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(CameraTheme.accent))
                                        .padding(.leading, 12)
                                        .padding(.top, 10)
                                }
                                Spacer()
                            }

                            if let tip = activeTipText {
                                Text(tip)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.95))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 7)
                                    .background(Color.black.opacity(0.58))
                                    .clipShape(Capsule())
                                    .overlay(
                                        Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                                    )
                                    .padding(.top, isComparingOriginalLUT ? 4 : 10)
                                    .padding(.horizontal, 24)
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
                                .font(.system(size: 74, weight: .light))
                                .monospacedDigit()
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.6), radius: 8)
                        }

                        if cameraService.shutterFlashActive {
                            Color.white.opacity(0.72)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(width: viewportSize.width, height: viewportSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // Authentic Apple Camera Optical Lens Selector
    private var lensSelectorRow: some View {
        HStack(spacing: 4) {
            ForEach(cameraService.availableLenses) { lens in
                let isCurrent = isLensActive(lens)
                let inactiveLabel = lens.label.replacingOccurrences(of: "x", with: "")
                let activeLabel = String(format: "%.1f×", cameraService.currentDisplayZoom).replacingOccurrences(of: ".0×", with: "×")

                Button {
                    cameraService.selectLens(lens)
                } label: {
                    Text(isCurrent ? activeLabel : inactiveLabel)
                        .font(.system(size: isCurrent ? 11.5 : 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundColor(isCurrent ? CameraTheme.accent : .white)
                        .frame(width: isCurrent ? 34 : 28, height: isCurrent ? 34 : 28)
                        .background(Color.black.opacity(isCurrent ? 0.72 : 0.0))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.45))
        .clipShape(Capsule())
        .overlay(
            Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
        )
    }

    // Authentic Apple Camera 68x68 Focus Square + Custom Vertical EV Hairline Scrubber
    private func focusAndEVOverlay(at point: CGPoint, viewportSize: CGSize) -> some View {
        let halfOverlayW: CGFloat = 54
        let halfOverlayH: CGFloat = 46
        let centerX = min(max(point.x + 14, halfOverlayW), max(halfOverlayW, viewportSize.width - halfOverlayW))
        let centerY = min(max(point.y, halfOverlayH), max(halfOverlayH, viewportSize.height - halfOverlayH))

        let trackH: CGFloat = 78
        let normalizedEV = CGFloat((cameraService.exposureBias + 2.0) / 4.0) // 0 bottom (-2), 1 top (+2)
        let sunY = (0.5 - normalizedEV) * trackH

        return HStack(spacing: 10) {
            // Sharp AF reticle with 4 inner midpoint ticks
            ZStack {
                Rectangle()
                    .strokeBorder(CameraTheme.accent, lineWidth: 1.2)
                    .frame(width: 68, height: 68)

                Rectangle().fill(CameraTheme.accent).frame(width: 1.0, height: 5).offset(y: -31)
                Rectangle().fill(CameraTheme.accent).frame(width: 1.0, height: 5).offset(y: 31)
                Rectangle().fill(CameraTheme.accent).frame(width: 5, height: 1.0).offset(x: -31)
                Rectangle().fill(CameraTheme.accent).frame(width: 5, height: 1.0).offset(x: 31)
            }
            .allowsHitTesting(false)

            // Custom vertical EV exposure hairline + draggable sun icon
            ZStack {
                Rectangle()
                    .fill(CameraTheme.accent.opacity(isAdjustingEV ? 0.85 : 0.45))
                    .frame(width: 1.0, height: trackH)

                Image(systemName: "sun.max.fill")
                    .font(.system(size: 13))
                    .foregroundColor(CameraTheme.accent)
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .background(Color.black.opacity(0.15).clipShape(Circle()))
                    .offset(y: sunY)
            }
            .frame(width: 28, height: trackH + 18)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isAdjustingEV {
                            isAdjustingEV = true
                            evDragStartBias = cameraService.exposureBias
                            focusDismissTask?.cancel()
                        }
                        let deltaEV = Float(-gesture.translation.height / trackH) * 4.0
                        cameraService.setExposureBias(evDragStartBias + deltaEV)
                    }
                    .onEnded { _ in
                        isAdjustingEV = false
                        scheduleFocusDismiss()
                    }
            )
        }
        .position(x: centerX, y: centerY)
    }

    private var permissionDeniedCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill")
                .font(.system(size: 36, weight: .light))
                .foregroundColor(CameraTheme.accent)

            Text("Chưa cấp quyền Camera")
                .font(.headline)
                .foregroundColor(.white)

            Text("Vui lòng mở Cài đặt iPhone và cho phép CamGuide LUT truy cập Camera để ngắm bố cục và xem màu film trực tiếp.")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.72))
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
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(CameraTheme.accent))
            }
        }
        .padding(24)
    }

    // MARK: - Bottom Camera Deck (Apple Camera Mode Strip + Dual-Ring Shutter)

    private var bottomControls: some View {
        VStack(spacing: 10) {
            if activeDrawer == .templates {
                TemplateDrawerView(
                    selectedCategory: $selectedCategory,
                    selectedTemplate: $selectedTemplate,
                    ghostImage: $ghostImage,
                    templateOpacity: $templateOpacity,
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
            } else {
                // Ultra-minimal active summary line when trays are collapsed
                HStack(spacing: 14) {
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            activeDrawer = .templates
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 10.5))
                            Text(selectedTemplate?.title ?? "Không khung")
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundColor(.white.opacity(0.68))
                    }
                    .buttonStyle(.plain)

                    Circle()
                        .fill(Color.white.opacity(0.25))
                        .frame(width: 3, height: 3)

                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            activeDrawer = .luts
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "camera.filters")
                                .font(.system(size: 10.5))
                            Text(activeLUTSummaryText)
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                        .foregroundColor(.white.opacity(0.68))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 2)
            }

            // Authentic Apple Camera Mode Strip
            HStack(spacing: 28) {
                modeBarItem(title: "CHỤP", isActive: activeDrawer == .none) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        activeDrawer = .none
                    }
                }

                modeBarItem(title: "BỐ CỤC", isActive: activeDrawer == .templates) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        activeDrawer = (activeDrawer == .templates) ? .none : .templates
                    }
                }

                modeBarItem(title: "MÀU FILM", isActive: activeDrawer == .luts) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        activeDrawer = (activeDrawer == .luts) ? .none : .luts
                    }
                }
            }
            .padding(.top, 2)

            // Shutter Row
            HStack {
                // Gallery Squircle Thumbnail
                Button {
                    if cameraService.lastCapturedImage != nil {
                        showRecentPhotoSheet = true
                    }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 48, height: 48)

                        if let thumb = cameraService.lastCapturedImage {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        } else {
                            Image(systemName: "photo")
                                .font(.system(size: 17, weight: .light))
                                .foregroundColor(.white.opacity(0.5))
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)

                Spacer()

                // Authentic Apple Dual-Ring Shutter Button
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
                                motionService.reading.isFullyAligned ? CameraTheme.accent : .white,
                                lineWidth: 3.5
                            )
                            .frame(width: 74, height: 74)

                        Circle()
                            .fill(Color.white)
                            .frame(width: 60, height: 60)
                            .scaleEffect(cameraService.isCapturing ? 0.86 : 1.0)
                            .animation(.spring(response: 0.18, dampingFraction: 0.72), value: cameraService.isCapturing)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                // Animated Camera Flip Button
                Button {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.75)) {
                        flipButtonRotation += 180
                    }
                    cameraService.toggleCameraPosition()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(.white)
                        .rotationEffect(.degrees(flipButtonRotation))
                        .frame(width: 48, height: 48)
                        .background(Color.white.opacity(0.11))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(CameraTheme.hairlineBorder, lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 2)
        }
    }

    private func modeBarItem(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .tracking(1.0)
                    .foregroundColor(isActive ? CameraTheme.accent : .white.opacity(0.68))

                Circle()
                    .fill(isActive ? CameraTheme.accent : Color.clear)
                    .frame(width: 4, height: 4)
            }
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
            .tint(CameraTheme.accent)
            .navigationTitle("Cài đặt Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { showQuickSettings = false }
                        .foregroundColor(CameraTheme.accent)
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
        lutStore.allPresets.first(where: { $0.id == selectedLUTID })?.name ?? "Màu film"
    }

    private var activeLUTSummaryText: String {
        if selectedLUTID == "original" {
            return "Gốc"
        }
        return "\(activeLUTName) \(Int((settings.lutIntensity * 100).rounded()))%"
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
        isOverlayTemporarilyHidden = false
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
