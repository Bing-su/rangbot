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

The event reference is `fight/opening/hit`. The [checked example](../tests/fixtures/timeline-authoring/timeline.kdl) also covers branches, loops and reactions. Successful parsing does not establish live availability; the [input profile](../src/engine/timeline/TimelineInput.res) validates signal fields.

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

Signal properties and `field` compare values according to the field's log schema. Rangbot compares hexadecimal fields such as ability IDs, marker IDs, and status `count` by value, so `count="2"` matches `02`. Text fields and GameLog codes use exact strings. Alternatives in one `field` are OR; distinct fields are AND. `regex` matches the whole projected field, including its log padding, accepts `ignore-case=#true`, and has no slash delimiters. The input profile uppercases hexadecimal fields as it projects them. Use `field at value` for a reserved property name. Cross-engine regex equivalence is not guaranteed. Unknown structural properties, duplicate fields, annotations and unavailable inputs fail preparation.

The session derives `InCombat isGameEntering="1"` for a known non-combat observation followed by an in-game combat observation, and `isGameLeaving="1"` for the reverse transition. First snapshots and observations following unavailable combat state use `"0"` for both fields, independently of the producer's change flags. Raw runtime recordings must supply the applicable derived field explicitly when they establish a known transition. R9S–R12S require it for combat-based starts and opening entry. An initial combat snapshot displays a synchronization-wait marker until an authored start or recovery entry matches.

Event `sync Ability ...` inherits the event time; `sync 2 Ability ...` overrides it. Standalone sync always requires a time. Section offsets shift event and sync times together. Both forms normalize before catalog resolution, including GameLog aliases. Input identifiers preserve producer meanings; `npcBaseId` and `npcNameId` remain distinct observed fields.

The live and combat replay input path maps action-effect lines 21 and 22 to `Ability`. The first received row of each action supplies the observation time and target fields, even when the producer's first target row is absent. The session shares execution identity with `ActionExecution` content rules, using normalized source, ability and packet sequence. Eligibility covers the union of authored Ability signals in all phases and execution rules. Literal ability IDs, literal caster IDs, and fixed-width hex ability patterns can rule out a timeline batch without inspecting its targets. For a fixed-width pattern, eligibility includes the spelling padded to that width so a later row cannot replace a first row with different padding. Other patterns and unrestricted rules keep eligibility broad. The record survives interleaved batches, phase transitions and wipes until a territory entry or source reset, including a territory entry with the same zone ID. Later rows of the action still reach per-target encounter triggers without adjusting the timeline again.

If a territory entry is missing from the input, the session keeps the last observed action history. A reused identity is treated as a previously seen batch, while a new identity remains eligible to synchronize the timeline. The next observed territory entry or source reset clears that history. Portable timeline recordings contain normalized observations without packet identities. Replay preserves their ordering and field values.

`SpawnNpcExtra` matches line 272 with `id`, `parentId`, `tetherId`, and `animationState`. These fields retain their hexadecimal spelling in uppercase. A `SpawnNpcExtra` tether is a separate signal from line 35 `Tether`.

## Progression and joins

`enter SIGNAL` without `resume-at` enters a step only after root `start`. `from=phase/step` or one child `from` list guards source positions; sources must be steps or choice options. Lists are nonempty and distinct and exclude a `from` property. `from-phase=phase` explicitly permits all progression positions in a grouping phase and excludes `from`. A choice ID is not a progression position.

`enter ... at=TIME before=TIME after=TIME` checks the source clock and requires `from`. `resume-at=TIME` sets the target step's starting offset and skips earlier cues. Use it with `from` or `from-phase` to recover only while a listed source position is active. An unguarded checkpoint can recover a stopped timeline or a control-only waiting step. Repeated unguarded entry to the current step does not restart it. An entry explicitly naming its own step in `from` requires `at` and a window opening strictly after zero. Every checkpoint must fall outside the target step's self-entry windows that can match the same signal. Self-entry closes the previous execution and creates a new execution of that step, including fresh event occurrences and cancellation of previous timeline work.

`after TIME from=phase/step` supplies a positive timed transition, including to the same step. Each source has at most one timed successor. A matching zero-offset self-entry anchor at the timed deadline retains its late correction window after scheduled entry. That window must end at or before the earliest potentially matching self-entry window opens in the new execution. Different signal kinds and disjoint literal constraints do not conflict. Overlap checks consider the padded spellings a regex may accept for a hexadecimal literal. Where regex overlap cannot be ruled out, another field can establish disjointness. Late correction adjusts the existing execution once without replaying delivered cues.

Projection follows positive-time transitions within its horizon and operation budget. It can forecast a visible row declared directly on the outgoing step at the exact transition time. The same rule applies to choice options, including their forecast before selection. The transition closes the outgoing scope before cue delivery at that time.

For mid-combat recovery, declare `enter SIGNAL resume-at=TIME` in the target step. If the timeline is stopped, a matching unguarded recovery entry starts it and enters that checkpoint without a duplicate root `start`. An unguarded recovery entry can also leave a waiting step that declares no events (including hidden or already delivered events), syncs, reactions, branches, loops or choices, and has no timed successor. Leaving any other active step requires an explicit source guard. The checkpoint uses the step's clock. Lifecycle stop signals and timeline faults take precedence. On a normal start or while running, ordinary entries and source-guarded checkpoints take precedence over unguarded recovery. When only a checkpoint starts a stopped timeline, only unguarded checkpoints compete. Multiple matching target steps at the winning priority suspend the timeline as ambiguous.

```kdl
phase fight {
    step ending {
        enter Ability id=B3A0 source="Vamp Fatale" resume-at=9
        event undead-deathmatch 9 name="Undead Deathmatch"
        event bloody-bondage 10.2 name="Bloody Bondage"
    }
}
```

The recovery signal must identify that progress position across all encounter routes. Recovery skips crossed cues and leaves unobserved branch choices unresolved. Ordinary sync windows still apply after recovery, and repeated observations cannot re-enter an active step. A recovered step's clock does not reconstruct the original pull time or ordinary trigger history.

A backward clock correction can make an already displayed row upcoming again. Projection displays that row at its corrected time, while its delivered cue and warning bindings remain consumed. This does not restore rows whose cues were skipped by recovery or forward correction.

See the [migration recovery examples](../.agents/skills/migrate-raid-content/references/raid-lessons.md#cold-start-recovery) for choosing a unique checkpoint and testing later input against it.

```kdl
choice dodge at=5 {
    shared { event common 3 name="Common attack"; }
    option left { when Left; event hit 4 name="Left"; }
    option right { when Right; event hit 4 name="Right"; }
    join fight/continuation after=6 recover-nominal=#false { when Join; }
}
```

Choice `when` inherits the nominal `choice.at` unless it specifies `at`, measured on the owning step clock. All `when` signals in one option must resolve to the same nominal time; their windows may differ. Each option uses its own nominal time for prediction and window matching, while display lanes retain one choice execution identity. The received observation is the option's zero. Without selection, shared events remain scheduled and real option schedules remain conditional alternatives; no option is guessed at close. Authored `preview` bodies are rejected.

Shared events retain one definition ID across nominal and selected routes. Nominal copies have no shared syncs; selected copies retain them. Put recovery anchors on the parent step as standalone syncs: an anchor at option-relative 7.4 in a choice at 7.1 becomes `sync 14.5 Ability ...` on the step. Shared events and every bound lead cue must occur at or after the latest option window closes on the nominal step schedule, preventing duplicate delivery during ownership transfer. Shared offsets remain relative to `choice.at` before selection and to the observed option origin afterward. Variant-specific times remain explicit.

Join deadlines are `choice at + after` on nominal paths and `after` on selected options. `when` permits selected paths unless `recover-nominal=#true` explicitly enables nominal recovery. Join `when` can set a paired window, not `at`, `from` or `resume-at`. The nominal join deadline must be at or after the latest option selection window closes. Targets are concrete steps. Timed entry retains matching late-entry anchors for one correction; observed entry does not. Duplicate late observations cannot repeatedly move the origin.

## Execution and closure

Lifecycle priority: `zone-exit`, `wipe`, `finish`, `boss-complete`, `start`. Wipe/finish/source loss/zone exit cancel clocks and pending work. Boss completion closes the active step while preserving fight time and branch history; optional `from` guards it. Source loss is an engine input, not an invented KDL signal.

Root schedules use the fight clock. Step transition cancels the old step's descendants and pending cues. A reaction has an independent clock; replacement leaves siblings intact. Ordinary option/merge anchors share the nearest step or iteration clock. Loop body sync corrects the current and future iteration origins without moving parent time or exit windows.

A loop sync at local time zero can open the first or next iteration early within its `before` window. Control signals and syncs in active scopes take priority. The next iteration replaces the previous one and counts toward the declared loop limit.

Ordered observations, control and sync precede same-time scheduled events. Normalized recordings process all observations at the same raw millisecond in input order before settling scheduled work at that time. A step with a due timed successor can still accept control and sync signals in its active scopes. New loop iterations wait until settlement determines which step owns that instant. Control observations cannot also synchronize events. Same-clock sync candidates prefer earliest absolute window end, then original declaration order and stable expansion order. Identical corrections coalesce. Cross-clock conflict skips only that correction.

Rangbot and btimeline share the [Ability deadline](../tests/fixtures/timeline-contract/ability-deadline.kdl) and [parent sync deadline](../tests/fixtures/timeline-contract/parent-sync-deadline.kdl) recordings. They cover an observation that matches only the destination step and a sync that moves the active step's timed transition past a competing loop start.

An ordinary sync that leaves the clock origin unchanged preserves a pending late-entry window, even if the observation also matches an inherited sync with a different destination. The window closes when a sync moves the clock or when an inherited sync contributes to the selected correction.

Forward correction skips crossed unprocessed work but retains exact-target events. Backward correction never repeats work or reopens closed branches or expired choice signals. Each new step execution starts with fresh selection windows. Sparse ticks process timed transitions at logical deadlines. Earlier observed transition cancels the old deadline; same-time lifecycle/control takes priority.

Ordinary options may use `fallback=#true` and `requires BRANCH OPTION`. Requirements use latest branch execution, persist across steps and clear on reset. Missing evidence remains unresolved. Missing, contradictory, self and cyclic references are invalid. Within a branch, a matching ordinary option with satisfied requirements or a matching merge takes precedence over fallback on the same observation. Fallback stops listening after selection. Option `resume-at` applies only before selection, skips through its checkpoint, cannot own loops and does not move parent time.

Merge watches from branch opening until parent closure within its window. A unique common signal may merge an unresolved branch and cancel option work. Loop merge windows are explicitly finite. Direct loop events/sync centers precede `every`; branch close may equal it. Option/merge work must fit for the latest permitted selection. `until` requires `at`; omitted `after` watches until parent closure, including before body start. At most one loop body per step runs. Post-loop recovery belongs in a subsequent step, not `on-exit`.

## Compilation, projection and errors

Execution compilation parses once into a located AST, normalizes, resolves catalogs and validates references/input before creating immutable `CompiledTimeline`. Events retain the original line number for inspection and the UTF-16 offset for runtime ordering. Shared expansions link the same source declaration to distinct owners. Precompiled bundles carry a SHA-256 of the original KDL for matching recordings. Export is separate from execution compilation.

`TimelineRuntime.project(frame, { horizonMs, maxRows })` reads state only. Bounds are finite and nonnegative; `maxRows` is an integer. Zero returns no future rows. It includes multiple loop iterations and timed successors, never consumes cues, creates scopes or changes clocks, and never guesses future observed choices/merges/exits. Runtime and projection share step/loop boundary calculations. Projection sorts by display time and original declaration order before applying the row limit. A 10,000-operation budget bounds traversal; `truncated` and `reason` identify incomplete results. The display shows an omitted-predictions marker.

Rows carry `originBasis: observed | scheduled | unknown` and `route: common | selected | unresolved`. Unknown origins show relative offsets, not countdowns. Observed origin does not prove a future attack occurred. Visibility, duration and translation do not authorize control or sync.

Compiled plans retain `choices` (canonical choice ID, owning step, nominal time, last selection close and ordered options with IDs and optional display names). Projection returns separate `rows` and `alternatives`; candidates never dispatch cues, activate syncs or enter the committed rows. Each alternative contains `current` (whether its owning step is executing), `choiceId`, `choiceAtMs` (the common nominal choice time used for display grouping), `optionId`, `atMs` (the candidate nominal time), `state` (`waiting`, `open`, `unresolved`), `rows` and `omitted`. An option whose selection window opens before the parent deadline can be forecast even if its nominal time equals the deadline. Shared rows appear only in the common schedule. Selection removes alternatives and uses the observed option origin. Timed nominal successors can expose subsequent choices without enumerating combinations of all paths.

`maxRows` bounds committed rows and, independently, the total alternative rows. Alternative capacity is distributed one row per option per round; `omitted` reports each option's row-limit omissions. Budget exhaustion sets the global truncation reason because unvisited rows cannot be counted. Consumers must not treat a truncated projection as complete. Rust `forecast` names the two collections `events` and `alternatives`; evaluation scores only `events`.

The engine projects current status independently of the forecast budget. A choice becomes unresolved when the last option window closes, including time already crossed before a correction. Generated join deadlines and observed join signals carry the owning choice ID. Only entry via those controls records a join on the new scope. Optional phase and option names and event presentation attributes affect display only.

Loop markers identify a particular execution. A scheduled re-entry starts at iteration one even if the previous run of the same step finished its last iteration. When a join leads into a repeat, the merge marker comes first.

Recent mechanics require a delivered event and a completed duration. The engine resolves their completion times against the current clock while the scope remains open and preserves those times when it closes. The history window includes the completion instant and excludes its two-second deadline. While the same occurrence is still visible in the main list at zero seconds, the overlay suppresses its duplicate in the history. This does not extend the deadline. Resetting the encounter clears the history. Replay reconstructs it from the sampled timeline even if no frame was rendered at completion.

The display projection returns one item per choice execution, with ordered options and their actions nested under it. The encounter router scopes each choice instance to its content ID. Each option carries its projection omission count so the overlay can report it separately from whole candidates hidden by available space.

The overlay preserves common → alternatives → join order and keeps canonical IDs out of player-facing labels. Forecasts associate alternatives with their own execution (`scopeId`) and its successor (`joinScopeId`). The merge precedes the successor's first visible item, including another choice, even if the outgoing candidate starts later. See [reading combat guidance](ui-settings.md#reading-combat-guidance) for display symbols.

Control ambiguity or concurrent-loop violation suspends only the timeline: owned pending cues/predictions are canceled, `timelineError` and a display marker appear, ordinary triggers and the host connection continue. Wipe/reset/reload allows a fresh run; the same pull is not silently resumed. Missing choice evidence merely remains unresolved. Corrupt input ordering and internal invariant failures retain their strong failure path.

Optional `create(document, bindings, { trace: true })` collects transition/sync/cancel/skip at logical time with input sequence, definition/target and applicable old/new origins. Trace is per advance, not a permanent event store. The authoring panel retains source lines and distinguishes definitions, predictions and observations. Plain recordings remain supplied evidence; projection envelopes require exact original-source SHA-256 equality.

Settings do not persist event references. Recordings remain unchanged; old hashed projections must be regenerated. Synthetic replay does not establish actual ACT/game accuracy or universal regex overlap safety.
