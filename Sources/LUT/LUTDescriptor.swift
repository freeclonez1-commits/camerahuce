import Foundation

struct LUTCubeData: Equatable, Sendable {
    let dimension: Int
    let rgbaFloats: [Float]
    private(set) var byteData: Data

    init(dimension: Int, rgbaFloats: [Float]) {
        self.dimension = dimension
        self.rgbaFloats = rgbaFloats
        self.byteData = rgbaFloats.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}

struct LUTPreset: Identifiable, Equatable, Codable, Sendable {
    let id: String
    var name: String
    let subtitle: String
    let isIdentity: Bool
    let isCustom: Bool
}

enum CubeParseError: LocalizedError, Equatable {
    case unsupported1DLUT
    case missing3DSize
    case invalidDimension(Int)
    case invalidDomain
    case tripletCountMismatch(expected: Int, actual: Int)
    case malformedNumber(line: Int)

    var errorDescription: String? {
        switch self {
        case .unsupported1DLUT:
            return "File .cube này chứa bảng LUT 1D (hoặc kết hợp 1D+3D). Vui lòng chọn file 3D LUT chuẩn (chỉ có LUT_3D_SIZE)."
        case .missing3DSize:
            return "Không tìm thấy thông số LUT_3D_SIZE hợp lệ trong file .cube."
        case .invalidDimension(let dim):
            return "Kích thước LUT_3D_SIZE (\(dim)) không hợp lệ (hỗ trợ từ 2 đến 128)."
        case .invalidDomain:
            return "Thông số DOMAIN_MIN / DOMAIN_MAX trong file .cube không hợp lệ."
        case .tripletCountMismatch(let expected, let actual):
            return "Dữ liệu màu trong file .cube bị thiếu hoặc thừa (cần \(expected) dòng RGB, thực tế có \(actual))."
        case .malformedNumber(let line):
            return "Dòng thứ \(line) trong file .cube chứa định dạng số không hợp lệ."
        }
    }
}
