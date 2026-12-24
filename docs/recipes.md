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
| `engineVersion` | Rendering engine: legacy (1), spectral (2), spectral-plus (3), or spectral-fiber (4) |
| `seed` | Deterministic rendering seed |
| `fiberAngle`, `fiberStrength`, `surfaceRoughness` | Fiber controls for versions 3 and 4 |
| `darkGrainStrength`, `lightGrainStrength` | Optional grain-strength overrides |
| `darkColor`, `lightColor` | Optional RGB colors for dark and light flecks |
| `baseOctaves` | Up to six grain layers with cell size and positive weight |
| `weavePeriod`, `darkPaper` | Optional weave spacing and light or dark classification |

Older recipes can omit newer fields. The decoder supplies compatibility defaults and derives a deterministic legacy seed from the original identity when needed. The renderer clamps rendering parameters; Paper rejects nonfinite numeric values and unsupported/incomplete data. Names are stripped of control characters and surrounding whitespace, must remain readable, and are limited to 80 characters.

Paper keeps the original engine for each imported recipe. An older legacy paper may change appearance once because the renderer now uses its saved seed instead of its local ID. Importing the same file again reproduces its grain.

Deckle 2.0 uses the fourth engine for built-ins and new papers. It draws tapered strands along the chosen angle and gives each built-in its own seed. A saved look that references a built-in follows that change. The Museum Studies below stay on version 3.

## Library backups

**Export library…** produces a versioned JSON backup of custom recipes, favorites and up to eight saved looks. **Import library…** merges that snapshot with the current collection. It remaps conflicting recipe/look IDs together and does not duplicate unchanged reimports. Invalid or over-capacity merges make no changes.

A backup has the same 1 MiB size limit. It does not include the selected city, app rules, display identities, desk profiles, shortcut bindings, or every other setting. See [`PaperArchive.swift`](../Sources/Paper/PaperArchive.swift) and its tests for the exact merge behavior.

### Moving between versions

Export a library backup before switching versions. Paper writes version 1 backups for compatible collections. Paper uses version 2 for a saved look with **Extra coarse** grain or a nonzero **Matte finish**. A v4 recipe or any of the new color, octave, weave period or classification fields also requires version 2. Paper 1.1 reads both versions. Looks without a finish use 0%.

Paper 1.0.5 can still open the local library as it stood before the first incompatible save. It cannot see newer additions. Opening the newer build again returns to its separate library. Export any edits made in the older build and import that backup into the newer one to bring those edits across. Settings such as selected texture and app assignments are shared across builds and may reset if an older version cannot find a referenced item.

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
