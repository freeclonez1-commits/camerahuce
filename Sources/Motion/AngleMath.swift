import Foundation
import CoreGraphics

enum CaptureHoldOrientation: String, Equatable, Sendable {
    case portrait
    case landscapeLeft
    case landscapeRight
    case portraitUpsideDown
}

struct GravitySample: Equatable, Sendable {
    let x: Double
    let y: Double
    let z: Double

    static let uprightDefault = GravitySample(x: 0.0, y: -1.0, z: 0.0)
}

struct PitchTargetRange: Equatable, Sendable {
    let minDegrees: Double
    let maxDegrees: Double
    let label: String

    func contains(_ pitch: Double, margin: Double = 0.0) -> Bool {
        pitch >= (minDegrees - margin) && pitch <= (maxDegrees + margin)
    }
}

struct AngleReading: Equatable, Sendable {
    let pitchDegrees: Double
    let rollDegrees: Double
    let isFlatlayMode: Bool
    let flatlayOffset: CGPoint
    let holdOrientation: CaptureHoldOrientation
    let isRollAligned: Bool
    let isPitchAligned: Bool
    let isFullyAligned: Bool
    let formattedPitchText: String
    let formattedRollText: String

    static let initial = AngleMath.evaluate(
        gravity: .uprightDefault,
        isFrontCamera: false,
        targetPitch: nil,
        isPitchLockEnabled: true
    )
}

struct HapticGateState: Equatable, Sendable {
    var isLatchedAligned: Bool = false
    var lastTriggerTimestamp: TimeInterval? = nil
}

enum AngleMath {
    static let flatlayZThreshold: Double = 0.88
    static let rollEnterThresholdDegrees: Double = 1.5
    static let rollExitThresholdDegrees: Double = 2.3
    static let flatlayEnterDegrees: Double = 2.5
    static let flatlayExitDegrees: Double = 3.3
    static let pitchExitMarginDegrees: Double = 0.8
    static let hapticCooldownSeconds: TimeInterval = 1.2

    static func smooth(
        previous: GravitySample?,
        current: GravitySample,
        alpha: Double = 0.18
    ) -> GravitySample {
        guard let previous else { return current }
        let clampedAlpha = min(max(alpha, 0.01), 1.0)
        return GravitySample(
            x: previous.x + clampedAlpha * (current.x - previous.x),
            y: previous.y + clampedAlpha * (current.y - previous.y),
            z: previous.z + clampedAlpha * (current.z - previous.z)
        )
    }

    static func evaluate(
        gravity: GravitySample,
        isFrontCamera: Bool,
        targetPitch: PitchTargetRange?,
        isPitchLockEnabled: Bool = true
    ) -> AngleReading {
        let opticalZ = isFrontCamera ? -gravity.z : gravity.z
        let clampedZ = min(max(opticalZ, -1.0), 1.0)
        let pitchDegrees = asin(clampedZ) * 180.0 / .pi

        let isFlatlayMode = abs(gravity.z) >= flatlayZThreshold
        let holdOrientation: CaptureHoldOrientation
        let rollDegrees: Double
        let isRollAligned: Bool
        let flatlayOffset: CGPoint

        if isFlatlayMode {
            holdOrientation = .portrait
            let planarMag = min(1.0, hypot(gravity.x, gravity.y))
            rollDegrees = asin(planarMag) * 180.0 / .pi
            isRollAligned = planarMag <= sin(flatlayEnterDegrees * .pi / 180.0)
            flatlayOffset = CGPoint(x: gravity.x, y: -gravity.y)
        } else {
            flatlayOffset = .zero
            if abs(gravity.y) >= abs(gravity.x) {
                if gravity.y <= 0 {
                    holdOrientation = .portrait
                    rollDegrees = atan2(gravity.x, -gravity.y) * 180.0 / .pi
                } else {
                    holdOrientation = .portraitUpsideDown
                    rollDegrees = atan2(-gravity.x, gravity.y) * 180.0 / .pi
                }
            } else {
                if gravity.x < 0 {
                    holdOrientation = .landscapeLeft
                    rollDegrees = atan2(-gravity.y, -gravity.x) * 180.0 / .pi
                } else {
                    holdOrientation = .landscapeRight
                    rollDegrees = atan2(gravity.y, gravity.x) * 180.0 / .pi
                }
            }
            isRollAligned = abs(rollDegrees) <= rollEnterThresholdDegrees
        }

        let isPitchAligned: Bool
        if let targetPitch, isPitchLockEnabled {
            isPitchAligned = targetPitch.contains(pitchDegrees, margin: 0.0)
        } else {
            isPitchAligned = true
        }

        let isFullyAligned = isRollAligned && isPitchAligned
        let formattedPitchText = formatPitch(pitchDegrees)
        let roundedRoll = Int(rollDegrees.rounded())
        let formattedRollText = isFlatlayMode
            ? "Lệch \(abs(roundedRoll))°"
            : "Ngang \(roundedRoll == 0 ? 0 : roundedRoll)°"

        return AngleReading(
            pitchDegrees: pitchDegrees,
            rollDegrees: rollDegrees,
            isFlatlayMode: isFlatlayMode,
            flatlayOffset: flatlayOffset,
            holdOrientation: holdOrientation,
            isRollAligned: isRollAligned,
            isPitchAligned: isPitchAligned,
            isFullyAligned: isFullyAligned,
            formattedPitchText: formattedPitchText,
            formattedRollText: formattedRollText
        )
    }

    static func updateHapticGate(
        state: inout HapticGateState,
        gravity: GravitySample,
        isFrontCamera: Bool,
        targetPitch: PitchTargetRange?,
        isPitchLockEnabled: Bool,
        now: TimeInterval
    ) -> Bool {
        let reading = evaluate(
            gravity: gravity,
            isFrontCamera: isFrontCamera,
            targetPitch: targetPitch,
            isPitchLockEnabled: isPitchLockEnabled
        )

        if state.isLatchedAligned {
            let rollExited: Bool
            if reading.isFlatlayMode {
                let planarMag = min(1.0, hypot(gravity.x, gravity.y))
                rollExited = planarMag > sin(flatlayExitDegrees * .pi / 180.0)
            } else {
                rollExited = abs(reading.rollDegrees) > rollExitThresholdDegrees
            }

            let pitchExited: Bool
            if let targetPitch, isPitchLockEnabled {
                pitchExited = !targetPitch.contains(reading.pitchDegrees, margin: pitchExitMarginDegrees)
            } else {
                pitchExited = false
            }

            if rollExited || pitchExited {
                state.isLatchedAligned = false
            }
            return false
        } else {
            guard reading.isFullyAligned else {
                return false
            }
            state.isLatchedAligned = true
            if let last = state.lastTriggerTimestamp, (now - last) < hapticCooldownSeconds {
                return false
            }
            state.lastTriggerTimestamp = now
            return true
        }
    }

    private static func formatPitch(_ pitchDegrees: Double) -> String {
        let rounded = Int(pitchDegrees.rounded())
        if pitchDegrees <= -87.0 {
            return "Phẳng 90°"
        } else if pitchDegrees >= 87.0 {
            return "Ngửa +90°"
        } else if abs(pitchDegrees) < 2.5 {
            return "Thẳng \(rounded == 0 ? 0 : rounded)°"
        } else if rounded > 0 {
            return "Ngửa +\(rounded)°"
        } else {
            return "Cúi \(abs(rounded))°"
        }
    }
}
