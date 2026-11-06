# Timeline document contract

The [portable runtime](timeline-runtime.md) executes structured documents in synthetic replay and the shared session. See [content authoring](content-authoring.md) for checked KDL, cue and catalog examples. KDL was selected after an isolated Linux/Bun prototype mapped the same ordered E3N excerpt and synthetic branch and loop to equivalent KDL, TOML and YAML data. KDL represents repeated rows and nested scopes directly. The reader checks duplicate properties before map conversion because ordinary KDL lookup returns the last value. The comparison established data equivalence for the samples. Runtime behavior is verified separately.

The target authoring and execution contract is btimeline's KDL 2 `timeline 1`, replacing Rangbot's flat `version 1` / `entry` design. This change covers the document types and reader, structural validation, and this specification. New session definitions can provide a structured KDL source with the supported parser profile and scoped fixed timeline alerts.

The baseline is the local btimeline revision `2330afc`, reviewed on 2026-11-03, with phase-local sequences defined at `4a4e3d5`, replayed at `023ac79` and applied to Sandoria at `39f6308`. Sources are the [schema](../../btimeline/.agents/skills/timeline-author/references/timeline-schema.md), [parser](../../btimeline/src/timeline/parse.rs), and [model](../../btimeline/src/timeline/mod.rs). These links require the sibling checkout; btimeline is not a runtime or build dependency. This document records the adopted rules so future upstream changes do not silently change Rangbot's contract.

## Document and engine boundaries

Rangbot now preserves received-time precision and uses half-open windows throughout execution. This supersedes the former rounded, inclusive runtime behavior; the adopted KDL authoring precision remains 0.1 seconds. Original timestamps are not changed to satisfy the document precision. Runtime parity with another KDL executor must be checked against these explicit rules.

For log-derived timelines, use consented and anonymized data and record source and tool revisions. Keep independent reports out of the generation sample. Review uncertain paths before authoring active rows, then verify matching and timing through Rangbot replay and actual ACT input. Each provides separate evidence.

| Concern              | New contract                                                                                                         | Current implementation                                                                                         |
| -------------------- | -------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| Document             | Exactly one `timeline 1 "English name" { ... }` root                                                                 | `timelineDocument.read(source)` in `src/engine/timeline/timeline-document.ts`                                  |
| Engine handoff       | Preserve lifecycle, scopes, conditions and references; never flatten branches or expand unbounded loops at import    | Shared session selects the structured executor without flattening; capability checks reject unavailable inputs |
| Time                 | Finite, nonnegative seconds in tenths, at most 10,000,000,000 seconds                                                | Reject finer authored values; convert to integer `*Ms` fields, multiples of 100                                |
| Observations         | Preserve original input precision and source order; compare half-open windows without rounding                       | Runtime clock arithmetic does not quantize observations; only authored document times use tenths               |
| Identity             | Phase, branch, event and loop IDs are unique per kind throughout the document; option IDs are unique within a branch | Document-wide validation, including all inactive alternatives                                                  |
| Display              | English `name` is distinct from stable event `id`; a repeated definition has one ID and multiple executions          | Preserve both; portable runtime occurrence IDs distinguish pull, scope and loop iteration                      |
| Translation          | TOML catalogs and display policy bind to stable event IDs; log matching is independent of display language           | The registered Summerford timeline resolves display text from sibling English and Korean catalogs              |
| Presentation filters | Role, player interpolation, and personal visibility are Rangbot presentation policy, outside portable KDL            | Existing `roles` / `requiresPlayer` entries remain on the old path; no new metadata format is introduced here  |
| Triggers             | TypeScript owns alert logic and references timeline event IDs                                                        | Registered cue rules bind KDL event IDs                                                                        |
| Input                | The input adapter must supply the declared type and exact string fields or report unavailable data                   | No inferred fields, synthetic ACT lifecycle, host changes, or FFLogs conversion                                |
| Evidence             | Optional provenance and analysis, never a runtime dependency                                                         | No evidence file is read                                                                                       |

The TypeScript result type is available as `ReturnType<typeof timelineDocument.read>`. Recursive branch, option and loop interfaces preserve the grammar; event and signal types derive from Zod schemas. Event and loop `sourceOffset` values retain document order across separately stored collections, for example two loops starting at the same time. They are source positions, not persistent IDs.

```kdl
// Synthetic signals illustrate the contract; they do not define a real encounter.
timeline 1 "Example" {
    start "InCombat" inGameCombat="1"
    wipe "ActorControl" command="4000000F"
    phase "opening" {
        enter "InCombat" inGameCombat="1"
        event "opening-hit" 4.2 name="Opening hit" duration=1.0 {
            sync 2.0 "StartsUsing" id="A001" before=1.0 after=2.0
            sync 4.2 "Ability" id="A001" before=1.0 after=1.0
        }
    }
}
```

## Grammar and validation

| Node                                                    | Arguments and properties                                                                                     | Children and constraints                                                                                                                     |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------- |
| `timeline`                                              | Version `1`, nonempty English name; no properties                                                            | Lifecycle signals, root events, phases                                                                                                       |
| `start`, `wipe`, `boss-complete`, `finish`, `zone-exit` | Nonempty signal type and string log fields                                                                   | Optional `field` and `regex` conditions; repeated role nodes mean OR; `boss-complete` accepts `from` to scope completion to a declared phase |
| `phase`                                                 | Nonempty ID; no properties                                                                                   | One or more `enter` signals, events, branches, loops, sequences                                                                              |
| `enter`                                                 | Signal type; optional `from`, `at`, `before`, `after`, `resume-at`                                           | `from` references an existing phase; `at` requires `from`; a window requires `at`; `resume-at` excludes `from`                               |
| `event`                                                 | Nonempty ID, seconds, required nonempty `name`; optional `duration` (default zero), `visible` (default true) | Zero or more independent `sync` signals; visibility never disables sync or triggers                                                          |
| `sync`                                                  | Seconds, signal type; optional paired `before` and `after`                                                   | Conditions; omitted window defaults to 2.5 seconds on each side                                                                              |
| `branch`                                                | Nonempty ID; required `open`, `close` with `open < close`                                                    | At least two options; at most one merge; direct child of phase or loop                                                                       |
| `option`                                                | Nonempty ID; optional boolean `fallback`                                                                     | At least one `when`, zero or more `requires`, events and loops                                                                               |
| `requires`                                              | Branch ID, option ID; no properties or children                                                              | AND across requirements; existing references, no self-reference, contradictory choices or dependency cycles                                  |
| `when` in option                                        | Signal type and string fields                                                                                | Optional `at`, `before`, `after`, and `resume-at`; timed selection also needs to be inside the branch window                                 |
| `merge`                                                 | No arguments or properties                                                                                   | At least one `when`, events only; merge `when` permits `at`, `before`, `after`                                                               |
| `loop`                                                  | Nonempty ID; required `start`, positive `every`, optional positive integer `count`                           | `until`, events, branches; direct child of phase or option; no direct or indirect loop nesting                                               |
| `until`                                                 | Signal type; required `at`, optional `before` and `after`                                                    | `before` defaults to zero; absent `after` means until the parent ends, not zero or infinity serialized as a number                           |
| `on-exit`                                               | No arguments or properties                                                                                   | Events only; requires at least one `until`                                                                                                   |
| `field`, `regex`                                        | Nonempty field name, at least one string value; no properties or children                                    | Alternatives within a field are OR; different fields are AND                                                                                 |

Unknown structural properties and children, duplicate properties or signal fields, annotations, unsupported versions, and invalid types are errors. Signal properties are log field names rather than a fixed whitelist: their availability is an input-adapter concern. Reserved timing fields can be matched literally with `field "at" "value"`. Literal fields match the entire string without automatic ID normalization.

Finite windows must have positive combined before/after width. One bound may be zero; a zero-width half-open window would never admit input and is rejected. Same-clock sync selection uses earliest absolute window end and then declaration order, rather than nearest event time. An unresolved cross-clock sync records a diagnostic and skips correction without aborting ordinary log processing. Conflicting lifecycle/phase/branch actions and structural violations retain their error behavior.

A `sequence "id"` is a direct child of a phase. IDs are unique within that phase; its event IDs remain unique throughout the document. Each sequence contains at least one `on "SignalType"` and one `event`, with no nested scopes. Its `on` signals use ordinary field matching without a window, `from`, or a resume offset.

An `enter resume-at=13.1` signal can resume a phase only while no phase is active. Earlier phase events are skipped and events at the checkpoint can fire on that observation. An option's `when resume-at=0.8` skips events through the checkpoint without moving the parent clock. It applies only to an unselected branch and an option without child loops. An option marked `fallback=#true` also stops listening once the branch has a selection.

`regex` patterns have no slash delimiters or flags and match the entire field. The reader checks both the authored pattern and its noncapturing whole-field wrapper using JavaScript `RegExp`. It preserves pattern strings; it does not execute matching. btimeline uses regress's ECMAScript implementation, so cross-engine pattern equivalence is explicitly unverified.

Inside a loop, direct events and their sync centers must precede `every`; branch close may equal `every`. Option event and sync centers must fit for every selection before the exclusive close at original input precision. Every loop merge signal requires explicit `at`, `before`, and `after` values, and its events and sync centers must fit after the latest possible merge. Exact end-of-iteration event centers are rejected. Display duration is not a cast time or a new execution boundary.

The validator also rejects overlapping literal option signals when their prerequisite sets are identical. Regex intersections and broader control conflicts are not proven statically.

## Runtime rules

| Situation                                      | Required behavior                                                                                                                                                                                                                              |
| ---------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Idle                                           | Wait for `start`; `enter` alone cannot start a fight. One observation may satisfy start and the first enter                                                                                                                                    |
| Lifecycle competition                          | Apply one in priority order: zone-exit, wipe, finish, boss-complete, start                                                                                                                                                                     |
| Wipe, finish, zone exit, source loss           | Clear clocks, choices, occurrences and pending work; wait for new synchronization. Source loss remains an engine input rather than an invented KDL signal                                                                                      |
| Boss completion                                | Close the active phase and pending phase work; preserve fight time and branch history                                                                                                                                                          |
| Phase transition                               | Evaluate `from` and window against the old active phase, close it, start the new phase at zero; repeated enter for the active phase does not restart it                                                                                        |
| Multiple phase candidates or exclusive actions | Report `ambiguous`; do not choose by document order                                                                                                                                                                                            |
| Signals and events due together                | Process valid signals, control transitions and sync first; emit only events that remain active. Do not reuse a control observation for event sync                                                                                              |
| Fight clock                                    | Root events use fight time, unaffected by phase transition or boss completion                                                                                                                                                                  |
| Shared phase clock                             | Option and merge record a relative origin in the nearest phase or loop iteration; they do not own independently corrected clocks                                                                                                               |
| Sync                                           | Evaluate half-open windows before correction. Merge identical corrections; on one clock choose earliest absolute window end then declaration order. Cross-clock conflicts skip correction with diagnostics; structural conflicts remain errors |
| Forward correction                             | Record intervening unprocessed occurrences as skipped; process occurrences exactly at the corrected time after signals                                                                                                                         |
| Backward correction                            | Never repeat processed events or completed iterations; never reopen a closed branch                                                                                                                                                            |
| Branch choice                                  | Accept a discriminator in `[open, close)`; activate only the selected option. Closing without a choice records unresolved                                                                                                                      |
| Requires                                       | Use the latest execution of the referenced branch before the observation. Preserve history across phases and boss completion; clear it on fight reset. Do not fall back to an older choice, buffer future signals or choose retroactively      |
| Merge                                          | Watch from branch open until its parent ends, subject to any window. A unique common signal can merge an unresolved branch; cancel remaining option work and retain unresolved history                                                         |
| Loop                                           | Repeat until a valid `until`, parent termination, or the end of the last corrected iteration when `count` is set. At most one loop body per phase may run; watching for an early exit does not count as a running body                         |
| Early loop exit                                | Watch until windows even before start. Exit without starting the body; use a follow-up phase for a separate recovery schedule                                                                                                                  |
| Iteration sync                                 | Correct the current iteration and schedule subsequent iterations from that corrected origin; do not move the parent phase or its until windows                                                                                                 |
| Parent termination                             | Cancel the loop body and pending work. Phase transition takes priority over loop exit                                                                                                                                                          |
| Entering after forward correction              | Skip complete missed iterations, record their unresolved choices, and start the iteration containing the corrected time; backward correction cannot replay them                                                                                |
| Visibility and localization                    | Affect presentation only. They cannot change matching, branch selection, clocks, or alert eligibility                                                                                                                                          |

Occurrence identity must include the definition ID and its execution context (fight, phase entry, iteration, and selected/merged/exited scope as applicable). The existing flat array index is insufficient: re-entering a phase and reusing a loop definition must not collide with an earlier execution.

## Validation result and implementation limits

`timelineDocument.read` throws on syntax, shape, value, reference, dependency or checked range errors. Success means only that these checks passed. `timelineDocument.unchecked` lists outstanding categories for authoring tools; callers must surface them alongside successful validation rather than present an unrestricted compatibility claim.

| Checked now                                                                                     | Not checked now                                                                   |
| ----------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| KDL grammar, types, unknown structural fields, duplicate properties and unsupported annotations | Source-file-aware diagnostics for every semantic error                            |
| ID uniqueness, phase and choice references, self/cyclic/contradictory requires                  | All static signal collisions and all statically provable simultaneous loop bodies |
| Allowed nesting, required signals, branch windows, positive loop periods                        | Runtime transition priorities, correction, history and occurrence identity        |
| Explicit loop event/sync centers and latest-choice/latest-merge bounds                          | Observation-dependent range violations and coverage                               |
| Literal option overlap with identical prerequisite sets; native regex syntax                    | Regex-engine equivalence, ACT field availability, host and game behavior          |

## Migration boundary

| Existing flat contract                                | Migration requirement                                                                                                   |
| ----------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| `version 1`, `entry offsetMs key=...`                 | Replace with a named `timeline 1` document and `event "id" seconds name=...`; retain stable catalog bindings separately |
| Initial anchors, resyncs and chat jumps in TypeScript | Express lifecycle, phase transitions and event syncs explicitly; do not translate arbitrary jumps into guessed branches |
| `durationMs`, `hidden`                                | Convert units to `duration`, invert hidden to `visible`                                                                 |
| Role and player filters in KDL                        | Move to Rangbot display/trigger policy when migrating a candidate; portable KDL rejects these extensions                |
| Repeated same-ID flat entries                         | Assign distinct definition IDs where they are separate events; use loop occurrence identity for actual repeats          |

Runtime integration must update session state, input mapping and chat filtering, timeline trigger scheduling/cancellation, catalog verification, candidate definitions, presentation projection, and replay fixtures together. No partial adapter may discard unsupported conditions and then execute the remaining rows.
