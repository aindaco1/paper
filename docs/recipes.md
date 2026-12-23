# Paper recipes

Paper imports Deckle-compatible JSON recipes, including files ending in `.decklepaper.json`. A recipe describes a texture. It is not an image, executable plugin, or web download instruction.

## Import an example

Save [Soft Linen](examples/soft-linen.decklepaper.json) and choose **Import paper…** in Paper. You can select more than one file. Invalid files report an error while valid files still import.

Each file is limited to 1 MiB (1,048,576 bytes), and Paper stores up to 50 custom papers. Each imported recipe receives a fresh local ID while keeping its rendering seed. Importing a recipe twice is different from reimporting an unchanged library backup.

## Recipe fields

The canonical model and conversion are in [`CustomPaper.swift`](../Sources/Paper/Vendor/Deckle/CustomPaper.swift), extracted from the pinned Deckle source. Prefer that implementation when extending a recipe rather than inventing a second schema.

| Field | Meaning |
| --- | --- |
| `id`, `name` | Original identity and display name; import assigns a new local identity |
| `tintRed`, `tintGreen`, `tintBlue` | Texture tint channels |
| `wash` | Tint wash strength |
| `weave`, `blotch` | Weave and low-frequency texture contributions |
| `engineVersion` | Rendering engine: legacy (1), spectral (2), or spectral-plus (3) |
| `seed` | Deterministic rendering seed |
| `fiberAngle`, `fiberStrength`, `surfaceRoughness` | Spectral-plus controls |
| `darkGrainStrength`, `lightGrainStrength` | Optional grain-strength overrides |

Older recipes can omit newer fields. The decoder supplies compatibility defaults and derives a deterministic legacy seed from the original identity when needed. The renderer clamps rendering parameters; Paper rejects nonfinite numeric values and unsupported/incomplete data. Names are stripped of control characters and surrounding whitespace, must remain readable, and are limited to 80 characters.

Paper exposes import/removal controls, not a recipe editor or online gallery.

## Library backups

**Export library…** produces a versioned JSON backup of custom recipes, favorites and up to eight saved looks. **Import library…** merges that snapshot with the current collection. It remaps conflicting recipe/look IDs together and does not duplicate unchanged reimports. Invalid or over-capacity merges make no changes.

A backup has the same 1 MiB size limit. It does not include the selected city, app rules, display identities, desk profiles, shortcut bindings, or every other setting. See [`PaperArchive.swift`](../Sources/Paper/PaperArchive.swift) and its tests for the exact merge behavior.

## Credit

Deckle's contributors built the recipe model, preset conversion and texture renderer used here. Paper retains their MIT notices and records the exact source in [the vendor manifest](vendor-sources.json). See [all third-party notices](../THIRD_PARTY_NOTICES.md).

## Museum studies

Import any of these optional Spectral+ recipes using **Import paper…**.
Try 20–35% intensity over text, fine drawing or monochrome photographs.

- [Kanagawa Fibre](examples/met-45434.decklepaper.json) draws on the light edges of [Hokusai's woodblock print](https://www.metmuseum.org/art/collection/search/45434).
- [Copperplate](examples/met-336228.decklepaper.json) uses [Dürer's Melencolia I](https://www.metmuseum.org/art/collection/search/336228) as a fine-line reference.
- [Silver Street](examples/met-631027.decklepaper.json) takes its warmer tone from the [street photograph](https://www.metmuseum.org/art/collection/search/631027).

The Met marks each image public domain. The recipes contain parameters and a
fixed seed only. A bright, low-variance edge in a digitization can include
mounting or scanner tone. These are visual interpretations.

To reproduce a study, save its public [Met API](https://metmuseum.github.io/)
object record and corresponding primaryImageSmall locally. For example,
run `swift script/study_papers.swift 45434.json 45434.jpg` and save standard
output as a .decklepaper.json file. The tool checks the public-domain flag
and measures the color, variance and directional detail of a light patch.
Deckle renders the grain procedurally. No museum image is bundled.
