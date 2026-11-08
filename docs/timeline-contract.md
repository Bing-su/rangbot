# Timeline format and execution

This reference owns Rangbot's KDL 2 `timeline 1` grammar and execution rules. [Content authoring](content-authoring.md) owns registration and TypeScript cues; [translation](translation-contract.md) owns catalog expansion. No sibling project checkout is required.

## Minimal document

```kdl
// Fictional IDs keep the example independent of a particular game encounter.
timeline 1 "Example" {
    start "Ability" id="A000"
    wipe "GameLog" code="0038" line="reset-example"
    phase "opening" {
        enter "Ability" id="A000"
        event "opening-hit" 4.2 name="Opening hit" duration=1.0 {
            sync 2.0 "StartsUsing" id="A001" before=1.0 after=2.0
            sync 4.2 "Ability" id="A001" before=1.0 after=1.0
        }
    }
}
```

The [checked example](examples/timeline-authoring/timeline.kdl) also demonstrates branching, merging, loops, hidden rows and phase-local sequences. Signals use parser-profile names and exact fields; accepted KDL alone does not establish input availability.

## Identity, time and matching

| Concern       | Rule                                                                                                                                           |
| ------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| Root          | Exactly one `timeline 1 "English name" { ... }`                                                                                                |
| Authored time | Finite, nonnegative seconds in tenths; converted to milliseconds by the reader                                                                 |
| Observed time | Preserve received precision and order; do not round input to authored tenths                                                                   |
| IDs           | Phase/branch/event/loop IDs unique per kind throughout the document; option IDs unique within a branch; sequence IDs unique within their phase |
| Labels        | `name` is English display source; stable event IDs bind execution and cues                                                                     |
| Literal match | Entire field, without automatic identifier normalization                                                                                       |
| Alternatives  | OR within one field; AND across fields                                                                                                         |
| Windows       | Start-inclusive/end-exclusive; finite windows need positive total width                                                                        |
| Validation    | Reject unknown structural fields, duplicates, annotations, invalid references and unsupported versions                                         |

The [reader](../src/engine/timeline/timeline-document.ts) owns numeric bounds and defaults. `timelineDocument.read` throws on invalid input. `timelineDocument.unchecked` describes categories outside static validation; tools must surface these limits rather than presenting parsing success as proof of full execution compatibility.

## Grammar

| Node                                                    | Arguments / properties                                               | Placement and children                                                                           |
| ------------------------------------------------------- | -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `start`, `wipe`, `finish`, `zone-exit`, `boss-complete` | Signal type and string fields; `boss-complete` may name `from` phase | Root lifecycle signals with optional field/regex conditions                                      |
| `phase`                                                 | ID                                                                   | Root; contains `enter`, events, branches, loops and sequences                                    |
| `enter`                                                 | Signal; optional `from`, `at`, `before`, `after`, `resume-at`        | Phase; one or more required. `at` requires `from`; windows require `at`; resume excludes `from`. |
| `event`                                                 | ID, seconds, required `name`; optional `duration`, `visible`, `icon` | Root or supported scope; contains independent syncs                                              |
| `sync`                                                  | Seconds and signal; optional paired `before` / `after`               | Event; defaults to the reader's symmetric sync window                                            |
| `sequence`                                              | ID                                                                   | Phase; one or more `on` and events, no nested scopes                                             |
| `on`                                                    | Signal                                                               | Sequence; no timing window, `from` or resume offset                                              |
| `branch`                                                | ID, `open`, `close` with `open < close`                              | Phase or loop; at least two options, optional merge                                              |
| `option`                                                | ID; optional `fallback`                                              | Branch; `when`, optional `requires`, events and loops                                            |
| `requires`                                              | Branch ID, option ID                                                 | Option; AND across requirements; no missing, contradictory, self or cyclic references            |
| Option `when`                                           | Signal; optional `at`, `before`, `after`, `resume-at`                | Selection must also fit the branch window                                                        |
| `merge`                                                 | No arguments/properties                                              | Branch; at least one `when`, plus events                                                         |
| Merge `when`                                            | Signal; optional `at`, `before`, `after`                             | Parent-clock window                                                                              |
| `loop`                                                  | ID, `start`, positive `every`, optional positive integer `count`     | Phase or option; `until`, events, branches; no nested loops                                      |
| `until`                                                 | Signal with `at`; optional `before`, `after`                         | Loop; omitted `after` means until parent closure                                                 |
| `on-exit`                                               | No arguments/properties                                              | Loop with at least one `until`; events only                                                      |
| `field`, `regex`                                        | Field name followed by one or more strings                           | Signal conditions; `regex` optionally accepts `ignore-case`                                      |

Signal properties represent input fields, except timing/control properties reserved by that node. Use `field "at" "value"` to match a reserved name literally. Regex patterns have no slash delimiters and match the whole field; validate both raw and wrapped patterns. `ignore-case=#true` enables case-insensitive matching. Cross-engine regex equivalence is not guaranteed.

## Clocks and synchronization

| Situation            | Behavior                                                                                                                                     |
| -------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| Idle                 | Wait for `start`; `enter` alone does not start a fight. One observation may satisfy both.                                                    |
| Root event           | Uses fight time, independent of phase transitions                                                                                            |
| Phase transition     | Check `from`/window against old phase, close it, start the new phase at zero. Repeated enter of the current phase does not restart it.       |
| Sequence receipt     | Start its event schedule from that observation; repeated `on` replaces that sequence's occurrences                                           |
| Option/merge         | Origin relative to the nearest phase or loop iteration; no independent corrected clock                                                       |
| Sync                 | Check window before correction. Same-clock candidates use earliest absolute window end, then declaration order. Identical corrections merge. |
| Cross-clock conflict | Record a diagnostic and skip correction; preserve ordinary log processing                                                                    |
| Forward correction   | Skip crossed unprocessed occurrences; events exactly at corrected time may execute                                                           |
| Backward correction  | Do not repeat processed events/iterations or reopen closed branches                                                                          |

Process signals, control transitions and synchronization before emitting due events. A control observation is not reused for event sync. Competing phase/exclusive actions report ambiguity rather than silently selecting by declaration order.

`enter resume-at=13.1` resumes only when no phase is active and skips earlier events; events at the checkpoint remain eligible. Option resume skips events through its checkpoint without moving the parent clock, applies only to an unselected branch and cannot be used by an option owning loops.

## Branches and loops

| Feature          | Behavior                                                                                                                                                     |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Branch selection | Accept an option signal in `[open, close)`; execute only that option. An unresolved close is recorded.                                                       |
| Fallback option  | Stops listening once a selection exists                                                                                                                      |
| Prerequisites    | Use the latest execution of the referenced branch; preserve history across phases, clear on fight reset. No retroactive choice or fallback to older history. |
| Merge            | Watch from branch open until parent closure, subject to its window. A unique common signal may merge an unresolved branch and cancels remaining option work. |
| Loop repetition  | End on valid `until`, parent closure or the final corrected iteration when `count` is set                                                                    |
| Loop-body sync   | Correct current/future iteration origins without moving parent time or until windows                                                                         |
| Early exit       | Until signals are watched before body start; use a later phase for a separate recovery schedule                                                              |
| Phase transition | Takes priority over loop exit and cancels the loop body                                                                                                      |

At most one loop body per phase may run. Direct loop events/sync centers precede `every`; a branch close may equal it. Option and merge events must fit even for the latest allowed selection/merge. Loop merge signals require explicit `at`, `before` and `after`. No direct or indirect loop nesting is allowed.

After a forward correction, complete missed iterations are skipped and the current iteration starts at the corrected time. Backward corrections do not replay them. Occurrence identity includes scope/iteration context, so a repeated definition does not reuse an earlier execution's cue identity.

## Closure and presentation

Lifecycle priority is `zone-exit`, `wipe`, `finish`, `boss-complete`, then `start`. Wipe/finish/zone exit/source loss clear pending work and clocks; a new start is required. Boss completion closes its active phase while preserving fight time and branch history. Source loss is an engine input, not an invented KDL signal.

Display duration controls how long a row is active; it does not supply observed cast evidence. `visible=#false` hides a row without disabling synchronization/cues. Labels, icons and localization cannot select a branch or advance a clock. Player-specific audience filtering belongs to the [encounter definition](content-authoring.md#timeline-cues).

Static validation covers references, allowed nesting and checked timing bounds. It does not prove arbitrary regex intersections, every simultaneous control conflict or live field availability. Update reader/runtime tests and the checked example when changing these semantics.
