# Timeline and trigger authoring design

Status: **authoring/integration proposal**, 2026-11-02. The syntax is the already adopted KDL 2 `timeline 1` [document contract](timeline-contract.md); this proposal adds no grammar extensions. The [trigger proposal](trigger-authoring-design.md) supplies behavior. The structured reader and portable executor exist, but the live session still executes the flat `version 1` / `entry` format.

## One encounter, three responsibilities

| File                         | Owns                                                                                                                                                     | Does not own                                                                                                   |
| ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| `timeline.kdl`               | Expected event schedule, synchronization signals/windows, lifecycle, phase transitions, branch selection/merge, repetition and signal-started sequences. | Player assignment algorithms, arbitrary TypeScript, alert/audio settings, translations or inferred game state. |
| `encounter.ts`               | Direct rules and mechanic state; timeline cue bindings by stable event ID; personal display/role policy; capability declarations.                        | A second copy of the KDL phase clock or native callback timers.                                                |
| `en.toml`, `ko.toml`         | Labels by event ID, alert/speech/fallback text, and explicitly declared name aliases where matching supports them.                                       | Timing, occurrence identity, selection logic or automatic translation of KDL signal fields.                    |
| `source.toml`, fixture files | Pinned provenance/license, observed requirements, known limitations and reproducible inputs/expected results.                                            | A hidden evidence dependency needed to execute the KDL.                                                        |

A timeline is a prediction corrected by observations. Reaching an event time emits a timeline cue; it does **not** prove that an ability executed, a status exists or a player received a marker. Mechanics requiring those facts must consume the actual input. Likewise, receiving an execution can synchronize the timeline without creating a second copy of its already-processed cue.

The scope/clock rules are part of the timeline module's interface. Hide their implementation behind the same advancement seam used by the trigger runtime and replay. Rendering must not select branches, finish mechanics or increment counters.

## Concrete example bundle

The [complete synthetic KDL](examples/timeline-authoring/timeline.kdl), [TypeScript binding fragment](examples/timeline-authoring/trigger-bindings.ts), [English catalog](examples/timeline-authoring/en.toml) and [Korean catalog](examples/timeline-authoring/ko.toml) form one checked authoring example. All IDs/timings are fictional. The fragment is proposed data, not a currently loadable encounter, and no live registration is added.

```kdl
// Excerpt: event time is execution; either observation can synchronize its phase clock.
event "opening-roar" 8.0 name="Opening roar" duration=1.0 {
    sync 3.0 "StartsUsing" id="A001" before=1.0 after=2.0
    sync 8.0 "Ability" id="A001" before=1.0 after=2.0
}
```

```typescript
// Proposed connection: keep warning behavior out of KDL and bind to a stable definition ID.
{
  id: "opening-roar-warning",
  on: { kind: "timelineCue", eventId: "opening-roar" },
  beforeMs: 3000,
  alert: { messageKey: "raidwideSoon", severity: "alert" },
}
```

| Reference                           | Meaning                                                                                                                                                                                                             |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `opening-roar`                      | Event definition ID shared by KDL, translation catalog and TypeScript binding. Renaming requires all references to change together.                                                                                 |
| `name="Opening roar"`               | English source/authoring label; not the event ID or an input predicate. The English catalog still explicitly binds the ID. A missing catalog key remains a diagnostic, not an automatically successful translation. |
| `8.0`                               | Seconds relative to the event's owning scope; here the phase. The parser represents it as 8000ms.                                                                                                                   |
| `sync 3.0 "StartsUsing"`            | Cast-start observation at phase time 3s; it is not substituted for the execution at 8s.                                                                                                                             |
| `before=1.0 after=2.0`              | Inclusive early/late matching tolerance around that sync center. It is not an alert lead time.                                                                                                                      |
| `duration=1.0`                      | Predicted displayed active interval, 8–9s in this example. It does not establish cast duration, damage state or mechanic completion.                                                                                |
| `beforeMs: 3000`                    | Warning cue at nominal phase time 5s. It is not an additional cast match or a delivery delay.                                                                                                                       |
| `delayMs`, `durationMs` in an alert | Delivery delay after cue evaluation and independent output lifetime; neither changes KDL time.                                                                                                                      |

All document time values use nonnegative finite seconds in 0.1s units. Trigger/effect fields explicitly ending in `Ms` use integer milliseconds. Observations retain original precision; the future executor applies the adopted window/clock rounding rules without merging records merely because they round to the same tenth.

The [revised trigger contract](trigger-execution-contract.md) applies one scalar-or-nonempty-array matcher to every admitted event field, including eventId and kind. The checked fragment binds both left-cleave and right-cleave through one eventId array and demonstrates a resolver passing an explicit player value to en/ko messages, with a fallback when identity is unknown. beforeMs remains rule configuration outside on; it is not an event predicate. The fragment's small types describe an offline example, not a complete implementation of that contract.

## Clocks and relative origins

| Location                                 | Time basis                                                                                      | Example                                                                                    |
| ---------------------------------------- | ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| Root `event`                             | Fight clock.                                                                                    | `fight-checkpoint` remains at fight time 48s across a phase transition.                    |
| Phase `event`; phase `branch open/close` | That phase entry's clock.                                                                       | `opening-roar` is at opening+8s; `cleave-order` accepts choice in opening `[15,20)`.       |
| Option `event`                           | Relative marker established when that option is selected, on the nearest phase/iteration clock. | Choosing `left-first` at opening+18s places `left-cleave` at opening+21s.                  |
| Branch `merge when at`                   | The branch's containing phase or iteration clock, not elapsed time since selection.             | Opening merge center is opening+26s, regardless of the selected order.                     |
| Merge `event`                            | Relative marker established by the actual merge observation, on that same nearest clock.        | A merge at opening+26s places `opening-convergence` at opening+28s.                        |
| Loop `start`                             | Parent phase or selected-option relative origin.                                                | `pulse-cycle` starts at cycle+5s. An option-owned loop would include its selection offset. |
| Loop `event`; nested branch windows      | Current loop iteration clock.                                                                   | `loop-pulse` is iteration+2s; `pulse-order` accepts a choice in iteration `[4,6)`.         |
| Loop `until at`                          | Parent phase or selected-option relative origin; iteration correction does not move it.         | Example exit center is cycle+29s, not iteration+29s.                                       |
| Recovery phase `event`                   | The follow-up phase clock starts at the transition signal.                                      | A transition at cycle+29s places the recovery event two seconds later.                     |

Option and merge relative markers do not create independently corrected clocks. In nominal clock coordinates, an event is at `marker + event offset`; correcting the nearest shared phase/iteration clock moves its unprocessed schedule consistently. Root fight time is separate. A loop sync corrects its current iteration and schedules later iterations from that corrected origin; it does not retroactively move the parent phase or `until` windows.

The adopted schema has an important zero-offset rule: after activating an option or merge, its `0.0` event is processed after the controlling signals even if rounding places the stored marker slightly ahead of the observation (for example, 1.051s rounds to 1.1s). Do not derive this case from nominal-time arithmetic alone. It needs a conformance fixture in the executor.

### Expected future trace, without synchronization drift

The following is a hand-specified acceptance trace, **not output from an implemented executor**. Times are fight seconds; choose the stated signals from the synthetic KDL.

| Input / time                                | Expected schedule/control result                                                                                                                 |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `Ability A000` at 0                         | Start fight and opening phase. No event-sync reuse of this control observation.                                                                  |
| Tick at 5; `Ability A001` at 8              | Opening warning cue due at 5; roar at 8 with 1s predicted display duration. Its real execution remains a separate observation.                   |
| `Ability B001` at 18                        | Select left-first. Cleave at 21 and stack at 25; right-first does not become active.                                                             |
| `Ability B00F` at 26                        | Merge, cancel remaining option work; convergence at 28. If no option was selected, common merge can still resume with unresolved choice history. |
| `Ability C000` at 30                        | End opening, enter cycle at zero. First loop iteration starts at fight 35, pulse at 37.                                                          |
| Loop choice at fight 40; common merge at 44 | Within iteration zero, selected spread is at 41 and merged stack at 45.                                                                          |
| No drift; next iteration at fight 47        | Same `loop-pulse` definition is scheduled at fight 49 with a different occurrence identity. Root checkpoint remains at 48.                       |
| `Ability C0FF` at fight 59                  | Parent cycle time is 29, within inclusive `[27,32]`; exit wins over starting another iteration. Recovery is at fight 61.                         |
| Phase/pull ends before recovery             | Cancel pending work. Recovery requires its own phase-entry signal.                                                                               |

## Branches, loops and incomplete evidence

| Case                        | Required authoring/runtime behavior                                                                                                                                                                                  |
| --------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Alternatives                | At least two options with distinct evidence. Do not pick the first option, the nearest predicted time or a display-language label when input is absent.                                                              |
| Multiple values             | `field "id" "A001" "A002"` means OR within the field; different fields are AND. Multiple signal nodes are alternatives. Prefer literal IDs; regex uses whole-field matching without delimiters/flags.                |
| Prior choice                | `requires "branch-id" "option-id"` uses the latest prior execution of that branch. No buffering a future prerequisite or falling back to an older convenient choice.                                                 |
| Unresolved choice           | At `close`, retain unresolved status and do not activate either option. UI may show explicitly tentative alternatives; they cannot generate option alerts or collector facts. A valid common merge is still allowed. |
| Ambiguous signal            | Report ambiguous control/sync; do not resolve by file order. Same-prerequisite literal option collisions are already rejected structurally; other intersections remain an executor/authoring check.                  |
| Loop termination            | Use an observed `until`, actual parent termination, or a repeat `count` supported by evidence. A missed finite until window reports unresolved and does not manufacture an exit.                                     |
| Early exit                  | Watch until windows even before the body starts. A verified early exit prevents the body from starting and closes its watcher.                                                                                       |
| Loop nesting / concurrency  | No direct or indirect nested loop; at most one running loop body per phase. A waiting early-exit watcher is not a running body.                                                                                      |
| Iteration bounds            | Account for latest option/merge selection plus every event and sync center; they must remain strictly before `every`. The example's latest merge at iteration+10s plus stack+1s fits before 12s.                     |
| Independent parallel clocks | The grammar does not supply arbitrary independent option clocks. If real branches drift independently, report that representation limit rather than distort offsets or invent syncs.                                 |

A successful parse cannot establish that any control signal actually occurs, that paths cover a fight, or that regex engines behave identically. Keep those limits visible beside validation results.

## Stable IDs, occurrence IDs and cue ownership

| Identity / output                | Contract                                                                                                                                                                                                                                             |
| -------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Event definition ID              | Globally unique within the document, independent of English/Korean display text. Separate authored occurrences outside a loop need separate IDs even if their names are identical.                                                                   |
| Runtime occurrence ID            | Definition plus source/pull generation, phase entry, loop iteration and selected/merged/exited scope as applicable. It cannot be a row index or a localized label.                                                                                   |
| Binding identity                 | Rule ID plus the occurrence and lead point. Two bindings to one event are distinct, ordered outputs.                                                                                                                                                 |
| Hidden row                       | `visible=#false` hides its row only. It does not disable sync, occurrences or a TypeScript cue binding. The example's hidden checkpoint warning deliberately says “Predicted checkpoint”.                                                            |
| Correction within one occurrence | Recompute unprocessed cue deadlines; backward correction cannot emit a processed cue again. Forward correction records crossed unprocessed cues skipped.                                                                                             |
| New loop iteration               | The definition can emit again under its new occurrence ID. No per-label global fired flag.                                                                                                                                                           |
| Scope activation after lead time | A warning cannot run before its owner exists. Skip past lead points instead of retroactively emitting them; exactly-at-activation cues run after selection/control. Apply the adopted zero-offset activation rule before evaluating this comparison. |
| Scope invalidation               | Cancel its unprocessed timeline cues and owned mechanic work before equal-time delivery. A root binding is not automatically owned by whichever phase happens to be active.                                                                          |
| Delayed output                   | Preserve occurrence identity into pending alert/task records. Closing that scope cancels undelivered output; successful mechanic completion and output display lifetime remain distinct.                                                             |

A `timelineCue` should carry the definition/occurrence/scope identity, lead point, predicted event time and its actual logical delivery time. It should not fabricate cast fields, actors or an `Ability` input. The exact exported type remains part of the trigger/runtime proposal.

## Signal profile and language behavior

The KDL reader accepts arbitrary signal-kind/field strings; it does not implement a log adapter. A future selected-input profile must document the following candidate mappings and report missing fields. These are **proposed mapping contracts**, not newly added runtime support.

| Normalized engine observation                | Candidate KDL signal view                                                             | Preconditions / missing behavior                                                                                                      |
| -------------------------------------------- | ------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `cast`                                       | `StartsUsing`: `id` from abilityId, `sourceId`, `source`, `targetId`, `target`.       | ID normalization must be specified once in the adapter. Do not substitute execution time or invent actor values.                      |
| `ability`                                    | `Ability`: the corresponding IDs/names.                                               | Only verified first-target action records (`targetIndex=0`) drive shared control/sync. Other targets are not additional executions.   |
| `headMarker`                                 | `HeadMarker`: `id` from markerId, `targetId`, `target`.                               | No source/caster field if the producer did not provide one; do not use it to guess occurrence correlation.                            |
| `gameLog`                                    | `GameLog`: `code` and `line` from text.                                               | Actual text depends on log language; the synthetic reset/finish echoes require their corresponding inputs, not a game-wipe inference. |
| Game combat / actor control / other families | No replacement inferred from a generic tick, ACT encounter flag or synthetic preview. | Follow input-inventory.md; required unavailable capabilities block live support. Source loss/reset remains an explicit engine input.  |

| Matching concern              | Design decision                                                                                                                                                                                                              |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Literal fields                | Match exact profile strings. Case, padding, number formatting and units must be specified by the profile, not guessed by the KDL reader.                                                                                     |
| `source="Leviathan"`          | A literal predicate on the signal field; it does not automatically call `content.matchesName`. The trigger proposal's `sourceName` property is a different interface.                                                        |
| English/Korean independence   | Prefer stable IDs when they actually identify the mechanic. The synthetic example uses no language-dependent source names. Keep output labels in TOML and test input/display choices independently.                          |
| Insufficient ID-only identity | Require real source/correlation evidence and an explicit locale-aware mapping design before enabling such a timeline. Do not drop a source condition simply to claim language support or silently rewrite raw source fields. |
| Unknown fields / units        | Surface required field/type/locale/capability diagnostics. A reader accepting a field string is not proof the adapter can populate it.                                                                                       |

The exact observation grouping also needs a conformance decision: the pinned btimeline schema describes handling same-original-time signals before newly activated zero-offset events, while the trigger proposal uses per-received-record transactions without a batch watermark. Preserve original precision/order in fixtures and make that grouping difference explicit before connecting the executor. Do not claim full btimeline behavioral equivalence merely because the KDL reader accepts its grammar.

## Validation and migration

| Validation layer              | Check / example status                                                                                                                                                                                                                                                |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Syntax and structure          | Existing reader checks KDL syntax, version, fields, references, allowed nesting and scoped range constraints. The new example uses that reader unchanged.                                                                                                             |
| Cross-file authoring          | The example test checks all 13 event definitions against en/ko catalogs and all proposed alert bindings against existing event/message IDs. It also checks distinct cast/execution centers, parent-relative windows and loop bounds retained by the parsed structure. |
| Required future static checks | Inspect bindings over the entire document including inactive alternatives and follow-up phases; report unknown/duplicate binding IDs, missing catalog keys, impossible lead points and unavailable signal fields/profiles. Do not silently run the valid subset.      |
| Executor conformance          | Execute the trace above plus missing/duplicate/control-collision input, fine-precision zero-offset activation, late scope activation, sync/cue deduplication and source-loss cancellation. Not implemented by this example test.                                      |
| Presentation                  | Project active, tentative, unresolved, skipped and ended states without changing engine state. Personal visibility and role policy stay in TypeScript/settings, outside portable KDL.                                                                                 |
| Live support                  | Requires producer/version/region evidence and actual lifecycle/correlation input. Fictional IDs and parser tests establish none of this.                                                                                                                              |

Run `bun run check:content` for the checked bundle and registered-content tests. The example lives under `docs/examples`, is not discovered by the live registry and adds no host dependency. It demonstrates structural authoring, not a second runtime or a generic production binding validator.

Migrate the existing flat KDL, TypeScript execution anchors/jumps, row keys, role filters and fixture expectations together only after the structured executor is ready. Keep `timeline 1` parsing separate from `timelineKdl.read`; never flatten branches or expand an unbounded loop to make the old session appear compatible. The source manifest and existing Hydaelyn study remain useful comparison evidence, not additional execution formats.
