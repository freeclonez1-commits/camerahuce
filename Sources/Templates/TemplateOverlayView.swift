import SwiftUI
import UIKit

struct TemplateOverlayView: View {
    let template: CompositionTemplate?
    let ghostImage: UIImage?
    let opacity: Double
    let isMirrored: Bool
    let spiralQuarterTurns: Int
    var isThumbnail: Bool = false

    private var clampedOpacity: Double {
        isThumbnail ? 1.0 : min(max(opacity, 0.15), 0.85)
    }

    private let accentYellow = Color(red: 1.0, green: 0.839, blue: 0.039) // #FFD60A

    var body: some View {
        GeometryReader { proxy in
            if let template {
                if template.kind == .ghostImage && !isThumbnail {
                    ghostLayer(size: proxy.size)
                } else {
                    Canvas { context, size in
                        drawVectorTemplate(
                            kind: template.kind,
                            in: &context,
                            size: size
                        )
                    }
                    .scaleEffect(x: isMirrored ? -1.0 : 1.0, y: 1.0)
                    .opacity(clampedOpacity)
                }
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func ghostLayer(size: CGSize) -> some View {
        if let ghostImage {
            Image(uiImage: ghostImage)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
                .scaleEffect(x: isMirrored ? -1.0 : 1.0, y: 1.0)
                .opacity(clampedOpacity)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 26, weight: .light))
                Text("Chọn ảnh mẫu trong mục Bố cục")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundColor(.white.opacity(0.85))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Optical Stroke Primitives

    private func strokeGuide(
        _ path: Path,
        in context: inout GraphicsContext,
        color: Color = .white,
        lineWidth: CGFloat = 1.25,
        dashed: Bool = false
    ) {
        let scaledWidth = isThumbnail ? max(0.85, lineWidth * 0.82) : lineWidth
        let dashPattern: [CGFloat] = dashed
            ? (isThumbnail ? [2.8, 2.4] : [5.5, 4.5])
            : []

        let fgStyle = StrokeStyle(
            lineWidth: scaledWidth,
            lineCap: .round,
            lineJoin: .round,
            dash: dashPattern
        )

        if !isThumbnail {
            let shadowStyle = StrokeStyle(
                lineWidth: scaledWidth + 1.2,
                lineCap: .round,
                lineJoin: .round,
                dash: dashPattern
            )
            context.stroke(path, with: .color(.black.opacity(0.45)), style: shadowStyle)
        }
        context.stroke(path, with: .color(color), style: fgStyle)
    }

    private func drawFocalPoint(_ pt: CGPoint, radius: CGFloat = 4.5, in context: inout GraphicsContext) {
        let r = isThumbnail ? max(1.8, radius * 0.42) : radius
        var ring = Path()
        ring.addEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
        strokeGuide(ring, in: &context, color: accentYellow, lineWidth: isThumbnail ? 0.9 : 1.25)
    }

    private func drawFootBaseline(y: CGFloat, fromX: CGFloat, toX: CGFloat, in context: inout GraphicsContext) {
        let tick = isThumbnail ? 2.5 : 6.0
        var bar = Path()
        bar.move(to: CGPoint(x: fromX, y: y))
        bar.addLine(to: CGPoint(x: toX, y: y))
        bar.move(to: CGPoint(x: fromX, y: y - tick))
        bar.addLine(to: CGPoint(x: fromX, y: y))
        bar.move(to: CGPoint(x: toX, y: y - tick))
        bar.addLine(to: CGPoint(x: toX, y: y))
        strokeGuide(bar, in: &context, color: accentYellow.opacity(0.95), lineWidth: 1.45)
    }

    // MARK: - Editorial Vector Dispatch (34 Layouts)

    private func drawVectorTemplate(
        kind: TemplateKind,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let w = size.width
        let h = size.height

        switch kind {
        // --- 1. GRIDS (6) ---
        case .ruleOfThirds:
            drawGrid(fractions: [1.0 / 3.0, 2.0 / 3.0], w: w, h: h, in: &context, highlightIntersections: true)

        case .phiGrid:
            drawGrid(fractions: [0.382, 0.618], w: w, h: h, in: &context, highlightIntersections: true)

        case .fibonacciSpiral:
            drawFibonacciSpiral(w: w, h: h, quarterTurns: spiralQuarterTurns, in: &context)

        case .goldenTriangle:
            drawGoldenTriangle(w: w, h: h, quarterTurns: spiralQuarterTurns, in: &context)

        case .centerCrossDiagonal:
            var diag = Path()
            diag.move(to: .zero)
            diag.addLine(to: CGPoint(x: w, y: h))
            diag.move(to: CGPoint(x: w, y: 0))
            diag.addLine(to: CGPoint(x: 0, y: h))
            strokeGuide(diag, in: &context, color: .white.opacity(0.55), lineWidth: 1.0, dashed: true)

            var cross = Path()
            cross.move(to: CGPoint(x: w * 0.5, y: 0))
            cross.addLine(to: CGPoint(x: w * 0.5, y: h))
            cross.move(to: CGPoint(x: 0, y: h * 0.5))
            cross.addLine(to: CGPoint(x: w, y: h * 0.5))
            strokeGuide(cross, in: &context, color: .white.opacity(0.9), lineWidth: 1.15)
            drawFocalPoint(CGPoint(x: w * 0.5, y: h * 0.5), radius: 9, in: &context)

        case .cinemaAnamorphic:
            // 2.39:1 letterbox safe frame guides centered inside viewport
            let bandH = max(h * 0.24, (h - w / 2.39) * 0.5)
            let topMask = CGRect(x: 0, y: 0, width: w, height: bandH)
            let botMask = CGRect(x: 0, y: h - bandH, width: w, height: bandH)
            context.fill(Path(topMask), with: .color(.black.opacity(isThumbnail ? 0.55 : 0.42)))
            context.fill(Path(botMask), with: .color(.black.opacity(isThumbnail ? 0.55 : 0.42)))

            var bars = Path()
            bars.move(to: CGPoint(x: 0, y: bandH))
            bars.addLine(to: CGPoint(x: w, y: bandH))
            bars.move(to: CGPoint(x: 0, y: h - bandH))
            bars.addLine(to: CGPoint(x: w, y: h - bandH))
            strokeGuide(bars, in: &context, color: accentYellow.opacity(0.9), lineWidth: 1.2)

            // Center 1/3 vertical safe lines inside active scope
            var inner = Path()
            inner.move(to: CGPoint(x: w / 3.0, y: bandH))
            inner.addLine(to: CGPoint(x: w / 3.0, y: h - bandH))
            inner.move(to: CGPoint(x: 2.0 * w / 3.0, y: bandH))
            inner.addLine(to: CGPoint(x: 2.0 * w / 3.0, y: h - bandH))
            strokeGuide(inner, in: &context, color: .white.opacity(0.45), lineWidth: 0.9, dashed: true)

        // --- 2. PORTRAIT (6) ---
        case .fullBodyHack:
            drawFootBaseline(y: h * 0.93, fromX: w * 0.20, toX: w * 0.80, in: &context)
            var headroom = Path()
            headroom.move(to: CGPoint(x: w * 0.30, y: h * 0.22))
            headroom.addLine(to: CGPoint(x: w * 0.70, y: h * 0.22))
            strokeGuide(headroom, in: &context, color: .white.opacity(0.5), lineWidth: 1.0, dashed: true)
            drawEditorialStandingPose(
                cx: w * 0.50, topY: h * 0.25, bottomY: h * 0.93, scale: w * 0.23,
                variant: .contrapposto, in: &context
            )

        case .threeQuarterPose:
            // Cut gently below hip / mid-thigh (never on knee joint), one hand at waist
            let bottomCrop = h * 0.98
            var eyeLine = Path()
            eyeLine.move(to: CGPoint(x: w * 0.14, y: h * 0.25))
            eyeLine.addLine(to: CGPoint(x: w * 0.86, y: h * 0.25))
            strokeGuide(eyeLine, in: &context, color: accentYellow.opacity(0.85), lineWidth: 1.0, dashed: true)
            drawEditorialStandingPose(
                cx: w * 0.48, topY: h * 0.17, bottomY: bottomCrop + h * 0.22, scale: w * 0.30,
                variant: .handOnHip, in: &context
            )
            drawFocalPoint(CGPoint(x: w * 0.48, y: h * 0.25), radius: 4.5, in: &context)

        case .halfBody:
            let cx = w * 0.42
            drawBustSilhouette(cx: cx, headY: h * 0.18, headH: h * 0.16, shoulderHalf: w * 0.24, bottomY: h * 0.98, in: &context)
            var eyeLine = Path()
            eyeLine.move(to: CGPoint(x: w * 0.12, y: h * 0.27))
            eyeLine.addLine(to: CGPoint(x: w * 0.88, y: h * 0.27))
            strokeGuide(eyeLine, in: &context, color: accentYellow, lineWidth: 1.1, dashed: true)
            drawFocalPoint(CGPoint(x: cx, y: h * 0.27), radius: 4.5, in: &context)

        case .headshot:
            let cx = w * 0.50
            drawBustSilhouette(cx: cx, headY: h * 0.15, headH: h * 0.34, shoulderHalf: w * 0.42, bottomY: h * 0.98, in: &context)
            let eyeY = h * 0.32
            var eyeAxis = Path()
            eyeAxis.move(to: CGPoint(x: w * 0.16, y: eyeY))
            eyeAxis.addLine(to: CGPoint(x: w * 0.84, y: eyeY))
            strokeGuide(eyeAxis, in: &context, color: accentYellow, lineWidth: 1.15, dashed: true)
            drawFocalPoint(CGPoint(x: cx - w * 0.08, y: eyeY), radius: 4.0, in: &context)
            drawFocalPoint(CGPoint(x: cx + w * 0.08, y: eyeY), radius: 4.0, in: &context)

        case .overShoulderBack:
            // Back view looking over left shoulder + directional gaze arrow
            let cx = w * 0.58
            var body = Path()
            let headR = CGRect(x: cx - w * 0.095, y: h * 0.20, width: w * 0.18, height: h * 0.15)
            body.addEllipse(in: headR)
            // Back & turned shoulders
            body.move(to: CGPoint(x: cx - w * 0.04, y: headR.maxY + h * 0.01))
            body.addQuadCurve(to: CGPoint(x: cx - w * 0.25, y: h * 0.44), control: CGPoint(x: cx - w * 0.22, y: h * 0.37))
            body.addQuadCurve(to: CGPoint(x: cx - w * 0.20, y: h * 0.72), control: CGPoint(x: cx - w * 0.28, y: h * 0.58))
            body.addLine(to: CGPoint(x: cx - w * 0.22, y: h * 0.98))

            body.move(to: CGPoint(x: cx + w * 0.03, y: headR.maxY + h * 0.01))
            body.addQuadCurve(to: CGPoint(x: cx + w * 0.19, y: h * 0.46), control: CGPoint(x: cx + w * 0.18, y: h * 0.38))
            body.addLine(to: CGPoint(x: cx + w * 0.17, y: h * 0.98))
            // Spine curve accent
            body.move(to: CGPoint(x: cx, y: h * 0.39))
            body.addQuadCurve(to: CGPoint(x: cx - w * 0.02, y: h * 0.76), control: CGPoint(x: cx + w * 0.03, y: h * 0.56))
            strokeGuide(body, in: &context, color: .white, lineWidth: 1.45)

            // Look-back arc toward left negative space
            var gaze = Path()
            gaze.move(to: CGPoint(x: headR.minX, y: headR.midY))
            gaze.addQuadCurve(to: CGPoint(x: w * 0.16, y: h * 0.29), control: CGPoint(x: w * 0.32, y: h * 0.23))
            strokeGuide(gaze, in: &context, color: accentYellow, lineWidth: 1.15, dashed: true)
            drawFocalPoint(CGPoint(x: headR.minX + w * 0.03, y: headR.midY), radius: 4.0, in: &context)

        case .mirrorSelfieOOTD:
            // Subtle mirror frame + standing OOTD pose holding iPhone clear of face
            let frameRect = CGRect(x: w * 0.08, y: h * 0.06, width: w * 0.84, height: h * 0.89)
            var mirror = Path()
            mirror.addRoundedRect(in: frameRect, cornerSize: CGSize(width: w * 0.06, height: w * 0.06))
            strokeGuide(mirror, in: &context, color: .white.opacity(0.45), lineWidth: 1.0, dashed: true)

            drawFootBaseline(y: h * 0.92, fromX: w * 0.22, toX: w * 0.78, in: &context)
            drawEditorialStandingPose(
                cx: w * 0.49, topY: h * 0.20, bottomY: h * 0.92, scale: w * 0.22,
                variant: .contrapposto, in: &context
            )
            // Phone box positioned right of chin (never blocking face)
            let phoneRect = CGRect(x: w * 0.56, y: h * 0.34, width: w * 0.09, height: h * 0.105)
            var phone = Path()
            phone.addRoundedRect(in: phoneRect, cornerSize: CGSize(width: 2.5, height: 2.5))
            strokeGuide(phone, in: &context, color: accentYellow, lineWidth: 1.35)

        // --- 3. STREET & TRAVEL (5) ---
        case .streetWalking:
            // Perspective sidewalk lines + dynamic mid-stride walking figure on left 1/3
            var street = Path()
            street.move(to: CGPoint(x: 0, y: h * 0.96))
            street.addLine(to: CGPoint(x: w * 0.65, y: h * 0.50))
            street.move(to: CGPoint(x: w, y: h * 0.82))
            street.addLine(to: CGPoint(x: w * 0.65, y: h * 0.50))
            strokeGuide(street, in: &context, color: .white.opacity(0.45), lineWidth: 1.0, dashed: true)

            drawFootBaseline(y: h * 0.91, fromX: w * 0.14, toX: w * 0.66, in: &context)
            drawEditorialStandingPose(
                cx: w * 0.40, topY: h * 0.23, bottomY: h * 0.91, scale: w * 0.22,
                variant: .walkingStride, in: &context
            )

        case .landmarkCheckin:
            // Tall tower/landmark occupying right-upper 2/3, smaller traveler standing at lower-left 1/3
            var landmark = Path()
            landmark.move(to: CGPoint(x: w * 0.48, y: h * 0.86))
            landmark.addLine(to: CGPoint(x: w * 0.57, y: h * 0.16))
            landmark.addLine(to: CGPoint(x: w * 0.68, y: h * 0.08))
            landmark.addLine(to: CGPoint(x: w * 0.79, y: h * 0.16))
            landmark.addLine(to: CGPoint(x: w * 0.88, y: h * 0.86))
            landmark.move(to: CGPoint(x: w * 0.54, y: h * 0.34))
            landmark.addLine(to: CGPoint(x: w * 0.82, y: h * 0.34))
            landmark.move(to: CGPoint(x: w * 0.51, y: h * 0.58))
            landmark.addLine(to: CGPoint(x: w * 0.85, y: h * 0.58))
            strokeGuide(landmark, in: &context, color: .white.opacity(0.65), lineWidth: 1.15, dashed: true)

            drawFootBaseline(y: h * 0.90, fromX: w * 0.14, toX: w * 0.42, in: &context)
            drawEditorialStandingPose(
                cx: w * 0.28, topY: h * 0.48, bottomY: h * 0.90, scale: w * 0.15,
                variant: .contrapposto, in: &context
            )
            drawFocalPoint(CGPoint(x: w * 0.68, y: h * 0.22), radius: 5.0, in: &context)

        case .railingBalcony:
            // Diagonal balcony railing + leaning silhouette looking out
            var rail = Path()
            rail.move(to: CGPoint(x: 0, y: h * 0.62))
            rail.addLine(to: CGPoint(x: w, y: h * 0.48))
            rail.move(to: CGPoint(x: 0, y: h * 0.66))
            rail.addLine(to: CGPoint(x: w, y: h * 0.52))
            for frac in [0.16, 0.36, 0.56, 0.76] as [CGFloat] {
                let topY = h * (0.66 - 0.14 * frac)
                rail.move(to: CGPoint(x: w * frac, y: topY))
                rail.addLine(to: CGPoint(x: w * frac, y: h))
            }
            strokeGuide(rail, in: &context, color: accentYellow.opacity(0.8), lineWidth: 1.15, dashed: true)

            drawBustSilhouette(cx: w * 0.40, headY: h * 0.24, headH: h * 0.13, shoulderHalf: w * 0.20, bottomY: h * 0.88, in: &context)
            drawFocalPoint(CGPoint(x: w * 0.40, y: h * 0.305), radius: 4.5, in: &context)

        case .stairsLowAngle:
            // Perspective converging staircase steps + seated/standing hero looking down
            var stairs = Path()
            for i in 0..<5 {
                let t = CGFloat(i) / 4.0
                let y = h * (0.94 - t * 0.38)
                let lx = w * (0.04 + t * 0.14)
                let rx = w * (0.96 - t * 0.14)
                stairs.move(to: CGPoint(x: lx, y: y))
                stairs.addLine(to: CGPoint(x: rx, y: y))
            }
            stairs.move(to: CGPoint(x: w * 0.04, y: h * 0.94))
            stairs.addLine(to: CGPoint(x: w * 0.26, y: h * 0.36))
            stairs.move(to: CGPoint(x: w * 0.96, y: h * 0.94))
            stairs.addLine(to: CGPoint(x: w * 0.74, y: h * 0.36))
            strokeGuide(stairs, in: &context, color: .white.opacity(0.55), lineWidth: 1.0, dashed: true)

            drawEditorialStandingPose(
                cx: w * 0.50, topY: h * 0.19, bottomY: h * 0.76, scale: w * 0.21,
                variant: .handOnHip, in: &context
            )

        case .crosswalkCandid:
            // Diagonal zebra crosswalk stripes converging to horizon
            let vp = CGPoint(x: w * 0.52, y: h * 0.40)
            var stripes = Path()
            for offset in [-0.42, -0.22, -0.02, 0.18, 0.38] as [CGFloat] {
                let bx = w * (0.5 + offset)
                let bw = w * 0.10
                stripes.move(to: CGPoint(x: bx - bw * 0.5, y: h * 0.98))
                stripes.addLine(to: CGPoint(x: vp.x + (bx - bw * 0.5 - vp.x) * 0.38, y: h * 0.64))
                stripes.addLine(to: CGPoint(x: vp.x + (bx + bw * 0.5 - vp.x) * 0.38, y: h * 0.64))
                stripes.addLine(to: CGPoint(x: bx + bw * 0.5, y: h * 0.98))
                stripes.closeSubpath()
            }
            strokeGuide(stripes, in: &context, color: accentYellow.opacity(0.65), lineWidth: 1.0, dashed: true)
            drawEditorialStandingPose(
                cx: w * 0.44, topY: h * 0.25, bottomY: h * 0.86, scale: w * 0.20,
                variant: .walkingStride, in: &context
            )

        // --- 4. CAFE & SEATED (4) ---
        case .sittingCafe:
            let headCenter = CGPoint(x: w * 0.37, y: h * 0.25)
            drawSeatedPose(headCenter: headCenter, w: w, h: h, in: &context)
            var table = Path()
            table.move(to: CGPoint(x: w * 0.52, y: h * 0.52))
            table.addLine(to: CGPoint(x: w * 0.92, y: h * 0.52))
            table.move(to: CGPoint(x: w * 0.72, y: h * 0.52))
            table.addLine(to: CGPoint(x: w * 0.72, y: h * 0.90))
            strokeGuide(table, in: &context, color: accentYellow.opacity(0.9), lineWidth: 1.2, dashed: true)
            drawFocalPoint(headCenter, radius: 4.5, in: &context)

        case .cafeTableAcross:
            // POV across cafe table: blurred cup foreground + person framed at upper-center
            drawBustSilhouette(cx: w * 0.50, headY: h * 0.19, headH: h * 0.145, shoulderHalf: w * 0.24, bottomY: h * 0.66, in: &context)
            var tableEdge = Path()
            tableEdge.move(to: CGPoint(x: 0, y: h * 0.64))
            tableEdge.addQuadCurve(to: CGPoint(x: w, y: h * 0.64), control: CGPoint(x: w * 0.5, y: h * 0.60))
            strokeGuide(tableEdge, in: &context, color: accentYellow, lineWidth: 1.25)

            // Foreground coffee cup on right third
            let cupCenter = CGPoint(x: w * 0.73, y: h * 0.78)
            var cup = Path()
            cup.addEllipse(in: CGRect(x: cupCenter.x - w * 0.11, y: cupCenter.y - h * 0.04, width: w * 0.22, height: h * 0.06))
            cup.move(to: CGPoint(x: cupCenter.x - w * 0.11, y: cupCenter.y - h * 0.01))
            cup.addLine(to: CGPoint(x: cupCenter.x - w * 0.08, y: cupCenter.y + h * 0.11))
            cup.addQuadCurve(to: CGPoint(x: cupCenter.x + w * 0.08, y: cupCenter.y + h * 0.11), control: CGPoint(x: cupCenter.x, y: cupCenter.y + h * 0.13))
            cup.addLine(to: CGPoint(x: cupCenter.x + w * 0.11, y: cupCenter.y - h * 0.01))
            strokeGuide(cup, in: &context, color: .white.opacity(0.85), lineWidth: 1.2)
            drawFocalPoint(CGPoint(x: w * 0.50, y: h * 0.26), radius: 4.5, in: &context)

        case .windowSideLight:
            // Vertical window mullions on left casting side light onto subject at right 2/3
            var win = Path()
            win.addRect(CGRect(x: w * 0.08, y: h * 0.10, width: w * 0.28, height: h * 0.76))
            win.move(to: CGPoint(x: w * 0.08, y: h * 0.48))
            win.addLine(to: CGPoint(x: w * 0.36, y: h * 0.48))
            win.move(to: CGPoint(x: w * 0.22, y: h * 0.10))
            win.addLine(to: CGPoint(x: w * 0.22, y: h * 0.86))
            strokeGuide(win, in: &context, color: accentYellow.opacity(0.75), lineWidth: 1.15, dashed: true)

            drawBustSilhouette(cx: w * 0.62, headY: h * 0.22, headH: h * 0.16, shoulderHalf: w * 0.24, bottomY: h * 0.96, in: &context)
            drawFocalPoint(CGPoint(x: w * 0.58, y: h * 0.30), radius: 4.5, in: &context)

        case .holdingCupClose:
            drawBustSilhouette(cx: w * 0.46, headY: h * 0.17, headH: h * 0.18, shoulderHalf: w * 0.28, bottomY: h * 0.98, in: &context)
            // Small raised cup offset near chest/chin right
            let cx = w * 0.60
            let cy = h * 0.56
            var cup = Path()
            cup.addRoundedRect(in: CGRect(x: cx - w * 0.075, y: cy - h * 0.06, width: w * 0.15, height: h * 0.14), cornerSize: CGSize(width: 4, height: 4))
            cup.move(to: CGPoint(x: cx + w * 0.02, y: cy - h * 0.06))
            cup.addLine(to: CGPoint(x: cx + w * 0.06, y: cy - h * 0.13))
            strokeGuide(cup, in: &context, color: accentYellow, lineWidth: 1.3)
            drawFocalPoint(CGPoint(x: w * 0.46, y: h * 0.26), radius: 4.5, in: &context)

        // --- 5. COUPLE & GROUP (4) ---
        case .couple:
            drawFootBaseline(y: h * 0.92, fromX: w * 0.14, toX: w * 0.86, in: &context)
            drawEditorialStandingPose(cx: w * 0.37, topY: h * 0.22, bottomY: h * 0.92, scale: w * 0.20, variant: .contrapposto, in: &context)
            drawEditorialStandingPose(cx: w * 0.63, topY: h * 0.27, bottomY: h * 0.92, scale: w * 0.19, variant: .handOnHip, in: &context)

        case .coupleWalkingHand:
            drawFootBaseline(y: h * 0.90, fromX: w * 0.16, toX: w * 0.84, in: &context)
            drawEditorialStandingPose(cx: w * 0.36, topY: h * 0.24, bottomY: h * 0.90, scale: w * 0.18, variant: .walkingStride, in: &context)
            drawEditorialStandingPose(cx: w * 0.64, topY: h * 0.28, bottomY: h * 0.90, scale: w * 0.18, variant: .walkingStride, in: &context)
            // Joined hands link indicator
            var link = Path()
            link.move(to: CGPoint(x: w * 0.44, y: h * 0.56))
            link.addQuadCurve(to: CGPoint(x: w * 0.56, y: h * 0.56), control: CGPoint(x: w * 0.50, y: h * 0.61))
            strokeGuide(link, in: &context, color: accentYellow, lineWidth: 1.45)

        case .coupleCloseHalf:
            // Intimate triangle framing of 2 upper bodies
            drawBustSilhouette(cx: w * 0.38, headY: h * 0.20, headH: h * 0.18, shoulderHalf: w * 0.24, bottomY: h * 0.98, in: &context)
            drawBustSilhouette(cx: w * 0.64, headY: h * 0.26, headH: h * 0.17, shoulderHalf: w * 0.22, bottomY: h * 0.98, in: &context)
            var eyeLine = Path()
            eyeLine.move(to: CGPoint(x: w * 0.14, y: h * 0.30))
            eyeLine.addLine(to: CGPoint(x: w * 0.86, y: h * 0.30))
            strokeGuide(eyeLine, in: &context, color: accentYellow.opacity(0.8), lineWidth: 1.0, dashed: true)

        case .groupTriangleThree:
            // 3-person staggered pyramid: center tallest, flanking slightly forward
            drawFootBaseline(y: h * 0.92, fromX: w * 0.10, toX: w * 0.90, in: &context)
            var pyramid = Path()
            pyramid.move(to: CGPoint(x: w * 0.50, y: h * 0.18))
            pyramid.addLine(to: CGPoint(x: w * 0.14, y: h * 0.88))
            pyramid.addLine(to: CGPoint(x: w * 0.86, y: h * 0.88))
            pyramid.closeSubpath()
            strokeGuide(pyramid, in: &context, color: accentYellow.opacity(0.6), lineWidth: 1.0, dashed: true)

            drawEditorialStandingPose(cx: w * 0.50, topY: h * 0.21, bottomY: h * 0.88, scale: w * 0.16, variant: .contrapposto, in: &context)
            drawEditorialStandingPose(cx: w * 0.25, topY: h * 0.29, bottomY: h * 0.92, scale: w * 0.16, variant: .handOnHip, in: &context)
            drawEditorialStandingPose(cx: w * 0.75, topY: h * 0.29, bottomY: h * 0.92, scale: w * 0.16, variant: .contrapposto, in: &context)

        // --- 6. FOOD & OBJECTS (3) ---
        case .flatlayTable:
            let heroCenter = CGPoint(x: w * 0.42, y: h * 0.58)
            let sideCenter = CGPoint(x: w * 0.73, y: h * 0.31)
            let cupCenter = CGPoint(x: w * 0.25, y: h * 0.25)
            let rHero = min(w, h) * 0.26
            let rSide = min(w, h) * 0.145
            let rCup = min(w, h) * 0.095

            var triangle = Path()
            triangle.move(to: heroCenter)
            triangle.addLine(to: sideCenter)
            triangle.addLine(to: cupCenter)
            triangle.closeSubpath()
            strokeGuide(triangle, in: &context, color: accentYellow.opacity(0.8), lineWidth: 1.05, dashed: true)

            var dishes = Path()
            dishes.addEllipse(in: CGRect(x: heroCenter.x - rHero, y: heroCenter.y - rHero, width: rHero * 2, height: rHero * 2))
            dishes.addEllipse(in: CGRect(x: heroCenter.x - rHero * 0.72, y: heroCenter.y - rHero * 0.72, width: rHero * 1.44, height: rHero * 1.44))
            dishes.addEllipse(in: CGRect(x: sideCenter.x - rSide, y: sideCenter.y - rSide, width: rSide * 2, height: rSide * 2))
            dishes.addEllipse(in: CGRect(x: cupCenter.x - rCup, y: cupCenter.y - rCup, width: rCup * 2, height: rCup * 2))
            strokeGuide(dishes, in: &context, color: .white, lineWidth: 1.35)
            drawFocalPoint(heroCenter, radius: 5.0, in: &context)

        case .food45Degree:
            let plateRect = CGRect(x: w * 0.14, y: h * 0.49, width: w * 0.66, height: h * 0.29)
            let innerRect = plateRect.insetBy(dx: w * 0.08, dy: h * 0.045)
            var plate = Path()
            plate.addEllipse(in: plateRect)
            plate.addEllipse(in: innerRect)
            strokeGuide(plate, in: &context, color: .white, lineWidth: 1.45)

            var bgCup = Path()
            let cupTop = CGRect(x: w * 0.66, y: h * 0.20, width: w * 0.18, height: h * 0.055)
            bgCup.addEllipse(in: cupTop)
            bgCup.move(to: CGPoint(x: cupTop.minX, y: cupTop.midY))
            bgCup.addLine(to: CGPoint(x: cupTop.minX + w * 0.02, y: h * 0.39))
            bgCup.addLine(to: CGPoint(x: cupTop.maxX - w * 0.02, y: h * 0.39))
            bgCup.addLine(to: CGPoint(x: cupTop.maxX, y: cupTop.midY))
            strokeGuide(bgCup, in: &context, color: accentYellow, lineWidth: 1.15, dashed: true)
            drawFocalPoint(CGPoint(x: plateRect.midX, y: plateRect.midY), radius: 5.0, in: &context)

        case .drinkCup:
            let cx = w * 0.50
            let rimRect = CGRect(x: cx - w * 0.18, y: h * 0.30, width: w * 0.36, height: h * 0.075)
            let baseRect = CGRect(x: cx - w * 0.13, y: h * 0.72, width: w * 0.26, height: h * 0.055)
            var cup = Path()
            cup.addEllipse(in: rimRect)
            cup.move(to: CGPoint(x: rimRect.minX, y: rimRect.midY))
            cup.addLine(to: CGPoint(x: baseRect.minX, y: baseRect.midY))
            cup.move(to: CGPoint(x: rimRect.maxX, y: rimRect.midY))
            cup.addLine(to: CGPoint(x: baseRect.maxX, y: baseRect.midY))
            cup.addEllipse(in: baseRect)
            cup.move(to: CGPoint(x: cx + w * 0.03, y: rimRect.midY))
            cup.addLine(to: CGPoint(x: cx + w * 0.12, y: h * 0.15))
            strokeGuide(cup, in: &context, color: .white, lineWidth: 1.45)
            drawFocalPoint(CGPoint(x: cx, y: h * 0.50), radius: 4.5, in: &context)

        // --- 7. LANDSCAPE & ARCHITECTURE (5) ---
        case .horizonLowerThird:
            drawHorizonTemplate(horizonY: h * (2.0 / 3.0), w: w, h: h, skyDominant: true, in: &context)

        case .horizonUpperThird:
            drawHorizonTemplate(horizonY: h * (1.0 / 3.0), w: w, h: h, skyDominant: false, in: &context)

        case .leadingLinesCenter:
            let vp = CGPoint(x: w * 0.5, y: h * 0.42)
            var horizon = Path()
            horizon.move(to: CGPoint(x: 0, y: vp.y))
            horizon.addLine(to: CGPoint(x: w, y: vp.y))
            strokeGuide(horizon, in: &context, color: accentYellow, lineWidth: 1.2)

            var rays = Path()
            let anchors = [
                CGPoint(x: 0, y: h),
                CGPoint(x: w * 0.22, y: h),
                CGPoint(x: w * 0.78, y: h),
                CGPoint(x: w, y: h),
                CGPoint(x: 0, y: h * 0.15),
                CGPoint(x: w, y: h * 0.15)
            ]
            for pt in anchors {
                rays.move(to: pt)
                rays.addLine(to: vp)
            }
            strokeGuide(rays, in: &context, color: .white.opacity(0.85), lineWidth: 1.1, dashed: true)
            drawFocalPoint(vp, radius: 6.0, in: &context)

        case .architectureSymmetry:
            var centerAxis = Path()
            centerAxis.move(to: CGPoint(x: w * 0.5, y: h * 0.05))
            centerAxis.addLine(to: CGPoint(x: w * 0.5, y: h * 0.95))
            strokeGuide(centerAxis, in: &context, color: accentYellow, lineWidth: 1.3)

            var verticals = Path()
            for frac in [0.18, 0.34, 0.66, 0.82] as [CGFloat] {
                verticals.move(to: CGPoint(x: w * frac, y: h * 0.12))
                verticals.addLine(to: CGPoint(x: w * frac, y: h * 0.90))
            }
            verticals.move(to: CGPoint(x: w * 0.18, y: h * 0.28))
            verticals.addQuadCurve(to: CGPoint(x: w * 0.82, y: h * 0.28), control: CGPoint(x: w * 0.5, y: h * 0.10))
            verticals.move(to: CGPoint(x: w * 0.12, y: h * 0.90))
            verticals.addLine(to: CGPoint(x: w * 0.88, y: h * 0.90))
            strokeGuide(verticals, in: &context, color: .white.opacity(0.85), lineWidth: 1.1, dashed: true)

        case .naturalFrameArch:
            // Framing arch / doorway enclosing centered subject reticle
            var arch = Path()
            arch.move(to: CGPoint(x: w * 0.16, y: h * 0.94))
            arch.addLine(to: CGPoint(x: w * 0.16, y: h * 0.38))
            arch.addQuadCurve(to: CGPoint(x: w * 0.84, y: h * 0.38), control: CGPoint(x: w * 0.50, y: h * 0.02))
            arch.addLine(to: CGPoint(x: w * 0.84, y: h * 0.94))
            strokeGuide(arch, in: &context, color: .white.opacity(0.9), lineWidth: 1.45)

            var innerArch = Path()
            innerArch.move(to: CGPoint(x: w * 0.24, y: h * 0.94))
            innerArch.addLine(to: CGPoint(x: w * 0.24, y: h * 0.41))
            innerArch.addQuadCurve(to: CGPoint(x: w * 0.76, y: h * 0.41), control: CGPoint(x: w * 0.50, y: h * 0.12))
            innerArch.addLine(to: CGPoint(x: w * 0.76, y: h * 0.94))
            strokeGuide(innerArch, in: &context, color: accentYellow.opacity(0.75), lineWidth: 1.0, dashed: true)
            drawFocalPoint(CGPoint(x: w * 0.50, y: h * 0.58), radius: 6.5, in: &context)

        // --- 8. GHOST IMAGE (1) ---
        case .ghostImage:
            if isThumbnail {
                var box = Path()
                box.addRoundedRect(in: CGRect(x: w * 0.18, y: h * 0.18, width: w * 0.64, height: h * 0.64), cornerSize: CGSize(width: 4, height: 4))
                strokeGuide(box, in: &context, color: accentYellow.opacity(0.85), lineWidth: 1.1, dashed: true)
            }
        }
    }

    // MARK: - Editorial Human Pose Helpers

    private enum StandingPoseVariant {
        case contrapposto
        case handOnHip
        case walkingStride
    }

    private func drawEditorialStandingPose(
        cx: CGFloat,
        topY: CGFloat,
        bottomY: CGFloat,
        scale shoulderW: CGFloat,
        variant: StandingPoseVariant,
        in context: inout GraphicsContext
    ) {
        let totalH = bottomY - topY
        let headH = totalH * 0.125
        let headW = headH * 0.76
        let neckY = topY + headH
        let shoulderY = topY + headH * 1.28
        let waistY = topY + totalH * 0.41
        let hipY = topY + totalH * 0.49
        let halfS = shoulderW * 0.5
        let halfW = shoulderW * 0.31
        let halfH = shoulderW * 0.42

        var fig = Path()
        // Smooth head oval tilted very slightly
        fig.addEllipse(in: CGRect(x: cx - headW * 0.5, y: topY, width: headW, height: headH))

        // Neck -> shoulders -> waist -> hip
        fig.move(to: CGPoint(x: cx - headW * 0.20, y: neckY))
        fig.addQuadCurve(to: CGPoint(x: cx - halfS, y: shoulderY + totalH * 0.04), control: CGPoint(x: cx - halfS * 0.85, y: shoulderY - totalH * 0.01))
        fig.addQuadCurve(to: CGPoint(x: cx - halfW, y: waistY), control: CGPoint(x: cx - halfS * 0.82, y: (shoulderY + waistY) * 0.52))
        fig.addQuadCurve(to: CGPoint(x: cx - halfH, y: hipY), control: CGPoint(x: cx - halfH * 0.98, y: waistY + totalH * 0.03))

        fig.move(to: CGPoint(x: cx + headW * 0.20, y: neckY))
        fig.addQuadCurve(to: CGPoint(x: cx + halfS, y: shoulderY + totalH * 0.04), control: CGPoint(x: cx + halfS * 0.85, y: shoulderY - totalH * 0.01))
        fig.addQuadCurve(to: CGPoint(x: cx + halfW, y: waistY), control: CGPoint(x: cx + halfS * 0.82, y: (shoulderY + waistY) * 0.52))
        fig.addQuadCurve(to: CGPoint(x: cx + halfH, y: hipY), control: CGPoint(x: cx + halfH * 0.98, y: waistY + totalH * 0.03))

        // Articulated arms & two distinct legs by variant
        switch variant {
        case .contrapposto:
            // Left arm relaxed along side, right arm gently angled out
            fig.move(to: CGPoint(x: cx - halfS, y: shoulderY + totalH * 0.04))
            fig.addQuadCurve(to: CGPoint(x: cx - halfH * 1.18, y: hipY + totalH * 0.03), control: CGPoint(x: cx - halfS * 1.15, y: waistY))
            fig.move(to: CGPoint(x: cx + halfS, y: shoulderY + totalH * 0.04))
            fig.addQuadCurve(to: CGPoint(x: cx + halfH * 1.05, y: hipY + totalH * 0.02), control: CGPoint(x: cx + halfS * 1.32, y: waistY))
            // Standing weight leg + slight forward elongated step leg
            fig.move(to: CGPoint(x: cx - halfH, y: hipY))
            fig.addLine(to: CGPoint(x: cx - halfH * 0.56, y: bottomY))
            fig.move(to: CGPoint(x: cx - halfH * 0.08, y: hipY + totalH * 0.04))
            fig.addLine(to: CGPoint(x: cx - halfH * 0.25, y: bottomY))
            fig.move(to: CGPoint(x: cx + halfH, y: hipY))
            fig.addQuadCurve(to: CGPoint(x: cx + halfH * 0.96, y: bottomY - totalH * 0.02), control: CGPoint(x: cx + halfH * 1.25, y: hipY + totalH * 0.25))
            fig.move(to: CGPoint(x: cx + halfH * 0.08, y: hipY + totalH * 0.04))
            fig.addQuadCurve(to: CGPoint(x: cx + halfH * 0.65, y: bottomY - totalH * 0.02), control: CGPoint(x: cx + halfH * 0.72, y: hipY + totalH * 0.25))

        case .handOnHip:
            // Left arm relaxed, right elbow bent sharply with hand tucked at waist/hip
            fig.move(to: CGPoint(x: cx - halfS, y: shoulderY + totalH * 0.04))
            fig.addQuadCurve(to: CGPoint(x: cx - halfH * 1.15, y: hipY + totalH * 0.04), control: CGPoint(x: cx - halfS * 1.14, y: waistY))
            fig.move(to: CGPoint(x: cx + halfS, y: shoulderY + totalH * 0.04))
            fig.addLine(to: CGPoint(x: cx + halfS * 1.56, y: waistY - totalH * 0.01))
            fig.addLine(to: CGPoint(x: cx + halfH * 0.85, y: hipY - totalH * 0.02))
            // Two poised legs
            fig.move(to: CGPoint(x: cx - halfH, y: hipY))
            fig.addLine(to: CGPoint(x: cx - halfH * 0.62, y: bottomY))
            fig.move(to: CGPoint(x: cx + halfH, y: hipY))
            fig.addQuadCurve(to: CGPoint(x: cx + halfH * 0.78, y: bottomY), control: CGPoint(x: cx + halfH * 1.18, y: hipY + totalH * 0.26))
            fig.move(to: CGPoint(x: cx, y: hipY + totalH * 0.05))
            fig.addLine(to: CGPoint(x: cx - halfH * 0.25, y: bottomY))

        case .walkingStride:
            // Swinging arms
            fig.move(to: CGPoint(x: cx - halfS, y: shoulderY + totalH * 0.04))
            fig.addLine(to: CGPoint(x: cx - halfS * 1.48, y: hipY))
            fig.move(to: CGPoint(x: cx + halfS, y: shoulderY + totalH * 0.04))
            fig.addLine(to: CGPoint(x: cx + halfS * 1.38, y: waistY + totalH * 0.04))
            // Dynamic A-stride legs
            fig.move(to: CGPoint(x: cx - halfH * 0.9, y: hipY))
            fig.addLine(to: CGPoint(x: cx - halfH * 1.55, y: bottomY - totalH * 0.03))
            fig.move(to: CGPoint(x: cx + halfH * 0.9, y: hipY))
            fig.addLine(to: CGPoint(x: cx + halfH * 1.45, y: bottomY))
            fig.move(to: CGPoint(x: cx, y: hipY + totalH * 0.05))
            fig.addLine(to: CGPoint(x: cx - halfH * 0.95, y: bottomY - totalH * 0.03))
            fig.move(to: CGPoint(x: cx, y: hipY + totalH * 0.05))
            fig.addLine(to: CGPoint(x: cx + halfH * 0.88, y: bottomY))
        }

        strokeGuide(fig, in: &context, color: .white, lineWidth: 1.4)
    }

    private func drawBustSilhouette(
        cx: CGFloat,
        headY: CGFloat,
        headH: CGFloat,
        shoulderHalf: CGFloat,
        bottomY: CGFloat,
        in context: inout GraphicsContext
    ) {
        let headW = headH * 0.78
        let neckY = headY + headH
        let shoulderY = neckY + headH * 0.34

        var bust = Path()
        bust.addEllipse(in: CGRect(x: cx - headW * 0.5, y: headY, width: headW, height: headH))
        // Neck & organic sloping shoulders
        bust.move(to: CGPoint(x: cx - headW * 0.21, y: neckY - 1))
        bust.addLine(to: CGPoint(x: cx - headW * 0.22, y: shoulderY - headH * 0.14))
        bust.addQuadCurve(to: CGPoint(x: cx - shoulderHalf, y: shoulderY + headH * 0.45), control: CGPoint(x: cx - shoulderHalf * 0.82, y: shoulderY - headH * 0.05))
        bust.addLine(to: CGPoint(x: cx - shoulderHalf * 0.92, y: bottomY))

        bust.move(to: CGPoint(x: cx + headW * 0.21, y: neckY - 1))
        bust.addLine(to: CGPoint(x: cx + headW * 0.22, y: shoulderY - headH * 0.14))
        bust.addQuadCurve(to: CGPoint(x: cx + shoulderHalf, y: shoulderY + headH * 0.45), control: CGPoint(x: cx + shoulderHalf * 0.82, y: shoulderY - headH * 0.05))
        bust.addLine(to: CGPoint(x: cx + shoulderHalf * 0.92, y: bottomY))

        strokeGuide(bust, in: &context, color: .white, lineWidth: 1.45)
    }

    private func drawSeatedPose(
        headCenter: CGPoint,
        w: CGFloat,
        h: CGFloat,
        in context: inout GraphicsContext
    ) {
        var pose = Path()
        pose.addEllipse(in: CGRect(x: headCenter.x - w * 0.068, y: headCenter.y - h * 0.055, width: w * 0.136, height: h * 0.11))
        // Leaning back -> hip -> elongated top leg sweeping diagonally to bottom-right
        pose.move(to: CGPoint(x: headCenter.x - w * 0.02, y: headCenter.y + h * 0.06))
        pose.addQuadCurve(to: CGPoint(x: w * 0.34, y: h * 0.56), control: CGPoint(x: w * 0.29, y: h * 0.42))
        pose.addQuadCurve(to: CGPoint(x: w * 0.78, y: h * 0.90), control: CGPoint(x: w * 0.58, y: h * 0.62))
        // Bent secondary knee
        pose.move(to: CGPoint(x: w * 0.38, y: h * 0.57))
        pose.addQuadCurve(to: CGPoint(x: w * 0.60, y: h * 0.88), control: CGPoint(x: w * 0.54, y: h * 0.68))
        // Arm resting toward table
        pose.move(to: CGPoint(x: headCenter.x + w * 0.03, y: headCenter.y + h * 0.11))
        pose.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.51), control: CGPoint(x: w * 0.46, y: h * 0.44))
        strokeGuide(pose, in: &context, color: .white, lineWidth: 1.45)
    }

    // MARK: - Grid & Geometric Helpers

    private func drawGrid(
        fractions: [CGFloat],
        w: CGFloat,
        h: CGFloat,
        in context: inout GraphicsContext,
        highlightIntersections: Bool
    ) {
        var grid = Path()
        for f in fractions {
            grid.move(to: CGPoint(x: w * f, y: 0))
            grid.addLine(to: CGPoint(x: w * f, y: h))
            grid.move(to: CGPoint(x: 0, y: h * f))
            grid.addLine(to: CGPoint(x: w, y: h * f))
        }
        strokeGuide(grid, in: &context, color: .white.opacity(0.85), lineWidth: 1.0)

        if highlightIntersections {
            for fx in fractions {
                for fy in fractions {
                    drawFocalPoint(CGPoint(x: w * fx, y: h * fy), radius: 4.0, in: &context)
                }
            }
        }
    }

    private func drawHorizonTemplate(
        horizonY: CGFloat,
        w: CGFloat,
        h: CGFloat,
        skyDominant: Bool,
        in context: inout GraphicsContext
    ) {
        var horizon = Path()
        horizon.move(to: CGPoint(x: 0, y: horizonY))
        horizon.addLine(to: CGPoint(x: w, y: horizonY))
        strokeGuide(horizon, in: &context, color: accentYellow, lineWidth: 1.35)

        var thirds = Path()
        thirds.move(to: CGPoint(x: w / 3.0, y: 0))
        thirds.addLine(to: CGPoint(x: w / 3.0, y: h))
        thirds.move(to: CGPoint(x: 2.0 * w / 3.0, y: 0))
        thirds.addLine(to: CGPoint(x: 2.0 * w / 3.0, y: h))
        strokeGuide(thirds, in: &context, color: .white.opacity(0.45), lineWidth: 0.9, dashed: true)

        var accent = Path()
        if skyDominant {
            accent.move(to: CGPoint(x: w * 0.08, y: horizonY))
            accent.addQuadCurve(to: CGPoint(x: w * 0.45, y: horizonY), control: CGPoint(x: w * 0.27, y: horizonY - h * 0.14))
            accent.addQuadCurve(to: CGPoint(x: w * 0.92, y: horizonY), control: CGPoint(x: w * 0.68, y: horizonY - h * 0.20))
        } else {
            accent.move(to: CGPoint(x: w * 0.12, y: h * 0.88))
            accent.addCurve(
                to: CGPoint(x: w * 0.66, y: horizonY + h * 0.04),
                control1: CGPoint(x: w * 0.72, y: h * 0.75),
                control2: CGPoint(x: w * 0.25, y: h * 0.52)
            )
        }
        strokeGuide(accent, in: &context, color: .white.opacity(0.75), lineWidth: 1.1, dashed: true)
        drawFocalPoint(CGPoint(x: w / 3.0, y: horizonY), radius: 4.5, in: &context)
    }

    private func drawGoldenTriangle(
        w: CGFloat,
        h: CGFloat,
        quarterTurns: Int,
        in context: inout GraphicsContext
    ) {
        let turns = ((quarterTurns % 4) + 4) % 4
        let flipX = (turns == 1 || turns == 2)
        let flipY = (turns == 2 || turns == 3)

        func pt(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: (flipX ? (1.0 - nx) : nx) * w, y: (flipY ? (1.0 - ny) : ny) * h)
        }

        // Main diagonal (0,1) -> (1,0)
        var diag = Path()
        diag.move(to: pt(0, 1))
        diag.addLine(to: pt(1, 0))
        strokeGuide(diag, in: &context, color: .white.opacity(0.9), lineWidth: 1.2)

        // Two perpendiculars from opposite corners onto main diagonal
        let len2 = w * w + h * h
        let t1 = (h * h) / len2
        let t2 = (w * w) / len2
        var perps = Path()
        perps.move(to: pt(0, 0))
        perps.addLine(to: pt(t1, 1.0 - t1))
        perps.move(to: pt(1, 1))
        perps.addLine(to: pt(t2, 1.0 - t2))
        strokeGuide(perps, in: &context, color: .white.opacity(0.7), lineWidth: 1.05, dashed: true)

        drawFocalPoint(pt(t1, 1.0 - t1), radius: 4.5, in: &context)
        drawFocalPoint(pt(t2, 1.0 - t2), radius: 4.5, in: &context)
    }

    private func drawFibonacciSpiral(
        w: CGFloat,
        h: CGFloat,
        quarterTurns: Int,
        in context: inout GraphicsContext
    ) {
        let turns = ((quarterTurns % 4) + 4) % 4
        let flipX = (turns == 1 || turns == 2)
        let flipY = (turns == 2 || turns == 3)

        func mapPoint(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            let x = flipX ? (1.0 - nx) * w : nx * w
            let y = flipY ? (1.0 - ny) * h : ny * h
            return CGPoint(x: x, y: y)
        }

        let eyeNorm = CGPoint(x: 0.724, y: 0.382)
        var spiral = Path()
        let steps = 110
        let maxTheta: CGFloat = 3.15 * .pi
        let b: CGFloat = 0.306349

        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let theta = maxTheta * (1.0 - t)
            let radius = 0.74 * exp(-b * (maxTheta - theta))
            let nx = min(max(eyeNorm.x - radius * cos(theta), 0.01), 0.99)
            let ny = min(max(eyeNorm.y + radius * sin(theta), 0.01), 0.99)
            let pt = mapPoint(nx, ny)
            if i == 0 {
                spiral.move(to: pt)
            } else {
                spiral.addLine(to: pt)
            }
        }

        var boxes = Path()
        boxes.move(to: mapPoint(0.618, 0.0))
        boxes.addLine(to: mapPoint(0.618, 1.0))
        boxes.move(to: mapPoint(0.618, 0.618))
        boxes.addLine(to: mapPoint(1.0, 0.618))
        boxes.move(to: mapPoint(0.764, 0.0))
        boxes.addLine(to: mapPoint(0.764, 0.618))
        strokeGuide(boxes, in: &context, color: .white.opacity(0.4), lineWidth: 0.9, dashed: true)
        strokeGuide(spiral, in: &context, color: .white, lineWidth: 1.4)
        drawFocalPoint(mapPoint(eyeNorm.x, eyeNorm.y), radius: 5.5, in: &context)
    }
}
