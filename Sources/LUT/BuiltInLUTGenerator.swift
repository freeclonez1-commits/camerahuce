import Foundation

enum BuiltInLUTGenerator {
    static let presets: [LUTPreset] = [
        LUTPreset(id: "original", name: "Gốc", subtitle: "RAW · Tự nhiên", isIdentity: true, isCustom: false),
        LUTPreset(id: "kodak_gold", name: "Kodak Gold", subtitle: "200 · Ấm nắng", isIdentity: false, isCustom: false),
        LUTPreset(id: "fuji_classic", name: "Fuji Classic", subtitle: "CHROME · Phim Nhật", isIdentity: false, isCustom: false),
        LUTPreset(id: "tokyo_clean", name: "Tokyo Clean", subtitle: "AIRY · Trong trẻo", isIdentity: false, isCustom: false),
        LUTPreset(id: "warm_foodie", name: "Warm Foodie", subtitle: "AMBER · Đồ ăn", isIdentity: false, isCustom: false),
        LUTPreset(id: "velvia_landscape", name: "Velvia Landscape", subtitle: "50 · Rực rỡ", isIdentity: false, isCustom: false),
        LUTPreset(id: "cinema_teal_orange", name: "Cinema Teal & Orange", subtitle: "2383 · Điện ảnh", isIdentity: false, isCustom: false),
        LUTPreset(id: "moody_cafe", name: "Moody Cafe", subtitle: "MATTE · Nâu trầm", isIdentity: false, isCustom: false),
        LUTPreset(id: "mono_film_bw", name: "Mono Film B&W", subtitle: "HP5 · Đen trắng", isIdentity: false, isCustom: false),
        LUTPreset(id: "kodak_portra_400", name: "Kodak Portra 400", subtitle: "400 · Da mịn tự nhiên", isIdentity: false, isCustom: false),
        LUTPreset(id: "cinestill_800t", name: "CineStill 800T", subtitle: "800T · Phố đêm điện ảnh", isIdentity: false, isCustom: false),
        LUTPreset(id: "fuji_classic_neg", name: "Classic Neg", subtitle: "NEG · Đường phố tương phản", isIdentity: false, isCustom: false),
        LUTPreset(id: "leica_mono_hc", name: "Leica Mono HC", subtitle: "MONO · Tương phản cao", isIdentity: false, isCustom: false)
    ]

    static func cubeData(for presetID: String, dimension: Int = 33) -> LUTCubeData? {
        guard presetID != "original" else {
            return nil
        }

        let n = max(2, min(dimension, 64))
        var rgba = [Float]()
        rgba.reserveCapacity(n * n * n * 4)
        let denom = Float(n - 1)

        for b in 0..<n {
            let bf = Float(b) / denom
            for g in 0..<n {
                let gf = Float(g) / denom
                for r in 0..<n {
                    let rf = Float(r) / denom
                    let (outR, outG, outB) = transform(presetID: presetID, r: rf, g: gf, b: bf)
                    rgba.append(clamp01(outR))
                    rgba.append(clamp01(outG))
                    rgba.append(clamp01(outB))
                    rgba.append(1.0)
                }
            }
        }

        return LUTCubeData(dimension: n, rgbaFloats: rgba)
    }

    @inline(__always)
    private static func clamp01(_ x: Float) -> Float {
        min(max(x, 0.0), 1.0)
    }

    @inline(__always)
    private static func sCurve(_ x: Float, strength: Float) -> Float {
        let clamped = clamp01(x)
        let smooth = clamped * clamped * (3.0 - 2.0 * clamped)
        return clamped + strength * (smooth - clamped)
    }

    @inline(__always)
    private static func adjustSaturation(r: Float, g: Float, b: Float, factor: Float) -> (Float, Float, Float) {
        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return (
            luma + (r - luma) * factor,
            luma + (g - luma) * factor,
            luma + (b - luma) * factor
        )
    }

    private static func transform(presetID: String, r: Float, g: Float, b: Float) -> (Float, Float, Float) {
        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let shadowWeight = (1.0 - luma) * (1.0 - luma)
        let highlightWeight = luma * luma

        switch presetID {
        case "kodak_gold":
            // Warm golden highlights, gentle film toe, flattering amber skin warmth
            var cr = sCurve(r, strength: 0.24)
            var cg = sCurve(g, strength: 0.20)
            var cb = sCurve(b, strength: 0.16)
            cr = 0.02 + cr * 0.98 + 0.045 * highlightWeight + 0.015 * shadowWeight
            cg = 0.015 + cg * 0.975 + 0.022 * highlightWeight
            cb = 0.025 + cb * 0.91 - 0.025 * highlightWeight
            return adjustSaturation(r: cr, g: cg, b: cb, factor: 1.08)

        case "fuji_classic":
            // Classic Neg / Chrome character: cool emerald-teal shadows, crisp midtones, restrained reds
            var cr = sCurve(r, strength: 0.30)
            var cg = sCurve(g, strength: 0.28)
            var cb = sCurve(b, strength: 0.26)
            cr = cr * 0.96 - 0.018 * shadowWeight + 0.015 * highlightWeight
            cg = 0.012 + cg * 0.97 + 0.016 * shadowWeight
            cb = 0.018 + cb * 0.96 + 0.022 * shadowWeight - 0.015 * highlightWeight
            return adjustSaturation(r: cr, g: cg, b: cb, factor: 0.93)

        case "tokyo_clean":
            // Bright airy Japanese street/portrait: lifted midtones, cool cyan-tinted shadows, clean highlights
            let liftR = pow(clamp01(r), 0.91)
            let liftG = pow(clamp01(g), 0.89)
            let liftB = pow(clamp01(b), 0.87)
            let cr = sCurve(liftR, strength: 0.12) - 0.015 * shadowWeight
            let cg = sCurve(liftG, strength: 0.14) + 0.012 * shadowWeight
            let cb = sCurve(liftB, strength: 0.14) + 0.028 * shadowWeight
            return adjustSaturation(r: cr, g: cg, b: cb, factor: 0.95)

        case "warm_foodie":
            // Rich warm appetizing amber/orange separation for food & coffee
            var cr = sCurve(pow(clamp01(r), 0.94), strength: 0.26) + 0.035 * (1.0 - shadowWeight)
            var cg = sCurve(pow(clamp01(g), 0.96), strength: 0.24) + 0.014 * highlightWeight
            var cb = sCurve(b, strength: 0.22) * 0.92
            (cr, cg, cb) = adjustSaturation(r: cr, g: cg, b: cb, factor: 1.16)
            return (cr, cg, cb)

        case "velvia_landscape":
            // Deep skies, lush greens, slide-film contrast
            let cr = sCurve(r, strength: 0.34)
            let cg = sCurve(g, strength: 0.34) + 0.015 * max(0.0, g - r)
            let cb = sCurve(b, strength: 0.36) + 0.025 * max(0.0, b - r)
            return adjustSaturation(r: cr, g: cg, b: cb, factor: 1.24)

        case "cinema_teal_orange":
            // Split-toned teal shadows and warm golden-orange highlights/skin
            var cr = sCurve(r, strength: 0.32) - 0.038 * shadowWeight + 0.042 * highlightWeight
            var cg = sCurve(g, strength: 0.28) + 0.010 * shadowWeight + 0.012 * highlightWeight
            var cb = sCurve(b, strength: 0.28) + 0.048 * shadowWeight - 0.040 * highlightWeight
            (cr, cg, cb) = adjustSaturation(r: cr, g: cg, b: cb, factor: 1.04)
            return (cr, cg, cb)

        case "moody_cafe":
            // Matte lifted black point, soft espresso warmth, rolled-off highlights
            let matteR = 0.035 + sCurve(r, strength: 0.28) * 0.925 + 0.020 * (1.0 - shadowWeight)
            let matteG = 0.030 + sCurve(g, strength: 0.26) * 0.915 + 0.008 * highlightWeight
            let matteB = 0.028 + sCurve(b, strength: 0.24) * 0.885
            return adjustSaturation(r: matteR, g: matteG, b: matteB, factor: 0.86)

        case "mono_film_bw":
            // Panchromatic silver-gelatin B&W (flattering red/yellow sensitivity like Ilford HP5)
            let panLuma = clamp01(0.33 * r + 0.55 * g + 0.12 * b)
            let silver = 0.015 + sCurve(panLuma, strength: 0.38) * 0.975
            return (silver, silver, silver)

        case "kodak_portra_400":
            // Iconic creamy portrait skin tones, gentle rolled-off highlights, soft lifted toe
            let lr = pow(clamp01(r), 0.95)
            let lg = pow(clamp01(g), 0.95)
            let lb = pow(clamp01(b), 0.97)
            var cr = 0.018 + sCurve(lr, strength: 0.14) * 0.962 + 0.024 * highlightWeight
            var cg = 0.016 + sCurve(lg, strength: 0.14) * 0.958 + 0.010 * highlightWeight
            var cb = 0.020 + sCurve(lb, strength: 0.12) * 0.935 + 0.012 * shadowWeight - 0.014 * highlightWeight
            (cr, cg, cb) = adjustSaturation(r: cr, g: cg, b: cb, factor: 0.96)
            return (cr, cg, cb)

        case "cinestill_800t":
            // Tungsten-balanced cinema night stock: cool cyan/blue shadows, warm amber-red halation glow
            let cr = sCurve(r, strength: 0.30) - 0.032 * shadowWeight + 0.060 * highlightWeight
            let cg = sCurve(g, strength: 0.28) + 0.018 * shadowWeight + 0.008 * highlightWeight
            let cb = sCurve(b, strength: 0.30) + 0.072 * shadowWeight - 0.026 * highlightWeight
            return adjustSaturation(r: cr, g: cg, b: cb, factor: 1.06)

        case "fuji_classic_neg":
            // Punchy street negative: hard shadows with cool green-cyan cast, warm amber-red highlights
            let cr = sCurve(r, strength: 0.40) - 0.024 * shadowWeight + 0.032 * highlightWeight
            let cg = sCurve(g, strength: 0.36) + 0.022 * shadowWeight - 0.006 * highlightWeight
            let cb = sCurve(b, strength: 0.34) + 0.026 * shadowWeight - 0.030 * highlightWeight
            return adjustSaturation(r: cr, g: cg, b: cb, factor: 0.92)

        case "leica_mono_hc":
            // Deep Leica Monochrom micro-contrast silver curve with crisp blacks and gleaming whites
            let ortho = clamp01(0.30 * r + 0.59 * g + 0.11 * b)
            let contrast = sCurve(ortho, strength: 0.62)
            let crushed = max(0.0, (contrast - 0.025) / 0.95)
            return (crushed, crushed, crushed)

        default:
            return (r, g, b)
        }
    }
}
