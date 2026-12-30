#!/usr/bin/env python3
"""
Local Windows pre-CI structural, contract, and syntax verifier for CamGuideLUT.
Validates project.yml, Assets.xcassets JSON, paid-entitlement absence, Swift
brace/delimiter balance, and per-task interfaces and XCTest coverage before
macOS GitHub Actions runs full `xcodebuild test` + `.ipa` build.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

FORBIDDEN_ENTITLEMENT_PATTERNS = [
    "aps-environment",
    "com.apple.developer.icloud",
    "com.apple.security.application-groups",
    "CODE_SIGN_ENTITLEMENTS",
]


def strip_swift_comments_and_strings(source: str) -> str:
    """Strip Swift line/block comments and string literals for accurate brace balance check."""
    out: list[str] = []
    i = 0
    n = len(source)
    while i < n:
        if source.startswith("//", i):
            nl = source.find("\n", i)
            if nl == -1:
                break
            out.append("\n")
            i = nl + 1
        elif source.startswith("/*", i):
            depth = 1
            i += 2
            while i < n and depth > 0:
                if source.startswith("/*", i):
                    depth += 1
                    i += 2
                elif source.startswith("*/", i):
                    depth -= 1
                    i += 2
                else:
                    if source[i] == "\n":
                        out.append("\n")
                    i += 1
        elif source.startswith('"""', i):
            i += 3
            while i < n and not source.startswith('"""', i):
                if source[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if source[i] == "\n":
                    out.append("\n")
                i += 1
            i += 3
        elif source[i] == '"':
            i += 1
            while i < n and source[i] != '"':
                if source[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                i += 1
            i += 1
        else:
            out.append(source[i])
            i += 1
    return "".join(out)


def check_swift_balance(rel_path: str, errors: list[str]) -> str:
    path = ROOT / rel_path
    if not path.is_file():
        errors.append(f"Missing required file: {rel_path}")
        return ""
    text = path.read_text(encoding="utf-8")
    cleaned = strip_swift_comments_and_strings(text)
    pairs = {"(": ")", "[": "]", "{": "}"}
    closing = {v: k for k, v in pairs.items()}
    stack: list[tuple[str, int]] = []
    line_no = 1
    for ch in cleaned:
        if ch == "\n":
            line_no += 1
        elif ch in pairs:
            stack.append((ch, line_no))
        elif ch in closing:
            if not stack or stack[-1][0] != closing[ch]:
                errors.append(f"{rel_path}:{line_no}: Unmatched delimiter '{ch}'")
                return text
            stack.pop()
    if stack:
        opener, ln = stack[-1]
        errors.append(f"{rel_path}:{ln}: Unclosed delimiter '{opener}'")
    return text


def require_substrings(rel_path: str, text: str, substrings: list[str], errors: list[str]) -> None:
    if not text:
        return
    for sub in substrings:
        if sub not in text:
            errors.append(f"{rel_path}: Missing expected symbol/contract '{sub}'")


def check_no_paid_entitlements(errors: list[str]) -> None:
    for ent in ROOT.rglob("*.entitlements"):
        if ".superpowers" in ent.parts:
            continue
        errors.append(f"Forbidden .entitlements file found (breaks free Apple ID sideload): {ent.relative_to(ROOT)}")
    proj = ROOT / "project.yml"
    if proj.is_file():
        txt = proj.read_text(encoding="utf-8")
        for pat in FORBIDDEN_ENTITLEMENT_PATTERNS:
            if pat in txt:
                errors.append(f"project.yml contains forbidden paid-account capability '{pat}'")


def verify_task_1(errors: list[str]) -> None:
    check_no_paid_entitlements(errors)
    for rel in [".gitignore", "project.yml"]:
        if not (ROOT / rel).is_file():
            errors.append(f"Missing required file: {rel}")

    proj_path = ROOT / "project.yml"
    if proj_path.is_file():
        proj_txt = proj_path.read_text(encoding="utf-8")
        require_substrings(
            "project.yml",
            proj_txt,
            [
                "name: CamGuideLUT",
                'iOS: "16.0"',
                "CamGuideLUTTests:",
                "bundle.unit-test",
                "NSCameraUsageDescription",
                "NSPhotoLibraryAddUsageDescription",
                "NSPhotoLibraryUsageDescription",
                "UIInterfaceOrientationPortrait",
            ],
            errors,
        )

    for json_rel in [
        "Resources/Assets.xcassets/Contents.json",
        "Resources/Assets.xcassets/AccentColor.colorset/Contents.json",
        "Resources/Assets.xcassets/AppIcon.appiconset/Contents.json",
    ]:
        p = ROOT / json_rel
        if not p.is_file():
            errors.append(f"Missing asset catalog file: {json_rel}")
        else:
            try:
                json.loads(p.read_text(encoding="utf-8"))
            except json.JSONDecodeError as exc:
                errors.append(f"Invalid JSON in {json_rel}: {exc}")

    aspect_txt = check_swift_balance("Sources/Models/CameraAspectRatio.swift", errors)
    require_substrings(
        "Sources/Models/CameraAspectRatio.swift",
        aspect_txt,
        [
            "enum CameraAspectRatio",
            'case fourThree = "4:3"',
            'case sixteenNine = "16:9"',
            'case square = "1:1"',
            "var portraitWidthToHeight: CGFloat",
            "func cropRect(for imageExtent: CGRect) -> CGRect",
        ],
        errors,
    )

    settings_txt = check_swift_balance("Sources/App/AppSettings.swift", errors)
    require_substrings(
        "Sources/App/AppSettings.swift",
        settings_txt,
        [
            "final class AppSettings: ObservableObject",
            "saveOriginalCopy",
            "hapticsEnabled",
            "shutterSoundEnabled",
            "selectedAspectRatio",
            "lutIntensity",
        ],
        errors,
    )

    app_txt = check_swift_balance("Sources/App/CamGuideLUTApp.swift", errors)
    require_substrings("Sources/App/CamGuideLUTApp.swift", app_txt, ["@main", "struct CamGuideLUTApp: App"], errors)

    test_txt = check_swift_balance("Tests/CamGuideLUTTests/TemplateAndCropTests.swift", errors)
    require_substrings(
        "Tests/CamGuideLUTTests/TemplateAndCropTests.swift",
        test_txt,
        [
            "testPortraitFourThreeLeavesNativeSensorUncropped",
            "testPortraitSixteenNineCenterCropsWidthIntegrally",
            "testLandscapeSixteenNineOrientsAlongMajorAxis",
            "testSquareCropRespectsNonZeroExtentOrigin",
        ],
        errors,
    )


def verify_task_2(errors: list[str]) -> None:
    math_txt = check_swift_balance("Sources/Motion/AngleMath.swift", errors)
    require_substrings(
        "Sources/Motion/AngleMath.swift",
        math_txt,
        [
            "enum CaptureHoldOrientation",
            "struct GravitySample",
            "struct PitchTargetRange",
            "struct AngleReading",
            "struct HapticGateState",
            "enum AngleMath",
            "static func smooth(",
            "static func evaluate(",
            "static func updateHapticGate(",
        ],
        errors,
    )

    svc_txt = check_swift_balance("Sources/Motion/MotionService.swift", errors)
    require_substrings(
        "Sources/Motion/MotionService.swift",
        svc_txt,
        [
            "final class MotionService: ObservableObject",
            "CMMotionManager",
            "UIImpactFeedbackGenerator",
            "func start()",
            "func stop()",
        ],
        errors,
    )

    test_txt = check_swift_balance("Tests/CamGuideLUTTests/AngleMathTests.swift", errors)
    require_substrings(
        "Tests/CamGuideLUTTests/AngleMathTests.swift",
        test_txt,
        [
            "testBackCameraUprightReadsZeroPitchAndZeroRoll",
            "testBackCameraTiltedUpTenDegreesMatchesFullBodyTarget",
            "testFrontCameraInvertsOpticalZSign",
            "testFlatlayModeEngagesAtNinetyDegreesDown",
            "testLandscapeHoldComputesZeroRollAgainstHorizon",
            "testHapticHysteresisPreventsBoundaryBuzzAndEnforcesCooldown",
        ],
        errors,
    )


def verify_task_3(errors: list[str]) -> None:
    desc_txt = check_swift_balance("Sources/LUT/LUTDescriptor.swift", errors)
    require_substrings(
        "Sources/LUT/LUTDescriptor.swift",
        desc_txt,
        [
            "struct LUTCubeData",
            "var byteData: Data",
            "struct LUTPreset",
            "enum CubeParseError",
        ],
        errors,
    )

    parser_txt = check_swift_balance("Sources/LUT/CubeFileParser.swift", errors)
    require_substrings(
        "Sources/LUT/CubeFileParser.swift",
        parser_txt,
        [
            "enum CubeFileParser",
            "static func parse(",
            "static func resampleTrilinear(",
            "LUT_3D_SIZE",
            "LUT_1D_SIZE",
            "DOMAIN_MIN",
            "DOMAIN_MAX",
        ],
        errors,
    )

    gen_txt = check_swift_balance("Sources/LUT/BuiltInLUTGenerator.swift", errors)
    require_substrings(
        "Sources/LUT/BuiltInLUTGenerator.swift",
        gen_txt,
        [
            "enum BuiltInLUTGenerator",
            "static let presets: [LUTPreset]",
            "static func cubeData(for presetID: String",
            '"Kodak Gold"',
            '"Fuji Classic"',
            '"Tokyo Clean"',
            '"Warm Foodie"',
            '"Velvia Landscape"',
            '"Cinema Teal & Orange"',
            '"Moody Cafe"',
            '"Mono Film B&W"',
        ],
        errors,
    )

    test_txt = check_swift_balance("Tests/CamGuideLUTTests/CubeFileParserTests.swift", errors)
    require_substrings(
        "Tests/CamGuideLUTTests/CubeFileParserTests.swift",
        test_txt,
        [
            "testParsesValidCubeWithCRLFCommentsAndDomain",
            "testResamplesSixtyFiveCubedResolveLUTDownToSixtyFourPreservingIdentity",
            "testRejects1DOnlyAndTruncatedCubeWithVietnameseErrors",
            "testBuiltInLUTGeneratorProducesAllNineSpecPresetsWithinValidColorBounds",
        ],
        errors,
    )


def verify_task_4(errors: list[str]) -> None:
    eng_txt = check_swift_balance("Sources/LUT/LUTEngine.swift", errors)
    require_substrings(
        "Sources/LUT/LUTEngine.swift",
        eng_txt,
        [
            "final class LUTEngine",
            "let ciContext: CIContext",
            "CIColorCubeWithColorSpace",
            "func apply(to image: CIImage, cube: LUTCubeData?, intensity: Float) -> CIImage",
            "func renderThumbnail(",
        ],
        errors,
    )

    store_txt = check_swift_balance("Sources/LUT/CustomLUTStore.swift", errors)
    require_substrings(
        "Sources/LUT/CustomLUTStore.swift",
        store_txt,
        [
            "final class CustomLUTStore: ObservableObject",
            "var customPresets: [LUTPreset]",
            "var allPresets: [LUTPreset]",
            "func cubeData(for presetID: String) -> LUTCubeData?",
            "func importCubeFile(from url: URL) throws -> LUTPreset",
            "func renamePreset(id: String, newName: String)",
            "func deletePreset(id: String)",
            "startAccessingSecurityScopedResource",
        ],
        errors,
    )

    test_txt = check_swift_balance("Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift", errors)
    require_substrings(
        "Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift",
        test_txt,
        [
            "testIntensityZeroReturnsUnmodifiedPixelAndMidpointBlendsLinearly",
            "testCustomLUTStorePersistsAcrossReloadAndDeduplicatesNames",
        ],
        errors,
    )


def verify_task_5(errors: list[str]) -> None:
    cat_txt = check_swift_balance("Sources/Templates/CompositionTemplate.swift", errors)
    require_substrings(
        "Sources/Templates/CompositionTemplate.swift",
        cat_txt,
        [
            "enum TemplateCategory",
            "enum TemplateKind",
            "struct CompositionTemplate",
            "enum TemplateCatalog",
            "ruleOfThirds",
            "phiGrid",
            "fibonacciSpiral",
            "centerCrossDiagonal",
            "fullBodyHack",
            "halfBody",
            "headshot",
            "sittingCafe",
            "couple",
            "flatlayTable",
            "food45Degree",
            "drinkCup",
            "horizonLowerThird",
            "horizonUpperThird",
            "leadingLinesCenter",
            "architectureSymmetry",
            "ghostImage",
        ],
        errors,
    )

    ov_txt = check_swift_balance("Sources/Templates/TemplateOverlayView.swift", errors)
    require_substrings(
        "Sources/Templates/TemplateOverlayView.swift",
        ov_txt,
        [
            "struct TemplateOverlayView: View",
            "Canvas",
            "allowsHitTesting(false)",
            "spiralQuarterTurns",
            "isMirrored",
        ],
        errors,
    )

    test_txt = check_swift_balance("Tests/CamGuideLUTTests/TemplateAndCropTests.swift", errors)
    require_substrings(
        "Tests/CamGuideLUTTests/TemplateAndCropTests.swift",
        test_txt,
        ["testTemplateCatalogCoversAllFiveCategoriesAndSpecTargetAngles"],
        errors,
    )


def verify_task_6(errors: list[str]) -> None:
    cfg_txt = check_swift_balance("Sources/Camera/CameraConfiguration.swift", errors)
    require_substrings(
        "Sources/Camera/CameraConfiguration.swift",
        cfg_txt,
        [
            "struct LensOption",
            "enum CameraConfiguration",
            "static func clampedQualityPrioritization(",
            "static func lensOptions(",
            "static func exifOrientation(",
        ],
        errors,
    )

    mtl_txt = check_swift_balance("Sources/Camera/MetalCameraPreviewView.swift", errors)
    require_substrings(
        "Sources/Camera/MetalCameraPreviewView.swift",
        mtl_txt,
        [
            "final class MetalCameraRenderTarget",
            "struct MetalCameraPreviewView: UIViewRepresentable",
            "MTKView",
        ],
        errors,
    )

    proc_txt = check_swift_balance("Sources/Camera/PhotoCaptureProcessor.swift", errors)
    require_substrings(
        "Sources/Camera/PhotoCaptureProcessor.swift",
        proc_txt,
        [
            "AVCapturePhotoCaptureDelegate",
            "PHPhotoLibrary",
            "cropRect(for:",
        ],
        errors,
    )

    cam_txt = check_swift_balance("Sources/Camera/CameraService.swift", errors)
    require_substrings(
        "Sources/Camera/CameraService.swift",
        cam_txt,
        [
            "final class CameraService: NSObject, ObservableObject",
            "AVCaptureSession",
            ".photo",
            "func requestAccessAndStart()",
            "func stopSession()",
            "func toggleCameraPosition()",
            "func selectLens(",
            "func setPinchZoom(",
            "func focusAndExpose(",
            "func setExposureBias(",
            "func updateLiveLUT(",
            "func triggerCapture(",
        ],
        errors,
    )

    test_txt = check_swift_balance("Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift", errors)
    require_substrings(
        "Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift",
        test_txt,
        [
            "testClampedQualityPrioritizationNeverExceedsDeviceMaximum",
            "testLensOptionsMapsTripleDualWideAndSingleCameraZoomFactors",
        ],
        errors,
    )


def verify_task_7(errors: list[str]) -> None:
    ang_txt = check_swift_balance("Sources/Views/AngleIndicatorViews.swift", errors)
    require_substrings(
        "Sources/Views/AngleIndicatorViews.swift",
        ang_txt,
        [
            "struct LiveAnglePillView: View",
            "struct HorizonLevelOverlayView: View",
            "struct FlatlayCrosshairView: View",
        ],
        errors,
    )

    tpl_txt = check_swift_balance("Sources/Views/TemplateDrawerView.swift", errors)
    require_substrings(
        "Sources/Views/TemplateDrawerView.swift",
        tpl_txt,
        [
            "struct TemplateDrawerView: View",
            "struct FloatingTemplateControlsView: View",
            "PhotosPicker",
        ],
        errors,
    )

    lut_txt = check_swift_balance("Sources/Views/LUTDrawerView.swift", errors)
    require_substrings(
        "Sources/Views/LUTDrawerView.swift",
        lut_txt,
        [
            "struct LUTDrawerView: View",
            "fileImporter",
            "Nhập .cube",
        ],
        errors,
    )

    cam_ui_txt = check_swift_balance("Sources/Views/CameraScreenView.swift", errors)
    require_substrings(
        "Sources/Views/CameraScreenView.swift",
        cam_ui_txt,
        [
            "struct CameraScreenView: View",
            "MetalCameraPreviewView",
            "TemplateOverlayView",
            "LiveAnglePillView",
            "HorizonLevelOverlayView",
            "FlatlayCrosshairView",
            "TemplateDrawerView",
            "LUTDrawerView",
            "openSettingsURLString",
        ],
        errors,
    )

    app_txt = check_swift_balance("Sources/App/CamGuideLUTApp.swift", errors)
    require_substrings("Sources/App/CamGuideLUTApp.swift", app_txt, ["CameraScreenView()"], errors)

    wf_rel = ".github/workflows/build-ios-ipa.yml"
    wf_path = ROOT / wf_rel
    if not wf_path.is_file():
        errors.append(f"Missing required file: {wf_rel}")
    else:
        wf_txt = wf_path.read_text(encoding="utf-8")
        require_substrings(
            wf_rel,
            wf_txt,
            [
                "macos-",
                "workflow_dispatch",
                "xcodegen generate",
                "xcodebuild test",
                "xcodebuild build",
                "CODE_SIGNING_REQUIRED=NO",
                "CODE_SIGNING_ALLOWED=NO",
                "Payload",
                "CamGuideLUT.ipa",
                "actions/upload-artifact@v4",
            ],
            errors,
        )

    guide_rel = "HUONG_DAN_CAI_IPA.md"
    guide_path = ROOT / guide_rel
    if not guide_path.is_file():
        errors.append(f"Missing required file: {guide_rel}")
    else:
        guide_txt = guide_path.read_text(encoding="utf-8")
        require_substrings(
            guide_rel,
            guide_txt,
            ["GitHub", "CamGuideLUT.ipa", "Sideloadly", "SideStore"],
            errors,
        )


IOS17_ONLY_SYMBOLS = [
    '"road.lanes"',
    '"photo.badge.plus"',
    '"bolt.badge.automatic.fill"',
    '"figure.seated.side.right"',
]


def verify_task_8(errors: list[str]) -> None:
    """Whole-branch review regression checks (Critical & Important fixes)."""
    # 1. Explicit `import Combine` in every file declaring ObservableObject / @Published
    for rel in [
        "Sources/App/AppSettings.swift",
        "Sources/Motion/MotionService.swift",
        "Sources/LUT/CustomLUTStore.swift",
        "Sources/Camera/CameraService.swift",
    ]:
        txt = check_swift_balance(rel, errors)
        require_substrings(rel, txt, ["import Combine"], errors)

    # 2 & 3 & 9. CameraService iOS 18 property name, mirroring guard, safe input switch, subject-area observer
    cam_txt = check_swift_balance("Sources/Camera/CameraService.swift", errors)
    if "isShutterSoundSuppressed" in cam_txt:
        errors.append("Sources/Camera/CameraService.swift: Invalid property 'isShutterSoundSuppressed' (must be 'isShutterSoundSuppressionEnabled')")
    require_substrings(
        "Sources/Camera/CameraService.swift",
        cam_txt,
        [
            "isShutterSoundSuppressionEnabled",
            "photoConnection.automaticallyAdjustsVideoMirroring = false",
            "AVCaptureDeviceSubjectAreaDidChange",
            "session.outputs.contains(photoOutput)",
        ],
        errors,
    )

    # 4. Generated Info.plists placed in Config/ outside sources:
    proj_txt = (ROOT / "project.yml").read_text(encoding="utf-8")
    if "Resources/GeneratedInfo.plist" in proj_txt or "Tests/CamGuideLUTTests/GeneratedTestInfo.plist" in proj_txt:
        errors.append("project.yml: Generated Info.plist still resides inside a sources directory")
    require_substrings(
        "project.yml",
        proj_txt,
        ["Config/GeneratedInfo.plist", "Config/GeneratedTestInfo.plist"],
        errors,
    )

    # 5. Zero iOS 17-only SF Symbols on iOS 16 deployment target
    for swift_file in (ROOT / "Sources").rglob("*.swift"):
        stxt = swift_file.read_text(encoding="utf-8")
        for sym in IOS17_ONLY_SYMBOLS:
            if sym in stxt:
                errors.append(f"{swift_file.relative_to(ROOT)}: Uses iOS 17+ SF Symbol {sym} on iOS 16 target")

    # 6. .cube parser BOM, normalized CRLF line counting, and hybrid 1D+3D guard
    parser_txt = check_swift_balance("Sources/LUT/CubeFileParser.swift", errors)
    require_substrings(
        "Sources/LUT/CubeFileParser.swift",
        parser_txt,
        ["\\u{FEFF}", '\\r\\n'],
        errors,
    )

    # 7. Async .cube import with NSFileCoordinator
    store_txt = check_swift_balance("Sources/LUT/CustomLUTStore.swift", errors)
    require_substrings(
        "Sources/LUT/CustomLUTStore.swift",
        store_txt,
        ["NSFileCoordinator", "importCubeFileAsync"],
        errors,
    )

    # 8. EXIF preservation via CGImageDestination in PhotoCaptureProcessor
    proc_txt = check_swift_balance("Sources/Camera/PhotoCaptureProcessor.swift", errors)
    require_substrings(
        "Sources/Camera/PhotoCaptureProcessor.swift",
        proc_txt,
        ["import ImageIO", "CGImageDestinationCreateWithData", "encodeJPEGPreservingMetadata"],
        errors,
    )

    # 10. Retina 1.0x scale fix in LUTEngine swatch cache
    eng_txt = check_swift_balance("Sources/LUT/LUTEngine.swift", errors)
    require_substrings(
        "Sources/LUT/LUTEngine.swift",
        eng_txt,
        ["UIGraphicsImageRendererFormat", "format.scale = 1.0"],
        errors,
    )

    # 11, 12, 13, 18. Recent photo delete + Ghost clear + EV drag guard + Landscape horizon rotation + non-MainActor Metal draw safety
    mtl_txt = check_swift_balance("Sources/Camera/MetalCameraPreviewView.swift", errors)
    if "UIApplication.shared" in mtl_txt:
        errors.append("Sources/Camera/MetalCameraPreviewView.swift: Accesses @MainActor UIApplication.shared inside Metal render target")
    require_substrings("Sources/Camera/MetalCameraPreviewView.swift", mtl_txt, ["func setActive("], errors)

    ang_ui = check_swift_balance("Sources/Views/AngleIndicatorViews.swift", errors)
    require_substrings("Sources/Views/AngleIndicatorViews.swift", ang_ui, ["minimumScaleFactor", "holdOrientation"], errors)

    tpl_ui = check_swift_balance("Sources/Views/TemplateDrawerView.swift", errors)
    require_substrings("Sources/Views/TemplateDrawerView.swift", tpl_ui, ["Xóa ảnh mẫu"], errors)

    cam_ui = check_swift_balance("Sources/Views/CameraScreenView.swift", errors)
    require_substrings("Sources/Views/CameraScreenView.swift", cam_ui, ["deleteLastCapturedPhoto", "isAdjustingEV"], errors)


TASK_VERIFIERS = {
    1: verify_task_1,
    2: verify_task_2,
    3: verify_task_3,
    4: verify_task_4,
    5: verify_task_5,
    6: verify_task_6,
    7: verify_task_7,
    8: verify_task_8,
}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--task", type=int, choices=range(1, 8))
    parser.add_argument("--all", action="store_true")
    args = parser.parse_args()

    tasks = sorted(TASK_VERIFIERS.keys()) if args.all else ([args.task] if args.task else [])
    if not tasks:
        parser.error("Specify --task <1..7> or --all")

    all_errors: list[str] = []
    for t in tasks:
        verifier = TASK_VERIFIERS.get(t)
        if verifier is None:
            all_errors.append(f"Task {t} verifier not yet registered")
            continue
        t_errors: list[str] = []
        verifier(t_errors)
        if t_errors:
            for e in t_errors:
                print(f"FAIL [Task {t}]: {e}")
            all_errors.extend(t_errors)
        else:
            print(f"PASS [Task {t}]")

    if all_errors:
        return 1
    if args.all:
        print(f"ALL {len(tasks)} TASKS VERIFIED PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
