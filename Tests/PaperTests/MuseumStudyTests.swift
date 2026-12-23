import AppKit
import XCTest
@testable import Paper

final class MuseumStudyTests: XCTestCase {
    func testImportableStudiesRetainFineDetailOnLightAndDarkSurfaces() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        for id in [45434, 336228, 631027] {
            let url = root.appendingPathComponent("docs/examples/met-\(id).decklepaper.json")
            let paper = try JSONDecoder().decode(CustomPaper.self, from: Data(contentsOf: url))
            XCTAssertEqual(paper.seed, UInt64(id))
            let preset = TexturePreset(custom: paper)
            for scale in [1, 2] {
                let tile = TextureRenderer.compositeTile(for: preset, backingScale: CGFloat(scale))
                let image = try XCTUnwrap(tile.cgImage(forProposedRect: nil, context: nil, hints: nil))
                let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
                let side = 128 * scale
                let ctx = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                                  bytesPerRow: side*4, space: space,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                // A one-pixel stroke against a light or dark reading surface.
                for background in [0.1, 0.9] {
                    ctx.setAlpha(1)
                    ctx.setFillColor(gray: background, alpha: 1)
                    ctx.fill(CGRect(x: 0,y: 0,width: side,height: side))
                    ctx.setFillColor(gray: 1-background, alpha: 1)
                    ctx.fill(CGRect(x: 32,y: 0,width: 1,height: side))
                    ctx.setAlpha(0.35)
                    ctx.draw(image, in: CGRect(x: 0,y: 0,width: image.width,height: image.height))
                    let bytes = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
                    let deltas = (0..<side).map { y -> Int in
                        let i = (side*y+32)*4
                        return abs(Int(bytes[i+1])-Int(bytes[i+5]))
                    }
                    XCTAssertGreaterThan(deltas.min() ?? 0, 140, paper.name)
                }
            }
        }
    }
}
