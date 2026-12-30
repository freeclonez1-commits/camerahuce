# Cam Guide & Live LUT (iOS) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native SwiftUI iOS camera app (`CamGuideLUT`) with multi-genre composition template overlays (plus custom Ghost Overlay), real-time 60Hz `CoreMotion` degree-level angle guidance, GPU-accelerated live `.cube` 3D LUT preview & full-resolution photo grading, and an automated GitHub Actions pipeline producing an unsigned `.ipa` for free-Apple-ID sideloading from Windows.

**Architecture:** `XcodeGen` (`project.yml`) defines a pure-Swift iOS 16+ app target (`CamGuideLUT`) and unit-test target (`CamGuideLUTTests`) with zero third-party packages and zero paid entitlements. `AVCaptureSession` (`.photo` preset) streams frames through a thread-safe CoreImage `CIColorCubeWithColorSpace` `LUTEngine` into a Metal-backed `MTKView` while `AVCapturePhotoOutput` grades and crops full-resolution stills; `CMMotionManager` feeds pure gravity-vector angle & hysteresis math at 60Hz; SwiftUI renders vector composition templates, Ghost overlays, and collapsible bottom drawers. Because development runs on Windows without local Xcode, each task verifies locally via `python scripts/verify_project.py` and runs full `XCTest` + unsigned `arm64` `.ipa` packaging on GitHub Actions (`macos-14`).

**Tech Stack:** Swift 5.9+, SwiftUI, AVFoundation, CoreImage, Metal / MetalKit, CoreMotion, Photos / PhotosUI, UniformTypeIdentifiers, XCTest, XcodeGen, GitHub Actions (`macos-14`), Python 3.12 (local Windows structural verifier).

**Spec:** `docs/superpowers/specs/2026-12-30-ios-composition-lut-camera-design.md`

## Global Constraints

- Minimum deployment target: `iOS 16.0`, architecture `arm64` (`iphoneos`), UI shell locked to `Portrait` (`UISupportedInterfaceOrientations = [UIInterfaceOrientationPortrait]`).
- Zero paid Apple Developer entitlements: NO `.entitlements` file with Push Notifications, iCloud/CloudKit, or App Groups; only `Info.plist` keys `NSCameraUsageDescription`, `NSPhotoLibraryAddUsageDescription`, and `NSPhotoLibraryUsageDescription`.
- Camera pipeline uses `AVCaptureSession.Preset.photo` and clamps `photoQualityPrioritization` to `photoOutput.maxPhotoQualityPrioritization`.
- Never burn composition guides, Ghost overlays, or degree HUD text into saved photos; saved photos contain only the sensor image (cropped to selected `4:3`, `16:9`, or `1:1` ratio) with active LUT & intensity applied (plus optional un-graded original copy).
- `CIColorCubeWithColorSpace` hardware limit: `inputCubeDimension <= 64` in `CGColorSpace.sRGB`; imported `.cube` files with `LUT_3D_SIZE > 64` (e.g., `65`) must be trilinearly resampled to `64`.
- Custom `.cube` imports must persist under `Documents/CustomLUTs/` so 7-day SideStore/AltStore/Sideloadly re-signing preserves user LUTs.
- All user-facing UI labels, template titles, tips, and error messages must be in natural Vietnamese as specified in the design doc.

## Review Focus

1. **DaVinci Resolve / Windows `.cube` files (`LUT_3D_SIZE 65`, `\r\n` CRLF, `DOMAIN_MIN`/`DOMAIN_MAX`, or 1D/truncated files):** Parser normalizes CRLF and domain bounds, resamples `65³` down to `64³` without losing identity mapping, and throws a localized Vietnamese `CubeParseError` on 1D-only or truncated files rather than crashing or rendering black frames (tested in Task 3).
2. **Front (selfie) camera vs. back camera & horizontal (`Landscape Left/Right`) phone hold during angle guidance:** Optical pitch inverts `gz` on front camera (`opticalZ = isFrontCamera ? -gz : gz`) so tilting the active lens upward is always `+Pitch`, and `rollDegrees` computes `0°` against the horizon in both portrait and landscape holds (tested in Task 2).
3. **Importing `.cube` files from iOS Files / iCloud Drive with duplicate names or across app restarts:** `CustomLUTStore` handles security-scoped URLs, deduplicates filenames/IDs without clobbering existing custom LUTs, and reloads binary `.lutcache` entries from disk on cold start (tested in Task 4).
4. **Center-cropping full-resolution sensor images across portrait (`3024×4032`) and landscape (`4032×3024`) post-EXIF extents:** `CameraAspectRatio.cropRect(for:)` orients the target aspect ratio to the image's major axis and produces integral pixel coordinates completely inside `imageExtent` (tested in Task 1).
5. **Single-lens / dual-lens iPhone models & `maxPhotoQualityPrioritization` hardware caps:** Camera configuration helpers clamp requested `.quality` prioritization down to `maxSupported` without throwing and expose seamless `0.5x / 1x / 2x` zoom factors gracefully even when ultra-wide or telephoto hardware is absent (tested in Task 6).

---

## Planned File Map

- `.gitignore` — Ignore `.xcodeproj`, `build/`, `DerivedData/`, `Payload/`, `*.ipa`, `.DS_Store`, `__pycache__/`.
- `project.yml` — `XcodeGen` spec for `CamGuideLUT` app target and `CamGuideLUTTests` unit-test target.
- `scripts/verify_project.py` — Windows pre-CI verifier checking `project.yml`, workflow YAML, paid-entitlement absence, and per-task Swift files/interfaces.
- `Resources/Assets.xcassets/` — `Contents.json`, `AccentColor.colorset/Contents.json` (`#34C759`), `AppIcon.appiconset/Contents.json`.
- `Sources/App/CamGuideLUTApp.swift` — `@main` app entry launching `CameraScreenView`.
- `Sources/App/AppSettings.swift` — Persistent user toggles (`saveOriginalCopy`, `hapticsEnabled`, `shutterSoundEnabled`, `selectedAspectRatio`, `defaultLUTIntensity`).
- `Sources/Models/CameraAspectRatio.swift` — `4:3`, `16:9`, `1:1` ratio math and orientation-aware integral `cropRect(for:)`.
- `Sources/Motion/AngleMath.swift` — Pure gravity-to-pitch/roll math, flatlay dual-crosshair offset, low-pass smoothing, and haptic hysteresis gate.
- `Sources/Motion/MotionService.swift` — `60Hz` `CMMotionManager` publisher + `UIImpactFeedbackGenerator(style: .light)`.
- `Sources/LUT/LUTDescriptor.swift` — `LUTCubeData`, `LUTPreset`, `CubeParseError`.
- `Sources/LUT/CubeFileParser.swift` — `.cube` text parser + `>64` trilinear resampler to `64³`.
- `Sources/LUT/BuiltInLUTGenerator.swift` — Deterministic `33³` generator for the 9 built-in presets.
- `Sources/LUT/LUTEngine.swift` — Thread-safe CoreImage `CIColorCubeWithColorSpace` + intensity blend + preview thumbnail renderer.
- `Sources/LUT/CustomLUTStore.swift` — `Documents/CustomLUTs/` importer, binary `.lutcache` serializer, rename/delete manager.
- `Sources/Templates/CompositionTemplate.swift` — `TemplateCategory`, `CompositionTemplate`, and `TemplateCatalog` (15 built-in vector guides + Ghost mode).
- `Sources/Templates/TemplateOverlayView.swift` — SwiftUI vector `Canvas` shapes (halo + crisp stroke, opacity, mirror, 4-corner Fibonacci rotation) + `GhostOverlayView`.
- `Sources/Camera/CameraConfiguration.swift` — Pure testable lens-factor discovery, zoom clamping, capture EXIF orientation mapping, and quality prioritization clamping.
- `Sources/Camera/MetalCameraPreviewView.swift` — `MTKView` `UIViewRepresentable` live GPU preview with tap-to-focus & pinch-to-zoom gestures.
- `Sources/Camera/PhotoCaptureProcessor.swift` — Full-resolution `AVCapturePhotoCaptureDelegate` applying `LUTEngine`, `CameraAspectRatio` crop, JPEG `0.95` export, and `PHPhotoLibrary` save.
- `Sources/Camera/CameraService.swift` — `AVCaptureSession` (`.photo`) controller, lens switching, flash, EV bias, countdown timer, and video-to-Metal pipeline.
- `Sources/Views/AngleIndicatorViews.swift` — `LiveAnglePillView`, `HorizonLevelOverlayView`, `FlatlayCrosshairView`.
- `Sources/Views/TemplateDrawerView.swift` — 5-tab template drawer, Ghost `PhotosPicker`, and floating opacity/flip controls.
- `Sources/Views/LUTDrawerView.swift` — Intensity slider (`0%–100%`), live-graded preset strip, `.fileImporter` for `.cube`, rename/delete menu.
- `Sources/Views/CameraScreenView.swift` — Full Viewfinder-First screen, Top Bar, Quick Settings sheet, recent-photo viewer sheet, and camera permission prompt.
- `Tests/CamGuideLUTTests/TemplateAndCropTests.swift` — Unit tests for aspect cropping and template catalog invariants.
- `Tests/CamGuideLUTTests/AngleMathTests.swift` — Unit tests for pitch/roll, front-cam sign, landscape hold, flatlay threshold, and haptic hysteresis.
- `Tests/CamGuideLUTTests/CubeFileParserTests.swift` — Unit tests for `.cube` parsing, CRLF/domains, `65³ -> 64³` resampling, and built-in presets.
- `Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift` — Unit tests for CoreImage LUT blending, custom `.cube` persistence, and camera config helpers.
- `.github/workflows/build-ios-ipa.yml` — macOS CI running `xcodegen`, `xcodebuild test`, unsigned Release build, and `.ipa` artifact upload.
- `HUONG_DAN_CAI_IPA.md` — Vietnamese sideloading guide (GitHub Actions -> SideStore / AltStore / Sideloadly on Windows).

---

### Task 1: Project Scaffold (`XcodeGen`), Local Verifier, App Settings & Aspect-Ratio Crop Geometry

**Files:**
- Create: `.gitignore`
- Create: `project.yml`
- Create: `scripts/verify_project.py`
- Create: `Resources/Assets.xcassets/Contents.json`
- Create: `Resources/Assets.xcassets/AccentColor.colorset/Contents.json`
- Create: `Resources/Assets.xcassets/AppIcon.appiconset/Contents.json`
- Create: `Sources/Models/CameraAspectRatio.swift`
- Create: `Sources/App/AppSettings.swift`
- Create: `Sources/App/CamGuideLUTApp.swift`
- Create: `Tests/CamGuideLUTTests/TemplateAndCropTests.swift`

**Interfaces:**
- Consumes: Foundation, CoreGraphics, SwiftUI
- Produces:
  - `enum CameraAspectRatio: String, CaseIterable, Codable, Identifiable` cases `.fourThree = "4:3"`, `.sixteenNine = "16:9"`, `.square = "1:1"`
  - `CameraAspectRatio.portraitWidthToHeight: CGFloat` (`3/4`, `9/16`, `1.0`)
  - `CameraAspectRatio.cropRect(for imageExtent: CGRect) -> CGRect`
  - `@MainActor final class AppSettings: ObservableObject` (`saveOriginalCopy: Bool`, `hapticsEnabled: Bool`, `shutterSoundEnabled: Bool`, `selectedAspectRatio: CameraAspectRatio`, `lutIntensity: Double` default `0.80`)

- [ ] **Step 1: Initialize git repository (if needed) and write `Tests/CamGuideLUTTests/TemplateAndCropTests.swift` + `scripts/verify_project.py`**

Initialize git if `.git` does not exist. Write `Tests/CamGuideLUTTests/TemplateAndCropTests.swift` testing `CameraAspectRatio.cropRect(for:)` across portrait (`3024×4032`), landscape (`4032×3024`), and non-zero-origin `CIImage` extents:

```swift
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
}
```

Write `scripts/verify_project.py` (using Python stdlib) accepting `--task <1..7>` that checks required files exist, balanced Swift braces, `project.yml` target/deployment/Info.plist keys, absence of `.entitlements` or paid capabilities (`aps-environment`, `com.apple.developer.icloud`), and expected exported Swift symbols per task.

- [ ] **Step 2: Run verifier for Task 1 to confirm failure before implementation**

Run: `python scripts/verify_project.py --task 1`
Expected: FAIL reporting missing `project.yml`, `Sources/Models/CameraAspectRatio.swift`, and `Sources/App/AppSettings.swift`.

- [ ] **Step 3: Create `.gitignore`, `project.yml`, `Resources/Assets.xcassets`, `CameraAspectRatio.swift`, `AppSettings.swift`, and placeholder `CamGuideLUTApp.swift`**

In `project.yml`:
- Project `CamGuideLUT`, `deploymentTarget.iOS: "16.0"`, `SWIFT_VERSION: "5.9"`.
- Target `CamGuideLUT` (`type: application`, `platform: iOS`, `sources: [Sources, Resources]`), `PRODUCT_BUNDLE_IDENTIFIER: com.personal.camguidelut`, Info.plist properties generated with `UISupportedInterfaceOrientations: [UIInterfaceOrientationPortrait]`, `UIStatusBarHidden: true`, `NSCameraUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NSPhotoLibraryUsageDescription` in Vietnamese, `CODE_SIGNING_ALLOWED: NO` under Release config overrides when unsigned.
- Target `CamGuideLUTTests` (`type: bundle.unit-test`, `platform: iOS`, `sources: [Tests/CamGuideLUTTests]`, dependency `target: CamGuideLUT`).

In `CameraAspectRatio.cropRect(for:)`: determine whether `imageExtent.width >= imageExtent.height` (landscape: target `width/height = 1 / portraitWidthToHeight`) or portrait (`width/height = portraitWidthToHeight`), center-crop inside `imageExtent`, round `origin` and dimensions to integral pixels (`floor`), and clamp inside `imageExtent`.

In `AppSettings`: store values in `UserDefaults` (accepting an injected `UserDefaults = .standard` in `init(defaults:)` for deterministic unit testing), defaulting `lutIntensity = 0.80`, `hapticsEnabled = true`, `saveOriginalCopy = false`, `shutterSoundEnabled = true`, `selectedAspectRatio = .fourThree`.

- [ ] **Step 4: Run verification**

Run: `python scripts/verify_project.py --task 1`
Expected: `PASS [Task 1]` (and on macOS CI: `xcodebuild test -scheme CamGuideLUT -destination "platform=iOS Simulator,name=iPhone 15"` -> PASS).

- [ ] **Step 5: Commit**

```powershell
git add .gitignore project.yml scripts/verify_project.py Resources Sources Tests
git commit -m "feat: scaffold XcodeGen project, settings, and aspect-ratio crop math"
```

---

### Task 2: `CoreMotion` 3D Gravity Angle Math, Hysteresis Gate & `MotionService`

**Files:**
- Create: `Sources/Motion/AngleMath.swift`
- Create: `Sources/Motion/MotionService.swift`
- Create: `Tests/CamGuideLUTTests/AngleMathTests.swift`
- Modify: `scripts/verify_project.py`

**Interfaces:**
- Consumes: Foundation, CoreGraphics, CoreMotion, UIKit (`UIImpactFeedbackGenerator`)
- Produces:
  - `enum CaptureHoldOrientation: Equatable, Sendable` (`.portrait`, `.landscapeLeft`, `.landscapeRight`, `.portraitUpsideDown`)
  - `struct GravitySample: Equatable, Sendable` (`x: Double`, `y: Double`, `z: Double`)
  - `struct PitchTargetRange: Equatable, Sendable` (`minDegrees: Double`, `maxDegrees: Double`, `label: String`; `func contains(_ pitch: Double, margin: Double = 0) -> Bool`)
  - `struct AngleReading: Equatable, Sendable` (`pitchDegrees: Double`, `rollDegrees: Double`, `isFlatlayMode: Bool`, `flatlayOffset: CGPoint`, `holdOrientation: CaptureHoldOrientation`, `isRollAligned: Bool`, `isPitchAligned: Bool`, `isFullyAligned: Bool`, `formattedPitchText: String`, `formattedRollText: String`)
  - `struct HapticGateState: Equatable, Sendable` (`isLatchedAligned: Bool`, `lastTriggerTimestamp: TimeInterval?`)
  - `enum AngleMath` with:
    - `static func smooth(previous: GravitySample?, current: GravitySample, alpha: Double = 0.18) -> GravitySample`
    - `static func evaluate(gravity: GravitySample, isFrontCamera: Bool, targetPitch: PitchTargetRange?, isPitchLockEnabled: Bool = true) -> AngleReading`
    - `static func updateHapticGate(state: inout HapticGateState, gravity: GravitySample, isFrontCamera: Bool, targetPitch: PitchTargetRange?, isPitchLockEnabled: Bool, now: TimeInterval) -> Bool`
  - `@MainActor final class MotionService: ObservableObject` (`@Published private(set) var reading: AngleReading`, `@Published var isFrontCamera: Bool`, `@Published var targetPitch: PitchTargetRange?`, `@Published var isPitchLockEnabled: Bool`, `func start()`, `func stop()`)

- [ ] **Step 1: Write failing tests in `Tests/CamGuideLUTTests/AngleMathTests.swift`**

Include tests pinning Spec Section 5.3 and Review Focus #2:
```swift
import XCTest
@testable import CamGuideLUT

final class AngleMathTests: XCTestCase {
    func testBackCameraUprightReadsZeroPitchAndZeroRoll() {
        let reading = AngleMath.evaluate(
            gravity: GravitySample(x: 0, y: -1, z: 0),
            isFrontCamera: false,
            targetPitch: PitchTargetRange(minDegrees: -3, maxDegrees: 3, label: "Thẳng 0°")
        )
        XCTAssertEqual(reading.pitchDegrees, 0, accuracy: 0.05)
        XCTAssertEqual(reading.rollDegrees, 0, accuracy: 0.05)
        XCTAssertFalse(reading.isFlatlayMode)
        XCTAssertTrue(reading.isFullyAligned)
    }

    func testBackCameraTiltedUpTenDegreesMatchesFullBodyTarget() {
        let z = sin(10.0 * .pi / 180.0)
        let y = -cos(10.0 * .pi / 180.0)
        let reading = AngleMath.evaluate(
            gravity: GravitySample(x: 0, y: y, z: z),
            isFrontCamera: false,
            targetPitch: PitchTargetRange(minDegrees: 6, maxDegrees: 14, label: "Ngửa +10°")
        )
        XCTAssertEqual(reading.pitchDegrees, 10.0, accuracy: 0.1)
        XCTAssertTrue(reading.isFullyAligned)
        XCTAssertEqual(reading.formattedPitchText, "Ngửa +10°")
    }

    func testFrontCameraInvertsOpticalZSign() {
        // Selfie camera points along +Z; tilting selfie lens UP tips +Z away from Earth (gz < 0)
        let z = -sin(10.0 * .pi / 180.0)
        let y = -cos(10.0 * .pi / 180.0)
        let reading = AngleMath.evaluate(
            gravity: GravitySample(x: 0, y: y, z: z),
            isFrontCamera: true,
            targetPitch: PitchTargetRange(minDegrees: 6, maxDegrees: 14, label: "Ngửa +10°")
        )
        XCTAssertEqual(reading.pitchDegrees, 10.0, accuracy: 0.1)
        XCTAssertTrue(reading.isFullyAligned)
    }

    func testFlatlayModeEngagesAtNinetyDegreesDown() {
        let reading = AngleMath.evaluate(
            gravity: GravitySample(x: 0.01, y: -0.01, z: -0.9999),
            isFrontCamera: false,
            targetPitch: PitchTargetRange(minDegrees: -90, maxDegrees: -87, label: "Phẳng 90°")
        )
        XCTAssertTrue(reading.isFlatlayMode)
        XCTAssertEqual(reading.pitchDegrees, -89.2, accuracy: 1.0)
        XCTAssertTrue(reading.isFullyAligned)
    }

    func testLandscapeHoldComputesZeroRollAgainstHorizon() {
        // Holding phone horizontally (Landscape Left: right edge down, gx = -1, gy = 0)
        let reading = AngleMath.evaluate(
            gravity: GravitySample(x: -1, y: 0, z: 0),
            isFrontCamera: false,
            targetPitch: nil
        )
        XCTAssertEqual(reading.holdOrientation, .landscapeLeft)
        XCTAssertEqual(reading.rollDegrees, 0, accuracy: 0.05)
        XCTAssertTrue(reading.isRollAligned)
    }

    func testHapticHysteresisPreventsBoundaryBuzzAndEnforcesCooldown() {
        var gate = HapticGateState(isLatchedAligned: false, lastTriggerTimestamp: nil)
        // Enter at 1.2° roll (<= 1.5°) -> fires at t = 10.0
        let gAligned = GravitySample(x: sin(1.2 * .pi / 180), y: -cos(1.2 * .pi / 180), z: 0)
        XCTAssertTrue(AngleMath.updateHapticGate(state: &gate, gravity: gAligned, isFrontCamera: false, targetPitch: nil, isPitchLockEnabled: true, now: 10.0))
        // Drift to 1.9° (between 1.5° and 2.3° exit buffer) and back to 1.0° -> still latched, must NOT fire
        let gBuffer = GravitySample(x: sin(1.9 * .pi / 180), y: -cos(1.9 * .pi / 180), z: 0)
        XCTAssertFalse(AngleMath.updateHapticGate(state: &gate, gravity: gBuffer, isFrontCamera: false, targetPitch: nil, isPitchLockEnabled: true, now: 12.0))
        XCTAssertTrue(gate.isLatchedAligned)
        // Drift outside 2.3° (3.0°) -> unlatches; re-enter within 0.5s (< 1.2s cooldown) -> suppressed; re-enter after 1.3s -> fires
        let gOut = GravitySample(x: sin(3.0 * .pi / 180), y: -cos(3.0 * .pi / 180), z: 0)
        _ = AngleMath.updateHapticGate(state: &gate, gravity: gOut, isFrontCamera: false, targetPitch: nil, isPitchLockEnabled: true, now: 10.4)
        XCTAssertFalse(gate.isLatchedAligned)
        XCTAssertFalse(AngleMath.updateHapticGate(state: &gate, gravity: gAligned, isFrontCamera: false, targetPitch: nil, isPitchLockEnabled: true, now: 10.8))
        _ = AngleMath.updateHapticGate(state: &gate, gravity: gOut, isFrontCamera: false, targetPitch: nil, isPitchLockEnabled: true, now: 11.0)
        XCTAssertTrue(AngleMath.updateHapticGate(state: &gate, gravity: gAligned, isFrontCamera: false, targetPitch: nil, isPitchLockEnabled: true, now: 11.5))
    }
}
```

- [ ] **Step 2: Run verification to confirm failure**

Run: `python scripts/verify_project.py --task 2`
Expected: FAIL reporting missing `Sources/Motion/AngleMath.swift` and `Sources/Motion/MotionService.swift`.

- [ ] **Step 3: Implement `Sources/Motion/AngleMath.swift` and `Sources/Motion/MotionService.swift`**

In `AngleMath`:
- `opticalZ = isFrontCamera ? -gravity.z : gravity.z`; `pitchDegrees = asin(min(max(opticalZ, -1.0), 1.0)) * 180.0 / .pi`.
- `isFlatlayMode = abs(gravity.z) >= 0.88`.
- When `isFlatlayMode`: `flatlayOffset = CGPoint(x: gravity.x, y: -gravity.y)`, `isRollAligned = hypot(gravity.x, gravity.y) <= sin(2.5 * .pi / 180.0)`, `rollDegrees = asin(min(1.0, hypot(gravity.x, gravity.y))) * 180.0 / .pi`.
- When `!isFlatlayMode`: determine dominant `CaptureHoldOrientation` from `(gravity.x, gravity.y)` (`|gy| >= |gx|` -> `.portrait` when `gy <= 0` else `.portraitUpsideDown`; `|gx| > |gy|` -> `.landscapeLeft` when `gx < 0` else `.landscapeRight`), compute signed `rollDegrees` in `-45...45` relative to that dominant axis (`atan2`), and `isRollAligned = abs(rollDegrees) <= 1.5`.
- `formattedPitchText`: `"Phẳng 90°"` when `pitchDegrees <= -87`, `"Thẳng \(Int(pitchDegrees.rounded()))°"` when `abs(pitchDegrees) < 2.5`, `"Ngửa +\(Int(pitchDegrees.rounded()))°"` when `> 0`, `"Cúi \(abs(Int(pitchDegrees.rounded())))°"` when `< 0`.
- Hysteresis gate: enter when `isRollAligned && isPitchAligned`; stay latched until `abs(rollDegrees) > 2.3` (or `hypot(gx, gy) > sin(3.3°)` in flatlay) or pitch exits `targetPitch` expanded by `0.8°` margin; fire haptic only when transitioning `false -> true` with `now - lastTrigger >= 1.2`.

In `MotionService`: configure `CMMotionManager` with `deviceMotionUpdateInterval = 1.0 / 60.0`, smooth samples via `AngleMath.smooth(alpha: 0.18)`, publish `reading` on `@MainActor`, and fire `UIImpactFeedbackGenerator(style: .light)` when `AppSettings.hapticsEnabled && updateHapticGate(...)`.

- [ ] **Step 4: Run verification**

Run: `python scripts/verify_project.py --task 2`
Expected: `PASS [Task 2]`.

- [ ] **Step 5: Commit**

```powershell
git add Sources/Motion Tests/CamGuideLUTTests/AngleMathTests.swift scripts/verify_project.py
git commit -m "feat: add 60Hz CoreMotion angle math, flatlay level, and haptic hysteresis"
```

---

### Task 3: `.cube` 3D LUT Parser (`65³ → 64³` Resampler) & 9 Built-in Film/Cinema Presets

**Files:**
- Create: `Sources/LUT/LUTDescriptor.swift`
- Create: `Sources/LUT/CubeFileParser.swift`
- Create: `Sources/LUT/BuiltInLUTGenerator.swift`
- Create: `Tests/CamGuideLUTTests/CubeFileParserTests.swift`
- Modify: `scripts/verify_project.py`

**Interfaces:**
- Consumes: Foundation
- Produces:
  - `struct LUTCubeData: Equatable, Sendable` (`dimension: Int`, `rgbaFloats: [Float]`, `var byteData: Data`)
  - `struct LUTPreset: Identifiable, Equatable, Codable, Sendable` (`id: String`, `name: String`, `subtitle: String`, `isIdentity: Bool`, `isCustom: Bool`)
  - `enum CubeParseError: LocalizedError, Equatable` (`.unsupported1DLUT`, `.missing3DSize`, `.invalidDimension(Int)`, `.invalidDomain`, `.tripletCountMismatch(expected: Int, actual: Int)`, `.malformedNumber(line: Int)`)
  - `enum CubeFileParser`:
    - `static func parse(contents: String, maxDimension: Int = 64) throws -> (title: String?, cube: LUTCubeData)`
    - `static func resampleTrilinear(cube: LUTCubeData, targetDimension: Int) -> LUTCubeData`
  - `enum BuiltInLUTGenerator`:
    - `static let presets: [LUTPreset]` (9 exact presets from Spec Section 5.4)
    - `static func cubeData(for presetID: String, dimension: Int = 33) -> LUTCubeData?` (`nil` for `"original"` identity preset)

- [ ] **Step 1: Write failing tests in `Tests/CamGuideLUTTests/CubeFileParserTests.swift`**

Pin Spec Section 5.4 and Review Focus #1:
```swift
import XCTest
@testable import CamGuideLUT

final class CubeFileParserTests: XCTestCase {
    func testParsesValidCubeWithCRLFCommentsAndDomain() throws {
        var lines = [
            "# Exported on Windows",
            "TITLE \"Warm Test\"",
            "DOMAIN_MIN 0.0 0.0 0.0",
            "DOMAIN_MAX 1.0 1.0 1.0",
            "LUT_3D_SIZE 2"
        ]
        for b in 0..<2 {
            for g in 0..<2 {
                for r in 0..<2 {
                    lines.append("\(r) \(g) \(b)")
                }
            }
        }
        let raw = lines.joined(separator: "\r\n")
        let parsed = try CubeFileParser.parse(contents: raw)
        XCTAssertEqual(parsed.title, "Warm Test")
        XCTAssertEqual(parsed.cube.dimension, 2)
        XCTAssertEqual(parsed.cube.rgbaFloats.count, 2 * 2 * 2 * 4)
        XCTAssertEqual(parsed.cube.rgbaFloats[3], 1.0)
    }

    func testResamplesSixtyFiveCubedResolveLUTDownToSixtyFourPreservingIdentity() throws {
        var lines = ["TITLE \"Resolve 65\"", "LUT_3D_SIZE 65"]
        lines.reserveCapacity(65 * 65 * 65 + 2)
        for b in 0..<65 {
            let bf = Float(b) / 64.0
            for g in 0..<65 {
                let gf = Float(g) / 64.0
                for r in 0..<65 {
                    let rf = Float(r) / 64.0
                    lines.append("\(rf) \(gf) \(bf)")
                }
            }
        }
        let parsed = try CubeFileParser.parse(contents: lines.joined(separator: "\n"))
        XCTAssertEqual(parsed.cube.dimension, 64)
        // Midpoint and upper corner remain exact identity within 1e-5
        let lastIdx = (64 * 64 * 64 - 1) * 4
        XCTAssertEqual(parsed.cube.rgbaFloats[lastIdx], 1.0, accuracy: 1e-4)
        XCTAssertEqual(parsed.cube.rgbaFloats[lastIdx + 1], 1.0, accuracy: 1e-4)
        XCTAssertEqual(parsed.cube.rgbaFloats[lastIdx + 2], 1.0, accuracy: 1e-4)
    }

    func testRejects1DOnlyAndTruncatedCubeWithVietnameseErrors() {
        XCTAssertThrowsError(try CubeFileParser.parse(contents: "LUT_1D_SIZE 32\n0 0 0")) { error in
            XCTAssertEqual(error as? CubeParseError, .unsupported1DLUT)
            XCTAssertNotNil(error.localizedDescription)
        }
        XCTAssertThrowsError(try CubeFileParser.parse(contents: "LUT_3D_SIZE 4\n0 0 0\n1 1 1")) { error in
            XCTAssertEqual(error as? CubeParseError, .tripletCountMismatch(expected: 64, actual: 2))
        }
    }

    func testBuiltInLUTGeneratorProducesAllNineSpecPresetsWithinValidColorBounds() {
        XCTAssertEqual(BuiltInLUTGenerator.presets.count, 9)
        let names = BuiltInLUTGenerator.presets.map(\.name)
        XCTAssertEqual(names, [
            "Gốc", "Kodak Gold", "Fuji Classic", "Tokyo Clean",
            "Warm Foodie", "Velvia Landscape", "Cinema Teal & Orange",
            "Moody Cafe", "Mono Film B&W"
        ])
        XCTAssertNil(BuiltInLUTGenerator.cubeData(for: "original"))
        for preset in BuiltInLUTGenerator.presets where !preset.isIdentity {
            let cube = BuiltInLUTGenerator.cubeData(for: preset.id)
            XCTAssertNotNil(cube)
            XCTAssertEqual(cube?.dimension, 33)
            XCTAssertTrue(cube!.rgbaFloats.allSatisfy { $0 >= 0.0 && $0 <= 1.0 })
        }
    }
}
```

- [ ] **Step 2: Run verification to confirm failure**

Run: `python scripts/verify_project.py --task 3`
Expected: FAIL reporting missing `Sources/LUT/CubeFileParser.swift` and `Sources/LUT/BuiltInLUTGenerator.swift`.

- [ ] **Step 3: Implement `LUTDescriptor.swift`, `CubeFileParser.swift`, and `BuiltInLUTGenerator.swift`**

In `CubeFileParser`:
- Strip comments (`#`), handle `\r\n` and `\n`, parse `TITLE`, `LUT_3D_SIZE N` (`2 <= N <= 128`, else `.invalidDimension(N)`), `LUT_1D_SIZE` without `LUT_3D_SIZE` -> `.unsupported1DLUT`, `DOMAIN_MIN` / `DOMAIN_MAX` (normalize values `(v - min) / (max - min)` clamped to `0...1`).
- Note `.cube` layout matches `CIColorCube`: red varies fastest (`for b -> for g -> for r`), packing `(r, g, b, 1.0)` into `[Float]`.
- When `N > maxDimension` (default `64`), run `resampleTrilinear(cube:targetDimension:64)` sampling continuous coordinates `u = Float(i) / Float(target - 1) * Float(N - 1)` across the 8 surrounding lattice corners.

In `BuiltInLUTGenerator`: generate 9 presets (`original`, `kodak_gold`, `fuji_classic`, `tokyo_clean`, `warm_foodie`, `velvia_landscape`, `cinema_teal_orange`, `moody_cafe`, `mono_film_bw`) using smooth S-curves, highlight roll-off, split-toning shadows/highlights, and channel matrices clamped cleanly to `0.0...1.0` so highlights never clip harshly and skin tones stay natural.

- [ ] **Step 4: Run verification**

Run: `python scripts/verify_project.py --task 3`
Expected: `PASS [Task 3]`.

- [ ] **Step 5: Commit**

```powershell
git add Sources/LUT/LUTDescriptor.swift Sources/LUT/CubeFileParser.swift Sources/LUT/BuiltInLUTGenerator.swift Tests/CamGuideLUTTests/CubeFileParserTests.swift scripts/verify_project.py
git commit -m "feat: add .cube 3D LUT parser with 64^3 resampler and 9 built-in film LUTs"
```

---

### Task 4: CoreImage GPU `LUTEngine` & Persistent `CustomLUTStore`

**Files:**
- Create: `Sources/LUT/LUTEngine.swift`
- Create: `Sources/LUT/CustomLUTStore.swift`
- Create: `Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift`
- Modify: `scripts/verify_project.py`

**Interfaces:**
- Consumes: `LUTCubeData`, `LUTPreset`, `CubeFileParser`, `BuiltInLUTGenerator`, CoreImage, UIKit
- Produces:
  - `final class LUTEngine: @unchecked Sendable`:
    - `func apply(to image: CIImage, cube: LUTCubeData?, intensity: Float) -> CIImage`
    - `func renderThumbnail(for cube: LUTCubeData?, intensity: Float, size: CGSize) -> UIImage?`
    - `let ciContext: CIContext` (backed by `MTLCreateSystemDefaultDevice()` when available, fallback software `CIContext` in headless simulator tests)
  - `@MainActor final class CustomLUTStore: ObservableObject`:
    - `@Published private(set) var customPresets: [LUTPreset]`
    - `var allPresets: [LUTPreset]` (built-in + custom)
    - `init(storageDirectory: URL? = nil)` (defaults to `Documents/CustomLUTs/`)
    - `func cubeData(for presetID: String) -> LUTCubeData?`
    - `@discardableResult func importCubeFile(from url: URL) throws -> LUTPreset`
    - `func renamePreset(id: String, newName: String)`
    - `func deletePreset(id: String)`

- [ ] **Step 1: Write failing tests in `Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift`**

Pin Spec Section 5.4 and Review Focus #3:
```swift
import XCTest
import CoreImage
@testable import CamGuideLUT

final class LUTEngineAndStoreTests: XCTestCase {
    func testIntensityZeroReturnsUnmodifiedPixelAndMidpointBlendsLinearly() {
        let engine = LUTEngine()
        // All-white LUT (maps every input RGB to 1, 1, 1)
        var floats = [Float]()
        for _ in 0..<(2 * 2 * 2) { floats.append(contentsOf: [1.0, 1.0, 1.0, 1.0]) }
        let whiteCube = LUTCubeData(dimension: 2, rgbaFloats: floats)
        let base = CIImage(color: CIColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1.0))
            .cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))

        let zeroOut = engine.apply(to: base, cube: whiteCube, intensity: 0.0)
        let halfOut = engine.apply(to: base, cube: whiteCube, intensity: 0.5)
        let fullOut = engine.apply(to: base, cube: whiteCube, intensity: 1.0)

        var pixel = [UInt8](repeating: 0, count: 4)
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        engine.ciContext.render(zeroOut, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: srgb)
        XCTAssertEqual(Double(pixel[0]) / 255.0, 0.2, accuracy: 0.03)

        engine.ciContext.render(fullOut, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: srgb)
        XCTAssertEqual(Double(pixel[0]) / 255.0, 1.0, accuracy: 0.02)

        engine.ciContext.render(halfOut, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: srgb)
        XCTAssertEqual(Double(pixel[0]) / 255.0, 0.6, accuracy: 0.05)
    }

    @MainActor
    func testCustomLUTStorePersistsAcrossReloadAndDeduplicatesNames() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cubeURL = tempDir.appendingPathComponent("CineLook.cube")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        var lines = ["TITLE \"CineLook\"", "LUT_3D_SIZE 2"]
        for b in 0..<2 { for g in 0..<2 { for r in 0..<2 { lines.append("\(r) \(g) \(b)") } } }
        try lines.joined(separator: "\n").write(to: cubeURL, atomically: true, encoding: .utf8)

        let store = CustomLUTStore(storageDirectory: tempDir.appendingPathComponent("CustomLUTs"))
        let first = try store.importCubeFile(from: cubeURL)
        let second = try store.importCubeFile(from: cubeURL)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first.name, "CineLook")
        XCTAssertEqual(second.name, "CineLook (2)")

        // Reload fresh instance pointing to same directory (simulates app restart / 7-day re-sign)
        let reloaded = CustomLUTStore(storageDirectory: tempDir.appendingPathComponent("CustomLUTs"))
        XCTAssertEqual(reloaded.customPresets.count, 2)
        XCTAssertNotNil(reloaded.cubeData(for: first.id))

        reloaded.renamePreset(id: first.id, newName: "Phim Đêm")
        XCTAssertEqual(reloaded.customPresets.first(where: { $0.id == first.id })?.name, "Phim Đêm")
        reloaded.deletePreset(id: second.id)
        XCTAssertEqual(reloaded.customPresets.count, 1)
    }
}
```

- [ ] **Step 2: Run verification to confirm failure**

Run: `python scripts/verify_project.py --task 4`
Expected: FAIL reporting missing `Sources/LUT/LUTEngine.swift` and `Sources/LUT/CustomLUTStore.swift`.

- [ ] **Step 3: Implement `LUTEngine.swift` and `CustomLUTStore.swift`**

In `LUTEngine`:
- Create `CIContext` using `MTLCreateSystemDefaultDevice()` with `workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)` (fallback to `CIContext()` if Metal device is nil).
- In `apply(to:cube:intensity:)`: fast-return `image` when `cube == nil || intensity <= 0.001`. Build `CIFilter(name: "CIColorCubeWithColorSpace")` (`inputImage: image`, `inputCubeDimension: cube.dimension`, `inputCubeData: cube.byteData`, `inputColorSpace: sRGB`). When `intensity >= 0.999`, return `graded`. When `0 < intensity < 1`, blend linearly on GPU via `CIFilter(name: "CIDissolveTransition")` (`inputImage: image`, `inputTargetImage: graded`, `inputTime: intensity`) cropped to `image.extent`.
- Cache built-in `LUTCubeData` lazily in memory so switching presets has zero allocation lag.
- `renderThumbnail`: grade a built-in miniature color-rich procedural sample swatch (warm skin gradient + sky cyan + foliage green + dark shadow) so every LUT pill clearly previews its color signature immediately.

In `CustomLUTStore`:
- Call `url.startAccessingSecurityScopedResource()` / `defer { stopAccessingSecurityScopedResource() }` when activated during `.cube` import.
- Deduplicate display names (`"Name"`, `"Name (2)"`, `"Name (3)"`) when importing a preset whose title matches an existing custom preset.
- Persist `index.json` (`[LUTPreset]`) + `<id>.lutbin` (`UInt32` dimension header + raw `Float32` RGBA bytes) inside `Documents/CustomLUTs/` for instant zero-reparse startup.

- [ ] **Step 4: Run verification**

Run: `python scripts/verify_project.py --task 4`
Expected: `PASS [Task 4]`.

- [ ] **Step 5: Commit**

```powershell
git add Sources/LUT/LUTEngine.swift Sources/LUT/CustomLUTStore.swift Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift scripts/verify_project.py
git commit -m "feat: add GPU CoreImage LUTEngine and persistent CustomLUTStore"
```

---

### Task 5: Multi-Genre Composition Template Catalog & Vector / Ghost Overlay Views

**Files:**
- Create: `Sources/Templates/CompositionTemplate.swift`
- Create: `Sources/Templates/TemplateOverlayView.swift`
- Modify: `Tests/CamGuideLUTTests/TemplateAndCropTests.swift`
- Modify: `scripts/verify_project.py`

**Interfaces:**
- Consumes: `PitchTargetRange` (from Task 2), SwiftUI, UIKit
- Produces:
  - `enum TemplateCategory: String, CaseIterable, Identifiable, Codable` (`.grids`, `.portrait`, `.food`, `.landscape`, `.ghost` with Vietnamese titles `"Lưới"`, `"Chân dung"`, `"Đồ ăn"`, `"Phong cảnh"`, `"Ảnh mẫu"` and SF Symbol icons)
  - `enum TemplateKind: String, Codable, Equatable` (`ruleOfThirds`, `phiGrid`, `fibonacciSpiral`, `centerCrossDiagonal`, `fullBodyHack`, `halfBody`, `headshot`, `sittingCafe`, `couple`, `flatlayTable`, `food45Degree`, `drinkCup`, `horizonLowerThird`, `horizonUpperThird`, `leadingLinesCenter`, `architectureSymmetry`, `ghostImage`)
  - `struct CompositionTemplate: Identifiable, Equatable` (`id: String`, `kind: TemplateKind`, `category: TemplateCategory`, `title: String`, `tip: String`, `iconName: String`, `targetPitch: PitchTargetRange?`, `supportsCornerRotation: Bool`)
  - `enum TemplateCatalog`:
    - `static let all: [CompositionTemplate]`
    - `static func templates(in category: TemplateCategory) -> [CompositionTemplate]`
  - `struct TemplateOverlayView: View` (`template: CompositionTemplate?`, `ghostImage: UIImage?`, `opacity: Double`, `isMirrored: Bool`, `spiralQuarterTurns: Int`)

- [ ] **Step 1: Add failing catalog tests to `Tests/CamGuideLUTTests/TemplateAndCropTests.swift`**

Add test cases verifying Spec Table 5.2 coverage:
```swift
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
```

- [ ] **Step 2: Run verification to confirm failure**

Run: `python scripts/verify_project.py --task 5`
Expected: FAIL reporting missing `Sources/Templates/CompositionTemplate.swift` and `Sources/Templates/TemplateOverlayView.swift`.

- [ ] **Step 3: Implement `CompositionTemplate.swift` and `TemplateOverlayView.swift`**

In `CompositionTemplate.swift`: define all 16 `TemplateCatalog.all` templates with clear Vietnamese titles, concise 1-line actionable `tip` strings (e.g., *"Đặt mũi chân sát vạch đáy khung, hơi ngửa máy +10° để chân dài tự nhiên"*), SF Symbols, and exact `targetPitch` ranges from Spec Table 5.2.

In `TemplateOverlayView.swift`:
- Render each `TemplateKind` inside a SwiftUI `Canvas` scaled smoothly to the active viewport size:
  - Draw every vector path twice: a dark outer shadow stroke (`Color.black.opacity(0.45)`, width `2.6`) beneath a crisp white/gold inner stroke (`Color.white.opacity(0.95)`, width `1.3`, dashed where appropriate for secondary guides) so guides remain legible over both bright skies and dark cafes.
  - Portrait templates draw clean, proportional human head/shoulder/torso/foot-line silhouette guides (not boxy rectangles); Food templates draw plate/cup/cutlery composition circles & triangle focal anchors; Landscape templates draw horizon lines, vanishing-point rays, and architectural vertical plumb lines; Fibonacci draws a smooth multi-arc golden spiral + golden subdivision boxes honoring `spiralQuarterTurns % 4` and `isMirrored`.
  - When `template.kind == .ghostImage` and `ghostImage != nil`, render `Image(uiImage:)` scaled `.aspectRatio(contentMode: .fill)` clipped to the viewport with `scaleEffect(x: isMirrored ? -1 : 1, y: 1)` and `.opacity(opacity)`.
  - `.allowsHitTesting(false)` so tap-to-focus and pinch-to-zoom pass straight through to the camera preview underneath!

- [ ] **Step 4: Run verification**

Run: `python scripts/verify_project.py --task 5`
Expected: `PASS [Task 5]`.

- [ ] **Step 5: Commit**

```powershell
git add Sources/Templates Tests/CamGuideLUTTests/TemplateAndCropTests.swift scripts/verify_project.py
git commit -m "feat: add 5-genre composition template catalog and vector/ghost overlay renderer"
```

---

### Task 6: `AVFoundation` Photo-Priority Camera Pipeline, Metal Live LUT Preview & Photo Capture Processor

**Files:**
- Create: `Sources/Camera/CameraConfiguration.swift`
- Create: `Sources/Camera/MetalCameraPreviewView.swift`
- Create: `Sources/Camera/PhotoCaptureProcessor.swift`
- Create: `Sources/Camera/CameraService.swift`
- Modify: `Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift`
- Modify: `scripts/verify_project.py`

**Interfaces:**
- Consumes: `LUTEngine`, `LUTCubeData`, `CameraAspectRatio`, `CaptureHoldOrientation`, `AppSettings`, AVFoundation, MetalKit, CoreImage, Photos
- Produces:
  - `struct LensOption: Identifiable, Equatable` (`id: String`, `label: String`, `deviceZoomFactor: CGFloat`)
  - `enum CameraConfiguration`:
    - `static func clampedQualityPrioritization(requested: AVCapturePhotoOutput.QualityPrioritization, maxSupported: AVCapturePhotoOutput.QualityPrioritization) -> AVCapturePhotoOutput.QualityPrioritization`
    - `static func lensOptions(constituentCount: Int, switchOverFactors: [NSNumber], maxZoomFactor: CGFloat) -> (options: [LensOption], defaultZoomFactor: CGFloat)`
    - `static func exifOrientation(for hold: CaptureHoldOrientation, isFrontCamera: Bool) -> Int32`
  - `final class MetalCameraRenderTarget` & `struct MetalCameraPreviewView: UIViewRepresentable` (`renderTarget: MetalCameraRenderTarget`, `aspectRatio: CameraAspectRatio`, `onTapFocus: (CGPoint, CGPoint) -> Void`, `onPinchZoom: (CGFloat) -> Void`)
  - `@MainActor final class CameraService: NSObject, ObservableObject`:
    - `@Published private(set) var authorizationStatus: AVAuthorizationStatus`
    - `@Published private(set) var availableLenses: [LensOption]`
    - `@Published private(set) var currentDisplayZoom: CGFloat`
    - `@Published private(set) var isFrontCamera: Bool`
    - `@Published var flashMode: AVCaptureDevice.FlashMode`
    - `@Published var timerSeconds: Int` (`0`, `3`, `10`)
    - `@Published private(set) var countdownRemaining: Int`
    - `@Published private(set) var exposureBias: Float` (`-2.0...2.0`)
    - `@Published private(set) var lastCapturedImage: UIImage?`
    - `@Published private(set) var isCapturing: Bool`
    - `@Published var lastErrorMessage: String?`
    - `let renderTarget: MetalCameraRenderTarget`
    - `func requestAccessAndStart()`, `func stopSession()`, `func toggleCameraPosition()`, `func selectLens(_ lens: LensOption)`, `func setPinchZoom(scaleDelta: CGFloat, began: Bool)`, `func focusAndExpose(devicePoint: CGPoint)`, `func setExposureBias(_ bias: Float)`, `func updateLiveLUT(cube: LUTCubeData?, intensity: Float)`, `func triggerCapture(aspectRatio: CameraAspectRatio, holdOrientation: CaptureHoldOrientation, saveOriginalCopy: Bool, shutterSoundEnabled: Bool)`

- [ ] **Step 1: Add failing hardware-configuration unit tests in `Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift`**

Pin Review Focus #5:
```swift
    func testClampedQualityPrioritizationNeverExceedsDeviceMaximum() {
        XCTAssertEqual(
            CameraConfiguration.clampedQualityPrioritization(requested: .quality, maxSupported: .balanced),
            .balanced
        )
        XCTAssertEqual(
            CameraConfiguration.clampedQualityPrioritization(requested: .quality, maxSupported: .speed),
            .speed
        )
        XCTAssertEqual(
            CameraConfiguration.clampedQualityPrioritization(requested: .quality, maxSupported: .quality),
            .quality
        )
    }

    func testLensOptionsMapsTripleDualWideAndSingleCameraZoomFactors() {
        // Triple camera: Ultra-Wide (1.0 native) -> Wide at switchOver 2.0 -> Tele at switchOver 6.0
        let triple = CameraConfiguration.lensOptions(constituentCount: 3, switchOverFactors: [2.0, 6.0], maxZoomFactor: 15.0)
        XCTAssertEqual(triple.options.map(\.label), ["0.5x", "1x", "3x"])
        XCTAssertEqual(triple.defaultZoomFactor, 2.0)

        // Single wide camera: 1x (1.0) and digital 2x (2.0)
        let single = CameraConfiguration.lensOptions(constituentCount: 1, switchOverFactors: [], maxZoomFactor: 5.0)
        XCTAssertEqual(single.options.map(\.label), ["1x", "2x"])
        XCTAssertEqual(single.defaultZoomFactor, 1.0)
    }
```

- [ ] **Step 2: Run verification to confirm failure**

Run: `python scripts/verify_project.py --task 6`
Expected: FAIL reporting missing `Sources/Camera/CameraConfiguration.swift`, `MetalCameraPreviewView.swift`, `PhotoCaptureProcessor.swift`, and `CameraService.swift`.

- [ ] **Step 3: Implement `CameraConfiguration.swift`, `MetalCameraPreviewView.swift`, `PhotoCaptureProcessor.swift`, and `CameraService.swift`**

Key implementation details:
- `CameraService` discovers back camera in priority order `[.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]` so `0.5x → 1x → 2x/3x` pinch-zoom and lens buttons work seamlessly on one `AVCaptureDeviceInput`, defaulting on launch to the `1x` Wide switchover factor (`defaultZoomFactor`).
- `session.sessionPreset = .photo`; `photoOutput.isHighResolutionCaptureEnabled` / `maxPhotoDimensions` configured to highest format dimension; `photoSettings.photoQualityPrioritization` clamped via `CameraConfiguration.clampedQualityPrioritization`.
- When `shutterSoundEnabled == false`, check `photoOutput.isShutterSoundSuppressionSupported` (available where permitted) or suppress auxiliary UI sound effects, while providing crisp `UIImpactFeedbackGenerator(style: .medium)` haptic feedback on capture when haptics are enabled.
- `AVCaptureVideoDataOutput` drops late frames (`alwaysDiscardsLateVideoFrames = true`), reads thread-safe `(cube, intensity)` snapshot on `videoOutputQueue`, applies `LUTEngine.apply`, and pushes the `CIImage` to `MetalCameraRenderTarget` (`MTKView` renders immediately via `commandBuffer` + `CIContext.render(_:to:commandBuffer:bounds:colorSpace:)`).
- `PhotoCaptureProcessor` decodes `photo.fileDataRepresentation()`, normalizes EXIF orientation via `CIImage(data:options:[.applyOrientationProperty: true])` combined with `holdOrientation`, applies `LUTEngine.apply`, crops via `aspectRatio.cropRect(for:)`, exports JPEG (`0.95`), and saves via `PHPhotoLibrary.shared().performChanges` (saving both graded and original un-graded data when `saveOriginalCopy == true`).

- [ ] **Step 4: Run verification**

Run: `python scripts/verify_project.py --task 6`
Expected: `PASS [Task 6]`.

- [ ] **Step 5: Commit**

```powershell
git add Sources/Camera Tests/CamGuideLUTTests/LUTEngineAndStoreTests.swift scripts/verify_project.py
git commit -m "feat: implement Photo-priority AVFoundation pipeline, Metal LUT preview, and still saver"
```

---

### Task 7: Viewfinder-First SwiftUI Camera UI, GitHub Actions `.ipa` CI Pipeline & Sideload Guide

**Files:**
- Create: `Sources/Views/AngleIndicatorViews.swift`
- Create: `Sources/Views/TemplateDrawerView.swift`
- Create: `Sources/Views/LUTDrawerView.swift`
- Create: `Sources/Views/CameraScreenView.swift`
- Modify: `Sources/App/CamGuideLUTApp.swift`
- Create: `.github/workflows/build-ios-ipa.yml`
- Create: `HUONG_DAN_CAI_IPA.md`
- Modify: `scripts/verify_project.py`

**Interfaces:**
- Consumes: `CameraService`, `MotionService`, `CustomLUTStore`, `LUTEngine`, `TemplateCatalog`, `TemplateOverlayView`, `CameraAspectRatio`, `AppSettings`
- Produces:
  - `LiveAnglePillView`, `HorizonLevelOverlayView`, `FlatlayCrosshairView`
  - `TemplateDrawerView`, `FloatingTemplateControlsView`
  - `LUTDrawerView`
  - `CameraScreenView` (launched by `CamGuideLUTApp`)
  - `.github/workflows/build-ios-ipa.yml` producing artifact `CamGuideLUT-unsigned-ipa` (`CamGuideLUT.ipa`)

- [ ] **Step 1: Extend `scripts/verify_project.py` with Task 7 checks and run to confirm failure**

Add Task 7 checks to `scripts/verify_project.py` verifying:
- All 4 SwiftUI view files exist and wire `CameraScreenView` in `CamGuideLUTApp.swift`.
- `.github/workflows/build-ios-ipa.yml` runs on `macos-14` (or `macos-latest`), triggers on `push` (`main`/`master`) and `workflow_dispatch`, runs `xcodegen generate`, runs `xcodebuild test`, runs `xcodebuild build` with `-sdk iphoneos -configuration Release -arch arm64 CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO`, packages `Payload/CamGuideLUT.app` into `CamGuideLUT.ipa`, and uploads `CamGuideLUT.ipa` via `actions/upload-artifact@v4`.
- `HUONG_DAN_CAI_IPA.md` exists and covers GitHub push, downloading `.ipa`, and installing via SideStore / AltStore / Sideloadly on Windows.

Run: `python scripts/verify_project.py --task 7`
Expected: FAIL reporting missing UI views, GitHub Actions workflow, and `HUONG_DAN_CAI_IPA.md`.

- [ ] **Step 2: Implement `AngleIndicatorViews.swift`, `TemplateDrawerView.swift`, `LUTDrawerView.swift`, `CameraScreenView.swift`, and wire `CamGuideLUTApp.swift`**

Follow Spec Section 5.1 strictly:
- **Top Bar:** Flash cycle (`off`/`auto`/`on`), Aspect Ratio cycle (`4:3` / `16:9` / `1:1`), center `LiveAnglePillView` (`"Ngang 0° • Cúi 45°"` glowing `#34C759` when `reading.isFullyAligned`, plus tap to toggle template pitch lock), Timer cycle (`Tắt` / `3s` / `10s`), Quick Settings gear sheet (`Lưu kèm ảnh gốc`, `Rung phản hồi khi chuẩn góc`, `Âm chụp`).
- **Center Viewport:** Sized cleanly to selected `CameraAspectRatio` (`4:3`, `16:9`, `1:1`) centered on pure `#000000` background; layers `MetalCameraPreviewView` -> `TemplateOverlayView` -> `HorizonLevelOverlayView` (when `!reading.isFlatlayMode`) or `FlatlayCrosshairView` (dual `+` crosshair when `reading.isFlatlayMode`) -> focus yellow box + vertical EV slider (`-2.0...+2.0`) on tap -> floating right-edge opacity slider (`15%–85%`) & flip/rotate buttons when a template is active -> lens selector pills (`0.5x`, `1x`, `2x`/`3x`) above bottom edge -> transient 2.5s Vietnamese `tip` toast when picking a template -> large countdown digits & subtle white shutter flash.
- **Bottom Controls:** Two mutually-exclusive toggle tabs (`Bố cục` and `Màu LUT` — tapping active tab collapses drawer so viewfinder stays uncluttered); main shutter row with last-photo thumbnail button (opens full-screen preview + `ShareLink`), large Shutter button whose outer ring glows `#34C759` when `reading.isFullyAligned`, and Front/Back camera switch button. When camera permission is `.denied` / `.restricted`, show a clean Vietnamese card with a button calling `UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)`.

- [ ] **Step 3: Create `.github/workflows/build-ios-ipa.yml` and `HUONG_DAN_CAI_IPA.md`**

In `.github/workflows/build-ios-ipa.yml`:
1. `actions/checkout@v4`
2. Install/check `xcodegen` (`brew install xcodegen` if not preinstalled) & run `xcodegen generate`
3. Select an available iPhone Simulator dynamically (`xcrun simctl list devices available` picking first available iPhone runtime) and run `xcodebuild test -project CamGuideLUT.xcodeproj -scheme CamGuideLUT -destination "platform=iOS Simulator,id=$SIM_ID"`
4. Run `xcodebuild build -project CamGuideLUT.xcodeproj -scheme CamGuideLUT -configuration Release -sdk iphoneos -arch arm64 -derivedDataPath build CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO`
5. Package `mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/CamGuideLUT.app Payload/ && zip -qr CamGuideLUT.ipa Payload`
6. `actions/upload-artifact@v4` uploading `CamGuideLUT.ipa` as `CamGuideLUT-iOS-IPA`.

In `HUONG_DAN_CAI_IPA.md`: write a concise, step-by-step Vietnamese guide for pushing this folder to a free private/public GitHub repo from Windows, downloading `CamGuideLUT.ipa` from the **Actions** tab, and installing + auto-refreshing via **Sideloadly** or **SideStore / AltStore** on iPhone.

- [ ] **Step 4: Run full verification across all 7 tasks**

Run: `python scripts/verify_project.py --all`
Expected: `ALL 7 TASKS VERIFIED PASSED`.

- [ ] **Step 5: Commit**

```powershell
git add Sources/Views Sources/App/CamGuideLUTApp.swift .github/workflows/build-ios-ipa.yml HUONG_DAN_CAI_IPA.md scripts/verify_project.py
git commit -m "feat: complete SwiftUI camera UI, GitHub Actions .ipa workflow, and sideload guide"
```
