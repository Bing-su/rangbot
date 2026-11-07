# Shared game resources

This plan defines how Rangbot will organize, collect, and update shared FFXIV data and assets.

## Ownership

| Location                          | Responsibility                                                            |
| --------------------------------- | ------------------------------------------------------------------------- |
| `src/resources/ffxiv/`            | Shared game IDs and metadata, localized game names, and job gauge layouts |
| `src/resources/protocol/`         | ACT log line field definitions and shared chat codes                      |
| `src/resources/assets/`           | Shared icons, artwork, and alert sounds as features adopt them            |
| `src/resources/messages/`         | Project-authored common alert messages and translations                   |
| `src/content/encounters/`         | Encounter-specific IDs, rules, KDL timelines, catalogs, and assets        |
| `src/engine/`                     | Lookup, parsing, validation, and combat behavior                          |
| `src/Rangbot.Host/Ffxiv/Packets/` | Packet decoding and the host-embedded `ffxiv-opcodes.toml`                |

## Inventory and collection

Job identity is authored in [job-ids.ts](../src/resources/ffxiv/job-ids.ts), with one numeric ID per official English abbreviation. Static traits are authored per job in [jobs.toml](../src/resources/ffxiv/jobs.toml), validated with Zod, and exposed by the read-only `jobs.get(number)` lookup. The TOML file records its cactbot reference revision. Update the constants, metadata and independent classification tests together when adding a job. Localized names continue to come from the existing edition snapshots; no resource code generation is required. See the [job data design](player-jobs-design.md).

Collect every available row of `ClassJob` and `TerritoryType` for each supported edition, selecting only the metadata fields the project uses. This keeps job and zone lookups complete for new content. Collect large assets such as icons, illustrations, and recorded audio only when registered content or the UI references them. An icon reference in a metadata row does not trigger a download by itself.

| Resource                          | Present today                                                  | Planned additions and collection                                                                                                                                                                           |
| --------------------------------- | -------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Jobs and gauges                   | Role mapping and gauge layouts                                 | Import job and class IDs, names, and categories from `ClassJob`. Compare role changes against the current mapping. Validate gauge layouts separately against direct observations and replay samples.       |
| Zones, duties, worlds             | Encounter-local zone IDs and routing                           | Import zone and duty names and IDs, content categories, worlds, and data centers from client sheets. Use explicit sheet relationships to join records.                                                     |
| Actions, statuses, NPCs           | IDs in parsers and pilots, plus encounter-local log aliases    | Import referenced IDs, localized names, and icon references from client sheets. Use direct logs to verify emitted names and record encounter-specific aliases.                                             |
| Weather, hunts, special fields    | No shared catalog                                              | Import available IDs, names, weather rates, and map metadata when a feature needs them. Use direct observations to confirm spawn conditions, field events, and map markers.                                |
| Log protocol and chat             | ACT log field definitions, chat schemas, parsers, and fixtures | Move the field definitions and add shared chat codes as needed. Report unknown types and field count changes from locally captured logs. Confirm new field meanings through replay and direct observation. |
| Common callouts                   | App and encounter TOML catalogs, sound and speech support      | Author shared alerts such as stack and spread in TOML. Check message keys and interpolation variables across locales.                                                                                      |
| Icons, images, sounds             | Sound playback and encounter asset conventions                 | Fetch only referenced game icons, subject to distribution terms. Author shared tactical illustrations and synthesize baseline alert sounds in the project.                                                 |
| Encounter timelines and mechanics | Summerford and complex mechanic pilots                         | Generate timeline drafts from directly collected logs. Review synchronization and branches, author mechanic logic in TypeScript, and verify against separate replay inputs.                                |

## Data sources

Use public APIs and suitable upstream repositories with recorded provenance. Use cactbot and its forks as references for organization and resource categories. Exclude them as sources of new code, datasets, and assets. Preserve the provenance of data already in Rangbot.

The [raphael-rs data updater](https://github.com/KonaeAkira/raphael-rs/tree/preview/raphael-data-updater) provides a model for a separate update command, per-edition version checks, and generated application tables. Its [provider configuration](https://github.com/KonaeAkira/raphael-rs/blob/preview/raphael-data-updater/src/lib.rs) identifies these candidate APIs.

| Edition | API                                                    | Language codes         |
| ------- | ------------------------------------------------------ | ---------------------- |
| Global  | [XIVAPI v2](https://v2.xivapi.com/docs/guides/sheets/) | `en`, `ja`, `de`, `fr` |
| China   | `https://boilmaster-chs.augenfrosch.dev/api`           | `chs`                  |
| Korea   | `https://boilmaster-ko.augenfrosch.dev/api`            | `ko`                   |
| Taiwan  | `https://boilmaster-tc.augenfrosch.dev/api`            | `tc`                   |

Verify live responses, sheet availability, and schema selection for each edition before adopting it. Raphael uses a Taiwan-specific schema override. Determine the required schema for Rangbot's target sheets from their responses. [ffxiv-datamining CSVs](https://github.com/xivapi/ffxiv-datamining#csvs), including data in its submodules, can supply historical comparisons and fields unavailable through the APIs.

## Images and audio

Put shared files under `src/resources/assets/` and encounter-specific files under the encounter's `assets/` directory. Use stable asset IDs in content and resolve them to bundled files at the presentation boundary. The regular build and live overlay use local assets.

| Asset                               | Format and location                                                                                                                                                  | Collection or authoring                                                                                                                                                                                                                                                                         |
| ----------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Job, action, and status icons       | Lossless WebP in `assets/icons/`                                                                                                                                     | Resolve icon paths from the game data resolved for the current update. Fetch the used icons from the matching edition, convert them to WebP with transparency preserved, and check distribution terms before bundling.                                                                          |
| Tactical diagrams and illustrations | Canvas shapes for dynamic diagrams. WebP for static encounter artwork. Use lossless for diagrams and lossy for illustrations where labels and details stay readable. | Author diagrams in the project and provide a localized text alternative. Adapt bundled raster files to the existing Canvas instruction image contract.                                                                                                                                          |
| Nonverbal alert sounds              | WebM in `assets/sounds/`                                                                                                                                             | Start with the existing `power-up.webm` after confirming its provenance and distribution terms. Produce new default cues in the project and normalize their playback levels.                                                                                                                    |
| Spoken callouts                     | Localized TOML text and host speech synthesis                                                                                                                        | Use TTS for dynamic messages and the selected content language. If a feature needs prerecorded speech, bundle short WebM/Opus clips by locale and message key in `assets/voice/` and record permission to distribute them. Missing clips use the corresponding TTS text when speech is enabled. |

For each bundled external asset, record its stable ID, source, version or revision, and distribution terms. The icon updater should fetch only referenced assets and verify that the returned files decode before replacing bundled copies. Check image rendering and text alternatives in browser tests. Verify playback, cancellation, and unavailable speech behavior in the browser and the ACT WebView2 host when introducing new audio assets.

Use WebP for bundled raster images and SVG for project-authored vector images such as symbols and static tactical diagrams. Bundle SVG as an image file and render it through an image element. Keep it self-contained, with no scripts or external resource references. For use in Canvas instructions, rasterize SVG to WebP during asset preparation. The current Canvas instruction contract accepts WebP. Consider AVIF if measurements on actual artwork show a meaningful size reduction and the instruction schema, browser, and ACT WebView2 pass decoding tests.

When an icon provider returns PNG, the asset updater downloads it to a temporary cache and encodes it as lossless WebP with a pinned encoder. Preserve pixel dimensions and transparency. Verify that the WebP decodes to the same RGBA pixels before publishing it, and keep the previous bundled file if validation fails. Record the original asset path, source version, and encoder version. Commit the generated WebP and provenance record. Keep cached PNGs local so regular builds can use the checked-in WebP files offline.

## Implementation and verification

Run `bun run update:resources` to refresh the checked-in [job and zone snapshots](../src/resources/ffxiv/game-data/). Each resource type has its own directory, with one file per edition and locale. For example, use `jobs/global-en.json` or `zones/kr-ko.json`. Stored locales use the provider language codes `en`, `fr`, `de`, `ja`, `ko`, `chs`, and `tc`. Each locale stores job rows as `{ id, name, role }` and zone rows as `{ id, name }`. IDs are decimal sheet row numbers. For example, Summerford's encounter zone ID `86` is hexadecimal and corresponds to sheet row `134`. Role codes come from the source sheet. Blank names preserve the source rows, including placeholders. Review snapshot changes with `git diff`.

1. Move the existing job-role mapping, gauge layouts, and log field definitions to `src/resources/`. Update consumers and provenance links. Verify behavior with the relevant engine tests, `bun run check`, and `bun run build`.
2. Add a Bun update command for `ClassJob` and `TerritoryType`. Resolve the latest available data from each edition API at the start of every update. When using a Git source, fetch the latest revision of its default branch and use the submodule revisions referenced by that snapshot. Use the resolved version throughout the run where the API supports versioned requests so tables and icons come from the same patch. Request only the required fields, validate with Zod, and normalize outputs in stable ID order. Preserve edition-specific row availability separately from translated names. Missing rows and failed requests need distinct diagnostics.
3. Generate candidate snapshots with provenance and a report of added, removed, and changed rows. Record provider, edition, locale, version, schema, and sheet for API inputs. Record repository, commit, and file path for Git inputs, including the exact submodule commit when used. Record these identifiers as provenance and resolve the latest sources again on the next update. Validate all requested outputs before replacing existing snapshots. Test deterministic generation and failure handling with fixed inputs. Builds and tests consume checked-in snapshots.
4. Add direct observation reports for log aliases, unknown IDs, and field layout changes. Keep raw captures local and use minimized fixtures for shared replay tests. Add action and status metadata and icons next, then extend the catalog as new features use it.
