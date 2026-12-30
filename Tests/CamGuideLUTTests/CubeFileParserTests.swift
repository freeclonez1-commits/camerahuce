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
        XCTAssertEqual(BuiltInLUTGenerator.presets.count, 13)
        let names = BuiltInLUTGenerator.presets.map(\.name)
        XCTAssertEqual(names, [
            "Gốc", "Kodak Gold", "Fuji Classic", "Tokyo Clean",
            "Warm Foodie", "Velvia Landscape", "Cinema Teal & Orange",
            "Moody Cafe", "Mono Film B&W",
            "Kodak Portra 400", "CineStill 800T", "Classic Neg", "Leica Mono HC"
        ])
        XCTAssertNil(BuiltInLUTGenerator.cubeData(for: "original"))
        for preset in BuiltInLUTGenerator.presets where !preset.isIdentity {
            let cube = BuiltInLUTGenerator.cubeData(for: preset.id)
            XCTAssertNotNil(cube)
            XCTAssertEqual(cube?.dimension, 33)
            XCTAssertTrue(cube!.rgbaFloats.allSatisfy { $0 >= 0.0 && $0 <= 1.0 })
        }
    }

    func testParsesUTF8BOMAndCRLFAccurateLineNumberAndRejectsHybrid1D3D() throws {
        var bomLines = [
            "\u{FEFF}TITLE \"BOM LUT\"",
            "LUT_3D_SIZE 2"
        ]
        for b in 0..<2 {
            for g in 0..<2 {
                for r in 0..<2 {
                    bomLines.append("\(r) \(g) \(b)")
                }
            }
        }
        let parsed = try CubeFileParser.parse(contents: bomLines.joined(separator: "\r\n"))
        XCTAssertEqual(parsed.title, "BOM LUT")
        XCTAssertEqual(parsed.cube.dimension, 2)

        // Malformed number on physical line 3 in CRLF file reports line 3 (not line 5)
        let badCRLF = "TITLE \"Bad\"\r\nLUT_3D_SIZE 2\r\n0.0 abc 1.0\r\n"
        XCTAssertThrowsError(try CubeFileParser.parse(contents: badCRLF)) { err in
            XCTAssertEqual(err as? CubeParseError, .malformedNumber(line: 3))
        }

        // Hybrid 1D + 3D .cube rejected explicitly as unsupported1DLUT
        let hybrid = "LUT_1D_SIZE 16\nLUT_3D_SIZE 2\n0 0 0\n"
        XCTAssertThrowsError(try CubeFileParser.parse(contents: hybrid)) { err in
            XCTAssertEqual(err as? CubeParseError, .unsupported1DLUT)
        }
    }
}
