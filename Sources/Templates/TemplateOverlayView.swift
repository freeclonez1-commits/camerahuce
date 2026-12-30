import SwiftUI
import UIKit

struct TemplateOverlayView: View {
    let template: CompositionTemplate?
    let ghostImage: UIImage?
    let opacity: Double
    let isMirrored: Bool
    let spiralQuarterTurns: Int

    private var clampedOpacity: Double {
        min(max(opacity, 0.15), 0.85)
    }

    var body: some View {
        GeometryReader { proxy in
            if let template {
                if template.kind == .ghostImage {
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
                Image(systemName: "plus.rectangle.on.rectangle")
                    .font(.system(size: 28, weight: .medium))
                Text("Chọn ảnh mẫu ở thanh Bố cục bên dưới")
                    .font(.footnote.weight(.medium))
            }
            .foregroundColor(.white.opacity(0.8))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func strokeGuide(
        _ path: Path,
        in context: inout GraphicsContext,
        color: Color = .white,
        lineWidth: CGFloat = 1.4,
        dashed: Bool = false
    ) {
        let dashPattern: [CGFloat] = dashed ? [6, 5] : []
        let shadowStyle = StrokeStyle(
            lineWidth: lineWidth + 1.4,
            lineCap: .round,
            lineJoin: .round,
            dash: dashPattern
        )
        let fgStyle = StrokeStyle(
            lineWidth: lineWidth,
            lineCap: .round,
            lineJoin: .round,
            dash: dashPattern
        )
        context.stroke(path, with: .color(.black.opacity(0.45)), style: shadowStyle)
        context.stroke(path, with: .color(color), style: fgStyle)
    }

    private func drawFocalPoint(_ pt: CGPoint, radius: CGFloat = 5.0, in context: inout GraphicsContext) {
        let gold = Color(red: 1.0, green: 0.82, blue: 0.28)
        var ring = Path()
        ring.addEllipse(in: CGRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2, height: radius * 2))
        strokeGuide(ring, in: &context, color: gold, lineWidth: 1.5)
    }

    private func drawVectorTemplate(
        kind: TemplateKind,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let w = size.width
        let h = size.height
        let gold = Color(red: 1.0, green: 0.82, blue: 0.28)

        switch kind {
        case .ruleOfThirds:
            drawGrid(fractions: [1.0 / 3.0, 2.0 / 3.0], w: w, h: h, in: &context, highlightIntersections: true)

        case .phiGrid:
            drawGrid(fractions: [0.382, 0.618], w: w, h: h, in: &context, highlightIntersections: true)

        case .fibonacciSpiral:
            drawFibonacciSpiral(w: w, h: h, quarterTurns: spiralQuarterTurns, in: &context)

        case .centerCrossDiagonal:
            var diag = Path()
            diag.move(to: .zero)
            diag.addLine(to: CGPoint(x: w, y: h))
            diag.move(to: CGPoint(x: w, y: 0))
            diag.addLine(to: CGPoint(x: 0, y: h))
            strokeGuide(diag, in: &context, color: .white.opacity(0.65), lineWidth: 1.1, dashed: true)

            var cross = Path()
            cross.move(to: CGPoint(x: w * 0.5, y: 0))
            cross.addLine(to: CGPoint(x: w * 0.5, y: h))
            cross.move(to: CGPoint(x: 0, y: h * 0.5))
            cross.addLine(to: CGPoint(x: w, y: h * 0.5))
            strokeGuide(cross, in: &context, color: .white, lineWidth: 1.3)
            drawFocalPoint(CGPoint(x: w * 0.5, y: h * 0.5), radius: 10, in: &context)

        case .fullBodyHack:
            // Foot baseline anchor near bottom edge + proportional standing human silhouette
            var footLine = Path()
            footLine.move(to: CGPoint(x: w * 0.20, y: h * 0.92))
            footLine.addLine(to: CGPoint(x: w * 0.80, y: h * 0.92))
            strokeGuide(footLine, in: &context, color: gold, lineWidth: 2.0)

            var headroom = Path()
            headroom.move(to: CGPoint(x: w * 0.32, y: h * 0.18))
            headroom.addLine(to: CGPoint(x: w * 0.68, y: h * 0.18))
            strokeGuide(headroom, in: &context, color: .white.opacity(0.6), lineWidth: 1.1, dashed: true)

            drawStandingPerson(
                centerX: w * 0.5,
                topY: h * 0.21,
                bottomY: h * 0.92,
                shoulderWidth: w * 0.24,
                in: &context
            )

        case .halfBody:
            // Off-center 1/3 portrait silhouette from waist up
            let cx = w * 0.40
            let headRect = CGRect(x: cx - w * 0.095, y: h * 0.19, width: w * 0.19, height: h * 0.17)
            var body = Path()
            body.addEllipse(in: headRect)

            // Shoulders & torso down to bottom frame
            body.move(to: CGPoint(x: cx - w * 0.04, y: headRect.maxY + h * 0.015))
            body.addQuadCurve(
                to: CGPoint(x: cx - w * 0.22, y: h * 0.52),
                control: CGPoint(x: cx - w * 0.19, y: headRect.maxY + h * 0.03)
            )
            body.addLine(to: CGPoint(x: cx - w * 0.20, y: h * 0.98))

            body.move(to: CGPoint(x: cx + w * 0.04, y: headRect.maxY + h * 0.015))
            body.addQuadCurve(
                to: CGPoint(x: cx + w * 0.23, y: h * 0.52),
                control: CGPoint(x: cx + w * 0.19, y: headRect.maxY + h * 0.03)
            )
            body.addLine(to: CGPoint(x: cx + w * 0.20, y: h * 0.98))
            strokeGuide(body, in: &context, color: .white, lineWidth: 1.6)

            // Eye line at upper third
            var eyeLine = Path()
            eyeLine.move(to: CGPoint(x: w * 0.12, y: h * 0.275))
            eyeLine.addLine(to: CGPoint(x: w * 0.88, y: h * 0.275))
            strokeGuide(eyeLine, in: &context, color: gold, lineWidth: 1.2, dashed: true)
            drawFocalPoint(CGPoint(x: cx, y: h * 0.275), radius: 5, in: &context)

        case .headshot:
            let cx = w * 0.5
            let faceRect = CGRect(x: cx - w * 0.18, y: h * 0.18, width: w * 0.36, height: h * 0.34)
            var headshot = Path()
            headshot.addEllipse(in: faceRect)
            headshot.move(to: CGPoint(x: cx - w * 0.07, y: faceRect.maxY + h * 0.01))
            headshot.addQuadCurve(
                to: CGPoint(x: w * 0.10, y: h * 0.86),
                control: CGPoint(x: w * 0.18, y: faceRect.maxY + h * 0.06)
            )
            headshot.move(to: CGPoint(x: cx + w * 0.07, y: faceRect.maxY + h * 0.01))
            headshot.addQuadCurve(
                to: CGPoint(x: w * 0.90, y: h * 0.86),
                control: CGPoint(x: w * 0.82, y: faceRect.maxY + h * 0.06)
            )
            strokeGuide(headshot, in: &context, color: .white, lineWidth: 1.7)

            let eyeY = h * 0.34
            var eyeAxis = Path()
            eyeAxis.move(to: CGPoint(x: w * 0.18, y: eyeY))
            eyeAxis.addLine(to: CGPoint(x: w * 0.82, y: eyeY))
            strokeGuide(eyeAxis, in: &context, color: gold, lineWidth: 1.3, dashed: true)
            drawFocalPoint(CGPoint(x: cx - w * 0.075, y: eyeY), radius: 4.5, in: &context)
            drawFocalPoint(CGPoint(x: cx + w * 0.075, y: eyeY), radius: 4.5, in: &context)

        case .sittingCafe:
            // Seated diagonal pose: head at upper-left 1/3, torso leaning slightly, legs extending diagonally to lower-right
            let headCenter = CGPoint(x: w * 0.38, y: h * 0.25)
            var pose = Path()
            pose.addEllipse(in: CGRect(x: headCenter.x - w * 0.07, y: headCenter.y - h * 0.055, width: w * 0.14, height: h * 0.11))

            // Back/torso -> hip -> extended legs toward bottom-right corner
            pose.move(to: CGPoint(x: headCenter.x, y: headCenter.y + h * 0.06))
            pose.addQuadCurve(
                to: CGPoint(x: w * 0.36, y: h * 0.56),
                control: CGPoint(x: w * 0.32, y: h * 0.42)
            )
            pose.addQuadCurve(
                to: CGPoint(x: w * 0.76, y: h * 0.90),
                control: CGPoint(x: w * 0.58, y: h * 0.64)
            )

            // Secondary bent knee line + cafe table edge
            pose.move(to: CGPoint(x: w * 0.38, y: h * 0.56))
            pose.addQuadCurve(
                to: CGPoint(x: w * 0.60, y: h * 0.88),
                control: CGPoint(x: w * 0.54, y: h * 0.68)
            )
            strokeGuide(pose, in: &context, color: .white, lineWidth: 1.7)

            var table = Path()
            table.move(to: CGPoint(x: w * 0.52, y: h * 0.50))
            table.addLine(to: CGPoint(x: w * 0.92, y: h * 0.50))
            strokeGuide(table, in: &context, color: gold, lineWidth: 1.3, dashed: true)
            drawFocalPoint(headCenter, radius: 5, in: &context)

        case .couple:
            var footLine = Path()
            footLine.move(to: CGPoint(x: w * 0.14, y: h * 0.91))
            footLine.addLine(to: CGPoint(x: w * 0.86, y: h * 0.91))
            strokeGuide(footLine, in: &context, color: gold, lineWidth: 1.8)

            drawStandingPerson(
                centerX: w * 0.38,
                topY: h * 0.21,
                bottomY: h * 0.91,
                shoulderWidth: w * 0.21,
                in: &context
            )
            drawStandingPerson(
                centerX: w * 0.62,
                topY: h * 0.26,
                bottomY: h * 0.91,
                shoulderWidth: w * 0.20,
                in: &context
            )

        case .flatlayTable:
            let heroCenter = CGPoint(x: w * 0.42, y: h * 0.58)
            let sideCenter = CGPoint(x: w * 0.73, y: h * 0.31)
            let cupCenter = CGPoint(x: w * 0.25, y: h * 0.25)
            let rHero = min(w, h) * 0.27
            let rSide = min(w, h) * 0.15
            let rCup = min(w, h) * 0.10

            var triangle = Path()
            triangle.move(to: heroCenter)
            triangle.addLine(to: sideCenter)
            triangle.addLine(to: cupCenter)
            triangle.closeSubpath()
            strokeGuide(triangle, in: &context, color: gold.opacity(0.8), lineWidth: 1.2, dashed: true)

            var dishes = Path()
            dishes.addEllipse(in: CGRect(x: heroCenter.x - rHero, y: heroCenter.y - rHero, width: rHero * 2, height: rHero * 2))
            dishes.addEllipse(in: CGRect(x: heroCenter.x - rHero * 0.74, y: heroCenter.y - rHero * 0.74, width: rHero * 1.48, height: rHero * 1.48))
            dishes.addEllipse(in: CGRect(x: sideCenter.x - rSide, y: sideCenter.y - rSide, width: rSide * 2, height: rSide * 2))
            dishes.addEllipse(in: CGRect(x: cupCenter.x - rCup, y: cupCenter.y - rCup, width: rCup * 2, height: rCup * 2))
            strokeGuide(dishes, in: &context, color: .white, lineWidth: 1.6)
            drawFocalPoint(heroCenter, radius: 5.5, in: &context)

        case .food45Degree:
            // Perspective elliptical hero plate in foreground + bokeh drink cup behind
            let plateRect = CGRect(x: w * 0.14, y: h * 0.48, width: w * 0.66, height: h * 0.30)
            let innerRect = plateRect.insetBy(dx: w * 0.08, dy: h * 0.045)
            var plate = Path()
            plate.addEllipse(in: plateRect)
            plate.addEllipse(in: innerRect)
            strokeGuide(plate, in: &context, color: .white, lineWidth: 1.7)

            // Background cup at upper right third
            var bgCup = Path()
            let cupTop = CGRect(x: w * 0.66, y: h * 0.20, width: w * 0.18, height: h * 0.06)
            bgCup.addEllipse(in: cupTop)
            bgCup.move(to: CGPoint(x: cupTop.minX, y: cupTop.midY))
            bgCup.addLine(to: CGPoint(x: cupTop.minX + w * 0.02, y: h * 0.39))
            bgCup.addLine(to: CGPoint(x: cupTop.maxX - w * 0.02, y: h * 0.39))
            bgCup.addLine(to: CGPoint(x: cupTop.maxX, y: cupTop.midY))
            strokeGuide(bgCup, in: &context, color: gold, lineWidth: 1.3, dashed: true)
            drawFocalPoint(CGPoint(x: plateRect.midX, y: plateRect.midY), radius: 5.5, in: &context)

        case .drinkCup:
            let cx = w * 0.5
            let rimRect = CGRect(x: cx - w * 0.18, y: h * 0.30, width: w * 0.36, height: h * 0.08)
            let baseRect = CGRect(x: cx - w * 0.13, y: h * 0.72, width: w * 0.26, height: h * 0.06)
            var cup = Path()
            cup.addEllipse(in: rimRect)
            cup.move(to: CGPoint(x: rimRect.minX, y: rimRect.midY))
            cup.addLine(to: CGPoint(x: baseRect.minX, y: baseRect.midY))
            cup.move(to: CGPoint(x: rimRect.maxX, y: rimRect.midY))
            cup.addLine(to: CGPoint(x: baseRect.maxX, y: baseRect.midY))
            cup.addEllipse(in: baseRect)
            // Straw diagonal
            cup.move(to: CGPoint(x: cx + w * 0.03, y: rimRect.midY))
            cup.addLine(to: CGPoint(x: cx + w * 0.12, y: h * 0.15))
            strokeGuide(cup, in: &context, color: .white, lineWidth: 1.7)
            drawFocalPoint(CGPoint(x: cx, y: h * 0.50), radius: 5.0, in: &context)

        case .horizonLowerThird:
            drawHorizonTemplate(horizonY: h * (2.0 / 3.0), w: w, h: h, skyDominant: true, in: &context)

        case .horizonUpperThird:
            drawHorizonTemplate(horizonY: h * (1.0 / 3.0), w: w, h: h, skyDominant: false, in: &context)

        case .leadingLinesCenter:
            let vp = CGPoint(x: w * 0.5, y: h * 0.42)
            var horizon = Path()
            horizon.move(to: CGPoint(x: 0, y: vp.y))
            horizon.addLine(to: CGPoint(x: w, y: vp.y))
            strokeGuide(horizon, in: &context, color: gold, lineWidth: 1.4)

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
            strokeGuide(rays, in: &context, color: .white, lineWidth: 1.3, dashed: true)
            drawFocalPoint(vp, radius: 7.0, in: &context)

        case .architectureSymmetry:
            var centerAxis = Path()
            centerAxis.move(to: CGPoint(x: w * 0.5, y: h * 0.05))
            centerAxis.addLine(to: CGPoint(x: w * 0.5, y: h * 0.95))
            strokeGuide(centerAxis, in: &context, color: gold, lineWidth: 1.6)

            var verticals = Path()
            for frac in [0.18, 0.34, 0.66, 0.82] as [CGFloat] {
                verticals.move(to: CGPoint(x: w * frac, y: h * 0.12))
                verticals.addLine(to: CGPoint(x: w * frac, y: h * 0.90))
            }
            // Arch / roof symmetry guide
            verticals.move(to: CGPoint(x: w * 0.18, y: h * 0.28))
            verticals.addQuadCurve(
                to: CGPoint(x: w * 0.82, y: h * 0.28),
                control: CGPoint(x: w * 0.5, y: h * 0.10)
            )
            verticals.move(to: CGPoint(x: w * 0.12, y: h * 0.90))
            verticals.addLine(to: CGPoint(x: w * 0.88, y: h * 0.90))
            strokeGuide(verticals, in: &context, color: .white, lineWidth: 1.3, dashed: true)

        case .ghostImage:
            break
        }
    }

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
        strokeGuide(grid, in: &context, color: .white.opacity(0.9), lineWidth: 1.2)

        if highlightIntersections {
            for fx in fractions {
                for fy in fractions {
                    drawFocalPoint(CGPoint(x: w * fx, y: h * fy), radius: 4.5, in: &context)
                }
            }
        }
    }

    private func drawStandingPerson(
        centerX: CGFloat,
        topY: CGFloat,
        bottomY: CGFloat,
        shoulderWidth: CGFloat,
        in context: inout GraphicsContext
    ) {
        let totalH = bottomY - topY
        let headH = totalH * 0.13
        let headW = headH * 0.78
        let shoulderY = topY + headH * 1.28
        let waistY = topY + totalH * 0.43
        let halfShoulder = shoulderWidth * 0.5
        let halfWaist = shoulderWidth * 0.34
        let halfAnkle = shoulderWidth * 0.24

        var fig = Path()
        fig.addEllipse(in: CGRect(x: centerX - headW * 0.5, y: topY, width: headW, height: headH))

        // Left contour: shoulder -> waist -> ankle
        fig.move(to: CGPoint(x: centerX - headW * 0.25, y: topY + headH * 1.05))
        fig.addQuadCurve(
            to: CGPoint(x: centerX - halfShoulder, y: shoulderY + totalH * 0.06),
            control: CGPoint(x: centerX - halfShoulder * 0.95, y: shoulderY - totalH * 0.01)
        )
        fig.addQuadCurve(
            to: CGPoint(x: centerX - halfWaist, y: waistY),
            control: CGPoint(x: centerX - halfShoulder * 0.85, y: (shoulderY + waistY) * 0.5)
        )
        fig.addLine(to: CGPoint(x: centerX - halfAnkle, y: bottomY))

        // Right contour: shoulder -> waist -> ankle
        fig.move(to: CGPoint(x: centerX + headW * 0.25, y: topY + headH * 1.05))
        fig.addQuadCurve(
            to: CGPoint(x: centerX + halfShoulder, y: shoulderY + totalH * 0.06),
            control: CGPoint(x: centerX + halfShoulder * 0.95, y: shoulderY - totalH * 0.01)
        )
        fig.addQuadCurve(
            to: CGPoint(x: centerX + halfWaist, y: waistY),
            control: CGPoint(x: centerX + halfShoulder * 0.85, y: (shoulderY + waistY) * 0.5)
        )
        fig.addLine(to: CGPoint(x: centerX + halfAnkle, y: bottomY))

        strokeGuide(fig, in: &context, color: .white, lineWidth: 1.55)
    }

    private func drawHorizonTemplate(
        horizonY: CGFloat,
        w: CGFloat,
        h: CGFloat,
        skyDominant: Bool,
        in context: inout GraphicsContext
    ) {
        let gold = Color(red: 1.0, green: 0.82, blue: 0.28)
        var horizon = Path()
        horizon.move(to: CGPoint(x: 0, y: horizonY))
        horizon.addLine(to: CGPoint(x: w, y: horizonY))
        strokeGuide(horizon, in: &context, color: gold, lineWidth: 1.8)

        var thirds = Path()
        thirds.move(to: CGPoint(x: w / 3.0, y: 0))
        thirds.addLine(to: CGPoint(x: w / 3.0, y: h))
        thirds.move(to: CGPoint(x: 2.0 * w / 3.0, y: 0))
        thirds.addLine(to: CGPoint(x: 2.0 * w / 3.0, y: h))
        strokeGuide(thirds, in: &context, color: .white.opacity(0.55), lineWidth: 1.0, dashed: true)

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
        strokeGuide(accent, in: &context, color: .white.opacity(0.8), lineWidth: 1.3, dashed: true)
        drawFocalPoint(CGPoint(x: w / 3.0, y: horizonY), radius: 5.0, in: &context)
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

        // Parametric logarithmic golden spiral normalized inside viewport converging to golden eye (0.72, 0.38)
        let eyeNorm = CGPoint(x: 0.724, y: 0.382)
        var spiral = Path()
        let steps = 110
        let maxTheta: CGFloat = 3.15 * .pi
        let b: CGFloat = 0.306349 // ln(phi) / (pi/2)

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
        strokeGuide(boxes, in: &context, color: .white.opacity(0.45), lineWidth: 1.0, dashed: true)
        strokeGuide(spiral, in: &context, color: .white, lineWidth: 1.7)
        drawFocalPoint(mapPoint(eyeNorm.x, eyeNorm.y), radius: 6.0, in: &context)
    }
}
