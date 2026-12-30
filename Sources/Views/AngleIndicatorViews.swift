import SwiftUI
import UIKit

enum CameraTheme {
    // Authentic Apple iOS Camera System Yellow (#FFD60A)
    static let accent = Color(red: 1.0, green: 0.839, blue: 0.039)
    static let gold = accent
    static let emerald = Color(red: 0.188, green: 0.820, blue: 0.345) // #30D158
    static let panelBackground = Color(white: 0.065).opacity(0.92)
    static let controlFill = Color.white.opacity(0.11)
    static let hairlineBorder = Color.white.opacity(0.16)
}

// MARK: - Precision Optical Corner Brackets (Halide / Leica LUX Viewfinder Frame)

struct ViewfinderCornerBracketsView: View {
    let isAligned: Bool
    var armLength: CGFloat = 14
    var lineWidth: CGFloat = 1.25

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 1.5
            let w = size.width
            let h = size.height
            let arm = armLength

            var path = Path()
            // Top-Left
            path.move(to: CGPoint(x: inset, y: inset + arm))
            path.addLine(to: CGPoint(x: inset, y: inset))
            path.addLine(to: CGPoint(x: inset + arm, y: inset))
            // Top-Right
            path.move(to: CGPoint(x: w - inset - arm, y: inset))
            path.addLine(to: CGPoint(x: w - inset, y: inset))
            path.addLine(to: CGPoint(x: w - inset, y: inset + arm))
            // Bottom-Left
            path.move(to: CGPoint(x: inset, y: h - inset - arm))
            path.addLine(to: CGPoint(x: inset, y: h - inset))
            path.addLine(to: CGPoint(x: inset + arm, y: h - inset))
            // Bottom-Right
            path.move(to: CGPoint(x: w - inset - arm, y: h - inset))
            path.addLine(to: CGPoint(x: w - inset, y: h - inset))
            path.addLine(to: CGPoint(x: w - inset, y: h - inset - arm))

            let color = isAligned ? CameraTheme.accent : Color.white.opacity(0.32)
            context.stroke(
                path,
                with: .color(color),
                style: StrokeStyle(lineWidth: isAligned ? 1.6 : lineWidth, lineCap: .square, lineJoin: .miter)
            )
        }
        .animation(.easeOut(duration: 0.16), value: isAligned)
        .allowsHitTesting(false)
    }
}

// MARK: - Precision Engraved Tick Dial (Replaces default UISlider inside trays)

struct PrecisionTickSliderView: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String
    let displayValue: String
    var isDisabled: Bool = false
    var onChanged: (() -> Void)? = nil

    @State private var lastDetentStep: Int = -1
    private let tickCount: Int = 33
    private let selectionHaptic = UISelectionFeedbackGenerator()

    private var normalized: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(max((value - range.lowerBound) / span, 0.0), 1.0)
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundColor(.white.opacity(isDisabled ? 0.35 : 0.62))

                Spacer()

                Text(displayValue)
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(isDisabled ? .white.opacity(0.32) : CameraTheme.accent)
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let height = geo.size.height

                Canvas { context, size in
                    let activeX = normalized * size.width
                    let midY = size.height * 0.55

                    for i in 0..<tickCount {
                        let t = CGFloat(i) / CGFloat(tickCount - 1)
                        let x = t * size.width
                        let isMajor = (i % 4 == 0)
                        let tickH: CGFloat = isMajor ? 11 : 6
                        let distance = abs(x - activeX)
                        let isNearNeedle = distance < 22 && !isDisabled
                        let isLeftOfNeedle = x <= activeX && !isDisabled

                        let color: Color
                        if isDisabled {
                            color = .white.opacity(isMajor ? 0.20 : 0.10)
                        } else if isNearNeedle {
                            color = .white.opacity(0.92)
                        } else if isLeftOfNeedle {
                            color = CameraTheme.accent.opacity(isMajor ? 0.72 : 0.42)
                        } else {
                            color = .white.opacity(isMajor ? 0.38 : 0.18)
                        }

                        var tick = Path()
                        tick.move(to: CGPoint(x: x, y: midY - tickH * 0.5))
                        tick.addLine(to: CGPoint(x: x, y: midY + tickH * 0.5))
                        context.stroke(tick, with: .color(color), lineWidth: isMajor ? 1.25 : 0.9)
                    }

                    // Active precision needle
                    if !isDisabled {
                        var needle = Path()
                        needle.move(to: CGPoint(x: activeX, y: 1))
                        needle.addLine(to: CGPoint(x: activeX, y: height - 1))
                        context.stroke(needle, with: .color(CameraTheme.accent), lineWidth: 2.0)

                        var pip = Path()
                        pip.addEllipse(in: CGRect(x: activeX - 2.5, y: 0, width: 5, height: 5))
                        context.fill(pip, with: .color(CameraTheme.accent))
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard !isDisabled else { return }
                            let fraction = min(max(Double(gesture.location.x / width), 0.0), 1.0)
                            let updated = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                            value = updated
                            onChanged?()

                            let step = Int((fraction * 20.0).rounded()) // Every 5%
                            if step != lastDetentStep {
                                lastDetentStep = step
                                selectionHaptic.selectionChanged()
                            }
                        }
                        .onEnded { _ in
                            lastDetentStep = -1
                        }
                )
            }
            .frame(height: 24)
        }
        .opacity(isDisabled ? 0.55 : 1.0)
    }
}

// MARK: - Top Bar Optical Telemetry HUD

struct LiveAnglePillView: View {
    let reading: AngleReading
    let hasTemplateTargetPitch: Bool
    let isPitchLockEnabled: Bool
    let onTogglePitchLock: () -> Void

    private var compactTelemetryText: String {
        let rollInt = Int(reading.rollDegrees.rounded())
        let pitchInt = Int(reading.pitchDegrees.rounded())
        let pitchFormatted: String
        if reading.pitchDegrees <= -87.0 {
            pitchFormatted = "90°"
        } else if pitchInt > 0 {
            pitchFormatted = "+\(pitchInt)°"
        } else {
            pitchFormatted = "\(pitchInt)°"
        }
        return "\(rollInt == 0 ? 0 : rollInt)° · \(pitchFormatted)"
    }

    var body: some View {
        Button(action: onTogglePitchLock) {
            HStack(spacing: 5) {
                Circle()
                    .fill(reading.isFullyAligned ? CameraTheme.accent : Color.white.opacity(0.42))
                    .frame(width: 5, height: 5)

                Text(compactTelemetryText)
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundColor(reading.isFullyAligned ? CameraTheme.accent : .white.opacity(0.92))

                if hasTemplateTargetPitch {
                    Image(systemName: isPitchLockEnabled ? "lock.fill" : "lock.open")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(isPitchLockEnabled ? CameraTheme.accent : .white.opacity(0.45))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(
                Capsule()
                    .fill(reading.isFullyAligned ? CameraTheme.accent.opacity(0.14) : Color.white.opacity(0.09))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        reading.isFullyAligned ? CameraTheme.accent.opacity(0.75) : CameraTheme.hairlineBorder,
                        lineWidth: reading.isFullyAligned ? 0.9 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(reading.formattedRollText), \(reading.formattedPitchText)")
    }
}

// MARK: - Apple Camera Split Spirit Level + Left-Edge Pitch Ladder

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
            // Native iOS Camera-style razor-thin split horizon line
            ZStack {
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(reading.isRollAligned ? CameraTheme.accent : Color.white.opacity(0.45))
                        .frame(width: 16, height: reading.isRollAligned ? 1.5 : 1.0)

                    Spacer().frame(width: reading.isRollAligned ? 0 : 52)

                    if reading.isRollAligned {
                        Rectangle()
                            .fill(CameraTheme.accent)
                            .frame(width: 52, height: 1.5)
                    }

                    Rectangle()
                        .fill(reading.isRollAligned ? CameraTheme.accent : Color.white.opacity(0.45))
                        .frame(width: 16, height: reading.isRollAligned ? 1.5 : 1.0)
                }
                .rotationEffect(.degrees(orientationBaseDegrees))

                if !reading.isRollAligned {
                    Rectangle()
                        .fill(Color.white.opacity(0.86))
                        .frame(width: 44, height: 1.0)
                        .shadow(color: .black.opacity(0.5), radius: 1.5, x: 0, y: 0.5)
                        .rotationEffect(.degrees(orientationBaseDegrees - reading.rollDegrees))
                        .animation(.interactiveSpring(response: 0.14, dampingFraction: 0.85), value: reading.rollDegrees)
                }
            }
            .animation(.easeInOut(duration: 0.18), value: reading.holdOrientation)
            .animation(.easeOut(duration: 0.12), value: reading.isRollAligned)

            if let targetPitch, isPitchLockEnabled {
                HStack {
                    opticalPitchScale(target: targetPitch)
                        .padding(.leading, 12)
                    Spacer()
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func opticalPitchScale(target: PitchTargetRange) -> some View {
        let trackHeight: CGFloat = 108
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
        let aligned = reading.isPitchAligned

        let compactBadge: String = {
            let mid = Int(((target.minDegrees + target.maxDegrees) * 0.5).rounded())
            if target.maxDegrees <= -85 { return "90°" }
            if mid > 0 { return "+\(mid)°" }
            return "\(mid)°"
        }()

        return VStack(spacing: 5) {
            Text(compactBadge)
                .font(.system(size: 9.5, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(aligned ? CameraTheme.accent : .white.opacity(0.85))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.48))
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(aligned ? CameraTheme.accent.opacity(0.75) : Color.white.opacity(0.18), lineWidth: 0.5)
                )

            ZStack {
                // Vertical tick ladder
                Canvas { context, size in
                    let xRight = size.width - 4
                    for i in 0...10 {
                        let y = CGFloat(i) / 10.0 * size.height
                        let major = (i % 5 == 0)
                        var tick = Path()
                        tick.move(to: CGPoint(x: xRight - (major ? 9 : 4.5), y: y))
                        tick.addLine(to: CGPoint(x: xRight, y: y))
                        context.stroke(tick, with: .color(.white.opacity(major ? 0.5 : 0.25)), lineWidth: major ? 1.0 : 0.7)
                    }
                }
                .frame(width: 24, height: trackHeight)

                // Target pitch zone bracket
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(aligned ? CameraTheme.accent.opacity(0.75) : CameraTheme.accent.opacity(0.32))
                    .frame(width: 2.5, height: zoneHeight)
                    .offset(x: 9.5, y: zoneCenterY)

                // Crisp horizontal live indicator needle
                HStack(spacing: 2) {
                    Rectangle()
                        .fill(aligned ? CameraTheme.accent : .white)
                        .frame(width: 14, height: aligned ? 2.0 : 1.5)
                        .shadow(color: .black.opacity(0.65), radius: 1.5)
                }
                .offset(x: 4, y: currentY)
            }
            .frame(width: 24, height: trackHeight)
        }
    }
}

// MARK: - Authentic iOS Camera Overhead Flatlay Dual-Crosshair

struct FlatlayCrosshairView: View {
    let reading: AngleReading

    var body: some View {
        let aligned = reading.isRollAligned
        let maxRadius: CGFloat = 58
        let dx = max(-maxRadius, min(maxRadius, reading.flatlayOffset.x * 175))
        let dy = max(-maxRadius, min(maxRadius, reading.flatlayOffset.y * 175))

        ZStack {
            crosshairShape(size: 20, thickness: aligned ? 1.8 : 1.2)
                .foregroundColor(aligned ? CameraTheme.accent : .white.opacity(0.78))

            crosshairShape(size: 20, thickness: aligned ? 1.8 : 1.4)
                .foregroundColor(CameraTheme.accent)
                .offset(x: aligned ? 0 : dx, y: aligned ? 0 : dy)
                .animation(.interactiveSpring(response: 0.14, dampingFraction: 0.82), value: dx)
                .animation(.interactiveSpring(response: 0.14, dampingFraction: 0.82), value: dy)
        }
        .shadow(color: .black.opacity(0.55), radius: 1.5)
        .allowsHitTesting(false)
    }

    private func crosshairShape(size: CGFloat, thickness: CGFloat) -> some View {
        ZStack {
            Rectangle().frame(width: size, height: thickness)
            Rectangle().frame(width: thickness, height: size)
        }
    }
}
