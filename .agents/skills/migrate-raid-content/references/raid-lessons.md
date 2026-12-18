# Raid migration lessons

Paths are relative to the repository root. These files provide design and testing examples; inspect their current contents when making subsequent changes. Do not copy particular test or event counts as completion criteria for new content.

## Timeline models by encounter

| Example                               | Files to read                                                                                                 | Reusable judgment                                                                                                                                                                                                       |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R9S: remove virtual time ranges       | `src/content/encounters/07-dt/raids/r9s/timeline.kdl`, `tests/rescript/encounters/RaidR9s_test.res`                                     | Replace virtual source ranges with actual phases and ultrasonic-order choices. Subtract the source origin when comparing actual times, durations, and sync windows. Map hidden anchors to their respective clocks.      |
| R10S: fixed progression               | `tests/rescript/encounters/RaidR10s_test.res`                                                    | Keep schedules simple when branching is unnecessary. Test full progression, hidden anchors, timing corrections from later observations, and restart after a wipe separately. Commented examples are not active signals. |
| R11S: choices and previews            | `tests/rescript/encounters/RaidR11s_test.res`                                                    | Distinguish actual left/right and comet routes from uncommitted alternatives. Verify that unselected routes produce no warnings and projection does not commit state.                                                   |
| R12S: multiple phases and P2 recovery | `tests/rescript/encounters/RaidR12s_test.res`, `tests/fixtures/fflogs/r12s-p2-observations.json` | Recover a missing P2 start through documented alternative observations. Duplicate entry observations must not execute phases or events twice. Verify combinations of successive choices and each phase clock's origin.  |

## Cold-start recovery

An unguarded `enter SIGNAL resume-at=T` can start an idle timeline without a root `start` match. `T` is step-relative. Use `from` or `from-phase` when the observation requires a known predecessor. See the [timeline contract](../../../../docs/timeline-contract.md#progression-and-joins) for execution semantics.

Choose a few major mechanic boundaries for recovery. Uniqueness makes a signal eligible, not mandatory: leave nearby follow-up hits as ordinary syncs and accept waiting until the next major checkpoint.

- Check the full source schedule, including repeats and alternatives, for other occurrences of the full recovery signal. An unguarded checkpoint must identify one position. An ability ID and source or a `MapEffect` location and flags can distinguish it. Use a predecessor guard where the same condition matches several positions.
- R2N uses first Heartsore damage (`917A`, 88.1 seconds). Honey B. Live, Finale and other recurring mechanics cannot locate an unknown execution by ID alone. Missing the sole safe checkpoint leaves the timeline waiting; make that limitation visible instead of guessing a later origin. See `tests/rescript/encounters/LightHeavyweightTimeline_test.res`.
- R12S `B528`, `B4D7` and Lindschrat spawns recur. Use them only with established source context, not as independent recovery anchors.
- Require `InCombat isGameEntering="1"` for a known combat start. Initial combat snapshots and snapshots after unavailable combat state must wait for a safe recovery anchor. Raw runtime fixtures must supply this session-derived field explicitly.
- Replay recovery from both idle and active states when applicable. A control-only waiting step can accept unguarded recovery, while leaving a scheduled step requires a predecessor guard. Check that past cues are skipped and duplicate observations do not restart the step.

## Boundary replays

Use [the encounter driver](../../../../tests/rescript/helpers/EncounterDriver.res) for log input, ticks, and position replies. For an unregistered KDL draft, load the KDL with `TimelineDocument.read` and drive the timeline with [the timeline replay helper](../../../../tests/rescript/helpers/TimelineReplay.res).

| Boundary | Sequence | Expected result and evidence |
| --- | --- | --- |
| Combat exit | Schedule the P7N Burst cue, leave combat, and tick past its due time. Then start another pull. | The cue is canceled and the next pull starts at its opening. cactbot's combat-exit defaults stop pending timers and the timeline. |
| Missed start or phase entry | Omit the opening signal and observe P7N `78E3` or Zot `62BA`. For P3N, miss the earlier transition and observe Dead Rebirth. | The next forecast uses the source checkpoint. P3N also leaves an active Sunbirds step when the observed checkpoint identifies Rebirth. |
| Mid-combat ambiguity | Attach during P12N and observe `82BC` without the earlier casts. Observe final-phase entry and another `82BC`. | The ambiguous cast produces no route-specific advice. The next cast after confirmed entry follows the final-phase order. |
| Pending position query | Issue a P8N Vent request, remove or replace an actor, then deliver the pending result. For Torch Flame, let another actor join the batch before the reply. | The old result produces no direction. A fresh reply for the current batch still provides the supported direction. |
| Unselected route | Project P8N before either reflection signal, then observe one of them. | Both routes are conditional before selection. Only the observed route becomes active and the other route produces no cue. |
| Clock correction and recovery | Observe Rubicante Inferno `7CEA` in an idle timeline. Replay it with a known opening clock. | Stay idle in the first sequence and correct the opening clock in the second. Inferno recurs in the final rotation. [Replay](../../../../tests/rescript/encounters/EndwalkerPatchTrialTimeline_test.res) |
| Recovery to a common route | Observe Hydaelyn Exodus, omit the final branch selection or its join, then observe Lightwave. | Resume the shared Lightwave schedule without selecting an unobserved branch. The pinned source places Lightwave after both routes converge. [Replay](../../../../tests/rescript/encounters/TrialHydaelyn_test.res) |
| Evidence at warning time | Observe Asura's three opening releases, including a duplicate target row, then the next Iconography cast. | The first moving-image warning is available at the cast. The store action `8CB2` occurs later, and the duplicate row contributes no release. [Replay](../../../../tests/rescript/encounters/TrialPatchTrials_test.res) |
| Conflicting source matchers | Observe Boulder Break `73CF` casts with `Barbariccia` and `Voidwalker` as the caster. | Warn only for Barbariccia. The [source timeline](../../../../tests/fixtures/cactbot/barbariccia.txt) uses Barbariccia as the action source, while the pinned trigger filters for Voidwalker. [Replay](../../../../tests/rescript/encounters/TrialPatchTrials_test.res) |

### Source-derived transition replays

These Babil examples use the arena seal as zero when reporting opening times.

| Case and source evidence | Rangbot behavior to verify |
| --- | --- |
| Lugae's first Chakram is at 39.8s from the seal. The second has the same `62F3` and arrives 8.5s later, within cactbot's `+10s` window. | Rangbot narrows the selection window to distinguish the two hits. Select Chakram on the first hit. Omit it and preserve the second at 48.3s. Keep the choice unresolved until a later Downpour identifies its schedule. After a known Downpour, omit the first of the next Chakrams and check that the second leaves the existing Mighty Blow forecast 2.5s ahead. |
| Barnabas's repeat selectors follow Thundercall at source `400.0` by `446.5 − 400.0 = 46.5s` and `449.1 − 400.0 = 49.1s`. | Run an opening selection and observe Thundercall. Assert both repeat forecasts relative to the observed Thundercall. Scrapline at `Thundercall + 50.0s` is within its late window. A wrong repeat offset preserves the option event rows while moving their previews and acceptance windows. |
| Anima's `5D79` follows `6309` by `2085.0 − 2082.5 = 2.5s`. The return sync `5D40` follows Oblivion by `2205.8 − 2199.1 = 6.7s`. | If `6309` is missed, Rangbot uses `5D79` to enter from the active opening at offset 2.5s. It schedules the return 6.7s after observed Oblivion so the schedule can continue without `5D40`. Verify the step just before and at that deadline. A late `5D40` can correct the scheduled origin once. |

For a separate Chakram boundary probe, the Rangbot window of ±2.5s around 39.8s ends at 42.3s. From a fresh opening, `62F3` from Lugae at 42.299s selects Chakram. At 42.300s it leaves the choice unresolved. A shorter window can pass the nominal and second-hit-only replays while rejecting 42.299s.

The [Babil source timeline](../../../../tests/fixtures/cactbot/the_tower_of_babil.txt) supplies the scheduled intervals. The [dungeon tests](../../../../tests/rescript/encounters/DungeonLevelingDungeons_test.res) illustrate route and omission replays and a separate schedule row comparison.

### Repeated mechanic and shared API replays

Golbez's Gale Sphere needs four distinct directions per use. Use two waves with different orders so a mix of old and new directions is visible in the callout. The source separates the first two setup actions by 92.9 seconds. Keep their spacing in every replay and remove all rows of the selected action when simulating its absence. Assert the exact callout times and order so an early or duplicate callout fails the test. [Source timing](../../../../tests/fixtures/cactbot/golbez.txt) · [Replay](../../../../tests/rescript/encounters/TrialPatchTrials_test.res)

| Omitted observations | Expected warnings |
| --- | --- |
| None | First and second directions, each at its fourth shadow |
| First wave's last shadow | Second directions only. The next setup clears the incomplete set. |
| Second wave's setup `844D` | Both warnings. The first complete set has already been consumed. |
| Both | Second directions only. Expiry separates the incomplete set from the new wave. |

For scheduling, put an independent delayed task and a policy-managed task in the same event group. Queue independent tasks on either side of repeated managed receipts. Assert that both independent tasks fire at their original deadlines and that the managed task uses the first deadline for `keepPending` and the last for `replacePending`. [Contract replay](../../../../tests/rescript/content/TriggerExecutionContracts_test.res)

Use `ActionExecution` for a mechanic that counts actions. Replay mixed 21 and 22 rows for one action, an interleaved action, and the first target omitted. Use `ActionEffect` when collecting targets. For a declared round, replay a repeat with different facts and let an old query reply arrive after the new opener. With `oncePerRound`, verify that later receipts still collect facts and the next round can schedule again. [Execution and scheduling replays](../../../../tests/rescript/content/TriggerExecutionContracts_test.res) · [Query replay](../../../../tests/rescript/content/PositionQueryLifecycle_test.res)

## Authoring decisions from R1S, R2N and Jeuno

Read the current timeline contract before applying these patterns; encounter timestamps are examples, not defaults for other fights.

| Situation                                              | Authoring decision                                                                                                                                                                                                          | Regression evidence                                                                                                                                                            |
| ------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Prishe candidates start at different times             | Put the candidate time on each option's `when at=...`. Keep one choice execution for display grouping; candidate times need not be equal across options.                                                                    | `tests/rescript/unit/TimelineChoiceTiming_test.res`: window boundaries, grouped previews, parent sync/recovery, shared events and lead cues, joins, repeats and cancellation. |
| A selected opening leads to a reused pattern           | Keep the short opening cast in the option, then enter a reusable step at resolution. Pair observed entry with a timed transition only where missing observations need coverage; shift every row and sync to the new origin. | Jeuno `timeline.kdl` and `tests/rescript/encounters/AllianceJeunoFirstWalk_test.res`: every predecessor/target pair, missing resolution, late correction, future option times.                                         |
| A source jump repeats the current step                 | Use observed/timed self-entry for a fresh execution when that matches the mechanic; keep a regular loop for fixed repetition such as R2N.                                                                                   | `tests/rescript/unit/TimelineSelfEntry_test.res`: early entry, late correction, duplicates, cancellation of old cues and distinct occurrence IDs.                             |
| Identical entry conditions have several predecessors   | Use one `enter` with a child `from` list. Keep timed `after` declarations per predecessor under the current grammar.                                                                                                        | Compare next scheduled events before/after consolidation, not only parsed node counts.                                                                                         |
| Arena seal is observed after its warning               | Jeuno's warning defines zero; the seal is 15 seconds later, so recovery uses `resume-at=15`. Scope by arena and test subsequent bosses and unseal cancellation.                                                             | Jeuno `timeline.kdl`, `AllianceJeunoFirstWalk_test.res` and `tests/rescript/unit/TimelineLogInput_test.res`.                                                                                    |
| A proposed restriction rejects otherwise valid content | Distinguish clock ambiguity from signal ambiguity. Overlapping self-entry windows can be safe when kind or field constraints separate the signals; regex intersections may remain conservative.                             | A rejection test for indistinguishable signals plus an accepted runtime sequence for distinguishable ones.                                                                     |

Preserve external field meanings such as `param1` and `data0` unless an authoritative protocol definition supports a more specific name. Give the encounter-specific meaning in content or an intent comment, rather than renaming a generic field globally.

### Literal names and catalogs

R2N's imported `regex source "Honey B. Lovely"` was unnecessary: the dot matched any character, and mixing this with escaped literal trigger names complicated translation rules. Use `source="Honey B. Lovely"`; the compiler expands localized names internally. Reserve regex authoring for actual pattern semantics.

`[names]` transforms authored pattern text, not received actor identities. Literal conditions are escaped before this transformation. When punctuation is present, inspect that escaped input and test both English and Korean observations plus a near-miss name such as `Honey BX Lovely`. Keep the TOML rule consistent with the chosen literal representation. Test using the registration's merged catalogs when global terms are referenced; raw encounter catalogs alone lack those terms.

Before deleting apparently unused catalog keys, inspect dynamic `$t(...)` references. Jeuno's `fafnir-touchdown.dir*` keys are consumed dynamically; the unused `common.dir*` and obsolete unknown-result keys were removable. Review composite timeline labels such as `--middle--` as well as attack names.

### Mechanic state and source corrections

- **R1S stored leaps:** retain the cast's side/order and the tethering clone's observed half until resolution; warn once per stored leap. Position freshness should fit the mechanic's actual delay, not an arbitrary shorter default. See `BlackCatSavageLeaps.res` and `BlackCatSavageCalls_test.res`; preserve actor/lifecycle checks when allowing older observations.
- **R1S delayed Mouser:** read position at the delayed decision when the source expects intervening observations. Test a position arriving during the delay, not just one present before the cast.
- **Jeuno collectors:** Unbridled Rage must collect and consume its own targets; Burning Court consumes its combination flags. Test a second mechanic with different or absent evidence to expose stale state and cross-mechanic list mistakes.
- **Jeuno heading:** Touchdown uses the relevant action's heading, not an earlier cast heading. Missing current heading must clear the old direction and produce the supported generic warning. Keep missing evidence distinct from a valid zero angle.

## State and test refactoring

Keep an abstraction when it makes real callers easier to maintain, even if total lines stay unchanged. Trial it on one mechanic before extending it across encounters. Existing declarations and small mechanic-specific helpers usually cost less than adding a new test language or content interpreter.

| Situation                                                 | Application and evidence                                                                                                                                                                                                                                                                                                                                |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Several casts have identical reactions                    | `VampFataleSavageEncounter.res` uses multi-ID matching for ordinary and heavy raidwides. `RaidR9s_test.res` checks distinct and repeated casts in one session; sharing a rule must not introduce suppression between them.                                                                                                                                          |
| Behavior tests and translation review repeat a long setup | `tests/rescript/encounters/WickedThunderSavageFixture.res` shares discovery and tether observation steps. `tests/rescript/encounters/WickedThunderSavageSwords_test.res` owns route, timing, omission and cancellation assertions; `tests/rescript/content/AlertTranslationReview_test.res` owns rendered output. The helper returns intermediate frames and accepts custom tether streams without embedding either set of expected results. |
| Combination tests merely check that an alert exists       | `RaidR9sHalfMoon_test.res` records expected safe lanes independently and checks all cast, lane-pair and heading combinations. A temporary fault replacing specific inner-lane guidance with generic `inside` passed the former tests but failed the explicit expectation table.                                                                            |
| Content repeats a shared execution guarantee              | R4N cleaves and R4S Sabbaths/Sunrise rely on `guard` rechecking current state before query completion. `tests/rescript/content/PositionQueryLifecycle_test.res` covers successful replies, unavailable replies and timeouts after evidence becomes invalid. Preserve separate actor-generation and position-validity checks that the guard does not establish.              |

### State updates and decision order

In `WickedThunderSavageRainingSwords.res`, the tether update records the sixth and eighteenth tether times before `announce` reads the updated collection. In `WickedThunderSavageSunrise.res`, the current round's observations determine its callout before the state clears the observations and advances the round. Preserve the decision order when changing how state is updated.

### Test responsibilities and temporary faults

Common response tests own generic target-selection and presentation contracts. Encounter tests still establish the skill binding, encounter-specific conditions and timing, and representative end-to-end output. Remove repeated checks only when their responsibility is covered elsewhere; retain negative cases and lifecycle evidence specific to the encounter.

For an important test refactor, try a small temporary fault such as delaying an R4S sword prediction, bypassing a tether-target check, or skipping the guard on query completion. Confirm the intended behavioral assertion fails, restore the temporary edits, and rerun the affected tests.

## Finding mechanic and output defects

| Area                           | Reference files                                                                                                        | Questions to answer                                                                                                                                    |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| R9S bat positions              | `VampFataleSavageBats.res`, `RaidR9sBats_test.res`                                                       | How do missing positions, directional boundaries, prior-encounter evidence, and player movement affect calculations and state?                         |
| R10S output selection          | `RaidR10s_test.res`, `RaidR10sWaves_test.res`, `RaidR10sSnaking_test.res`                        | Do the direction, target, and mechanic instructions selected for each observation match the rendered wording?                                          |
| R11S translations and branches | `src/content/encounters/07-dt/raids/r11s/ko.toml`, `RaidR11s_test.res`                                                  | Are all routes translated? Does any part of a composite label remain untranslated?                                                                     |
| R12S display and speech        | `LindwurmIdyllic.res`, `RaidR12sIdyllic_test.res`                                                | Are detailed strategy-specific display messages separated from concise speech? Are fallback speech keys and values valid when no strategy is selected? |
| R12S large mechanic modules    | `LindwurmReplicationOneModel.res`, `LindwurmFirstReplication.res`, `RaidR12sReplicationReplay_test.res` | Are pure calculations separated from observation/output wiring? Is state correct during sequential replay, beyond individual calculation tests?        |
| Rendered output review         | `tests/rescript/content/AlertTranslationReview_test.res`, `tests/rescript/content/TimelineTranslationReview_test.res`                                              | Have final display, speech, alternatives, and parameters been checked beyond static key existence? Have snapshot changes been reviewed by a human?     |

## When shared contracts are involved

For shared trigger behavior, use [the trigger contract tests](../../../../tests/rescript/content/TriggerExecutionContracts_test.res) and affected encounter replays.

For position scope, read `tests/rescript/content/EncounterPositionScope_test.res` together with `src/engine/world/ActorPositions.res`. The default encounter scope excludes observations before the encounter boundary, but does not indiscriminately discard valid observations received before the first start. Specify territory scope only for content that needs it. Follow current tests for precise contract boundaries.

For repeated queries, consult `tests/rescript/content/PositionQueryLifecycle_test.res` and the Summerford tests. Territory tasks must expire even without an encounter owner. Distinguish exact deadlines from late ticks, input ordering between success and expiry, and cancellation after reset/sourceLost. Do not replace the expiry callback's logical time with the tick's actual arrival time.

The current agreement for same-territory notifications is to clear player/world information while preserving the ordinary timeline, and to execute explicit `zone-exit` declarations. These tests establish that contract:

- `tests/rescript/unit/OrderedInputAdapter_test.res`: same-territory logs after the initial snapshot, and ignoring late snapshots.
- `tests/rescript/unit/OverlayIdentityTransitions_test.res`: identity invalidation and clock preservation on same-territory notifications.
- `tests/rescript/unit/TimelineSession_test.res`: timeline preservation on duplicate territory notifications and explicit closure.

These tests are not evidence of duplicate-notification frequency in live gameplay. Do not change the contract based only on assumptions about input paths. If a change is needed, investigate the actual producer path or recordings and decide separately.

## Additional validation tools and evidence limits

Use the following checks when modifying the relevant layer or comparing recordings.

| Check                        | Command / reference                                                                            | What it establishes                                                                                                                                                            |
| ---------------------------- | ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Final translation review     | `bun run review:translations`                                                                  | Display/speech output and timeline translations for selected fixtures. Verify overall mechanic execution coverage separately.                                                  |
| Recording projection replay  | `bun run replay:timeline-projection <timeline.kdl> <projection.json> <new-report.json>` | Validates the envelope's timeline hash and replays observations. Requires a new report path. Preserve `not_checked` in the result.                                             |
| Cross-runtime comparison     | btimeline's offline replay guide and `scripts/rangbot/check-timeline-parity.ts`                 | Compares Rangbot and btimeline on fixtures in `tests/fixtures/timeline-contract`. Include `cold-recovery` when changing recovery semantics. |
| Live ACT/regional validation | `docs/client-updates.md`, `docs/windows-act-plugin.md`                                         | Input production, regional packets, and native queries are verified only to the extent observed in that environment. Content test results cannot substitute for this evidence. |

The projection's `input_sha256` is provenance information passed into the report. The script does not reread the original input to verify its hash. Treat unrecorded behavior and `not_checked` items as unverified.

For recovery, compare future event identities, remaining times and durations between full-start replay and replay cut immediately before an anchor; also cut after the last safe anchor and verify it stays waiting. For timeline restructuring, compare future schedules after corresponding observations and inspect conditional alternatives separately. Runtime success alone cannot establish forecast equivalence.

Keep raw observations and comparison reports under ignored cache paths. Distinguish multi-target packets from repeated mechanics, and reports from independent fights: identical event streams/durations can be duplicate uploads. Report sampled duration and loop coverage, not merely the number of downloaded files. Confirm the chosen btimeline binary's `--help` before using collection flags; an existing release binary may predate the checkout's collection interface.
