import SwiftUI
import UniformTypeIdentifiers
import UIKit

// MARK: - Leica LUX / Kino-Inspired Filmstrip LUT Drawer

struct LUTDrawerView: View {
    @ObservedObject var lutStore: CustomLUTStore
    @Binding var selectedLUTID: String
    @Binding var intensity: Double
    let lutEngine: LUTEngine
    let onLUTChanged: () -> Void
    let onError: (String) -> Void

    @State private var isImportingCube = false
    @State private var isProcessingImport = false
    @State private var thumbnails: [String: UIImage] = [:]
    @State private var presetPendingRename: LUTPreset?
    @State private var renameDraft: String = ""

    private var allowedCubeTypes: [UTType] {
        var types: [UTType] = []
        if let cubeType = UTType(filenameExtension: "cube") {
            types.append(cubeType)
        }
        types.append(contentsOf: [.data, .plainText, .item])
        return types
    }

    var body: some View {
        VStack(spacing: 12) {
            PrecisionTickSliderView(
                value: $intensity,
                range: 0.0...1.0,
                label: "CƯỜNG ĐỘ FILM",
                displayValue: "\(Int((intensity * 100).rounded()))%",
                isDisabled: selectedLUTID == "original",
                onChanged: {
                    onLUTChanged()
                }
            )
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(lutStore.allPresets) { preset in
                        lutCard(preset)
                    }

                    importCubeButton
                }
                .padding(.horizontal, 14)
            }
        }
        .padding(.vertical, 12)
        .background(CameraTheme.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .onAppear {
            refreshMissingThumbnailsAsync()
        }
        .fileImporter(
            isPresented: $isImportingCube,
            allowedContentTypes: allowedCubeTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let firstURL = urls.first else { return }
                isProcessingImport = true
                Task {
                    do {
                        let imported = try await lutStore.importCubeFileAsync(from: firstURL)
                        isProcessingImport = false
                        await generateThumbnailAsync(for: imported)
                        selectedLUTID = imported.id
                        onLUTChanged()
                    } catch {
                        isProcessingImport = false
                        onError(error.localizedDescription)
                    }
                }
            case .failure(let error):
                onError("Không thể mở file .cube: \(error.localizedDescription)")
            }
        }
        .alert("Đổi tên màu LUT", isPresented: Binding(
            get: { presetPendingRename != nil },
            set: { if !$0 { presetPendingRename = nil } }
        )) {
            TextField("Tên LUT", text: $renameDraft)
            Button("Lưu") {
                if let target = presetPendingRename {
                    lutStore.renamePreset(id: target.id, newName: renameDraft)
                }
                presetPendingRename = nil
            }
            Button("Hủy", role: .cancel) {
                presetPendingRename = nil
            }
        }
    }

    private func filmStockCode(for preset: LUTPreset) -> String {
        if preset.isCustom { return "CUBE" }
        return preset.subtitle.components(separatedBy: " · ").first ?? ""
    }

    private func lutCard(_ preset: LUTPreset) -> some View {
        let isSelected = (selectedLUTID == preset.id)
        return Button {
            selectedLUTID = preset.id
            onLUTChanged()
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    if let thumb = thumbnails[preset.id] {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color(white: 0.14)
                    }
                }
                .frame(width: 60, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isSelected ? CameraTheme.accent : Color.white.opacity(0.16), lineWidth: isSelected ? 1.7 : 0.5)
                )

                Text(preset.name)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? CameraTheme.accent : .white.opacity(0.88))
                    .lineLimit(1)
                    .frame(width: 68)

                Text(filmStockCode(for: preset))
                    .font(.system(size: 8, weight: .semibold))
                    .monospacedDigit()
                    .tracking(0.6)
                    .foregroundColor(isSelected ? CameraTheme.accent.opacity(0.85) : .white.opacity(0.45))
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            if preset.isCustom {
                Button {
                    renameDraft = preset.name
                    presetPendingRename = preset
                } label: {
                    Label("Đổi tên", systemImage: "pencil")
                }

                Button(role: .destructive) {
                    let wasSelected = (selectedLUTID == preset.id)
                    lutStore.deletePreset(id: preset.id)
                    thumbnails.removeValue(forKey: preset.id)
                    if wasSelected {
                        selectedLUTID = "original"
                        onLUTChanged()
                    }
                } label: {
                    Label("Xóa LUT này", systemImage: "trash")
                }
            }
        }
    }

    private var importCubeButton: some View {
        Button {
            if !isProcessingImport {
                isImportingCube = true
            }
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 60, height: 48)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(CameraTheme.accent.opacity(0.55), style: StrokeStyle(lineWidth: 0.9, dash: [3.5, 3]))
                        )

                    if isProcessingImport {
                        ProgressView()
                            .tint(CameraTheme.accent)
                    } else {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(CameraTheme.accent)
                    }
                }

                Text(isProcessingImport ? "Đang nạp" : "Nhập .cube")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(CameraTheme.accent)
                    .lineLimit(1)

                Text("3D LUT")
                    .font(.system(size: 8, weight: .semibold))
                    .tracking(0.6)
                    .foregroundColor(.white.opacity(0.45))
            }
        }
        .buttonStyle(.plain)
    }

    private func refreshMissingThumbnailsAsync() {
        let missing = lutStore.allPresets.filter { thumbnails[$0.id] == nil }
        guard !missing.isEmpty else { return }
        Task {
            for preset in missing {
                await generateThumbnailAsync(for: preset)
            }
        }
    }

    private func generateThumbnailAsync(for preset: LUTPreset) async {
        let cube = lutStore.cubeData(for: preset.id)
        let engine = lutEngine
        let rendered = await Task.detached(priority: .utility) {
            engine.renderThumbnail(for: cube, intensity: 1.0, size: CGSize(width: 96, height: 76))
        }.value
        if let rendered {
            thumbnails[preset.id] = rendered
        }
    }
}
