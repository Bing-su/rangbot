# Cactbot timeline conversion

R1N has a registered encounter in `src/content/encounters/07-dt/raids/r1n`. The generic converter accounts for all 101 active source lines and emits 96 event definitions. The two hide directives, one label, reset lifecycle row and duplicate terminal boundary explain the difference. The sixteen upstream reaction entries are also ported as reviewed TypeScript; the converter extracts their selected literal texts through `[timelines.<key>.triggerMessages]`. See [reaction coverage](r1n-reactions.md) for behavior and limitations.

## Reproduce

```powershell
bun run import:cactbot timeline --source D:/repos/cactbot --recipe docs/imports/cactbot.toml --encounter r1n --out src/content/encounters/07-dt/raids/r1n
```

Append `--check` to verify without writing. The source must be clean at the exact recipe revision. `[timelines.r1n]` supplies the title and reviewed start/wipe source event IDs; these are data, not branches in tool code. Select another encounter and add reviewed decisions to reuse the same command. Do not infer lifecycle from ability names or game combat from ACT combat.

| Module                                 | Responsibility                                                                                                                                  |
| -------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `scripts/cactbot/timeline-parser.ts`   | Tokenize source text, statically read literals with the existing TypeScript AST extractor, retain rows/locations and report unsupported grammar |
| `scripts/cactbot/timeline-lowering.ts` | Validate selected lifecycle rows, analyze jump structure, prove a quiet loop seam, or return blocking reasons and implementation methods        |
| `scripts/cactbot/timeline-render.ts`   | Emit KDL, English/Korean catalogs and per-line source mapping; validate the document and every parser-profile requirement                       |
| `scripts/import-cactbot.ts`            | Validate recipe and source identity, select an encounter and apply existing generated-file ownership protection                                 |

The command writes `timeline.kdl`, `en.toml`, `ko.toml` and one `import.toml`. The manifest combines `[metadata.source]` revision/license/input hashes, `[metadata.conversion]` decisions and row/text mappings, and `[files]` output hashes. Its checksum covers the metadata and output hashes without hashing the manifest into itself. It does not own the hand-authored `encounter.ts`. Unsupported syntax, flow, translation expressions or parser fields stop generation before any output files are written. Errors include the reason and implementation guidance; existing generated files remain intact. Broader IO failure behavior follows the [migration tooling contract](cactbot-migration.md#tool-interface).

## Supported grammar and failures

| Source feature                      | Current conversion                                                                                                      | Failure reason and implementation method                                                                                                                        |
| ----------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Timed quoted rows                   | Stable slug/time event IDs, with deterministic suffixes for repeated definitions at the same time/name                  | Unknown commands or malformed rows produce source locations; extend the parser and add a fixture rather than dropping the row                                   |
| Literal net-log sync objects        | Scalar/array conditions, quoted/unquoted keys and trailing commas; regex strings retain their meaning                   | Computed expressions, spreads or non-string match values require a static extraction extension or explicit reviewed conditions; upstream code is never executed |
| `window before,after`               | Preserve both bounds, including zero                                                                                    | Finer-than-tenth values are unrepresentable in the adopted KDL contract; do not round them silently                                                             |
| `window totalWidth`                 | Split into equal half-widths, matching the source parser                                                                | A width whose halves are not representable in tenths blocks conversion; extend the time contract or explicitly review the source change                         |
| Default window                      | Implicit 2.5 seconds before/after when both properties are omitted                                                      | Nondefault windows retain both explicit properties; parsed bounds remain unchanged                                                                              |
| `duration` and `hideall`            | Preserve duration; exact source-name visibility never disables sync                                                     | A duration crossing the proposed loop seam blocks loop lowering                                                                                                 |
| Quoted hashes and trailing comments | Preserve hashes inside quoted strings; exclude commented-out syncs                                                      | Legacy raw-log `sync /.../` lacks a canonical-event mapping; implement an explicit input mapping or keep it offline                                             |
| Zero-time start/reset anchors       | Require explicit recipe selections; reset must be a hidden normal jump to zero                                          | Unusual lifecycle rows need a reviewed contract; no synthetic clear, finish or combat-end condition is added                                                    |
| No jumps                            | Emit a straight schedule under one phase                                                                                | Labels without control effects remain documented source rows                                                                                                    |
| One terminal forced backward jump   | Lower only when its destination has one equivalent event and a safe seam exists                                         | Conditional, nonterminal, forward, unresolved or multiple jumps need a flow-graph transformation with explicit branches/phases and route replays                |
| English/Korean replacements         | Preserve replaceText as `[timeline]` regex rules, name replaceSync as `[names]`, and trigger output IDs as `[messages]` | Dynamic maps or duplicate Korean maps require review; invalid fields, final patterns and order-dependent translations fail before writing                       |
| Regex matching                      | Preserve patterns and include the portable validator's unchecked categories in the source map                           | Cross-engine equivalence and static signal collision freedom are not proven; validate new patterns and producer fields independently                            |

KDL retains English names and explicit regex sources. `[names]` rules translate those sources with `gi` before runtime validation; translated results become whole-field patterns with `i`. English identity rules use `$&`. IDs are never translated. `[timeline]` independently translates displayed event names, and alerts retain exact message IDs. See the [translation contract](translation-contract.md) for arrays, explicit terms/global reuse and collision checks.

The selected ActorControl reset is intentionally lowered to an unconditional `wipe`. The source has no dedicated reset directive, so it expresses reset with a jump to zero and a very large window. That window is an implementation workaround, not an intended encounter-time restriction. Large artificial timeline coordinates can exceed its upper bound and incorrectly prevent reset; preserving that ceiling would reproduce a source limitation rather than its intent. Reset-window size is therefore not a migration discrepancy or an improvement target. Ordinary synchronization windows are still preserved.

## Loop derivation

R1N's label is at 272.8s; the final Bloody Scratch at 492.2s forces the timeline back to that label. The repeated schedule has a nominal period of **219.4s**. The terminal and destination rows have identical names, conditions, windows, duration and visibility.

Putting the loop seam exactly at 272.8s would lose early synchronization before the next iteration becomes active. The converter therefore moves the invisible seam earlier:

| Quantity           | Derivation                                                       | R1N value                                  |
| ------------------ | ---------------------------------------------------------------- | ------------------------------------------ |
| Padding            | Head's before-window plus one authored tick for scope activation | 2.6s                                       |
| First seam         | Label time minus padding                                         | 270.2s                                     |
| Period             | Terminal time minus label time                                   | 219.4s                                     |
| Head offset        | Label time minus seam                                            | 2.6s                                       |
| First repeat seam  | First seam plus period                                           | 489.6s                                     |
| First repeat head  | First repeat seam plus head offset                               | 492.2s                                     |
| Repeat sync window | First repeat head minus/plus 2.5s                                | 489.7–494.7s with an exclusive upper bound |

All body events shift by the same seam offset; their predicted absolute times remain unchanged. The converter requires opening work to finish before the first seam, and each repeated event, duration and sync window to fit within its iteration. It activates the loop one authored tick before the head window opens and never shortens source windows or durations. An unsafe seam blocks generation with an implementation path instead of producing a partial schedule.

The terminal source row maps to the **next occurrence of the existing head definition**. It is not emitted as a second definition at the end of an iteration. This preserves one boundary Bloody Scratch, while the ordinary loop supplies the timed fallback and the head sync supplies early/late observation corrections. Each iteration still gets a distinct occurrence identity.

## Differences and remaining limits

| Behavior                                              | Current result                                                                    | Why / implementation path                                                                                                                                                                   |
| ----------------------------------------------------- | --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Repeated InCombat start signal while running          | Reuses an authored initial sync inside its window without restarting the pull     | Tested inside and exactly at the excluded end; generation, scopes and processed occurrence identities are preserved                                                                         |
| Combat end and boss clear                             | No invented signals                                                               | No new finish condition or root-actor death heuristic is added. Source loss, explicit wipe/reset and actual territory change use the existing session lifecycle                             |
| Sync window comparison                                | Exact received-time arithmetic and half-open bounds                               | Authored times stay in tenths; input timestamps, corrections and branch/merge/loop origins are not rounded. Empty windows are rejected                                                      |
| Reused ability IDs in overlapping windows             | Same-clock candidates choose earliest absolute window end, then declaration order | R1N at 29s with Ability 930A selects the 27.8s anchor. Original windows remain intact; no nearest-event heuristic or encounter-specific option is used                                      |
| Ordinary session after an unresolved cross-clock sync | Skips that correction and records a sync diagnostic while continuing              | Other clocks and predictions retain their previous origins; structural violations and ambiguous control transitions still reject execution                                                  |
| Upcoming loop rows                                    | Active rows plus one pending iteration per admitted loop are projected            | R1N head is visible thirty seconds ahead. Preview identity survives activation; filtering, finite counts, correction, exit and cancellation are tested without creating live scopes or cues |
| Trigger callouts and speech                           | All sixteen source entries are ported as fourteen authored rules                  | See [R1N reaction coverage](r1n-reactions.md) for global responses, localized output, adaptations and source TODOs; actual speech delivery remains unverified                               |
| Live ACT/game timing                                  | Unverified                                                                        | Parser-profile success proves available schema shapes, not the host producer, region-specific fields, actual timing or real-party behavior                                                  |

These limits are also summarized in the generated `import.toml`. Source coverage and nominal synthetic replay are separate evidence from behavioral equivalence or live support.

## Improvement rollout

Work proceeds in the following order, with behavior tests and regenerated source evidence at each affected stage. Existing uncommitted work is preserved.

| Stage | Change                                                                                                    | Status   |
| ----- | --------------------------------------------------------------------------------------------------------- | -------- |
| 1     | Omit default windows and use literal property shorthand for all signal roles                              | Complete |
| 2     | Resolve timeline text conditions through TOML names                                                       | Complete |
| 3     | Preserve observation precision throughout runtime calculations; use start-inclusive/end-exclusive windows | Complete |
| 4     | Apply the agreed synchronization selection and recovery policy                                            | Complete |
| 5     | Preview bounded future loop rows without executing them                                                   | Complete |
| 6     | Separate initial start admission from repeated initial synchronization                                    | Complete |

The agreed synchronization policy merges identical clock/destination corrections, selects the earliest absolute window end for competing destinations on the same clock, and breaks ties by declaration order. A conflict across different clocks skips only that observation's correction and records a diagnostic. Structural violations and conflicting control transitions remain errors. Do not narrow authored windows or add encounter-specific priority options.

Reset-window size is not an improvement target. Combat-end and clear handling stay unchanged pending actual-game verification. Disabling synchronization requires omitting the sync node, not a new option.

## Authoring improvements

These authoring improvements are implemented and covered by generation and runtime regression tests.

| Improvement                                | Former issue                                                                                    | Implemented change and acceptance                                                                                                                                                                                                                                                                                                                     |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Omit default synchronization windows       | Every sync emits `before=2.5 after=2.5`, obscuring exceptional timing                           | Omit both properties when both equal the existing default. Preserve nondefault windows with the required paired properties and verify identical parsed bounds                                                                                                                                                                                         |
| Use literal condition shorthand throughout | The generator emits every condition as a field child, including start, wipe and phase enter     | Prefer property shorthand for every single literal condition across start, wipe, finish, boss-complete, zone-exit, enter, sync, when, until and sequence on signals. Retain field for alternatives or names reserved by that signal role, and regex for patterns. Omit empty child blocks and verify that both spellings produce identical conditions |
| Resolve log names through TOML             | Earlier generated KDL embedded localized aliases instead of retaining English source conditions | Keep authored English source conditions and compile `[names]` gi replacements into whole-field i patterns. Verify catalog edits, literal punctuation, regex sources and missing translations independently of display language                                                                                                                        |

The shorthand applies to lifecycle and phase signals as well as event syncs. The generator now emits these property conditions; alternatives and reserved property names retain explicit field nodes.

```kdl
start "InCombat" inGameCombat="1"
wipe "ActorControl" command="4000000F"
phase "fight" {
    enter "InCombat" inGameCombat="1"
}
```

For the quoted R1N row, the intended compact form is illustrated below. Its source name is resolved through the declared TOML names in both catalogs before runtime validation.

```kdl
event "elevate-and-eviscerate-3291" 58.9 name="Elevate and Eviscerate" {
    sync 58.9 "Ability" id="9317" source="Copy Cat"
}
```

## Evidence and checks

| Check                    | Evidence                                                                                                                                                                                        |
| ------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Source accounting        | 101 active lines, 96 event definitions, one lifecycle reset, one label, two hide directives and one terminal-to-head alias; source paths/lines and original text are retained                   |
| Reproducibility          | Unmodified pinned `.txt` and `.ts` fixtures regenerate KDL/catalogs/source map without an upstream checkout; fixture hashes match the source manifest                                           |
| Nominal schedule         | First visible Bloody Scratch at 13.6s; repeated heads at 272.8s, 492.2s and 711.6s; sparse ticks do not duplicate boundaries                                                                    |
| Loop correction          | Both repeat-window limits and observations 0.1s outside them; no clipped sync windows or guessed duplicate events                                                                               |
| Translation and matching | Korean labels plus English/Korean parsed casts; unrelated source names do not resync; disabled sync comments remain inactive                                                                    |
| Lifecycle                | Raw line 260 start, parsed Director wipe, idle after wipe, fresh start, reset, source loss, actual territory record and imported-log exclusion                                                  |
| Generic failures         | Conditional/missing-target/non-equivalent jumps, unsafe duration/window seams, malformed literals, unsupported precision and unavailable canonical fields all fail with implementation guidance |

```powershell
bun run test run tests/unit/content/cactbot-timeline.test.ts tests/unit/content/cactbot-import.test.ts src/content/encounters/07-dt/raids/r1n/timeline.test.ts
bun run check:content
bun run build
```

After adding files matched by the registry glob, a stale Vitest filesystem transform cache can retain the old encounter list. If that occurs, run `bun x vp test --clearCache` once and rerun normally; do not hand-edit the registry or treat the missing cached entry as gameplay evidence.

See [migration ownership and trigger work](cactbot-migration.md), [content provenance](content-provenance.md), [fixture provenance](../tests/fixtures/cactbot/README.md) and the [timeline contract](timeline-contract.md).
