import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// A user-created paper: a tiny recipe the procedural engine renders exactly
/// like a built-in preset. Values are clamped on conversion so imported
/// files can't produce anything outside the app's visual range.
struct CustomPaper: Codable, Equatable, Identifiable {
    var id: String = "custom-\(UUID().uuidString.lowercased())"
    var name: String = "My Paper"
    var tintRed: Double = 0.96 {
        didSet { releaseTintDerivedAppearance(from: oldValue, to: tintRed) }
    }
    var tintGreen: Double = 0.94 {
        didSet { releaseTintDerivedAppearance(from: oldValue, to: tintGreen) }
    }
    var tintBlue: Double = 0.90 {
        didSet { releaseTintDerivedAppearance(from: oldValue, to: tintBlue) }
    }
    /// Tint wash opacity at full design strength.
    var wash: Double = 0.38
    /// Woven crosshatch amount; 0 disables the weave.
    var weave: Double = 0 {
        didSet { enableGrainIfEditingTexture(from: oldValue, to: weave) }
    }
    /// Coarse mottling mixed into the grain.
    var blotch: Double = 0 {
        didSet { enableGrainIfEditingTexture(from: oldValue, to: blotch) }
    }
    /// Procedural engine used to render this paper. Freshly created papers
    /// use the current engine; papers saved before this field existed
    /// decode as `.legacy` so they keep rendering with the original
    /// generator, unchanged.
    var engineVersion: TextureEngineVersion = .current
    /// Stable per-paper RNG seed. Generated once when the paper is created
    /// and stored from then on (it round-trips through export/import)
    /// rather than being recomputed on every render.
    var seed: UInt64 = .random(in: .min ... .max)

    // MARK: - v3 (spectral+) parameters

    /// Dominant fiber orientation in radians (0 = horizontal, π/2 = vertical).
    var fiberAngle: Float = 0.3
    /// How strongly oriented fibers modulate the grain field, 0…1.
    var fiberStrength: Float = 0.30 {
        didSet { enableGrainIfEditingTexture(from: oldValue, to: fiberStrength) }
    }
    /// Perlin surface roughness mixed into the field, 0…1.
    var surfaceRoughness: Float = 0.15 {
        didSet { enableGrainIfEditingTexture(from: oldValue, to: surfaceRoughness) }
    }

    /// Optional strengths preserve quiet built-ins when copied into Paper Mill.
    /// Missing values retain the historical custom-paper rendering exactly.
    var darkGrainStrength: Float?
    var lightGrainStrength: Float?

    // MARK: - Duplicated built-in recipe
    //
    // Optional so a copy of a built-in renders like its source, and absent
    // on ordinary custom papers (which derive all of these from the tint).

    /// Speckle colours. Normally derived from the tint.
    var darkColor: PaperRGB?
    var lightColor: PaperRGB?
    /// Grain octaves other than the 16-cell blotch octave `blotch` controls.
    var baseOctaves: [PaperOctave]?
    /// Weave period in grid pixels; 8 when absent.
    var weavePeriod: Int?
    /// Light/dark classification. Normally derived from tint luminance.
    var darkPaper: Bool?

    /// Explicit colours and classification belong to the source tint;
    /// once the tint changes, derive them from the new tint again.
    private mutating func releaseTintDerivedAppearance(from oldValue: Double, to newValue: Double) {
        guard oldValue != newValue else { return }
        darkColor = nil
        lightColor = nil
        darkPaper = nil
    }

    /// Grain-free built-ins carry explicit zero strengths when duplicated so
    /// their initial copy remains uniform. Once a texture-producing control
    /// changes, return to normal custom-paper strengths so the edit is visible.
    private mutating func enableGrainIfEditingTexture<T: Equatable>(from oldValue: T, to newValue: T) {
        guard oldValue != newValue, darkGrainStrength == 0, lightGrainStrength == 0 else { return }
        darkGrainStrength = nil
        lightGrainStrength = nil
    }

    var isDark: Bool {
        if let darkPaper { return darkPaper }
        // Classification must use the same clamped tint as the renderer.
        return 0.299 * min(max(tintRed, 0), 1)
            + 0.587 * min(max(tintGreen, 0), 1)
            + 0.114 * min(max(tintBlue, 0), 1) < 0.5
    }

    init(
        id: String = "custom-\(UUID().uuidString.lowercased())",
        name: String = "My Paper",
        tintRed: Double = 0.96,
        tintGreen: Double = 0.94,
        tintBlue: Double = 0.90,
        wash: Double = 0.38,
        weave: Double = 0,
        blotch: Double = 0,
        engineVersion: TextureEngineVersion = .current,
        seed: UInt64 = .random(in: .min ... .max),
        fiberAngle: Float = 0.3,
        fiberStrength: Float = 0.30,
        surfaceRoughness: Float = 0.15,
        darkGrainStrength: Float? = nil,
        lightGrainStrength: Float? = nil,
        darkColor: PaperRGB? = nil,
        lightColor: PaperRGB? = nil,
        baseOctaves: [PaperOctave]? = nil,
        weavePeriod: Int? = nil,
        darkPaper: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.tintRed = tintRed
        self.tintGreen = tintGreen
        self.tintBlue = tintBlue
        self.wash = wash
        self.weave = weave
        self.blotch = blotch
        self.engineVersion = engineVersion
        self.seed = seed
        self.fiberAngle = fiberAngle
        self.fiberStrength = fiberStrength
        self.surfaceRoughness = surfaceRoughness
        self.darkGrainStrength = darkGrainStrength
        self.lightGrainStrength = lightGrainStrength
        self.darkColor = darkColor
        self.lightColor = lightColor
        self.baseOctaves = baseOctaves
        self.weavePeriod = weavePeriod
        self.darkPaper = darkPaper
    }

    /// A Paper Mill draft that renders like `preset`: same colours, octave
    /// recipe, weave, strengths, engine and fiber settings. `compose(from:)`
    /// still assigns the fresh id and seed.
    init(duplicating preset: TexturePreset) {
        func rgb(_ color: NSColor) -> PaperRGB? {
            color.usingColorSpace(.sRGB).map {
                PaperRGB(red: Double($0.redComponent), green: Double($0.greenComponent), blue: Double($0.blueComponent))
            }
        }
        let tint = rgb(preset.tint) ?? PaperRGB(red: 0.96, green: 0.94, blue: 0.90)
        let blotch = preset.octaves.first { $0.cell == 16 }
        self.init(
            name: "\(preset.name) Copy",
            tintRed: tint.red,
            tintGreen: tint.green,
            tintBlue: tint.blue,
            wash: Double(preset.tintAlpha),
            weave: Double(preset.weave?.amplitude ?? 0),
            blotch: Double(blotch?.weight ?? 0),
            engineVersion: preset.engineVersion,
            seed: preset.seed,
            fiberAngle: preset.v3Config?.fiberAngle ?? 0.3,
            fiberStrength: preset.v3Config?.fiberStrength ?? 0.30,
            surfaceRoughness: preset.v3Config?.surfaceRoughness ?? 0.15,
            darkGrainStrength: preset.darkStrength,
            lightGrainStrength: preset.lightStrength,
            darkColor: rgb(preset.darkColor),
            lightColor: rgb(preset.lightColor),
            baseOctaves: preset.octaves.filter { $0.cell != 16 }.map { PaperOctave(cell: $0.cell, weight: Double($0.weight)) },
            weavePeriod: preset.weave?.period,
            darkPaper: preset.isDark
        )
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, tintRed, tintGreen, tintBlue, wash, weave, blotch, engineVersion, seed
        case fiberAngle, fiberStrength, surfaceRoughness
        case darkGrainStrength, lightGrainStrength
        case darkColor, lightColor, baseOctaves, weavePeriod, darkPaper
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        tintRed = try container.decode(Double.self, forKey: .tintRed)
        tintGreen = try container.decode(Double.self, forKey: .tintGreen)
        tintBlue = try container.decode(Double.self, forKey: .tintBlue)
        wash = try container.decode(Double.self, forKey: .wash)
        weave = try container.decode(Double.self, forKey: .weave)
        blotch = try container.decode(Double.self, forKey: .blotch)
        // Version-less saves predate the v2 engine: keep them on the
        // original generator so previously exported papers render unchanged.
        engineVersion = try container.decodeIfPresent(TextureEngineVersion.self, forKey: .engineVersion) ?? .legacy
        // Seed-less saves predate stored seeds: derive one deterministically
        // from the paper's id so re-imports keep reproducing the same grain.
        seed = try container.decodeIfPresent(UInt64.self, forKey: .seed) ?? CustomPaper.legacySeed(from: id)
        // v3 parameters: default to zero (no fibers, no roughness) for
        // papers that predate v3.
        fiberAngle = try container.decodeIfPresent(Float.self, forKey: .fiberAngle) ?? 0
        fiberStrength = try container.decodeIfPresent(Float.self, forKey: .fiberStrength) ?? 0
        surfaceRoughness = try container.decodeIfPresent(Float.self, forKey: .surfaceRoughness) ?? 0
        darkGrainStrength = try container.decodeIfPresent(Float.self, forKey: .darkGrainStrength)
        lightGrainStrength = try container.decodeIfPresent(Float.self, forKey: .lightGrainStrength)
        darkColor = try container.decodeIfPresent(PaperRGB.self, forKey: .darkColor)
        lightColor = try container.decodeIfPresent(PaperRGB.self, forKey: .lightColor)
        baseOctaves = try container.decodeIfPresent([PaperOctave].self, forKey: .baseOctaves)
        weavePeriod = try container.decodeIfPresent(Int.self, forKey: .weavePeriod)
        darkPaper = try container.decodeIfPresent(Bool.self, forKey: .darkPaper)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(tintRed, forKey: .tintRed)
        try container.encode(tintGreen, forKey: .tintGreen)
        try container.encode(tintBlue, forKey: .tintBlue)
        try container.encode(wash, forKey: .wash)
        try container.encode(weave, forKey: .weave)
        try container.encode(blotch, forKey: .blotch)
        try container.encode(engineVersion, forKey: .engineVersion)
        try container.encode(seed, forKey: .seed)
        try container.encode(fiberAngle, forKey: .fiberAngle)
        try container.encode(fiberStrength, forKey: .fiberStrength)
        try container.encode(surfaceRoughness, forKey: .surfaceRoughness)
        try container.encodeIfPresent(darkGrainStrength, forKey: .darkGrainStrength)
        try container.encodeIfPresent(lightGrainStrength, forKey: .lightGrainStrength)
        try container.encodeIfPresent(darkColor, forKey: .darkColor)
        try container.encodeIfPresent(lightColor, forKey: .lightColor)
        try container.encodeIfPresent(baseOctaves, forKey: .baseOctaves)
        try container.encodeIfPresent(weavePeriod, forKey: .weavePeriod)
        try container.encodeIfPresent(darkPaper, forKey: .darkPaper)
    }

    /// djb2 hash — deterministic across launches, so a legacy paper decoded
    /// without a stored seed always derives the same one from its id.
    private static func legacySeed(from id: String) -> UInt64 {
        var hash: UInt64 = 5381
        for byte in id.utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }
        return hash
    }
}

struct PaperRGB: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
}

struct PaperOctave: Codable, Equatable {
    var cell: Int
    var weight: Double
}

extension TexturePreset {
    /// Renders a custom paper through the same engine as built-ins: colors
    /// derive from the tint, blotch adds a coarse octave, weave adds the
    /// crosshatch. Every input is clamped — imports are untrusted.
    init(custom paper: CustomPaper) {
        func clamp(_ v: Double, _ range: ClosedRange<Double>) -> Double {
            min(max(v, range.lowerBound), range.upperBound)
        }
        let r = clamp(paper.tintRed, 0...1)
        let g = clamp(paper.tintGreen, 0...1)
        let b = clamp(paper.tintBlue, 0...1)
        let wash = clamp(paper.wash, 0.10...0.60)
        let weave = clamp(paper.weave, 0...0.35)
        let blotch = clamp(paper.blotch, 0...0.40)
        let dark = paper.isDark

        func color(_ rgb: PaperRGB) -> NSColor {
            NSColor(srgbRed: clamp(rgb.red, 0...1), green: clamp(rgb.green, 0...1), blue: clamp(rgb.blue, 0...1), alpha: 1)
        }
        // Imported octaves are untrusted: bounded count, power-of-two cells
        // (anything else seams the legacy engine), and positive weights.
        let importedOctaves = (paper.baseOctaves ?? []).prefix(6).compactMap { octave -> (cell: Int, weight: Float)? in
            let weight = clamp(octave.weight, 0...1)
            guard weight > 0 else { return nil }
            let exponent = Int(log2(Double(min(max(octave.cell, 1), 64))).rounded())
            return (1 << exponent, Float(weight))
        }
        var octaves: [(cell: Int, weight: Float)] = importedOctaves.isEmpty
            ? [(1, 0.45), (2, 0.30), (4, 0.25)]
            : importedOctaves
        if blotch > 0.01 {
            octaves.append((16, Float(blotch)))
        }

        self.init(
            id: paper.id,
            name: paper.name.isEmpty ? "My Paper" : paper.name,
            subtitle: "Custom paper",
            tint: NSColor(srgbRed: r, green: g, blue: b, alpha: 1),
            tintAlpha: wash,
            // Speckles: darkened tint for shadows, lightened for highlights —
            // keeps custom papers tonally coherent at any hue.
            darkColor: paper.darkColor.map(color)
                ?? NSColor(srgbRed: r * 0.30, green: g * 0.28, blue: b * 0.25, alpha: 1),
            lightColor: paper.lightColor.map(color)
                ?? NSColor(srgbRed: r + (1 - r) * 0.85, green: g + (1 - g) * 0.85, blue: b + (1 - b) * 0.85, alpha: 1),
            darkStrength: paper.darkGrainStrength.map { Float(clamp(Double($0), 0...1)) } ?? (dark ? 0.30 : 0.50),
            lightStrength: paper.lightGrainStrength.map { Float(clamp(Double($0), 0...1)) } ?? (dark ? 0.45 : 0.35),
            octaves: octaves,
            weave: weave > 0.01 ? (period: min(max(paper.weavePeriod ?? 8, 2), 64), amplitude: Float(weave)) : nil,
            isDark: dark,
            engineVersion: paper.engineVersion,
            seed: paper.seed,
            v3Config: paper.engineVersion.usesFiberConfig
                ? TextureEngineConfig(
                    fiberAngle: Float(clamp(Double(paper.fiberAngle), 0...(Double.pi / 2))),
                    fiberStrength: Float(clamp(Double(paper.fiberStrength), 0...1)),
                    surfaceRoughness: Float(clamp(Double(paper.surfaceRoughness), 0...1))
                )
                : nil
        )
    }
}

