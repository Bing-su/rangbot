# Timeline v2 contract

Rangbot accepts KDL 2 documents with `timeline 2`. Version 1 and authoring `sequence` are rejected. [Content authoring](content-authoring.md) owns bindings; [translation](translation-contract.md) owns catalogs. Internal names `phaseId` and `sequence` denote a compiled step and reaction, not additional authoring syntax.

## Minimal document

```kdl
timeline 2 "Example" {
    start Ability id=A000
    wipe GameLog code="0038" line="reset-example"
    phase fight {
        step opening {
            enter Ability id=A000
            event hit 4.2 name="Opening hit" {
                sync StartsUsing id=A001 before=1 after=2
            }
        }
    }
}
```

The event reference is `fight/opening/hit`. The [checked example](examples/timeline-authoring/timeline.kdl) also covers branches, loops and reactions. Successful parsing does not establish live availability; the [input profile](../src/engine/timeline/timeline-input.ts) validates signal fields.

## Structure and identity

| Declaration                             | Placement and meaning                                                                                                                  |
| --------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `phase ID`                              | Root; groups one or more steps, without its own clock or direct events                                                                 |
| `step ID`                               | Phase; exclusive progression position with `enter`/`after`, events, syncs, sections, reactions, branches, loops and at most one choice |
| `event ID TIME name=TEXT`               | Root or schedule; optional `duration`, Boolean `visible`, supported `icon`; children are syncs                                         |
| `sync TIME SIGNAL`                      | Root or schedule; corrects the owner's clock without a display or cue                                                                  |
| `section ID at=TIME`                    | Step, reaction or option; offsets schedule times and supported control boundaries, without a namespace or execution instance           |
| `reaction ID`                           | Step; `on` observations and event/sync schedules. Repeated receipt replaces this reaction's pending execution                          |
| `choice ID at=TIME`                     | Step; independent-clock options, optional shared and join. Selection closes the prior step                                             |
| `branch ID open=TIME close=TIME`        | Step or loop; at least two options, optional merge, sharing the parent clock                                                           |
| `loop ID start=TIME every=TIME count=N` | Step or ordinary branch option; positive period, optional positive integer count, `until`, events and branches; no nested loops        |

Reaction bodies cannot own control flow. Sections do not relax the enclosing scope's allowed controls. Local IDs cannot contain `/`. Reserved segments `shared`, `reaction`, `loop` are rejected where they would collide with generated paths. Section names may repeat; events must remain distinct within their owner.

| Owner                          | Canonical event reference                               |
| ------------------------------ | ------------------------------------------------------- |
| Root                           | `event`                                                 |
| Step                           | `phase/step/event`                                      |
| Choice option                  | `phase/step/choice/option/event`                        |
| Shared                         | `phase/step/choice/shared/event`                        |
| Reaction                       | `phase/step/reaction/id/event`                          |
| Loop                           | `phase/step/loop/id/event`                              |
| Ordinary branch option / merge | `owner/branch/option/event`, `owner/branch/merge/event` |

Bindings use these references, never labels. Occurrences additionally distinguish pull, scope and iteration. Moving a section or changing translation does not rename a definition.

## Signals and time

Authored times are finite nonnegative seconds in 0.1-second units. Observations retain original precision and order. Windows include their start and exclude their end. Default sync/choice windows are ±2.5 seconds. Explicit windows require both `before` and `after` and positive total width.

Signal properties are exact string matches. Alternatives in one `field` are OR; distinct fields are AND. `regex` matches the whole field, accepts `ignore-case=#true`, and has no slash delimiters. Use `field at value` for a reserved property name. Cross-engine regex equivalence is not guaranteed. Unknown structural properties, duplicate fields, annotations and unavailable inputs fail preparation.

Event `sync Ability ...` inherits the event time; `sync 2 Ability ...` overrides it. Standalone sync always requires a time. Section offsets shift event and sync times together. Both forms normalize before catalog resolution, including GameLog aliases. Input identifiers preserve producer meanings; `npcBaseId` and `npcNameId` remain distinct observed fields.

## Progression and joins

`enter SIGNAL` enters a step only after root `start`. `from=phase/step` or one child `from` list guards source positions; sources must be steps or choice options. Lists are nonempty and distinct and exclude a `from` property. `from-phase=phase` explicitly permits all progression positions in a grouping phase and excludes `from`. A choice ID is not a progression position.

`enter ... at=TIME before=TIME after=TIME` checks the source clock and requires `from`. `resume-at=TIME` permits recovery only without an active step, excludes `from`, and skips earlier cues. Repeated entry to the current step does not restart it. `after TIME from=phase/step` supplies a positive timed transition; each source has at most one timed successor.

```kdl
choice dodge at=5 {
    shared { event common 3 name="Common attack"; }
    option left { when Left; event hit 4 name="Left"; }
    option right { when Right; event hit 4 name="Right"; }
    join fight/continuation after=6 recover-nominal=#false { when Join; }
}
```

Choice `when` inherits nominal time and may override its paired window. The received observation is the option's zero. Without selection, shared events remain scheduled and real option schedules remain conditional alternatives; no option is guessed at close. Authored `preview` bodies are rejected.

Shared events retain one definition ID across nominal and selected routes. Nominal copies have no shared syncs; selected copies retain them. Put recovery anchors on the parent step as standalone syncs: an anchor at option-relative 7.4 in a choice at 7.1 becomes `sync 14.5 Ability ...` on the step. Shared events and every bound lead cue must occur at or after selection closes, preventing duplicate delivery during ownership transfer. Variant-specific times remain explicit.

Join deadlines are `choice at + after` on nominal paths and `after` on selected options. `when` permits selected paths unless `recover-nominal=#true` explicitly enables nominal recovery. Join `when` can set a paired window, not `at`, `from` or `resume-at`. Targets are concrete steps. Timed entry retains matching late-entry anchors for one correction; observed entry does not. Duplicate late observations cannot repeatedly move the origin.

## Execution and closure

Lifecycle priority: `zone-exit`, `wipe`, `finish`, `boss-complete`, `start`. Wipe/finish/source loss/zone exit cancel clocks and pending work. Boss completion closes the active step while preserving fight time and branch history; optional `from` guards it. Source loss is an engine input, not an invented KDL signal.

Root schedules use the fight clock. Step transition cancels the old step's descendants and pending cues. A reaction has an independent clock; replacement leaves siblings intact. Ordinary option/merge anchors share the nearest step or iteration clock. Loop body sync corrects the current and future iteration origins without moving parent time or exit windows.

Ordered observations, control and sync precede same-time scheduled events. Control observations cannot also synchronize events. Same-clock sync candidates prefer earliest absolute window end, then original declaration order and stable expansion order. Identical corrections coalesce. Cross-clock conflict skips only that correction.

Forward correction skips crossed unprocessed work but retains exact-target events. Backward correction never repeats work or reopens closed branches. Sparse ticks process timed transitions at logical deadlines. Earlier observed transition cancels the old deadline; same-time lifecycle/control takes priority.

Ordinary options may use `fallback=#true` and `requires BRANCH OPTION`. Requirements use latest branch execution, persist across steps and clear on reset. Missing evidence remains unresolved. Missing, contradictory, self and cyclic references are invalid. Fallback stops listening after selection. Option `resume-at` applies only before selection, skips through its checkpoint, cannot own loops and does not move parent time.

Merge watches from branch opening until parent closure within its window. A unique common signal may merge an unresolved branch and cancel option work. Loop merge windows are explicitly finite. Direct loop events/sync centers precede `every`; branch close may equal it. Option/merge work must fit for the latest permitted selection. `until` requires `at`; omitted `after` watches until parent closure, including before body start. At most one loop body per step runs. Post-loop recovery belongs in a subsequent step, not `on-exit`.

## Compilation, projection and errors

Execution compilation parses once into a located AST, normalizes, resolves catalogs and validates references/input before creating immutable `CompiledTimeline`. No formatted intermediate is reparsed. Events retain original UTF-16 `sourceSpan` (`file`, `start`, `end`) and separate `declarationOrder`. Shared expansions link the same source declaration to distinct owners. Export is separate from execution compilation.

`timelineRuntime.project(frame, { horizonMs, maxRows })` reads state only. Bounds are finite and nonnegative; `maxRows` is an integer. Zero returns no future rows. It includes multiple loop iterations and timed successors, never consumes cues, creates scopes or changes clocks, and never guesses future observed choices/merges/exits. Runtime and projection share step/loop boundary calculations. Sorting precedes row limiting. A 10,000-operation budget bounds traversal; `truncated` and `reason` identify incomplete results. The display shows an omitted-predictions marker.

Rows carry `originBasis: observed | scheduled | unknown` and `route: common | selected | unresolved`. Unknown origins show relative offsets, not countdowns. Observed origin does not prove a future attack occurred. Visibility, duration, audience and translation do not authorize control or sync.

Compiled plans retain `choices` (canonical choice ID, owning step, nominal time and option IDs). Projection returns separate `rows` and `alternatives`; candidates never dispatch cues, activate syncs or enter the committed rows. Each alternative contains `choiceId`, `optionId`, `atMs`, `state` (`waiting`, `open`, `unresolved`), `rows` and `omitted`. Shared rows appear only in the common schedule. Selection removes alternatives and uses the observed option origin. Missing selection does not reopen the selection window. Timed nominal successors can expose subsequent choices without enumerating combinations of all paths.

`maxRows` bounds committed rows and, independently, the total alternative rows. Alternative capacity is distributed one row per option per round; `omitted` reports each option's row-limit omissions. Budget exhaustion sets the global truncation reason because unvisited rows cannot be counted. Consumers must not treat a truncated projection as complete. Rust `forecast` names the two collections `events` and `alternatives`; evaluation scores only `events`.

The overlay preserves common → alternatives → join order. Conditional paths use separate lanes (four on wide surfaces, two at medium widths, stacked on narrow surfaces), without confirmed-event progress fills. `~` marks a scheduled countdown, `+` marks an unknown-origin offset, and lane headers distinguish scheduled from unconfirmed paths. `(+N)` in a lane header counts rows omitted by the available height. Canonical IDs stay out of player-facing labels.

Control ambiguity or concurrent-loop violation suspends only the timeline: owned pending cues/predictions are canceled, `timelineError` and a display marker appear, ordinary triggers and the host connection continue. Wipe/reset/reload allows a fresh run; the same pull is not silently resumed. Missing choice evidence merely remains unresolved. Corrupt input ordering and internal invariant failures retain their strong failure path.

Optional `create(document, bindings, { trace: true })` collects transition/sync/cancel/skip at logical time with input sequence, definition/target and applicable old/new origins. Trace is per advance, not a permanent event store. The authoring panel retains source lines and distinguishes definitions, predictions and observations. Plain recordings remain supplied evidence; projection envelopes require exact original-source SHA-256 equality.

The [migration map](research/timeline-v2-id-map.json) records old references. Settings do not persist event references. Recordings remain unchanged; old hashed projections must be regenerated. Synthetic replay does not establish actual ACT/game accuracy or universal regex overlap safety.
