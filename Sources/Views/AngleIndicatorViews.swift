import SwiftUI

enum CameraTheme {
    static let emerald = Color(red: 0.204, green: 0.780, blue: 0.349) // #34C759
    static let gold = Color(red: 1.0, green: 0.82, blue: 0.28)
    static let panelBackground = Color(white: 0.09).opacity(0.92)
}

struct LiveAnglePillView: View {
    let reading: AngleReading
    let hasTemplateTargetPitch: Bool
    let isPitchLockEnabled: Bool
    let onTogglePitchLock: () -> Void

    var body: some View {
        Button(action: onTogglePitchLock) {
            HStack(spacing: 5) {
                Circle()
                    .fill(reading.isFullyAligned ? CameraTheme.emerald : Color.white.opacity(0.55))
                    .frame(width: 7, height: 7)

                Text("\(reading.formattedRollText) • \(reading.formattedPitchText)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundColor(reading.isFullyAligned ? CameraTheme.emerald : .white)

                if hasTemplateTargetPitch {
                    Image(systemName: isPitchLockEnabled ? "lock.fill" : "lock.open")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(isPitchLockEnabled ? CameraTheme.gold : .white.opacity(0.5))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(reading.isFullyAligned ? CameraTheme.emerald.opacity(0.18) : Color.black.opacity(0.55))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        reading.isFullyAligned ? CameraTheme.emerald : Color.white.opacity(0.22),
                        lineWidth: 1.1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

struct HorizonLevelOverlayView: View {
    let reading: AngleReading
    let targetPitch: PitchTargetRange?
    let isPitchLockEnabled: Bool

    private var orientationBaseDegrees: Double {
        switch reading.holdOrientation {
        case .portrait:
            return 0.0
        case .portraitUpsideDown:
            return 180.0
        case .landscapeLeft:
            return 90.0
        case .landscapeRight:
            return -90.0
        }
    }

    var body: some View {
        ZStack {
            // Center horizon level reference + rotating bar aligned to physical horizon
            ZStack {
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: 16, height: 1.5)

                    Spacer().frame(width: 108)

                    Rectangle()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: 16, height: 1.5)
                }
                .rotationEffect(.degrees(orientationBaseDegrees))

                Rectangle()
                    .fill(reading.isRollAligned ? CameraTheme.emerald : Color.white.opacity(0.88))
                    .frame(width: 96, height: reading.isRollAligned ? 2.4 : 1.5)
                    .shadow(color: .black.opacity(0.55), radius: 2, x: 0, y: 1)
                    .rotationEffect(.degrees(orientationBaseDegrees - reading.rollDegrees))
                    .animation(.interactiveSpring(response: 0.14, dampingFraction: 0.85), value: reading.rollDegrees)
                    .animation(.easeInOut(duration: 0.2), value: reading.holdOrientation)
            }

            if let targetPitch, isPitchLockEnabled {
                HStack {
                    pitchTargetGauge(target: targetPitch)
                        .padding(.leading, 14)
                    Spacer()
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func pitchTargetGauge(target: PitchTargetRange) -> some View {
        let trackHeight: CGFloat = 116
        let minScale: Double = -90.0
        let maxScale: Double = 45.0

        func yOffset(for deg: Double) -> CGFloat {
            let clamped = min(max(deg, minScale), maxScale)
            let normalized = (clamped - minScale) / (maxScale - minScale)
            return trackHeight * (0.5 - CGFloat(normalized))
        }

        let topZoneY = yOffset(for: target.maxDegrees)
        let bottomZoneY = yOffset(for: target.minDegrees)
        let zoneHeight = max(8, abs(bottomZoneY - topZoneY))
        let zoneCenterY = (topZoneY + bottomZoneY) * 0.5
        let currentY = yOffset(for: reading.pitchDegrees)

        return VStack(spacing: 4) {
            Text(target.label)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundColor(reading.isPitchAligned ? CameraTheme.emerald : CameraTheme.gold)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.55))
                .clipShape(Capsule())

            ZStack {
                Capsule()
                    .fill(Color.black.opacity(0.45))
                    .frame(width: 8, height: trackHeight)
                    .overlay(
                        Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.8)
                    )

                Capsule()
                    .fill(reading.isPitchAligned ? CameraTheme.emerald.opacity(0.65) : CameraTheme.gold.opacity(0.55))
                    .frame(width: 6, height: zoneHeight)
                    .offset(y: zoneCenterY)

                Circle()
                    .fill(reading.isPitchAligned ? CameraTheme.emerald : Color.white)
                    .frame(width: 10, height: 10)
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .offset(y: currentY)
            }
        }
    }
}

struct FlatlayCrosshairView: View {
    let reading: AngleReading

    var body: some View {
        let aligned = reading.isRollAligned
        let maxRadius: CGFloat = 64
        let dx = max(-maxRadius, min(maxRadius, reading.flatlayOffset.x * 180))
        let dy = max(-maxRadius, min(maxRadius, reading.flatlayOffset.y * 180))

        ZStack {
            Circle()
                .strokeBorder(
                    aligned ? CameraTheme.emerald.opacity(0.75) : Color.white.opacity(0.35),
                    lineWidth: 1.2
                )
                .frame(width: 48, height: 48)

            crosshairShape(size: 22, thickness: aligned ? 2.4 : 1.6)
                .foregroundColor(aligned ? CameraTheme.emerald : .white.opacity(0.85))

            crosshairShape(size: 22, thickness: aligned ? 2.4 : 1.8)
                .foregroundColor(aligned ? CameraTheme.emerald : CameraTheme.gold)
                .offset(x: aligned ? 0 : dx, y: aligned ? 0 : dy)
                .animation(.interactiveSpring(response: 0.14, dampingFraction: 0.82), value: dx)
                .animation(.interactiveSpring(response: 0.14, dampingFraction: 0.82), value: dy)
        }
        .shadow(color: .black.opacity(0.55), radius: 2)
        .allowsHitTesting(false)
    }

    private func crosshairShape(size: CGFloat, thickness: CGFloat) -> some View {
        ZStack {
            Rectangle().frame(width: size, height: thickness)
            Rectangle().frame(width: thickness, height: size)
        }
    }
}
