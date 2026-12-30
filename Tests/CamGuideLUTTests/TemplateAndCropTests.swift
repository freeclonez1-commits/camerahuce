import XCTest
@testable import CamGuideLUT

final class TemplateAndCropTests: XCTestCase {
    func testPortraitFourThreeLeavesNativeSensorUncropped() {
        let extent = CGRect(x: 0, y: 0, width: 3024, height: 4032)
        let crop = CameraAspectRatio.fourThree.cropRect(for: extent)
        XCTAssertEqual(crop, extent)
    }

    func testPortraitSixteenNineCenterCropsWidthIntegrally() {
        let extent = CGRect(x: 0, y: 0, width: 3024, height: 4032)
        let crop = CameraAspectRatio.sixteenNine.cropRect(for: extent)
        XCTAssertEqual(crop.height, 4032)
        XCTAssertEqual(crop.width, 2268)
        XCTAssertEqual(crop.origin.x, 378)
        XCTAssertTrue(extent.contains(crop))
    }

    func testLandscapeSixteenNineOrientsAlongMajorAxis() {
        let extent = CGRect(x: 0, y: 0, width: 4032, height: 3024)
        let crop = CameraAspectRatio.sixteenNine.cropRect(for: extent)
        XCTAssertEqual(crop.width, 4032)
        XCTAssertEqual(crop.height, 2268)
        XCTAssertEqual(crop.origin.y, 378)
        XCTAssertTrue(extent.contains(crop))
    }

    func testSquareCropRespectsNonZeroExtentOrigin() {
        let extent = CGRect(x: 10, y: 20, width: 3024, height: 4032)
        let crop = CameraAspectRatio.square.cropRect(for: extent)
        XCTAssertEqual(crop.width, 3024)
        XCTAssertEqual(crop.height, 3024)
        XCTAssertEqual(crop.origin.x, 10)
        XCTAssertEqual(crop.origin.y, 524)
    }

    func testTemplateCatalogCoversAllFiveCategoriesAndSpecTargetAngles() {
        XCTAssertEqual(TemplateCategory.allCases.map(\.title), ["Lưới", "Chân dung", "Đồ ăn", "Phong cảnh", "Ảnh mẫu"])
        XCTAssertEqual(TemplateCatalog.templates(in: .grids).count, 4)
        XCTAssertEqual(TemplateCatalog.templates(in: .portrait).count, 5)
        XCTAssertEqual(TemplateCatalog.templates(in: .food).count, 3)
        XCTAssertEqual(TemplateCatalog.templates(in: .landscape).count, 4)

        let fullBody = TemplateCatalog.all.first { $0.kind == .fullBodyHack }
        XCTAssertEqual(fullBody?.targetPitch, PitchTargetRange(minDegrees: 6, maxDegrees: 14, label: "Ngửa +6°..+14°"))

        let flatlay = TemplateCatalog.all.first { $0.kind == .flatlayTable }
        XCTAssertEqual(flatlay?.targetPitch, PitchTargetRange(minDegrees: -90, maxDegrees: -87, label: "Phẳng 90°"))

        let food45 = TemplateCatalog.all.first { $0.kind == .food45Degree }
        XCTAssertEqual(food45?.targetPitch, PitchTargetRange(minDegrees: -52, maxDegrees: -38, label: "Cúi 45°"))

        let arch = TemplateCatalog.all.first { $0.kind == .architectureSymmetry }
        XCTAssertEqual(arch?.targetPitch, PitchTargetRange(minDegrees: -3, maxDegrees: 3, label: "Thẳng 0°"))

        let spiral = TemplateCatalog.all.first { $0.kind == .fibonacciSpiral }
        XCTAssertTrue(spiral?.supportsCornerRotation == true)
    }
}
