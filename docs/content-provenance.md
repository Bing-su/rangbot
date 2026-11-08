# Content and data provenance

This reference records reused sources and required attribution. Keep enough source information to locate adapted material and preserve its license. Imported drafts may be edited freely; content does not need a generation manifest or byte-for-byte correspondence with upstream.

## Source identity

| Material                                    | Authoritative record                                                                   |
| ------------------------------------------- | -------------------------------------------------------------------------------------- |
| Extraction commands and source paths        | [Import workflow](development.md#import-tooling); targets are supplied per invocation  |
| Adapted encounter sources                   | The source table below                                                                 |
| Shared catalogs                             | [English](../src/content/global/en.toml), [Korean](../src/content/global/ko.toml)      |
| Unmodified upstream test inputs             | [Fixture attribution](../tests/fixtures/cactbot/README.md)                             |
| Third-party notices shipped with the plugin | [licenses](licenses), copied by the [Windows packager](../scripts/package-windows.ps1) |

A recorded revision identifies earlier adapted material; it does not restrict which source directory can be used for later work. Update attribution when changing sources. Source coverage does not establish complete encounter support or live regional compatibility.

## Encounter adaptations

The following content adapts Bing-su/cactbot2 revision `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b` under [Apache-2.0](licenses/cactbot-apache-2.0.txt). Paths are under `ui/raidboss/data/`.

| Content                        | Source                                           | Adapted material                                                                                             |
| ------------------------------ | ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------ |
| R1N / AAC Light-heavyweight M1 | `07-dt/raid/r1n.{txt,ts}`                        | Timeline and reaction behavior                                                                               |
| Rrax                           | `07-dt/hunts/yaktel.ts`                          | Direction collection and sequence                                                                            |
| Heshuala                       | `07-dt/hunts/heritage_found.ts`                  | Safe positions and release                                                                                   |
| Pkuucha                        | `07-dt/hunts/kozamauka.ts`                       | Delayed move-behind warning                                                                                  |
| The Forecaster                 | `07-dt/hunts/living_memory.ts`                   | Forecasts, revisions and sequence                                                                            |
| Arch Aethereater               | `07-dt/hunts/ss_rank.ts`                         | Raidwide and personal heat/cold deadlines                                                                    |
| Mica the Magical Mu            | `07-dt/hunts/living_memory.ts`                   | Card sequences, board evidence and arena geometry                                                            |
| Summerford training            | Earlier versions adapted `00-misc/test.{txt,ts}` | Current schedule, instructions and echo commands are authored for Rangbot; protocol meanings remain external |

Hunt/FATE adaptations cover selected mechanics. English/Korean directions and callouts may derive from the same source. Inspection of another encounter by import tools does not make it bundled content.

## Shared catalogs

Global English/Korean catalogs combine text adapted from cactbot's `resources/outputs.ts` with hand-authored terms. Source interpolation changes from `${player}` to `{{player}}`. The catalogs are maintained alongside Rangbot content and may change independently of extraction output.

Use the [import workflow](development.md#import-tooling) to generate optional drafts into an ignored cache. Review and merge messages while preserving authored terms. Text reuse does not supply target/role conditions, severity or timing; validate those through behavior tests.

## Protocol, game and presentation data

| Material                           | Source identity                                                                                                                | License and adaptation                                                                                                                                                                                               |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Log metadata and selected examples | cactbot2 `resources/netlog_defs.ts` / `docs/LogGuide.md`, revision above                                                       | [Apache-2.0](licenses/cactbot-apache-2.0.txt); field names/indices, optional/repeated fields and selected fixtures. PlayerStats fields are corrected for the current writer; parser algorithms are project-authored. |
| Packet layouts/opcode baseline     | OverlayPlugin `5b16a642351e588fc729f3ea9cf345cb0862f9d4`, `OverlayPlugin.Core`                                                 | [MIT](licenses/overlayplugin-mit.txt); source-derived decoding. Active mappings live in the [profile](../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml).                                                      |
| Job-gauge fields/properties        | FFXIVClientStructs `b69073ae2d789527fc1b9a78aa7aa590e0f299dc`, `FFXIV/Client/Game/Gauge/JobGauges.cs` and `JobGaugeManager.cs` | [MIT](licenses/ffxiv-client-structs-mit.txt); [definitions](../src/resources/ffxiv/job-gauges.ts) preserve source spelling and offsets relative to the post-vtable data.                                             |
| Job numbers                        | cactbot2 `resources/util.ts`, revision above                                                                                   | [Apache-2.0](licenses/cactbot-apache-2.0.txt)                                                                                                                                                                        |
| Overlay icons                      | Lucide and Feather                                                                                                             | [ISC/MIT notices](licenses/lucide-isc-and-feather-mit.txt)                                                                                                                                                           |
| Power-up sound                     | GameAudio, obtained through cactbot                                                                                            | [CC0 provenance](licenses/power-up.md)                                                                                                                                                                               |

Other bundled dependency notices remain under [licenses](licenses). Source-layout identity does not authenticate the running game build.

## Updating adapted material

Keep source attribution and required notices, then update tests for changed behavior. There is no checksum or regeneration gate for normal content edits. Keep generated reports, raw captures and one-off investigations outside published documentation. Review drafts before merging them into maintained content.
