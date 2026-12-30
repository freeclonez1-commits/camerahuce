import Foundation

enum TemplateCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case grids
    case portrait
    case street
    case cafe
    case coupleGroup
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
        case .street:
            return "Phố & Du lịch"
        case .cafe:
            return "Cafe & Ngồi"
        case .coupleGroup:
            return "Cặp đôi & Nhóm"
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
            return "person.crop.rectangle"
        case .street:
            return "figure.walk"
        case .cafe:
            return "cup.and.saucer.fill"
        case .coupleGroup:
            return "person.2.fill"
        case .food:
            return "fork.knife"
        case .landscape:
            return "mountain.2.fill"
        case .ghost:
            return "photo.on.rectangle.angled"
        }
    }
}

enum TemplateKind: String, Codable, Equatable, Sendable {
    // Grids (6)
    case ruleOfThirds
    case phiGrid
    case fibonacciSpiral
    case goldenTriangle
    case centerCrossDiagonal
    case cinemaAnamorphic

    // Portrait (6)
    case fullBodyHack
    case threeQuarterPose
    case halfBody
    case headshot
    case overShoulderBack
    case mirrorSelfieOOTD

    // Street & Travel (5)
    case streetWalking
    case landmarkCheckin
    case railingBalcony
    case stairsLowAngle
    case crosswalkCandid

    // Cafe & Seated (4)
    case sittingCafe
    case cafeTableAcross
    case windowSideLight
    case holdingCupClose

    // Couple & Group (4)
    case couple
    case coupleWalkingHand
    case coupleCloseHalf
    case groupTriangleThree

    // Food & Objects (3)
    case flatlayTable
    case food45Degree
    case drinkCup

    // Landscape & Architecture (5)
    case horizonLowerThird
    case horizonUpperThird
    case leadingLinesCenter
    case architectureSymmetry
    case naturalFrameArch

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
    let badgeOverride: String?

    var badgeText: String? {
        if let badgeOverride {
            return badgeOverride
        }
        guard let targetPitch else { return nil }
        let mid = Int(((targetPitch.minDegrees + targetPitch.maxDegrees) * 0.5).rounded())
        if targetPitch.maxDegrees <= -85 { return "90°" }
        if mid < 0 { return "\(abs(mid))°" }
        if mid > 0 { return "+\(mid)°" }
        return "0°"
    }

    init(
        kind: TemplateKind,
        category: TemplateCategory,
        title: String,
        tip: String,
        iconName: String,
        targetPitch: PitchTargetRange? = nil,
        supportsCornerRotation: Bool = false,
        badgeOverride: String? = nil
    ) {
        self.id = kind.rawValue
        self.kind = kind
        self.category = category
        self.title = title
        self.tip = tip
        self.iconName = iconName
        self.targetPitch = targetPitch
        self.supportsCornerRotation = supportsCornerRotation
        self.badgeOverride = badgeOverride
    }
}

enum TemplateCatalog {
    static let all: [CompositionTemplate] = [
        // 1. Lưới chuẩn (6)
        CompositionTemplate(
            kind: .ruleOfThirds,
            category: .grids,
            title: "Lưới 1/3",
            tip: "Đặt mắt hoặc chủ thể chính vào 1 trong 4 điểm giao vàng.",
            iconName: "squareshape.split.3x3",
            badgeOverride: "3×3"
        ),
        CompositionTemplate(
            kind: .phiGrid,
            category: .grids,
            title: "Tỷ lệ vàng Phi",
            tip: "Khung tỷ lệ 1:1.618 gom chủ thể gần tâm tự nhiên và có chiều sâu hơn.",
            iconName: "rectangle.split.3x3",
            badgeOverride: "PHI"
        ),
        CompositionTemplate(
            kind: .fibonacciSpiral,
            category: .grids,
            title: "Xoắn ốc vàng",
            tip: "Đặt điểm nhấn chính tại tâm xoắn ốc; bấm nút Xoay để đổi góc xoắn.",
            iconName: "hurricane",
            supportsCornerRotation: true,
            badgeOverride: "FIB"
        ),
        CompositionTemplate(
            kind: .goldenTriangle,
            category: .grids,
            title: "Tam giác vàng",
            tip: "Đặt chủ thể động men theo đường chéo, điểm nhấn nằm tại giao tuyến vuông góc.",
            iconName: "triangle",
            supportsCornerRotation: true,
            badgeOverride: "△"
        ),
        CompositionTemplate(
            kind: .centerCrossDiagonal,
            category: .grids,
            title: "Đối xứng & Chéo",
            tip: "Căn chủ thể chính giữa tâm hoặc men theo hai trục chéo.",
            iconName: "plus.viewfinder"
        ),
        CompositionTemplate(
            kind: .cinemaAnamorphic,
            category: .grids,
            title: "Điện ảnh 2.39:1",
            tip: "Giữ máy thẳng 0° và gói trọn hành động bên trong khung an toàn màn ảnh rộng.",
            iconName: "rectangle.grid.1x2",
            targetPitch: PitchTargetRange(minDegrees: -3, maxDegrees: 3, label: "Thẳng 0°"),
            badgeOverride: "2.39:1"
        ),

        // 2. Chân dung (6)
        CompositionTemplate(
            kind: .fullBodyHack,
            category: .portrait,
            title: "Toàn thân hack dáng",
            tip: "Đặt mũi chân sát vạch đáy khung, hơi ngửa máy +10° để chân dài tự nhiên.",
            iconName: "figure.stand",
            targetPitch: PitchTargetRange(minDegrees: 6, maxDegrees: 14, label: "Ngửa +6°..+14°")
        ),
        CompositionTemplate(
            kind: .threeQuarterPose,
            category: .portrait,
            title: "Dáng 3/4 đùi",
            tip: "Cắt nhẹ ngang trên hoặc dưới đầu gối (tránh cắt đúng khớp), 1 tay chống hông tự nhiên.",
            iconName: "person.crop.rectangle",
            targetPitch: PitchTargetRange(minDegrees: -2, maxDegrees: 8, label: "Góc -2°..+8°")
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
            kind: .overShoulderBack,
            category: .portrait,
            title: "Quay lưng ngoảnh",
            tip: "Quay lưng 3/4 theo đường hút, ngoảnh mặt nhẹ qua vai nhìn vào camera.",
            iconName: "figure.stand",
            targetPitch: PitchTargetRange(minDegrees: -4, maxDegrees: 6, label: "Góc -4°..+6°")
        ),
        CompositionTemplate(
            kind: .mirrorSelfieOOTD,
            category: .portrait,
            title: "Gương OOTD",
            tip: "Giữ máy ngang vai/ngực không che mặt, xoay nhẹ hông 30° và bước 1 chân trước.",
            iconName: "rectangle.portrait.on.rectangle.portrait",
            targetPitch: PitchTargetRange(minDegrees: -6, maxDegrees: 6, label: "Thẳng ±6°")
        ),

        // 3. Phố & Du lịch (5)
        CompositionTemplate(
            kind: .streetWalking,
            category: .street,
            title: "Bước đi phố",
            tip: "Chân trước bước sải dài trên trục 1/3, hơi ngửa máy +6° để ảnh đầy năng lượng.",
            iconName: "figure.walk",
            targetPitch: PitchTargetRange(minDegrees: 2, maxDegrees: 10, label: "Ngửa +2°..+10°")
        ),
        CompositionTemplate(
            kind: .landmarkCheckin,
            category: .street,
            title: "Check-in kiến trúc",
            tip: "Người đứng gọn góc 1/3 dưới thấp, nhường 2/3 trên tôn trọn tòa nhà / tháp.",
            iconName: "building.2.crop.circle",
            targetPitch: PitchTargetRange(minDegrees: 4, maxDegrees: 14, label: "Ngửa +4°..+14°")
        ),
        CompositionTemplate(
            kind: .railingBalcony,
            category: .street,
            title: "Tựa lan can",
            tip: "Đặt khuỷu tay tựa nhẹ trên đường ngang lan can, mặt nhìn chéo đón nắng.",
            iconName: "figure.stand",
            targetPitch: PitchTargetRange(minDegrees: -5, maxDegrees: 8, label: "Góc -5°..+8°")
        ),
        CompositionTemplate(
            kind: .stairsLowAngle,
            category: .street,
            title: "Bậc thang góc thấp",
            tip: "Ngồi hoặc đứng trên bậc thang, hạ thấp camera ngửa +12° tạo chiều sâu hút mắt.",
            iconName: "chart.bar.fill",
            targetPitch: PitchTargetRange(minDegrees: 8, maxDegrees: 18, label: "Ngửa +8°..+18°")
        ),
        CompositionTemplate(
            kind: .crosswalkCandid,
            category: .street,
            title: "Sang đường candid",
            tip: "Căn vạch kẻ đường dẫn chéo lên, bắt khoảnh khắc sải bước tự nhiên giữa khung.",
            iconName: "figure.walk",
            targetPitch: PitchTargetRange(minDegrees: 0, maxDegrees: 8, label: "Ngửa 0°..+8°")
        ),

        // 4. Cafe & Ngồi (4)
        CompositionTemplate(
            kind: .sittingCafe,
            category: .cafe,
            title: "Dáng ngồi cafe",
            tip: "Hướng chân duỗi chéo về góc dưới khung để dáng ngồi thanh thoát.",
            iconName: "person.crop.square",
            targetPitch: PitchTargetRange(minDegrees: -10, maxDegrees: 10, label: "Góc -10°..+10°")
        ),
        CompositionTemplate(
            kind: .cafeTableAcross,
            category: .cafe,
            title: "Ngồi đối diện bàn",
            tip: "Đặt ly cafe/bánh ở tiền cảnh mờ góc dưới, người ngồi giữa trên trục 1/3.",
            iconName: "cup.and.saucer.fill",
            targetPitch: PitchTargetRange(minDegrees: -12, maxDegrees: 2, label: "Cúi nhẹ 0°..12°")
        ),
        CompositionTemplate(
            kind: .windowSideLight,
            category: .cafe,
            title: "Bên khung cửa sổ",
            tip: "Đặt khung cửa sổ tạo ánh sáng ven 45° lên mặt, giữ đường dọc song song mép ảnh.",
            iconName: "macwindow",
            targetPitch: PitchTargetRange(minDegrees: -5, maxDegrees: 6, label: "Góc -5°..+6°")
        ),
        CompositionTemplate(
            kind: .holdingCupClose,
            category: .cafe,
            title: "Cầm ly cận ngực",
            tip: "Nâng ly cafe ngang ngực hơi chếch khỏi cằm để không che nét mặt.",
            iconName: "cup.and.saucer",
            targetPitch: PitchTargetRange(minDegrees: -8, maxDegrees: 5, label: "Góc -8°..+5°")
        ),

        // 5. Cặp đôi & Nhóm (4)
        CompositionTemplate(
            kind: .couple,
            category: .coupleGroup,
            title: "Cặp đôi toàn thân",
            tip: "Hai vai hơi nghiêng gần nhau ở trung tâm, mũi chân chạm vạch chuẩn dưới.",
            iconName: "person.2.fill",
            targetPitch: PitchTargetRange(minDegrees: 0, maxDegrees: 10, label: "Ngửa 0°..+10°")
        ),
        CompositionTemplate(
            kind: .coupleWalkingHand,
            category: .coupleGroup,
            title: "Nắm tay bước đi",
            tip: "Chụp phía sau hoặc chếch góc khi hai người sải bước song song hướng về đường chân trời.",
            iconName: "person.2.fill",
            targetPitch: PitchTargetRange(minDegrees: 2, maxDegrees: 10, label: "Ngửa +2°..+10°")
        ),
        CompositionTemplate(
            kind: .coupleCloseHalf,
            category: .coupleGroup,
            title: "Cặp đôi nửa người",
            tip: "Căn chênh lệch chiều cao nhẹ để hai đầu tạo bố cục tam giác mềm mại.",
            iconName: "person.2.crop.square.stack",
            targetPitch: PitchTargetRange(minDegrees: -5, maxDegrees: 8, label: "Góc -5°..+8°")
        ),
        CompositionTemplate(
            kind: .groupTriangleThree,
            category: .coupleGroup,
            title: "Nhóm 3 tam giác",
            tip: "Người giữa cao hơn hoặc lùi sâu hơn, 2 người bên nghiêng vai tạo hình tam giác cân.",
            iconName: "person.3.fill",
            targetPitch: PitchTargetRange(minDegrees: 0, maxDegrees: 10, label: "Ngửa 0°..+10°")
        ),

        // 6. Đồ ăn (3)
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

        // 7. Phong cảnh & Kiến trúc (5)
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
        CompositionTemplate(
            kind: .naturalFrameArch,
            category: .landscape,
            title: "Khung vòm đóng khung",
            tip: "Dùng cổng vòm, tán cây hoặc ô cửa bao quanh chủ thể ở đúng trung tâm khung.",
            iconName: "building.columns",
            targetPitch: PitchTargetRange(minDegrees: -3, maxDegrees: 3, label: "Thẳng 0°")
        ),

        // 8. Ảnh mẫu (1)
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
