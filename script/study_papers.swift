// Offline measurement of study material for optional Deckle recipes.
// No raster, crop or remote URL is embedded in an import.
import Foundation
import CoreGraphics
import ImageIO

struct Record: Decodable {
    let objectID: Int
    let isPublicDomain: Bool
}
enum StudyError: Error { case usage, unapprovedRecord, unreadableSource, noSample }
let names = [45434: "Kanagawa Fibre", 336228: "Copperplate", 631027: "Silver Street"]
let args = CommandLine.arguments
guard args.count == 3 else { throw StudyError.usage }
let record = try JSONDecoder().decode(Record.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
guard let name = names[record.objectID], record.isPublicDomain,
      URL(fileURLWithPath: args[2]).deletingPathExtension().lastPathComponent == String(record.objectID)
else { throw StudyError.unapprovedRecord }
let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                kCGImageSourceThumbnailMaxPixelSize: 640]
guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                              bytesPerRow: image.width * 4, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
      let data = context.data else { throw StudyError.unreadableSource }
let w = image.width, h = image.height
context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
let bytes = data.assumingMemoryBound(to: UInt8.self)
struct Sample { let color: [Double]; let texture, dx, dy, rank: Double }
var best: Sample?
let side = 16
// Favor light, unprinted-looking edge patches while rejecting pure scanner white.
for y in stride(from: 0, through: h-side, by: 8) {
    for x in stride(from: 0, through: w-side, by: 8) where min(x,y,w-x-side,h-y-side) < min(w,h)/6 {
        var sums = [0.0,0.0,0.0], mean = 0.0, second = 0.0, dx = 0.0, dy = 0.0
        let n = Double(side*side)
        for row in y..<(y+side) {
            for col in x..<(x+side) {
                let i = (row*w+col)*4
                for k in 0..<3 { sums[k] += Double(bytes[i+k])/255/n }
                let v = Double(bytes[i+1])
                mean += v/n
                second += v*v/n
                if col > x { dx += abs(v-Double(bytes[i-3]))/n }
                if row > y { dy += abs(v-Double(bytes[i+1-w*4]))/n }
            }
        }
        let sigma = sqrt(max(0,second-mean*mean))
        guard mean > 105, mean < 251, sigma > 0.7, sigma < 24 else { continue }
        let rank = mean - sigma*1.7
        if rank > (best?.rank ?? -.infinity) {
            best = Sample(color: sums, texture: min(1,sigma/12), dx: dx, dy: dy, rank: rank)
        }
    }
}
guard let patch = best else { throw StudyError.noSample }
func rounded(_ value: Double) -> Double { (value*1000).rounded()/1000 }
let tint = patch.color.map { rounded(0.35 + 0.65*$0) }
let recipe: [String: Any] = [
    "id": "met-study-\(record.objectID)", "seed": record.objectID, "name": name,
    "engineVersion": 3, "tintRed": tint[0], "tintGreen": tint[1], "tintBlue": tint[2],
    "wash": 0.23, "weave": 0, "blotch": rounded(patch.texture*0.15),
    "fiberAngle": patch.dx > patch.dy ? 1.571 : 0.0,
    "fiberStrength": rounded(0.12 + abs(patch.dx-patch.dy)/(patch.dx+patch.dy)*0.65),
    "surfaceRoughness": rounded(0.08 + 0.3*patch.texture),
    "darkGrainStrength": 0.19, "lightGrainStrength": 0.15
]
let output = try JSONSerialization.data(withJSONObject: recipe, options: [.prettyPrinted,.sortedKeys])
print(String(decoding: output, as: UTF8.self))
