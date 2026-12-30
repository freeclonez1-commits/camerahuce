import Foundation
import Combine

@MainActor
final class CustomLUTStore: ObservableObject {
    @Published private(set) var customPresets: [LUTPreset] = []

    var allPresets: [LUTPreset] {
        BuiltInLUTGenerator.presets + customPresets
    }

    private let storageDirectory: URL
    private let indexFileURL: URL
    private var cubeCache: [String: LUTCubeData] = [:]

    init(storageDirectory: URL? = nil) {
        let dir: URL
        if let storageDirectory {
            dir = storageDirectory
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            dir = docs.appendingPathComponent("CustomLUTs", isDirectory: true)
        }
        self.storageDirectory = dir
        self.indexFileURL = dir.appendingPathComponent("index.json")

        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        loadPersistedIndex()
    }

    func cubeData(for presetID: String) -> LUTCubeData? {
        if presetID == "original" {
            return nil
        }

        if let cached = cubeCache[presetID] {
            return cached
        }

        if BuiltInLUTGenerator.presets.contains(where: { $0.id == presetID }) {
            if let generated = BuiltInLUTGenerator.cubeData(for: presetID) {
                cubeCache[presetID] = generated
                return generated
            }
            return nil
        }

        let binURL = binaryFileURL(for: presetID)
        if let loaded = readBinaryCube(from: binURL) {
            cubeCache[presetID] = loaded
            return loaded
        }
        return nil
    }

    @discardableResult
    func importCubeFile(from url: URL) throws -> LUTPreset {
        let contents = try Self.readCoordinatedText(from: url)
        let parsed = try CubeFileParser.parse(contents: contents, maxDimension: 64)
        return try persistImportedCube(parsed: parsed, sourceURL: url)
    }

    @discardableResult
    func importCubeFileAsync(from url: URL) async throws -> LUTPreset {
        let parsed = try await Task.detached(priority: .userInitiated) {
            let contents = try CustomLUTStore.readCoordinatedText(from: url)
            return try CubeFileParser.parse(contents: contents, maxDimension: 64)
        }.value
        return try persistImportedCube(parsed: parsed, sourceURL: url)
    }

    nonisolated private static func readCoordinatedText(from url: URL) throws -> String {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        var coordinatorError: NSError?
        var readResult: Result<Data, Error>?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinatorError) { coordinatedURL in
            readResult = Result { try Data(contentsOf: coordinatedURL) }
        }

        if let coordinatorError {
            throw coordinatorError
        }
        guard let readResult else {
            throw CubeParseError.missing3DSize
        }
        let data = try readResult.get()

        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        } else if let latin1 = String(data: data, encoding: .isoLatin1) {
            return latin1
        } else {
            throw CubeParseError.malformedNumber(line: 1)
        }
    }

    private func persistImportedCube(
        parsed: (title: String?, cube: LUTCubeData),
        sourceURL: URL
    ) throws -> LUTPreset {
        let fallbackName = sourceURL.deletingPathExtension().lastPathComponent
        let rawBaseName = (parsed.title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            $0.isEmpty ? nil : $0
        } ?? (fallbackName.isEmpty ? "Custom LUT" : fallbackName)

        let uniqueName = makeUniqueName(base: rawBaseName)
        let newID = "custom_\(UUID().uuidString.lowercased())"

        try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        try writeBinaryCube(parsed.cube, to: binaryFileURL(for: newID))

        let preset = LUTPreset(
            id: newID,
            name: uniqueName,
            subtitle: "LUT .cube (\(parsed.cube.dimension)³)",
            isIdentity: false,
            isCustom: true
        )

        cubeCache[newID] = parsed.cube
        customPresets.append(preset)
        savePersistedIndex()
        return preset
    }

    func renamePreset(id: String, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = customPresets.firstIndex(where: { $0.id == id }) else {
            return
        }
        customPresets[index].name = trimmed
        savePersistedIndex()
    }

    func deletePreset(id: String) {
        customPresets.removeAll { $0.id == id }
        cubeCache.removeValue(forKey: id)
        try? FileManager.default.removeItem(at: binaryFileURL(for: id))
        savePersistedIndex()
    }

    private func makeUniqueName(base: String) -> String {
        let existing = Set(customPresets.map(\.name))
        if !existing.contains(base) {
            return base
        }
        var suffix = 2
        while existing.contains("\(base) (\(suffix))") {
            suffix += 1
        }
        return "\(base) (\(suffix))"
    }

    private func binaryFileURL(for id: String) -> URL {
        storageDirectory.appendingPathComponent("\(id).lutbin")
    }

    private func loadPersistedIndex() {
        guard let data = try? Data(contentsOf: indexFileURL),
              let decoded = try? JSONDecoder().decode([LUTPreset].self, from: data) else {
            customPresets = []
            return
        }
        customPresets = decoded.filter { FileManager.default.fileExists(atPath: binaryFileURL(for: $0.id).path) }
    }

    private func savePersistedIndex() {
        guard let encoded = try? JSONEncoder().encode(customPresets) else { return }
        try? encoded.write(to: indexFileURL, options: .atomic)
    }

    private func writeBinaryCube(_ cube: LUTCubeData, to url: URL) throws {
        var dimLE = UInt32(cube.dimension).littleEndian
        var out = Data(bytes: &dimLE, count: MemoryLayout<UInt32>.size)
        out.append(cube.byteData)
        try out.write(to: url, options: .atomic)
    }

    private func readBinaryCube(from url: URL) -> LUTCubeData? {
        guard let data = try? Data(contentsOf: url),
              data.count > MemoryLayout<UInt32>.size else {
            return nil
        }

        var dimLE: UInt32 = 0
        _ = withUnsafeMutableBytes(of: &dimLE) { dest in
            data.copyBytes(to: dest, from: 0..<MemoryLayout<UInt32>.size)
        }
        let dim = Int(UInt32(littleEndian: dimLE))
        guard dim >= 2 && dim <= 64 else {
            return nil
        }

        let floatCount = dim * dim * dim * 4
        let expectedByteCount = floatCount * MemoryLayout<Float>.size
        let payloadRange = MemoryLayout<UInt32>.size..<data.count
        guard payloadRange.count == expectedByteCount else {
            return nil
        }

        var floats = [Float](repeating: 0.0, count: floatCount)
        floats.withUnsafeMutableBytes { dest in
            _ = data.copyBytes(to: dest, from: payloadRange)
        }
        return LUTCubeData(dimension: dim, rgbaFloats: floats)
    }
}
