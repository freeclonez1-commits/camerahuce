import SwiftUI
import PhotosUI
import UIKit

struct FloatingTemplateControlsView: View {
    @Binding var opacity: Double
    @Binding var isMirrored: Bool
    @Binding var spiralQuarterTurns: Int
    let supportsCornerRotation: Bool

    var body: some View {
        VStack(spacing: 12) {
            Button {
                isMirrored.toggle()
            } label: {
                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isMirrored ? CameraTheme.gold : .white)
                    .frame(width: 34, height: 34)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Circle())
            }

            if supportsCornerRotation {
                Button {
                    spiralQuarterTurns = (spiralQuarterTurns + 1) % 4
                } label: {
                    Image(systemName: "rotate.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(CameraTheme.gold)
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Circle())
                }
            }

            VStack(spacing: 6) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.8))

                Slider(value: $opacity, in: 0.15...0.85)
                    .tint(CameraTheme.gold)
                    .frame(width: 88)
                    .rotationEffect(.degrees(-90))
                    .frame(width: 30, height: 94)

                Text("\(Int((opacity * 100).rounded()))%")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.8))
            }
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.55))
            .clipShape(Capsule())
        }
    }
}

struct TemplateDrawerView: View {
    @Binding var selectedCategory: TemplateCategory
    @Binding var selectedTemplate: CompositionTemplate?
    @Binding var ghostImage: UIImage?
    let onSelectTemplate: (CompositionTemplate?) -> Void

    @State private var pickedPhotoItem: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TemplateCategory.allCases) { category in
                        let isSelected = (selectedCategory == category)
                        Button {
                            selectedCategory = category
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: category.iconName)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(category.title)
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(isSelected ? .black : .white.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(isSelected ? CameraTheme.gold : Color.white.opacity(0.12))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }

            if selectedCategory == .ghost {
                ghostControlsRow
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        offCard

                        ForEach(TemplateCatalog.templates(in: selectedCategory)) { item in
                            templateCard(item)
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
        .padding(.vertical, 10)
        .background(CameraTheme.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
            VStack(spacing: 6) {
                Image(systemName: "eye.slash")
                    .font(.system(size: 18, weight: .medium))
                Text("Tắt khung")
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundColor(isOff ? CameraTheme.gold : .white.opacity(0.75))
            .frame(width: 78, height: 64)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(isOff ? 0.16 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isOff ? CameraTheme.gold : Color.clear, lineWidth: 1.4)
            )
        }
        .buttonStyle(.plain)
    }

    private func templateCard(_ item: CompositionTemplate) -> some View {
        let isActive = (selectedTemplate?.id == item.id)
        return Button {
            onSelectTemplate(item)
        } label: {
            VStack(spacing: 5) {
                Image(systemName: item.iconName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(isActive ? CameraTheme.gold : .white)

                Text(item.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(isActive ? CameraTheme.gold : .white.opacity(0.88))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                if let pitch = item.targetPitch {
                    Text(pitch.label)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(CameraTheme.emerald)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
            .frame(width: 96, height: 64)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(isActive ? 0.18 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isActive ? CameraTheme.gold : Color.white.opacity(0.12), lineWidth: isActive ? 1.5 : 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    private var ghostControlsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                offCard

                PhotosPicker(selection: $pickedPhotoItem, matching: .images) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.rectangle.on.rectangle")
                            .font(.system(size: 18, weight: .semibold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ghostImage == nil ? "Chọn ảnh mẫu từ máy" : "Đổi ảnh mẫu khác")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Phủ mờ lên camera để căn góc giống hệt")
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.65))
                        }
                    }
                    .foregroundColor(CameraTheme.gold)
                    .padding(.horizontal, 14)
                    .frame(height: 64)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white.opacity(0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(CameraTheme.gold.opacity(0.6), lineWidth: 1.1)
                    )
                }

                if ghostImage != nil {
                    Button {
                        if let ghostTpl = TemplateCatalog.templates(in: .ghost).first {
                            onSelectTemplate(ghostTpl)
                        }
                    } label: {
                        Text("Bật bóng")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .frame(height: 64)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CameraTheme.gold))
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
                                .font(.system(size: 15, weight: .semibold))
                            Text("Xóa ảnh mẫu")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundColor(.red.opacity(0.9))
                        .padding(.horizontal, 10)
                        .frame(height: 64)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
    }
}
