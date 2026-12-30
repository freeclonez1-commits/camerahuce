import SwiftUI
import PhotosUI
import UIKit

// MARK: - Right-Edge Frosted Optical Tool Rail (No rotated UISlider)

struct FloatingTemplateControlsView: View {
    @Binding var opacity: Double
    @Binding var isMirrored: Bool
    @Binding var spiralQuarterTurns: Int
    let supportsCornerRotation: Bool
    var isOverlayHidden: Binding<Bool> = .constant(false)
    var isComparingOriginal: Binding<Bool> = .constant(false)

    var body: some View {
        VStack(spacing: 10) {
            // Quick hide/show guide
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    isOverlayHidden.wrappedValue.toggle()
                }
            } label: {
                Image(systemName: isOverlayHidden.wrappedValue ? "eye.slash" : "eye")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(isOverlayHidden.wrappedValue ? .black : .white)
                    .frame(width: 34, height: 34)
                    .background(isOverlayHidden.wrappedValue ? CameraTheme.accent : Color.black.opacity(0.46))
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(isOverlayHidden.wrappedValue ? CameraTheme.accent : CameraTheme.hairlineBorder, lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)

            // Mirror / Flip pose horizontally
            Button {
                isMirrored.toggle()
            } label: {
                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(isMirrored ? .black : .white)
                    .frame(width: 34, height: 34)
                    .background(isMirrored ? CameraTheme.accent : Color.black.opacity(0.46))
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(isMirrored ? CameraTheme.accent : CameraTheme.hairlineBorder, lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)

            // 4-Corner rotation for spiral / golden triangle
            if supportsCornerRotation {
                Button {
                    spiralQuarterTurns = (spiralQuarterTurns + 1) % 4
                } label: {
                    Image(systemName: "rotate.right")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(CameraTheme.accent)
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.46))
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(CameraTheme.hairlineBorder, lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
            }

            // Hold-to-Compare Original (bypasses LUT while pressed)
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(isComparingOriginal.wrappedValue ? .black : .white)
                .frame(width: 34, height: 34)
                .background(isComparingOriginal.wrappedValue ? CameraTheme.accent : Color.black.opacity(0.46))
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .strokeBorder(isComparingOriginal.wrappedValue ? CameraTheme.accent : CameraTheme.hairlineBorder, lineWidth: 0.5)
                )
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if !isComparingOriginal.wrappedValue {
                                isComparingOriginal.wrappedValue = true
                            }
                        }
                        .onEnded { _ in
                            isComparingOriginal.wrappedValue = false
                        }
                )
        }
    }
}

// MARK: - SOVS2 / Ulike-Inspired Visual Pose & Composition Tray

struct TemplateDrawerView: View {
    @Binding var selectedCategory: TemplateCategory
    @Binding var selectedTemplate: CompositionTemplate?
    @Binding var ghostImage: UIImage?
    @Binding var templateOpacity: Double
    let onSelectTemplate: (CompositionTemplate?) -> Void

    @State private var pickedPhotoItem: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 10) {
            // Precision engraved tick dial for overlay opacity
            PrecisionTickSliderView(
                value: $templateOpacity,
                range: 0.15...0.85,
                label: "ĐỘ MỜ KHUNG",
                displayValue: "\(Int((templateOpacity * 100).rounded()))%",
                isDisabled: selectedTemplate == nil
            )
            .padding(.horizontal, 16)

            // Clean Apple Camera-style underlined category bar (no bulky pill boxes)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(TemplateCategory.allCases) { category in
                        let isSelected = (selectedCategory == category)
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                selectedCategory = category
                            }
                        } label: {
                            VStack(spacing: 5) {
                                Text(category.title)
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                    .foregroundColor(isSelected ? CameraTheme.accent : .white.opacity(0.62))
                                    .lineLimit(1)

                                Rectangle()
                                    .fill(isSelected ? CameraTheme.accent : Color.clear)
                                    .frame(height: 1.5)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            if selectedCategory == .ghost {
                ghostControlsRow
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        offCard

                        ForEach(TemplateCatalog.templates(in: selectedCategory)) { item in
                            templatePreviewCard(item)
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
        .padding(.vertical, 11)
        .background(CameraTheme.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .onChange(of: pickedPhotoItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        ghostImage = image
                        if let ghostTpl = TemplateCatalog.templates(in: .ghost).first {
                            onSelectTemplate(ghostTpl)
                        }
                    }
                }
            }
        }
    }

    private var offCard: some View {
        let isOff = (selectedTemplate == nil)
        return Button {
            onSelectTemplate(nil)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(isOff ? 0.14 : 0.06))
                        .frame(width: 52, height: 64)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(isOff ? CameraTheme.accent : Color.white.opacity(0.14), lineWidth: isOff ? 1.4 : 0.5)
                        )

                    Image(systemName: "eye.slash")
                        .font(.system(size: 16, weight: .light))
                        .foregroundColor(isOff ? CameraTheme.accent : .white.opacity(0.65))
                }

                Text("Tắt")
                    .font(.system(size: 10, weight: isOff ? .semibold : .regular))
                    .foregroundColor(isOff ? CameraTheme.accent : .white.opacity(0.68))
                    .lineLimit(1)
            }
            .frame(width: 56)
        }
        .buttonStyle(.plain)
    }

    // Mini 3:4 vector preview card (modeled on SOVS2 / Ulike)
    private func templatePreviewCard(_ item: CompositionTemplate) -> some View {
        let isActive = (selectedTemplate?.id == item.id)
        return Button {
            onSelectTemplate(item)
        } label: {
            VStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(white: 0.12))

                    TemplateOverlayView(
                        template: item,
                        ghostImage: nil,
                        opacity: 1.0,
                        isMirrored: false,
                        spiralQuarterTurns: 0,
                        isThumbnail: true
                    )
                    .padding(4)

                    if let badge = item.badgeText {
                        Text(badge)
                            .font(.system(size: 8, weight: .bold))
                            .monospacedDigit()
                            .foregroundColor(isActive ? .black : CameraTheme.accent)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule()
                                    .fill(isActive ? CameraTheme.accent : Color.black.opacity(0.68))
                            )
                            .padding(3)
                    }
                }
                .frame(width: 54, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isActive ? CameraTheme.accent : Color.white.opacity(0.14), lineWidth: isActive ? 1.5 : 0.5)
                )

                Text(item.title)
                    .font(.system(size: 9.5, weight: isActive ? .semibold : .regular))
                    .foregroundColor(isActive ? CameraTheme.accent : .white.opacity(0.78))
                    .lineLimit(1)
                    .frame(width: 66)
            }
        }
        .buttonStyle(.plain)
    }

    private var ghostControlsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                offCard

                PhotosPicker(selection: $pickedPhotoItem, matching: .images) {
                    HStack(spacing: 10) {
                        if let img = ghostImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 44, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(CameraTheme.accent.opacity(0.7), lineWidth: 1)
                                )
                        } else {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 18, weight: .light))
                                .foregroundColor(CameraTheme.accent)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(ghostImage == nil ? "Chọn ảnh mẫu" : "Đổi ảnh mẫu")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                            Text("Phủ mờ lên khung ngắm để căn góc")
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.55))
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 64)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(CameraTheme.accent.opacity(0.55), lineWidth: 0.7)
                    )
                }

                if ghostImage != nil {
                    Button {
                        if let ghostTpl = TemplateCatalog.templates(in: .ghost).first {
                            onSelectTemplate(ghostTpl)
                        }
                    } label: {
                        Text("Bật mẫu")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .frame(height: 64)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CameraTheme.accent))
                    }
                    .buttonStyle(.plain)

                    Button {
                        ghostImage = nil
                        pickedPhotoItem = nil
                        if selectedTemplate?.kind == .ghostImage {
                            onSelectTemplate(nil)
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.system(size: 14, weight: .medium))
                            Text("Xóa ảnh mẫu")
                                .font(.system(size: 9.5, weight: .medium))
                        }
                        .foregroundColor(.red.opacity(0.9))
                        .padding(.horizontal, 10)
                        .frame(height: 64)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.red.opacity(0.32), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
    }
}
