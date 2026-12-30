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
        // Holding phone horizontally (Landscape Left: top rotated left, gx = -1, gy = 0)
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
        // Drift to 1.9° (between 1.5° and 2.3° exit buffer) -> still latched, must NOT fire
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
