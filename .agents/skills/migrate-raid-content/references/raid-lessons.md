# Raid migration lessons

Paths are relative to the repository root. These files provide design and testing examples; inspect their current contents when making subsequent changes. Do not copy particular test or event counts as completion criteria for new content.

## Timeline models by encounter

| Example                               | Files to read                                                                                                 | Reusable judgment                                                                                                                                                                                                       |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R9S: remove virtual time ranges       | `src/content/encounters/07-dt/raids/r9s/timeline.kdl`, `timeline.test.ts`                                     | Replace virtual source ranges with actual phases and ultrasonic-order choices. Subtract the source origin when comparing actual times, durations, and sync windows. Map hidden anchors to their respective clocks.      |
| R10S: fixed progression               | `src/content/encounters/07-dt/raids/r10s/timeline.test.ts`                                                    | Keep schedules simple when branching is unnecessary. Test full progression, hidden anchors, timing corrections from later observations, and restart after a wipe separately. Commented examples are not active signals. |
| R11S: choices and previews            | `src/content/encounters/07-dt/raids/r11s/timeline.test.ts`                                                    | Distinguish actual left/right and comet routes from uncommitted alternatives. Verify that unselected routes produce no warnings and projection does not commit state.                                                   |
| R12S: multiple phases and P2 recovery | `src/content/encounters/07-dt/raids/r12s/timeline.test.ts`, `tests/fixtures/fflogs/r12s-p2-observations.json` | Recover a missing P2 start through documented alternative observations. Duplicate entry observations must not execute phases or events twice. Verify combinations of successive choices and each phase clock's origin.  |

## Cold-start recovery

Use `enter SIGNAL resume-at=T` in the target step; it starts an idle timeline without duplicating the signal in root `start`. T is step-relative. Ordinary progression uses `from`/`from-phase`, and event syncs correct drift after entry. See `docs/timeline-contract.md` for execution semantics.

Choose a few major mechanic boundaries for recovery. Uniqueness makes a signal eligible, not mandatory: leave nearby follow-up hits as ordinary syncs and accept waiting until the next major checkpoint.

Test recovery after a known start or checkpoint with the opening signal omitted, not only from an idle runtime. A control-only waiting step can accept recovery; a step with schedule or timed progression remains protected.

- Check the full source schedule, including loop bodies and alternatives, alongside whole-pull recordings to establish that kind/ID/source identifies one position. A completed fast kill can omit later repetitions; report that coverage gap. Use btimeline collection/evidence tools when local evidence is missing; retain report/fight IDs and raw indices.
- R2N uses first Heartsore damage (`917A`, 88.1 seconds). Honey B. Live, Finale and other recurring mechanics cannot locate an unknown execution by ID alone. Missing the sole safe checkpoint leaves the timeline waiting; make that limitation visible instead of guessing a later origin. See `src/content/encounters/07-dt/raids/r2n/timeline.test.ts`.
- R12S `B528`, `B4D7` and Lindschrat spawns recur. Use them only with established source context, not as independent recovery anchors.
- Require `InCombat isGameEntering="1"` for a known combat start. Initial combat snapshots and snapshots after unavailable combat state must wait for a safe recovery anchor. Raw runtime fixtures must supply this session-derived field explicitly.
- Read `src/content/encounters/07-dt/raids/mid-combat.test.ts` and `r12s/mid-combat.test.ts`. Cut recordings before/after recovery signals without fabricating an opening start; verify skipped past cues, future forecasts, duplicate observations, active-step exclusion, source loss and reset. Keep unobserved choices unresolved.
- For shared execution changes, update btimeline and run the cross-runtime comparison below, including `cold-recovery` fixtures. Synthetic replay does not establish ACT compatibility or uniqueness in unseen routes.

## Authoring decisions from R1S, R2N and Jeuno

Read the current timeline contract before applying these patterns; encounter timestamps are examples, not defaults for other fights.

| Situation                                              | Authoring decision                                                                                                                                                                                                          | Regression evidence                                                                                                                                                            |
| ------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Prishe candidates start at different times             | Put the candidate time on each option's `when at=...`. Keep one choice execution for display grouping; candidate times need not be equal across options.                                                                    | `src/engine/timeline/timeline-choice-timing.test.ts`: window boundaries, grouped previews, parent sync/recovery, shared events and lead cues, joins, repeats and cancellation. |
| A selected opening leads to a reused pattern           | Keep the short opening cast in the option, then enter a reusable step at resolution. Pair observed entry with a timed transition only where missing observations need coverage; shift every row and sync to the new origin. | Jeuno `timeline.kdl` and `encounter.test.ts`: every predecessor/target pair, missing resolution, late correction, future option times.                                         |
| A source jump repeats the current step                 | Use observed/timed self-entry for a fresh execution when that matches the mechanic; keep a regular loop for fixed repetition such as R2N.                                                                                   | `src/engine/timeline/timeline-self-entry.test.ts`: early entry, late correction, duplicates, cancellation of old cues and distinct occurrence IDs.                             |
| Identical entry conditions have several predecessors   | Use one `enter` with a child `from` list. Keep timed `after` declarations per predecessor under the current grammar.                                                                                                        | Compare next scheduled events before/after consolidation, not only parsed node counts.                                                                                         |
| Arena seal is observed after its warning               | Jeuno's warning defines zero; the seal is 15 seconds later, so recovery uses `resume-at=15`. Scope by arena and test subsequent bosses and unseal cancellation.                                                             | Jeuno `timeline.kdl`, `encounter.test.ts` and `src/engine/timeline/timeline-input.test.ts`.                                                                                    |
| A proposed restriction rejects otherwise valid content | Distinguish clock ambiguity from signal ambiguity. Overlapping self-entry windows can be safe when kind or field constraints separate the signals; regex intersections may remain conservative.                             | A rejection test for indistinguishable signals plus an accepted runtime sequence for distinguishable ones.                                                                     |

Source and UI clocks must stay separate: an invisible sync corrects a clock; it does not by itself describe possible future branches. Choose an existing `sync`, `choice`, entry or loop according to its role, then verify both the committed schedule and conditional display. Avoid replacing real alternatives with question-mark rows or duplicating a whole schedule just to make its preview appear.

Preserve external field meanings such as `param1` and `data0` unless an authoritative protocol definition supports a more specific name. Give the encounter-specific meaning in content or an intent comment, rather than renaming a generic field globally.

### Literal names and catalogs

R2N's imported `regex source "Honey B. Lovely"` was unnecessary: the dot matched any character, and mixing this with escaped literal trigger names complicated translation rules. Use `source="Honey B. Lovely"`; the compiler expands localized names internally. Reserve regex authoring for actual pattern semantics.

`[names]` transforms authored pattern text, not received actor identities. Literal conditions are escaped before this transformation. When punctuation is present, inspect that escaped input and test both English and Korean observations plus a near-miss name such as `Honey BX Lovely`. Keep the TOML rule consistent with the chosen literal representation. Test using the registration's merged catalogs when global terms are referenced; raw encounter catalogs alone lack those terms.

Before deleting apparently unused catalog keys, inspect dynamic `$t(...)` references. Jeuno's `fafnir-touchdown.dir*` keys are consumed dynamically; the unused `common.dir*` and obsolete unknown-result keys were removable. Review composite timeline labels such as `--middle--` as well as attack names.

### Mechanic state and source corrections

- **R1S stored leaps:** retain the cast's side/order and the tethering clone's observed half until resolution; warn once per stored leap. Position freshness should fit the mechanic's actual delay, not an arbitrary shorter default. See `r1s/leaps.ts` and `encounter.test.ts`; preserve actor/lifecycle checks when allowing older observations.
- **R1S delayed Mouser:** read position at the delayed decision when the source expects intervening observations. Test a position arriving during the delay, not just one present before the cast.
- **Jeuno collectors:** Unbridled Rage must collect and consume its own targets; Burning Court consumes its combination flags. Test a second mechanic with different or absent evidence to expose stale state and cross-mechanic list mistakes.
- **Jeuno heading:** Touchdown uses the relevant action's heading, not an earlier cast heading. Missing current heading must clear the old direction and produce the supported generic warning. Keep missing evidence distinct from a valid zero angle.

Preserve source intent while correcting demonstrated upstream mistakes. Record the intentional difference in provenance and add a regression reproducing the defect; copying an upstream collector typo does not establish fidelity.

## State and test refactoring

Keep an abstraction when it makes real callers easier to maintain, even if total lines stay unchanged. Trial it on one mechanic before extending it across encounters. Existing declarations and small mechanic-specific helpers usually cost less than adding a new test language or content interpreter.

| Situation                                                 | Application and evidence                                                                                                                                                                                                                                                                                                                                |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Several casts have identical reactions                    | R9S `encounter.ts` uses multi-ID matching for ordinary and heavy raidwides. `encounter.test.ts` checks distinct and repeated casts in one session; sharing a rule must not introduce suppression between them.                                                                                                                                          |
| Behavior tests and translation review repeat a long setup | `tests/helpers/r4s-swords.ts` shares discovery and tether observation steps. `r4s/raining-swords.test.ts` owns route, timing, omission and cancellation assertions; `src/content/alert-review.test.ts` owns rendered output. The helper returns intermediate frames and accepts custom tether streams without embedding either set of expected results. |
| Combination tests merely check that an alert exists       | R9S `half-moon.test.ts` records expected safe lanes independently and checks all cast, lane-pair and heading combinations. A temporary fault replacing specific inner-lane guidance with generic `inside` passed the former tests but failed the explicit expectation table.                                                                            |
| Content repeats a shared execution guarantee              | R4N cleaves and R4S Sabbaths/Sunrise rely on `guard` rechecking current state before query completion. `src/content/position-query.test.ts` covers successful replies, unavailable replies and timeouts after evidence becomes invalid. Preserve separate actor-generation and position-validity checks that the guard does not establish.              |

### Immer and decision order

Content imports `produce` through `$src/content/api`. In R4S `raining-swords.ts`, appending a tether and recording the sixth/eighteenth tether times happen in one draft update; `announce(next, nowMs)` then sees the updated collection. In `sunrise.ts`, the current round's observations determine its callout while `next` clears those observations and advances the round. Preserve these different decision orders when replacing manual copies.

Use ordinary spreads for a simple field replacement. Prefer a draft when nested copying obscures which fields change; keep query requests and alert decisions in their existing engine hooks. A wholesale spread-to-Immer conversion does not establish a readability improvement.

### Test responsibilities and temporary faults

Common response tests own generic target-selection and presentation contracts. Encounter tests still establish the skill binding, encounter-specific conditions and timing, and representative end-to-end output. Remove repeated checks only when their responsibility is covered elsewhere; retain negative cases and lifecycle evidence specific to the encounter.

For an important test refactor, a small temporary fault can reveal a weak assertion: delay an R4S sword prediction, bypass a tether-target check, or skip the guard on query completion. Confirm the intended behavioral assertion fails, restore only the temporary edits while preserving existing work, and rerun the affected tests. This is a targeted confidence check, not a requirement for every edit. Keep expected values grounded in source behavior, explicit fixtures or recordings rather than generating them from the changed implementation.

## Finding mechanic and output defects

| Area                           | Reference files                                                                                                        | Questions to answer                                                                                                                                    |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| R9S bat positions              | `src/content/encounters/07-dt/raids/r9s/bats.ts`, `bats.test.ts`                                                       | How do missing positions, directional boundaries, prior-encounter evidence, and player movement affect calculations and state?                         |
| R10S output selection          | `src/content/encounters/07-dt/raids/r10s/encounter.test.ts`, `waves.test.ts`, `snaking.test.ts`                        | Do the direction, target, and mechanic instructions selected for each observation match the rendered wording?                                          |
| R11S translations and branches | `src/content/encounters/07-dt/raids/r11s/ko.toml`, `timeline.test.ts`                                                  | Are all routes translated? Does any part of a composite label remain untranslated?                                                                     |
| R12S display and speech        | `src/content/encounters/07-dt/raids/r12s/idyllic.ts`, `idyllic.test.ts`                                                | Are detailed strategy-specific display messages separated from concise speech? Are fallback speech keys and values valid when no strategy is selected? |
| R12S large mechanic modules    | `src/content/encounters/07-dt/raids/r12s/replication-one-model.ts`, `replication-one.ts`, `replication-replay.test.ts` | Are pure calculations separated from observation/output wiring? Is state correct during sequential replay, beyond individual calculation tests?        |
| Rendered output review         | `src/content/alert-review.test.ts`, `src/content/timeline-review.test.ts`                                              | Have final display, speech, alternatives, and parameters been checked beyond static key existence? Have snapshot changes been reviewed by a human?     |

## When shared contracts are involved

For position scope, read `src/content/position-scope.test.ts` together with `src/engine/world/actor-positions.ts`. The default encounter scope excludes observations before the encounter boundary, but does not indiscriminately discard valid observations received before the first start. Specify territory scope only for content that needs it. Follow current tests for precise contract boundaries.

For repeated queries, consult `src/content/position-query.test.ts` and the Summerford tests. Territory tasks must expire even without an encounter owner. Distinguish exact deadlines from late ticks, input ordering between success and expiry, and cancellation after reset/sourceLost. Do not replace the expiry callback's logical time with the tick's actual arrival time.

The current agreement for same-territory notifications is to clear player/world information while preserving the ordinary timeline, and to execute explicit `zone-exit` declarations. These tests establish that contract:

- `src/engine/input/input-adapter.test.ts`: same-territory logs after the initial snapshot, and ignoring late snapshots.
- `src/engine/overlay/overlay-identity.test.ts`: identity invalidation and clock preservation on same-territory notifications.
- `src/engine/timeline/timeline-session.test.ts`: timeline preservation on duplicate territory notifications and explicit closure.

These tests are not evidence of duplicate-notification frequency in live gameplay. Do not change the contract based only on assumptions about input paths. If a change is needed, investigate the actual producer path or recordings and decide separately.

## Additional validation tools and evidence limits

Validate ordinary content changes with targeted tests and `check:content`. Add the following checks when modifying the relevant layer or comparing recordings.

| Check                        | Command / reference                                                                            | What it establishes                                                                                                                                                            |
| ---------------------------- | ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Final translation review     | `bun run review:translations`                                                                  | Display/speech output and timeline translations for selected fixtures. Verify overall mechanic execution coverage separately.                                                  |
| Recording projection replay  | `bun scripts/replay-timeline-projection.ts <timeline.kdl> <projection.json> <new-report.json>` | Validates the envelope's timeline hash and replays observations. Requires a new report path. Preserve `not_checked` in the result.                                             |
| Cross-runtime comparison     | btimeline's offline replay guide and `scripts/rangbot/check-timeline-parity.ts`                 | Compares Rangbot and btimeline on contract fixtures in `tests/fixtures/timeline-contract`. This does not validate all raids or live gameplay.                                  |
| Live ACT/regional validation | `docs/client-updates.md`, `docs/windows-act-plugin.md`                                         | Input production, regional packets, and native queries are verified only to the extent observed in that environment. Content test results cannot substitute for this evidence. |

The projection's `input_sha256` is provenance information passed into the report. This script does not reread the original input file to verify its hash. Do not count unrecorded behavior or `not_checked` items as passed. Avoid circular validation by deriving fixture expectations directly from the current implementation's output.

For recovery, compare future event identities, remaining times and durations between full-start replay and replay cut immediately before an anchor; also cut after the last safe anchor and verify it stays waiting. For timeline restructuring, compare future schedules after corresponding observations and inspect conditional alternatives separately. Runtime success alone cannot establish forecast equivalence.

Keep raw observations and comparison reports under ignored cache paths. Distinguish multi-target packets from repeated mechanics, and reports from independent fights: identical event streams/durations can be duplicate uploads. Report sampled duration and loop coverage, not merely the number of downloaded files. Confirm the chosen btimeline binary's `--help` before using collection flags; an existing release binary may predate the checkout's collection interface.
