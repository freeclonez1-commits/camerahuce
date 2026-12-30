import Foundation

enum CubeFileParser {
    static func parse(
        contents: String,
        maxDimension: Int = 64
    ) throws -> (title: String?, cube: LUTCubeData) {
        var title: String?
        var dimension: Int?
        var saw1DLUT = false
        var domainMin: (Float, Float, Float) = (0.0, 0.0, 0.0)
        var domainMax: (Float, Float, Float) = (1.0, 1.0, 1.0)

        var rgbaFloats: [Float] = []
        var tripletCount = 0

        let withoutBOM = contents.hasPrefix("\u{FEFF}") ? String(contents.dropFirst()) : contents
        let normalized = withoutBOM
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized.split(separator: "\n", omittingEmptySubsequences: false)
        for (idx, rawLineSlice) in rawLines.enumerated() {
            let rawLine = String(rawLineSlice)
            let lineNumber = idx + 1
            let uncommented: Substring
            if let hashIndex = rawLine.firstIndex(of: "#") {
                uncommented = rawLine[..<hashIndex]
            } else {
                uncommented = Substring(rawLine)
            }

            let trimmed = uncommented.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                continue
            }

            let upper = trimmed.uppercased()
            if upper.hasPrefix("TITLE") {
                let remainder = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                let cleaned = remainder.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if !cleaned.isEmpty {
                    title = cleaned
                }
                continue
            }

            if upper.hasPrefix("LUT_1D_SIZE") {
                saw1DLUT = true
                throw CubeParseError.unsupported1DLUT
            }

            if upper.hasPrefix("LUT_1D_INPUT_RANGE") || upper.hasPrefix("LUT_3D_INPUT_RANGE") {
                let parts = trimmed.split(whereSeparator: \.isWhitespace)
                if parts.count == 3, let lo = Float(parts[1]), let hi = Float(parts[2]), hi > lo {
                    domainMin = (lo, lo, lo)
                    domainMax = (hi, hi, hi)
                }
                continue
            }

            if upper.hasPrefix("LUT_3D_SIZE") {
                let parts = trimmed.split(whereSeparator: \.isWhitespace)
                guard parts.count == 2, let size = Int(parts[1]) else {
                    throw CubeParseError.missing3DSize
                }
                guard size >= 2 && size <= 128 else {
                    throw CubeParseError.invalidDimension(size)
                }
                dimension = size
                rgbaFloats.reserveCapacity(size * size * size * 4)
                continue
            }

            if upper.hasPrefix("DOMAIN_MIN") {
                let parts = trimmed.split(whereSeparator: \.isWhitespace)
                guard parts.count == 4,
                      let r = Float(parts[1]),
                      let g = Float(parts[2]),
                      let b = Float(parts[3]) else {
                    throw CubeParseError.invalidDomain
                }
                domainMin = (r, g, b)
                continue
            }

            if upper.hasPrefix("DOMAIN_MAX") {
                let parts = trimmed.split(whereSeparator: \.isWhitespace)
                guard parts.count == 4,
                      let r = Float(parts[1]),
                      let g = Float(parts[2]),
                      let b = Float(parts[3]) else {
                    throw CubeParseError.invalidDomain
                }
                domainMax = (r, g, b)
                continue
            }

            let parts = trimmed.split(whereSeparator: \.isWhitespace)
            guard parts.count == 3,
                  let rawR = Float(parts[0]),
                  let rawG = Float(parts[1]),
                  let rawB = Float(parts[2]),
                  rawR.isFinite, rawG.isFinite, rawB.isFinite else {
                throw CubeParseError.malformedNumber(line: lineNumber)
            }

            let spanR = domainMax.0 - domainMin.0
            let spanG = domainMax.1 - domainMin.1
            let spanB = domainMax.2 - domainMin.2
            guard spanR > 0, spanG > 0, spanB > 0 else {
                throw CubeParseError.invalidDomain
            }

            let normR = min(max((rawR - domainMin.0) / spanR, 0.0), 1.0)
            let normG = min(max((rawG - domainMin.1) / spanG, 0.0), 1.0)
            let normB = min(max((rawB - domainMin.2) / spanB, 0.0), 1.0)

            rgbaFloats.append(normR)
            rgbaFloats.append(normG)
            rgbaFloats.append(normB)
            rgbaFloats.append(1.0)
            tripletCount += 1
        }

        guard let dim = dimension else {
            if saw1DLUT {
                throw CubeParseError.unsupported1DLUT
            }
            throw CubeParseError.missing3DSize
        }

        let expectedTriplets = dim * dim * dim
        guard tripletCount == expectedTriplets else {
            throw CubeParseError.tripletCountMismatch(expected: expectedTriplets, actual: tripletCount)
        }

        let parsedCube = LUTCubeData(dimension: dim, rgbaFloats: rgbaFloats)
        if dim > maxDimension {
            let resampled = resampleTrilinear(cube: parsedCube, targetDimension: maxDimension)
            return (title, resampled)
        }
        return (title, parsedCube)
    }

    static func resampleTrilinear(cube: LUTCubeData, targetDimension: Int) -> LUTCubeData {
        let srcN = cube.dimension
        guard targetDimension >= 2, srcN != targetDimension else {
            return cube
        }

        let src = cube.rgbaFloats
        var dst = [Float](repeating: 1.0, count: targetDimension * targetDimension * targetDimension * 4)
        let scale = Float(srcN - 1) / Float(targetDimension - 1)

        @inline(__always)
        func sampleIndex(_ r: Int, _ g: Int, _ b: Int) -> Int {
            ((b * srcN + g) * srcN + r) * 4
        }

        var outOffset = 0
        for tb in 0..<targetDimension {
            let fz = Float(tb) * scale
            let z0 = min(Int(floor(fz)), srcN - 1)
            let z1 = min(z0 + 1, srcN - 1)
            let tz = fz - Float(z0)

            for tg in 0..<targetDimension {
                let fy = Float(tg) * scale
                let y0 = min(Int(floor(fy)), srcN - 1)
                let y1 = min(y0 + 1, srcN - 1)
                let ty = fy - Float(y0)

                for tr in 0..<targetDimension {
                    let fx = Float(tr) * scale
                    let x0 = min(Int(floor(fx)), srcN - 1)
                    let x1 = min(x0 + 1, srcN - 1)
                    let tx = fx - Float(x0)

                    let i000 = sampleIndex(x0, y0, z0)
                    let i100 = sampleIndex(x1, y0, z0)
                    let i010 = sampleIndex(x0, y1, z0)
                    let i110 = sampleIndex(x1, y1, z0)
                    let i001 = sampleIndex(x0, y0, z1)
                    let i101 = sampleIndex(x1, y0, z1)
                    let i011 = sampleIndex(x0, y1, z1)
                    let i111 = sampleIndex(x1, y1, z1)

                    for c in 0..<3 {
                        let c00 = src[i000 + c] * (1.0 - tx) + src[i100 + c] * tx
                        let c10 = src[i010 + c] * (1.0 - tx) + src[i110 + c] * tx
                        let c01 = src[i001 + c] * (1.0 - tx) + src[i101 + c] * tx
                        let c11 = src[i011 + c] * (1.0 - tx) + src[i111 + c] * tx

                        let c0 = c00 * (1.0 - ty) + c10 * ty
                        let c1 = c01 * (1.0 - ty) + c11 * ty

                        let value = c0 * (1.0 - tz) + c1 * tz
                        dst[outOffset + c] = min(max(value, 0.0), 1.0)
                    }
                    dst[outOffset + 3] = 1.0
                    outOffset += 4
                }
            }
        }

        return LUTCubeData(dimension: targetDimension, rgbaFloats: dst)
    }
}
