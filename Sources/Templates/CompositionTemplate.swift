import Foundation

enum TemplateCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case grids
    case portrait
    case food
    case landscape
    case ghost

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grids:
            return "Lưới"
        case .portrait:
            return "Chân dung"
        case .food:
            return "Đồ ăn"
        case .landscape:
            return "Phong cảnh"
        case .ghost:
            return "Ảnh mẫu"
        }
    }

    var iconName: String {
        switch self {
        case .grids:
            return "squareshape.split.3x3"
        case .portrait:
            return "figure.stand"
        case .food:
            return "cup.and.saucer.fill"
        case .landscape:
            return "mountain.2.fill"
        case .ghost:
            return "photo.on.rectangle.angled"
        }
    }
}

enum TemplateKind: String, Codable, Equatable, Sendable {
    // Grids (4)
    case ruleOfThirds
    case phiGrid
    case fibonacciSpiral
    case centerCrossDiagonal

    // Portrait (5)
    case fullBodyHack
    case halfBody
    case headshot
    case sittingCafe
    case couple

    // Food & Cafe (3)
    case flatlayTable
    case food45Degree
    case drinkCup

    // Landscape & Architecture (4)
    case horizonLowerThird
    case horizonUpperThird
    case leadingLinesCenter
    case architectureSymmetry

    // Ghost Overlay (1)
    case ghostImage
}

struct CompositionTemplate: Identifiable, Equatable, Sendable {
    let id: String
    let kind: TemplateKind
    let category: TemplateCategory
    let title: String
    let tip: String
    let iconName: String
    let targetPitch: PitchTargetRange?
    let supportsCornerRotation: Bool

    init(
        kind: TemplateKind,
        category: TemplateCategory,
        title: String,
        tip: String,
        iconName: String,
        targetPitch: PitchTargetRange? = nil,
        supportsCornerRotation: Bool = false
    ) {
        self.id = kind.rawValue
        self.kind = kind
        self.category = category
        self.title = title
        self.tip = tip
        self.iconName = iconName
        self.targetPitch = targetPitch
        self.supportsCornerRotation = supportsCornerRotation
    }
}

enum TemplateCatalog {
    static let all: [CompositionTemplate] = [
        // 1. Lưới chuẩn (4)
        CompositionTemplate(
            kind: .ruleOfThirds,
            category: .grids,
            title: "Lưới 1/3",
            tip: "Đặt mắt hoặc chủ thể chính vào 1 trong 4 điểm giao vàng.",
            iconName: "squareshape.split.3x3"
        ),
        CompositionTemplate(
            kind: .phiGrid,
            category: .grids,
            title: "Tỷ lệ vàng Phi",
            tip: "Khung tỷ lệ 1:1.618 gom chủ thể gần tâm tự nhiên và có chiều sâu hơn.",
            iconName: "rectangle.split.3x3"
        ),
        CompositionTemplate(
            kind: .fibonacciSpiral,
            category: .grids,
            title: "Xoắn ốc vàng",
            tip: "Đặt điểm nhấn chính tại tâm xoắn ốc; bấm nút Xoay để đổi góc xoắn.",
            iconName: "hurricane",
            supportsCornerRotation: true
        ),
        CompositionTemplate(
            kind: .centerCrossDiagonal,
            category: .grids,
            title: "Đối xứng & Chéo",
            tip: "Căn chủ thể chính giữa tâm hoặc men theo hai trục chéo.",
            iconName: "plus.viewfinder"
        ),

        // 2. Chân dung / Người (5)
        CompositionTemplate(
            kind: .fullBodyHack,
            category: .portrait,
            title: "Toàn thân hack dáng",
            tip: "Đặt mũi chân sát vạch đáy khung, hơi ngửa máy +10° để chân dài tự nhiên.",
            iconName: "figure.stand",
            targetPitch: PitchTargetRange(minDegrees: 6, maxDegrees: 14, label: "Ngửa +6°..+14°")
        ),
        CompositionTemplate(
            kind: .halfBody,
            category: .portrait,
            title: "Nửa người",
            tip: "Đặt đầu và vai khớp khung 1/3, chừa khoảng thở phía ánh mắt nhìn.",
            iconName: "person.crop.rectangle",
            targetPitch: PitchTargetRange(minDegrees: -5, maxDegrees: 8, label: "Góc -5°..+8°")
        ),
        CompositionTemplate(
            kind: .headshot,
            category: .portrait,
            title: "Cận mặt",
            tip: "Căn hai mắt trùng đúng đường ngang 1/3 trên để khuôn mặt hài hòa nhất.",
            iconName: "person.fill.viewfinder",
            targetPitch: PitchTargetRange(minDegrees: -5, maxDegrees: 8, label: "Góc -5°..+8°")
        ),
        CompositionTemplate(
            kind: .sittingCafe,
            category: .portrait,
            title: "Dáng ngồi cafe",
            tip: "Hướng chân duỗi chéo về góc dưới khung để dáng ngồi thanh thoát.",
            iconName: "person.crop.square",
            targetPitch: PitchTargetRange(minDegrees: -10, maxDegrees: 10, label: "Góc -10°..+10°")
        ),
        CompositionTemplate(
            kind: .couple,
            category: .portrait,
            title: "Cặp đôi",
            tip: "Hai vai hơi nghiêng gần nhau ở trung tâm, mũi chân chạm vạch chuẩn dưới.",
            iconName: "person.2.fill",
            targetPitch: PitchTargetRange(minDegrees: 0, maxDegrees: 10, label: "Ngửa 0°..+10°")
        ),

        // 3. Đồ ăn / Cafe (3)
        CompositionTemplate(
            kind: .flatlayTable,
            category: .food,
            title: "Flatlay bàn ăn 90°",
            tip: "Cúi phẳng máy 90° cho 2 dấu + trùng khít, xếp đĩa chính và ly theo tam giác.",
            iconName: "circle.grid.2x2",
            targetPitch: PitchTargetRange(minDegrees: -90, maxDegrees: -87, label: "Phẳng 90°")
        ),
        CompositionTemplate(
            kind: .food45Degree,
            category: .food,
            title: "Món chính 45°",
            tip: "Cúi máy khoảng 45° như góc mắt người ngồi bàn ăn, đặt đĩa chính ở tiền cảnh.",
            iconName: "fork.knife.circle",
            targetPitch: PitchTargetRange(minDegrees: -52, maxDegrees: -38, label: "Cúi 45°")
        ),
        CompositionTemplate(
            kind: .drinkCup,
            category: .food,
            title: "Ly cafe / Đồ uống",
            tip: "Hạ thấp máy cúi nhẹ 15°–20° để lấy trọn thân ly và lớp bọt/đá nổi khối.",
            iconName: "cup.and.saucer",
            targetPitch: PitchTargetRange(minDegrees: -25, maxDegrees: -10, label: "Cúi 10°..25°")
        ),

        // 4. Phong cảnh / Kiến trúc (4)
        CompositionTemplate(
            kind: .horizonLowerThird,
            category: .landscape,
            title: "Chân trời 1/3 dưới",
            tip: "Đặt đường chân trời ở vạch 1/3 dưới để tôn bầu trời, mây hoặc hoàng hôn.",
            iconName: "sun.haze.fill"
        ),
        CompositionTemplate(
            kind: .horizonUpperThird,
            category: .landscape,
            title: "Chân trời 1/3 trên",
            tip: "Đặt chân trời ở vạch 1/3 trên để lấy trọn tiền cảnh mặt biển, cánh đồng.",
            iconName: "water.waves"
        ),
        CompositionTemplate(
            kind: .leadingLinesCenter,
            category: .landscape,
            title: "Đường dẫn 1 điểm tụ",
            tip: "Căn hai mép con đường, cầu hoặc hành lang hút thẳng vào tâm điểm tụ.",
            iconName: "point.topleft.down.curvedto.point.bottomright.up"
        ),
        CompositionTemplate(
            kind: .architectureSymmetry,
            category: .landscape,
            title: "Kiến trúc đối xứng",
            tip: "Giữ máy thẳng đứng 0° để các cột tòa nhà song song, không bị nghiêng đổ.",
            iconName: "building.columns.fill",
            targetPitch: PitchTargetRange(minDegrees: -3, maxDegrees: 3, label: "Thẳng 0°")
        ),

        // 5. Ảnh mẫu (1)
        CompositionTemplate(
            kind: .ghostImage,
            category: .ghost,
            title: "Ảnh mẫu tự chọn",
            tip: "Chọn 1 tấm ảnh đẹp từ máy làm lớp bóng mờ để căn góc và dáng y hệt.",
            iconName: "photo.on.rectangle.angled"
        )
    ]

    static func templates(in category: TemplateCategory) -> [CompositionTemplate] {
        all.filter { $0.category == category }
    }
}
