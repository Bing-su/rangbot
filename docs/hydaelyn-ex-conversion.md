# Hydaelyn Extreme: KDL conversion and display study

This is a source-based authoring and design example, not a registered live encounter. The converted [KDL](../src/content/encounters/06-endwalker/trials/hydaelyn-ex/timeline.kdl) covers the complete authored Hydaelyn Extreme timeline, including both possible orders of each of its two branches and their shared follow-ups. It does not port combat triggers.

The application now exposes the opening branch as a working display preview: choose either route, simulate the merge, or play its countdown. The display runs synthetic observations through the portable KDL executor and projects its rows and uses the [compact panel rules](overlay-design.md#compact-branching-timeline), including a height-based row budget. The earlier static design data remains a record of its source checkpoints, not the runtime row limit.

| Artifact                                                                    | Purpose                                                                                  |
| --------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| `src/content/encounters/06-endwalker/trials/hydaelyn-ex/timeline.kdl`       | 137 event definitions in three phases, two branches and two merges                       |
| `src/content/encounters/06-endwalker/trials/hydaelyn-ex/en.toml`, `ko.toml` | Display labels keyed by event ID; English log-matching fields remain unchanged           |
| `src/content/encounters/06-endwalker/trials/hydaelyn-ex/source.toml`        | Source revision, file hashes and source line/time/origin for every event                 |
| `src/content/encounters/06-endwalker/trials/hydaelyn-ex/fixtures/*.json`    | Four synthetic normalized recordings covering the two-by-two route combinations          |
| [Design data](hydaelyn-ex-design-data.toml)                                 | Exact labels, relative offsets and countdowns extracted from the KDL for the image study |

The source is [Bing-su/cactbot2 at e79ea7f](https://github.com/Bing-su/cactbot2/tree/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b): [`hydaelyn-ex.txt`](https://github.com/Bing-su/cactbot2/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/06-ew/trial/hydaelyn-ex.txt) and the Korean `timelineReplace` section of [`hydaelyn-ex.ts`](https://github.com/Bing-su/cactbot2/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/06-ew/trial/hydaelyn-ex.ts). Both are Apache-2.0; the [license](licenses/cactbot-apache-2.0.txt) is retained in this repository. Changes are the structured KDL rewrite, event IDs, per-event catalogs, and synthetic/design fixtures. No real player logs are included.

## Mapping decisions

| Source feature                              | Conversion                                                                                                                                                      |
| ------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `InCombat` and ActorControl reset           | Explicit start, opening enter and wipe; no guessed clear or zone-exit signal                                                                                    |
| First jump at 44.8                          | `crystallize-order`: Highest Holy first (`6598`) or Anthelion first (`6594`)                                                                                    |
| Artificial destinations 144.8 / 242.9       | Both option schedules start at zero; subtract the corresponding source destination from each authored time                                                      |
| First return at 207.3 / 307.1               | Merge on the original Aureole IDs, with phase-relative window centers 107.3 / 109.0; shared rows start relative to that observation                             |
| Variable crystal phase                      | Enter on `Ability 65BC`, leave on `Ability 65BB`; no invented crystal duration in KDL                                                                           |
| Second jump at 1575.3                       | `parhelion-order` at lightwaves phase 141.7: Parhelion first (`6594`) or Parhelic Circle first (`6598`)                                                         |
| Artificial destinations 1675.3 / 1966.1     | Two option schedules relative to the observed selection; retain each route's distinct timings                                                                   |
| Second return at 1806.7 / 2097.7            | Merge on Lightwave `6693/6694/6695`; relative centers 273.1 / 273.3 yield the union window `[270.6, 276.0]`                                                     |
| Source `window before,after`                | Preserve on event syncs; default 2.5 seconds each side. The first and second selection windows become half-open tenths ranges `[42.3,47.4)` and `[139.2,144.3)` |
| ID regular expressions                      | Expand the finite source classes to exact string alternatives, for example `65A[23]` becomes `65A2`, `65A3`                                                     |
| `--sync--`, duration, simultaneous rows     | Preserve hidden anchors, authored durations and separate event identities at equal times                                                                        |
| Speculative `...?` lookahead rows           | Replace duplicate preview rows with the actual alternative schedules, rather than duplicate them as definite common events                                      |
| Return-coordinate previews after jump lines | Use the canonical shared destination schedule once; no events are emitted on the abandoned artificial coordinate                                                |
| English/Korean text                         | Retain English `name` and exact log fields in KDL; move display translations to TOML, keyed by definition ID                                                    |

The merge centers are arithmetic, not new observations. For example Highest Holy first returns after `207.3 - 144.8 = 62.5` seconds, placing its merge at opening `44.8 + 62.5 = 107.3`. Anthelion first returns after `307.1 - 242.9 = 64.2`, giving opening `109.0`. Neither branch has an assumed automatic merge.

Cross-phase entry uses the observed phase-start ability and the active predecessor, rather than the original very broad sync windows over artificial coordinates. Mid-fight acquisition without a known start is not implemented. These changes and the shared-clock model mean structural success and the synthetic replay below are not a claim of complete cactbot behavioral equivalence.

## Display states

| State                                         | Data shown                                                                                                        |
| --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Before choice, opening elapsed 20.0 seconds   | Shining Saber in 6.1 seconds and Crystallize in 15.6 seconds, followed by both eight-event alternatives           |
| Highest Holy first selected at 44.8; now 45.8 | Seven upcoming confirmed events in 3.0, 10.6, 20.8, 29.9, 39.1, 43.1 and 51.3 seconds                             |
| Unselected paths                              | Relative time from selection, with a common `선택 후` label; no definite countdown or active countdown fill       |
| Shared follow-up                              | Relative time from the merge signal, not a predicted absolute countdown                                           |
| Timed rows                                    | Full row-height fills shrinking with remaining time on a shared 60-second horizon; numeric seconds remain visible |

Use the original labels (such as `지고의 홀리`, `맞무리해`, `크리스탈 워터가`) rather than generic invented “spread” or “stack” mechanics. No branding, phase counter, explanatory sentences, or unrelated timelines belong inside the overlay. The image study may omit the targetability marker as presentation policy; the KDL retains it.

## Verification

| Check                                | Result                                                                                                                                       |
| ------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------- |
| cactbot3 reader                      | All 137 event definitions parse, including references and bounds                                                                             |
| btimeline validator                  | Valid structure; its reported unchecked categories still apply                                                                               |
| Four synthetic full-route recordings | Each produces one run, three phases, two choices, two merges and 99 event executions; no ambiguous, unresolved, violation or skipped records |
| Source-row/catalog regression tests  | Assert route offsets, merge centers, source-map coverage, simultaneous rows, hidden anchors, duration and Korean bindings                    |
| Real logs / Windows / rendering      | Not verified; the current live engine is not connected to this KDL                                                                           |

The recordings follow nominal source-relative timings. Their crystal interval is explicitly **synthetic 60 seconds** and is not an estimate for the game. They feed authored IDs and do not independently establish signal availability or correctness. Four route combinations cover these fixtures, not all possible timing deviations or failures.

With the sibling btimeline checkout built, reproduce structure and replay checks from this repository:

```sh
../btimeline/target/debug/btimeline validate src/content/encounters/06-endwalker/trials/hydaelyn-ex/timeline.kdl
../btimeline/target/debug/btimeline compare src/content/encounters/06-endwalker/trials/hydaelyn-ex/timeline.kdl src/content/encounters/06-endwalker/trials/hydaelyn-ex/fixtures/*.json --json
bun run test src/content/encounters/06-endwalker/trials/hydaelyn-ex/timeline.test.ts
```

## Portable execution verification

The four existing synthetic recordings now run through `timelineRuntime.step` in `replay.test.ts`, using original-time signal groups. Tests require every event in the chosen paths and common sections, distinct occurrence IDs, the expected two choices, the final enrage, deterministic repeated replay, and no ambiguous, skipped or unresolved diagnostics. These are authored timings and synthetic observations; they do not establish actual game timing or independent availability of InCombat/ActorControl inputs.

The opening display preview uses this same executor for start, choice, merge and countdowns. Playwright verifies the existing choice/merge controls and screenshots. The full encounter remains outside live registration until its input and lifecycle requirements are independently available and verified.
