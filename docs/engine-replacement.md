# Replacing the encounter engine

**Status** — Phase 6 switched the default at `8bde08bf` and retired the reference executor at `bf6bc182`. See [verification and rollback](#verification-and-rollback). The starting revision is `d195426c`. The [ECS experiments](encounter-ecs.md) include scratch patches. Their test totals describe those builds.

The replacement is complete when every registered encounter runs through one new engine in live play, replay and preview, and the old engine and migration adapters can be deleted. Preserve external protocol meanings, existing user data and the gameplay decisions encoded in content. Internal representations and authoring APIs may change together with their callers.

## What contributors must preserve

Start with [encounter design](encounter-design.md), [theory](encounter-theory.md), [external systems](encounter-external-systems.md) and the [timeline contract](timeline-contract.md). Use normal game logs as the primary design input. Record the evidence for each exceptional sequence. Distinguish observed game behavior, intentionally constructed boundary tests and unsupported speculation.

| Requirement                                  | Evidence to collect before replacing it                                                                                                                                                                                                               |
| -------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Write a fight in guide order                 | Copy an existing simple call and a multi-file mechanic. Change the timing, recipient and reset separately. List every independent declaration the author must keep in agreement.                                                                      |
| Preserve the author's vocabulary             | Keep direct boss calls, typed observations, `world.player` and ordinary ReScript calculations available. A simple call needs no state declaration. A mechanic's initializer constrains its handlers. Compile a mismatched handler as a negative test. |
| Keep observation and interpretation distinct | Move a clone after its tether. Its current position changes while its assigned direction stays fixed. Preserve all eight assignments when that makes the solution easier to read.                                                                     |
| Preserve silent work                         | Check collection during suppressed output, later reads on the same input, and cancellation even when no alert is emitted.                                                                                                                             |
| Respect time and audience                    | Compare recipient, severity, speech, duration, update and withdrawal independently. Keep info, alert and alarm available. A later reminder can differ from the first call.                                                                            |
| Reproduce a fight                            | Retain a frame, run two different continuations, compare each with fresh replay and verify the parent is unchanged. Include a reset and actor ID reuse.                                                                                               |
| Contain failures                             | Validate external input and imported content. Preserve the rejection of invalid completions and prove a failed immediate replacement leaves the earlier task intact.                                                                                  |

Treat a difference as a question about the game, the public contract or the reference implementation. Keep independent expected outcomes for the important cases. A known defect needs a separate correction with evidence and a regression test.

## Proposed execution model

Compile a declaration into a plan shared across pulls. Run each ordered input against a frame. Return a new frame plus effects for the host. Clock reads, position requests, rendering, persistence and network I/O stay at the edges. A position reply re-enters as ordered input. An implementation can use private mutable work during a step if retained frames remain read-only.

| Owner                 | Definition or data                                                                                                                         | Lifetime                                                   |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------- |
| Observation           | Typed log event, matcher and normalized identity. Keep individual target rows and the derived action execution distinguishable.            | One ordered input                                          |
| World                 | Player, party and persistent actor evidence. Evaluate freshness, withdrawal, generation and expiry when queried.                           | Across inputs according to source and actor lifecycle      |
| Encounter plan        | Ordered declarations, compiled matching, mechanic definitions, factories, validation and timeline dependencies                             | Shared by sessions using that content                      |
| Encounter instance    | Shared fight progress and active scopes, including territory, encounter, phase and round boundaries                                        | According to the owning scope                              |
| Mechanic instance     | A definition, live owner and optional instance key identify a row. Keep the authored value directly, including zero, false, null and None. | From first use through reset or closure                    |
| Scheduler and outputs | Due work, captures, replacement policy, retries, suppression, active outputs and their owning scopes                                       | Until execution, withdrawal, cancellation or owner closure |

Preserve the mechanic definition through compilation. Each expanded handler references its definition. A shared event group ID alone cannot establish shared memory. Keep stateless calls cheap. Keep the distinction between an absent row, an omitted write and a write of None. Test a variant that starts as Idle and later carries a plan. Selecting a validator by sampling the first value fails that case.

Separate the key for shared memory from the key for competing tasks. Two rules can read the same assignment and have independent reminders. An owner closing must invalidate its work without cancelling an unrelated occurrence. A capture preserves only the facts fixed at receipt. Delayed decisions read current state and World at their logical execution time.

### Ordering to specify before optimizing

Use [CombatSession](../src/engine/session/CombatSession.res), [PlannedRules](../src/engine/plan/PlannedRules.res) and [RuleTransition](../src/engine/session/RuleTransition.res) to derive executable examples. These are observable constraints on the new implementation.

1. Preserve input sequence at equal timestamps. Keep time moving even when a defeated actor's signal is ignored. Count a multi-target action once where the declaration asks for an execution.
2. Resolve deadlines strictly before an input against the prior world and eligible scopes. Account for closures, source changes and retries crossed by a sparse input.
3. Make the updated observation available to eligible handlers. Process cancellation of older work and preserve declaration order, including same-input writes visible to later handlers.
4. Specify equal-time cases separately for log input, tick, timeline synchronization, owner closure and query reply. Test a refresh exactly at expiry and an immediate replacement that fails. A single queue ordered only by milliseconds loses these distinctions.
5. Publish committed state and ordered effects. A comparison must include withdrawals and failed or silent steps as well as visible alerts.

## Decisions to make with working code

Start with ReScript, the existing persistent actor index and a sequential executor as the reference candidate. Compare the following on identical inputs, assertions and branching workloads. Use a shared test harness so losing candidates can be discarded early.

| Candidate                                      | Implement enough to test                                                                                                                | Reason to drop it                                                                                                         |
| ---------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| A. Full ECS                                    | Actors, mechanics, assignments, tasks and outputs as entities. Include a library-backed trial using the earlier ECS work.               | Reconstructing retained worlds, ordering systems or maintaining relationships costs more than the shared lifecycle saves. |
| B. ECS for actors and mechanic instances       | Typed actor components, keyed occurrences and explicit queues. Keep one assignment record when the guide treats it as a unit.           | The second entity store duplicates ownership already expressed by ordinary maps.                                          |
| C. Persistent records and explicit transitions | Actor index, maps of typed values and a separate schedule. Compare direct implementation and library operations where updates dominate. | Independent cleanup and cross-owner joins repeatedly require parallel indexes or inconsistent decisions.                  |

B was the initial hypothesis and C was the simplest comparison. The phase 1 measurements below led to a different choice. Reuse the [World measurements](encounter-ecs.md#engine-decision--persistent-actors-in-world) as context. They exclude full rule execution. Compare a Rust/WASM kernel only if profiling identifies a separable bottleneck. Include boundary calls, copying, browser startup, bundle cost and the effect on typed authoring in that decision.

Also test three independent choices before making them permanent.

- Compare ordered scanning with an event and ID index. Preserve wildcard matches, expansion and source order. Add indexing only where measured gains justify maintenance.
- Compare explicit queues with shared scheduling for casts, effects and timeline cues. Identify which deadlines move on resync or refresh, which stay fixed and which owners can cancel them.
- Try an opt-in explanation for a single alert using existing trace data, source sequence, rule, owner, capture and delivery time. Measure retained memory. Arbitrary callback dependencies may require explicit annotations. Keep automatic provenance outside the release criteria.

## Delivery sequence

Each phase ends with reviewable evidence. Commit the tests alongside the behavior they establish. Keep the reference build reproducible while the candidate evolves.

### 0. Establish the comparison baseline

1. Enumerate [EncounterRegistry](../src/content/EncounterRegistry.res) by encounter ID, load each lazy definition and catalog, and record zone routes, settings, languages and available fixtures. At the starting revision, 201 tracked source paths match `src/content/encounters/**/*Encounter.res`. Use the loaded registry as the denominator. Detect additions, omissions and duplicate IDs on every run.
2. Create a migration ledger keyed by ID with columns for owner model, input families, timeline, fixture or recording, reference result, candidate result, differences, coverage gaps and status. Keep private recordings outside version control.
3. Pin the reference revision, toolchain, content assets and reference checkout. Build a runner that feeds both engines the same ordered observations, ticks and external replies. Also retain raw-input cases so a shared parser cannot hide event loss.
4. Write the ordering examples above. Start with R4N, Byakko Unreal and R12S. Prove the comparator detects a missing row, reversed alert order, changed severity and stale task after reset by injecting each fault into a copy of the results.

**Exit** — Every ID has a ledger row. Two reference runs agree. Each deliberate change produces a localized difference with encounter, input sequence and logical time. Missing evidence remains visible.

#### Reproducing the reference

The [registry ledger](../tests/fixtures/engine-reference.tsv) records 201 loaded encounters, 230 encounter-zone pairs and 171 distinct zones. There are 134 definitions with a timeline and 14 with settings. The state and event columns describe compiled declarations. An empty state column means none of the four listed signals was present. It cannot prove a fight has no history. The coverage column applies only to this runner. Other encounter tests and private recordings are outside that count.

Use the repository lockfile and content assets at the baseline revision. The first run used Node 26.15.1, Bun 1.5.0 and ReScript 12.3.1. For the full suite set `CACTBOT_SOURCE` to a checkout at `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`. The focused run uses local fixtures.

```sh
bun run test --run EngineReference_test
bun run test --run --maxWorkers=4
```

The [registry test](../tests/rescript/encounters/EngineReference_test.res) prepares all routes, opens both catalogs and verifies which sessions are active on each zone entry and following tick. For each encounter-zone pair and each pilot, it compares two direct replays with a third run through the ordered input adapter. The [reference adapter](../tests/rescript/encounters/EngineReference.res) uses synthetic inputs including raw log lines. Both paths use the same parser and engine. These comparisons establish repeatability. A deterministic error common to both paths can still pass.

When the registry or fixture inventory intentionally changes, use `ENGINE_BASELINE=write bun run test --run EngineReference_test` in the reference build, review the ledger diff and rerun without the variable. Never regenerate to silence an unexplained difference. The ledger records reference coverage and reserves candidate columns. It contains no serialized session frames.

| Ordering probe                                                                                                                                                | Independent expectation                                                                                                                                                                                                                   |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R4N triple                                                                                                                                                    | Three observed directions produce S, N, S in order.                                                                                                                                                                                       |
| Byakko repeated casts                                                                                                                                         | At 11 s the stack count is two. On territory departure at 2 s in a separate run, the pending cleanup disappears. It cannot clear the next pull at 21 s. Use a territory log for changes. A zone snapshot initializes the connection only. |
| R12S Idyllic                                                                                                                                                  | Tether direction at 3.3 s and locked stack at 7.9 s survive a sparse tick at 10 s.                                                                                                                                                        |
| [Cancellation](../tests/rescript/content/TriggerCancellation_test.res) and [response completion](../tests/rescript/content/TriggerResponseContracts_test.res) | Check cancellation at the deadline, current evidence with original capture and failed immediate replacement.                                                                                                                              |
| [Position queries](../tests/rescript/content/PositionQueryLifecycle_test.res) and [timeline loops](../tests/rescript/unit/TimelineLoopExecution_test.res)     | At the deadline a reply can succeed. One millisecond later it expires. Check owner closure and multiple crossed iterations on a sparse tick.                                                                                              |

[EngineComparison](../tests/rescript/encounters/EngineComparison.res) reports the first mismatch by encounter, sequence, elapsed time and field, including both values. It distinguishes a missing field from a recorded None. Fault tests remove a checkpoint, reverse alerts, change severity and restore a stale queued task in a copy of an actual reset frame. The last fault is located at sequence 3, 2,000 ms.

The Phase 0 ledger had mechanic inputs for three encounters and entry coverage for 198. Phase 4 extends that inventory with a separate gameplay or timeline lifecycle probe for every ID. When the candidate changes storage, project both implementations to the same named gameplay facts before comparing them. Keep strict structural checks for repeated runs of the same implementation. Compare independent parser results and rejected input counts separately during migration.

### 1. Choose the architecture

Implement the smallest comparable A, B and C trials that cover an R12S assignment, a repeatable counter with a scheduled clear, and a retained branch. Include a group whose second handler receives the first event. Test direct locals and record-only ordinary responses. Compare declaration edits and runtime measurements. Document the chosen representation, rejected alternatives, ownership rules and equal-time table before widening the migration.

**Exit** — Select one implementation for the full engine. Every disputed behavior has a checked example or a named unresolved decision. Archive or remove the other prototypes.

#### Decision and equal-time requirements

The [five storage trials](encounter-ecs.md#phase-1--where-does-entity-storage-pay-for-itself) select C with Belt.Map.String for the first integration. Carry the mechanic definition and its lazy factory through compilation. A scope instance, definition and optional authored key address the value. The session manages lifetime, suppression, task competition and outputs. Only the observation layer updates actor evidence. Existing ReScript declarations remain the starting point.

| Boundary                                               | Required behavior                                                                                                | Evidence                                                                                                                        |
| ------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| Work due before an input                               | Use the previous World and eligible owners. Drain successive crossed deadlines.                                  | Existing session tests and the Byakko and R12S branches                                                                         |
| Log at a deadline, followed by a tick at the same time | The log can read the old value. The tick settles surviving equal-time work.                                      | Two-key ownership probe with a read at 50 ms                                                                                    |
| Owner closes or cancellation arrives at the deadline   | Drop the old work. Same-input admissions belong to the new invocation.                                           | Existing cancellation and query lifecycle tests                                                                                 |
| Reply at the request deadline                          | Accept a still-active request. A reply one millisecond later cannot revive it.                                   | Existing query lifecycle tests                                                                                                  |
| Timeline cue and task at the same instant              | Preserve the tested loop scope and keyed cue ordering.                                                           | Existing position query and timeline tests                                                                                      |
| Multiple matching handlers                             | Maintain source order and visibility of earlier committed writes. Preserve the existing task order for due work. | Existing [session execution](../src/engine/plan/PlannedRules.res) and [task comparator](../src/engine/session/RuleSchedule.res) |

The trial uses a small subset of these boundaries. Port the remaining contract tests before replacing their execution paths. Keep the direct record model unless a concrete counterexample or a measured workload warrants a revision.

### 2. Build the independent engine

Deliver in dependency order. Keep the old implementation callable from the comparison harness. The candidate must execute its own transitions.

1. Normalize ordered input and build immutable World views. Reuse verified actor storage. Check parser output, target rows, execution identity and query results independently.
2. Compile typed observations and ordered mechanic definitions. Derive storage contracts from owners. Validate hand-written groups, ordinary triggers, ambiguous ownership and invalid completions.
3. Implement the instance store, shared fight state and sequential admission, collection and decision. Preserve independent suppression and task identity.
4. Add scheduling, timeline synchronization, cancellation, round and phase cleanup, retries and position replies. Verify atomic replacement and same-time cases.
5. Connect presentation effects, localization, replay, seek, preview and a live-input adapter. Run a complete fight through each applicable path. During comparison only one engine may send external requests or user-visible alerts.

**Exit** — A full encounter runs from zone entry through reset and a second pull without calling the old rule executor. A retained frame can branch independently. The candidate has no dependency on the Windows host for combat decisions.

#### Implementation and verification

[CombatSession](../src/engine/session/CombatSession.res) runs the same pipeline for direct and routed inputs. The historical comparison used two builds. Only the selected engine delivered outputs to the host.

1. [SessionObservation](../src/engine/session/SessionObservation.res) prepares the input and updates the existing persistent World. [Observation tests](../tests/rescript/encounters/SessionObservation_test.res) distinguish an execution from its target rows and check query evidence.
2. [MechanicPlan](../src/engine/plan/MechanicPlan.res) compiles ordered handlers with typed scopes and observation sources. A group factory establishes the storage contract without running the factory. Handler defaults on hand-written groups still use record validation. Conflicting group factories fail during preparation.
3. [PlannedRules](../src/engine/plan/PlannedRules.res) admits one handler at a time and publishes committed writes into [InstanceStore](../src/engine/plan/InstanceStore.res). A retained frame keeps its map root. A collected value can change during suppression. Only an admitted reaction opens cancellation boundaries.
4. [SessionWork](../src/engine/session/SessionWork.res) manages deadlines, replies and cleanup. The two executors shared these functions during migration, so their agreement could not validate them independently. Keep the contract tests.
5. [Session tests](../tests/rescript/encounters/SessionBranches_test.res) branch a populated frame at a deadline and run a sparse synthetic Byakko fight through enrage, wipe and the next pull. The ordered adapter, routed replay, backward seek and projected preview use the selected engine. Include the idle observation before combat so the timeline sees an entry transition.

Run `bun run test --run --maxWorkers=4` with the pinned cactbot checkout available. The full suite covers localized presentation, timers, cancellation, queries and live ingress.

The [recording comparison](#phase-5-evidence) used the same [filtered ACT stream and replay clock](encounter-ecs.md#replay-of-an-act-recording--the-abyssal-fracture-extreme). Across 70,517 accepted inputs both paths agreed on mechanic owners, local and shared state, tasks, output owners, alerts, changes, requests, content failures and traces. Each produced 82 alerts and zero content failures. The comparison excludes 34,227 rejected rows. It does not establish live ACT compatibility or complete mechanic coverage.

### 3. Prove the difficult encounters together

| Encounter                 | Required observation                                                                                                                                                                   |
| ------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R4N                       | Idle, Collecting and Firing share one occurrence. Branch the last blast direction. Verify the earlier prefix, announcement and remaining sequence.                                     |
| Byakko Unreal             | A second cast increments the counter before cleanup and starts from one after cleanup. Compare both branches from the same frame.                                                      |
| R12S                      | Exercise doorboss, Idyllic, Replication and phase changes across files. Preserve tether-time direction, full assignments, conflicting evidence and the first announcement.             |
| R8S                       | Check distinct collection and delivery conditions in Circuit and the meaning of application duration in Wolves.                                                                        |
| R5S                       | Keep dance order, repeated waves, reset boundaries and silent inputs. Check independent occurrences for accidental task replacement.                                                   |
| Euphrosyne                | Set, retain and clear Spinner. Distinguish omitted updates from explicit None. Check timed march instructions.                                                                         |
| Additional registry cases | Select at least one multi-boss reset, a roster or actor replacement, an effect refresh and loss, a position query retry, and a timeline resync. Identify the chosen IDs in the ledger. |

Use existing encounter tests plus independent expectations for the new cases. Repeat the authoring exercise with a simple call, a stateful sequence and R12S. Preserve readable guide order through compilation. Resolve recurring design problems at their shared owner before batch migration.

**Exit** — Every row has an executed case. No unexplained difference remains in the pilot fights. Freeze the author-facing conventions and execution contracts for bulk migration. Reopen them only with a concrete counterexample and a regression test.

#### Pilot ledger and comparison procedure

This ledger records executed mechanic scenarios separately from the generated entry inventory. Every row below passed on both engines. All use synthetic inputs. Live coverage remains unknown.

| Registered ID            | Executed evidence                                                                                                                                                                                                                                                                                                                                                                                                                                |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| dt-raid-r4n              | [Retained frame](../tests/rescript/encounters/SessionBranches_test.res) with south then north. A final south changes sides, a final north stays. Verify all three directions, the remaining pair, severity, return to Idle and the untouched prefix.                                                                                                                                                                                             |
| dt-trial-byakko-un       | [Deadline forks](../tests/rescript/encounters/SessionBranches_test.res) at 21,000 ms. The second cast sees two before the tick. The tick, a later cast and a wipe each lead to a fresh count.                                                                                                                                                                                                                                                    |
| dt-raid-r12s             | [Doorboss](../tests/rescript/encounters/RaidR12sDoorboss_test.res), [Idyllic](../tests/rescript/encounters/RaidR12sIdyllic_test.res), [first mark](../tests/rescript/encounters/RaidR12sReplicationOne_test.res) and [phase recovery](../tests/rescript/encounters/RaidR12sReplicationReplay_test.res). Check all eight ordered direction, player and ability triples, movement after tether, conflict after announcement and reset to doorboss. |
| dt-raid-r8s              | [Circuit](../tests/rescript/encounters/RaidR8s_test.res) records distinct fangs before requesting positions. Check the prefix including a duplicate, then closure before reply. [Pack](../tests/rescript/encounters/RaidR8sPack_test.res) sees equal remaining time but different application durations, surge counts and severities.                                                                                                            |
| dt-raid-r5s              | [Dance and Wavelength](../tests/rescript/encounters/RaidR5s_test.res). Eight silent inputs preserve order, a second resolution sees no directions, Hustle repeats across waves and resets, and both effect keys deliver independently at 20,800 and 25,900 ms.                                                                                                                                                                                   |
| ew-alliance-euphrosyne   | [Spinner and Floral Haze](../tests/rescript/encounters/AllianceEuphrosyne_test.res). A tether leaves the stored effect intact. The first deadline clears it explicitly. The second stays silent. Check march immediately before, at and after its window.                                                                                                                                                                                        |
| ew-dungeon-the-dead-ends | [Multi-boss reset](../tests/rescript/encounters/DungeonTheDeadEnds_test.res). Retry seals restart the corresponding opening clock and a wipe discards directional evidence.                                                                                                                                                                                                                                                                      |
| dt-raid-r11s             | [Weapon actors](../tests/rescript/encounters/RaidR11sWeapons_test.res). A replacement cannot supply a pending sequence's positions.                                                                                                                                                                                                                                                                                                              |
| dt-raid-r6s              | [Heating Up](../tests/rescript/encounters/RaidR6s_test.res). Refresh moves the deadline. Loss silences the replacement.                                                                                                                                                                                                                                                                                                                          |
| ew-raid-p8n              | [Torch Flame](../tests/rescript/encounters/RaidP8n_test.res). A fourth actor expands the retry request while the original deadline remains 2,000 ms.                                                                                                                                                                                                                                                                                             |
| dt-raid-r10n             | [Loop resync](../tests/rescript/encounters/RaidR10n_test.res). Rejoin cycle two at both 422,500 and 424,100 ms.                                                                                                                                                                                                                                                                                                                                  |

The migration driver passed each prepared input to a retained reference session and compared checkpoints. Only the planned session fed requests back to the fixture. The run passed 5,108 tests across 229 files. Tests bypassing this driver, including pure models and direct replay, retain their own assertions. The two full suite runs cover those paths independently. The generated entry inventory changed in one place when Spinner gained a local owner.

#### Authoring exercise and freeze

In a disposable copy of `85c6e232`, the [exercise](experiments/log-world/phase-three-authoring.patch) changed three independent decisions. Apply its test hunks first, then its content hunks. Run the comparison command above with `RaidR5s_test RaidR12sReplicationOne_test -t 'author exercise|announces the first'` appended. Four expectations failed before the edits and passed afterward. The synthetic IDs and altered timings belong only to the exercise.

- Copy the quarter-beats call, give it its own label and cast ID and add `~condition=isTarget`. The message and level stay with the call. Another target stays silent.
- Insert one `Mechanic.resetOnExecution` before the dance collectors. It reuses the initial array. A discarded first direction must leave room for all eight subsequent casts.
- Change the delay in FirstMark from 1,300 to 1,600 ms. Both elements change together. Gathering assignments, announcing the first personal mark and registering the mechanic in the fight stay untouched.

For Phase 4, freeze the following conventions. Keep simple calls direct. Write observations and reactions in guide order. Use local state when the same mechanic owns initialization and consumption. Keep cross-file assignments accessible to their consumers. Choose a value that describes the game, including a sequence, a variant or an optional identity. Preserve accepted-only writes, silent collection, explicit clearing and separate task keys. Respect the Phase 1 equal-time table and Phase 2 callback contracts. Require a reproducible counterexample and a failing test to reopen a convention. These exercises measure edits and behavior. They do not measure a new contributor's learning time.

### 4. Migrate the complete registry

Batch by execution behavior. Start with simple calls and timeline-only content, then grouped responses, stateful collectors, scheduled mechanics and multi-file fights. Count pilot encounters once. Automate mechanical changes only after inspecting representative matches. Review gameplay choices by hand and keep translations, settings identifiers and timelines with their content.

For each batch, load every affected definition, run targeted tests and compare all available traces. Keep the migration status separate from recording coverage. An encounter without a recording needs a deterministic scenario with independent expected behavior. Mark live coverage as unknown. Reconcile the ledger with the current registry after each batch.

**Exit** — Every registered ID loads and runs on the candidate. All routes resolve. Each ID has an executed scenario, and the candidate runs without a per-encounter fallback.

#### Registry migration results

All 201 registrations can now run on the planned executor. The selected engine constructs its own store during session initialization, including sessions used for chat subscriptions. The candidate compiles the existing declarations without per-ID adapters. Phase 4 retained the reference as the default during comparison.

The [migration ledger](../tests/fixtures/engine-reference.tsv) covers 230 encounter-zone pairs in 171 zones. The [batch classifier](../tests/rescript/encounters/RegistryCases.res) assigns each ID once. Timeline-only definitions have no log handlers. For the remaining definitions, a directory with multiple ReScript sources takes precedence, followed by task, delay or query declarations, state or collection, and grouped handlers or match alternatives. This grouping organizes verification and never selects an executor.

| Batch                 | Registrations | Zone bindings |
| --------------------- | ------------: | ------------: |
| Simple calls          |            23 |            37 |
| Timeline only         |             4 |             4 |
| Grouped responses     |            17 |            26 |
| Stateful collectors   |            23 |            23 |
| Scheduled mechanics   |            72 |            78 |
| Multi-file encounters |            62 |            62 |

The [migration suite](../tests/rescript/encounters/RegistryCoverage_test.res) checks exact ID coverage including duplicates. Its [runner](../tests/rescript/encounters/RegistryProbe.res) enters each territory with the complete registry, supplies a player and a combat transition, exercises a mechanic, advances time and sends a wipe. A direct session consumes the same prepared inputs with matching territory and invocation offset. Each step checks timeline activity, content errors and the ordered checkpoint. The fixtures also check the expected gameplay result independently.

The expected outcomes are supplied by the fixtures in [Dawntrail](../tests/rescript/encounters/DawntrailProbes.res), [Endwalker](../tests/rescript/encounters/EndwalkerProbes.res), [raids](../tests/rescript/encounters/RaidProbes.res), [trials](../tests/rescript/encounters/TrialProbes.res) and the remaining registry cases. They are independent of the compared outputs.

- 196 IDs check the ordered message keys and logical delivery times after routing, filtered by content ID. Necron Extreme uses the five-second Fear of Death cast so the raidwide and hand bait are distinct. Suzaku Unreal checks both raidwide IDs.
- North Horn checks the critical encounter selected by a director event.
- R7N, Arkveld, Arkveld Extreme and Zelenia check entry into fight/main and shutdown on wipe. This covers timeline lifecycle only.

The ledger records partial synthetic coverage. A passing row covers its probe, not every mechanic or branch. The separate [recording comparison](#phase-5-evidence) covers the filtered Zeromus Extreme stream described in Phase 2. No other recording coverage follows from this suite. See the [Windows verification scope](#verification-and-rollback).

Run `bun run test --run EngineReference_test RegistryCoverage_test` before accepting a ledger update. Review any change to expected outcomes against the encounter tests and timeline.

### 5. Verify behavior and cost

Compare at the first divergent input. Align by logical encounter, occurrence, rule purpose and output identity. Preserve event order and multiplicity. Where storage layouts differ, compare named facts such as assigned direction, pending deadline and active owner. Keep original traces for investigation. Never sort away a difference in delivery order.

- **Inputs** — Report source rows, accepted observations, rejected rows by reason, missing spans and exercised branches. The [recorded ECS replay](encounter-ecs.md#engine-decision--persistent-actors-in-world) excluded 34,227 rows. Matching its 82 alerts alone cannot establish full coverage.
- **Outputs** — Compare logical time, order, audience, message key and parameters, severity, speech, duration, replacement, withdrawal, queries and failures. Check localized rendering separately.
- **Cost** — Run identical release builds on the same machine with the same recordings, warm-up, retained frames and branch points. Report cold startup, bundle size, throughput, median and p95 step latency, peak and retained memory, seek time and variance. Measure raw ingestion and prepared-input execution separately. Establish tolerances from reference noise before comparing candidates.
- **Integration** — Exercise live input, replay, seek, preview, overlay and host boundaries. Verify persisted settings and externally visible identifiers. Record the actual client, log language and host versions tested. Keep live ACT verification distinct from synthetic and recorded playback.

**Exit** — No unexplained gameplay differences or unreviewed coverage losses. End-to-end throughput and latency meet the reference within the predeclared noise bounds. Investigate memory or startup regressions before rollout. Record unsupported environments and any remaining release blockers.

#### Phase 5 evidence

Both implementations passed the 354-file suite (8,042 tests each). The reference stayed selected during the initial cost review.

**Behavior.** The paired driver advanced both engines on the same prepared input, checking the in-memory projections after each step. Across 201 encounter IDs, 5,339 encounter tests produced 43,457 paired driver steps (36,599 English, 1,868 Korean and 4,990 with unknown log language). The ordered traces matched, including 7,508 alerts, 124 changes (103 emitted, 19 retractions, two updates), 564 position requests, 537 position replies as inputs, two content failures and 26,613 rule trace entries. Counts are totals across independent scenarios. Requests can remain unanswered. Localized text is checked separately by fixture expectations including Byakko Unreal in English and Korean. The Phase 4 probes cover the 230 ID/zone bindings. Neither count implies exhaustive mechanic coverage.

**Recording.** The [pinned English Zeromus Extreme log](encounter-ecs.md#engine-decision--persistent-actors-in-world) identifies FFXIV_64 2023.09.28.0000.0000 and FFXIV_ACT_Plugin 2.6.9.4. Preserve file order, append the placeholder checksum to trailing pipes, and clamp 16,361 regressing timestamps. Of 104,744 rows, 70,517 reached both sessions (70,504 events and 13 ignored inputs). The 34,227 exclusions formed 16,234 contiguous runs. The longest covered rows 46,304–46,430 at one clamped time. The largest first-to-last rejected timestamp span was 1,468 ms at rows 310–311. These are holes in this replay, not estimates of missing game time.

| Exclusion                                          |   Rows |
| -------------------------------------------------- | -----: |
| Missing ownerId (13,863 type 21 and 4,338 type 22) | 18,201 |
| CombatantMemory normalization                      | 15,120 |
| NetworkGauge normalization                         |    884 |
| Player stat field count                            |     15 |
| Missing isACTChanged                               |      7 |

No divergence in owner, shared or local facts, pending work, ordered outputs or rule traces. The log exercised 144 committed resolutions and two guard stops, with 82 alerts over 26 keys. It had no accepted ability or AOE rows, alert changes, queries or failures. Multi-target resolution, cancellation and query behavior rely on synthetic coverage. The shared parser means identical results cannot detect a shared decoding defect.

**Measurement correction at switchover.** The earlier package import of CombatSession bypassed the relative-path Vite alias. The archived candidate benchmark ran PlannedRules through the router but SessionRules in the direct loop. Discard the old direct and whole-process comparisons. The two original raw comparisons remain valid. The corrected release builder checks the direct store and every prepared route against the requested executor. The check failed on the mixed build before the alias fix. The repeat below uses the original reference calibration.

**Cost.** Linux x86-64, Ryzen 7 7840HS, Node 26.15.1, Bun 1.5.0, ReScript 12.3.1. Use production Vite builds and fresh Node processes. Three concurrent reference runs on CPU pairs (2,10), (4,12), (6,14) set each adverse tolerance to 100 × range / median before comparing. Run four waves per comparison, reference/candidate/candidate/reference on the outside pairs and the reverse on the middle pair. Each cell gives median ± sample standard deviation across six runs. The machine was shared. Three calibration runs are a screening threshold with limited precision.

Warm each path with 4,096 inputs, then replay the same accepted rows from a fresh session. Raw includes envelope, parsing, routing and delivery through the registry. Prepared steps one encounter directly. Both retain frames at stride 556. Rate includes collection and timing overhead. Latency times the step alone. Seek uses 32 deterministic forward/backward positions on the raw replay cursor. Heap after forced GC includes both input arrays. Retained is the increase since warm-up with replay frames alive. RSS is the process high-water mark. Initialization covers module loading and preparation of all 201 entries.

| Metric                |        Reference |         Planned |  Change % | Limit % |
| --------------------- | ---------------: | --------------: | --------: | ------: |
| Initialize ms         |   945.89 ± 10.58 |  952.14 ± 21.24 | **+0.66** |    0.54 |
| Peak RSS MiB          |    640.72 ± 0.60 |   641.74 ± 1.44 |     +0.16 |    0.24 |
| Seek median ms        |     55.76 ± 2.45 |    54.57 ± 2.69 |     -2.15 |   13.66 |
| Seek p95 ms           |    141.83 ± 8.24 |   138.15 ± 2.75 |     -2.59 |    3.22 |
| Raw inputs/s          | 4831.48 ± 131.63 | 4860.96 ± 71.06 |     +0.61 |    3.32 |
| Raw median µs         |    202.63 ± 4.78 |   202.05 ± 2.03 |     -0.28 |    1.94 |
| Raw p95 µs            |   390.11 ± 14.47 |   391.58 ± 8.98 |     +0.38 |    4.56 |
| Raw heap MiB          |    262.73 ± 0.03 |   263.35 ± 0.02 | **+0.24** |    0.02 |
| Raw retained MiB      |     10.11 ± 0.02 |    10.05 ± 0.01 |     -0.53 |    0.27 |
| Prepared inputs/s     |  6733.51 ± 45.08 | 6742.18 ± 89.51 |     +0.13 |    4.30 |
| Prepared median µs    |    155.20 ± 0.64 |   154.32 ± 1.26 |     -0.57 |    5.17 |
| Prepared p95 µs       |    300.94 ± 3.55 |   300.42 ± 7.61 |     -0.17 |    6.49 |
| Prepared heap MiB     |    258.90 ± 0.03 |   259.52 ± 0.04 | **+0.24** |    0.04 |
| Prepared retained MiB |      5.61 ± 0.01 |     5.55 ± 0.05 |     -1.14 |    0.11 |

Positive changes are increases. Bold marks an adverse change outside the original calibration. The earlier raw rates changed by +1.81% and +6.43%, with raw p95 changes of −2.69% and −8.06%. The corrected comparison above uses six fresh processes per engine. Treat small differences as noise.

Cold page startup measured the visible Encounter tab in en-US Chromium 160.0.8195.19 with 20 fresh browsers per build after one discarded pair, alternating order. Reference against itself took 207.80 ± 12.91 and 207.95 ± 3.61 ms. At switchover the reference and planned builds took 192.90 ± 3.46 and 193.75 ± 5.74 ms (p90 197.0 and 200.5). Total bytes went from 4,942,385 to 4,943,007, gzip from 2,070,625 to 2,070,896. Browser startup and size are descriptive.

**Decision.** Both raw and prepared throughput and latency stayed within bounds. Node initialization increased by 6.25 ms, exceeding the screening threshold by 0.12 percentage points. Initialization includes compiling all 201 encounters once. The difference is smaller than the within-build SD and the browser median changed by 0.85 ms. The additional heap persisted. With the other session fields retained, releasing only the initial rule stores recovered 0.044 MiB for the reference and 0.725 MiB for the planned engine. The compiled handlers and owners live with those stores. Replay retention decreased slightly in both paths. Accept the observed startup and registry costs for the default switch and keep the live gate for deletion.

**Integration.** Candidate Chromium tests passed 158 cases including live-style overlay input, replay inspection, seeking, settings persistence, previews and translated UI. Host checks passed with .NET SDK 11.0.101 on Linux, including packet capture replay, enemy memory, target withdrawal/recovery and combat flags. After the switch, only the reference packet replay needs a Bun preload. ACT build and formatting passed. No live Windows ACT, WebView or game client session was exercised. Newer recordings are useful for parser compatibility. The live host check remains open.

**Historical reproduction.** Use the exact pre-removal checkout for paired test traces, the filtered Zeromus comparison and the two-build cost experiment. Its Phase 5 procedure applies inside that checkout only. The optional environment switches and comparison scripts were retired from the application checkout. Keep the scratch directory and recordings private.

```sh
export CACTBOT_SOURCE="$PWD/.cache/endwalker/cactbot-e79ea7f"
export OUT="$(mktemp -d)"
git worktree add --detach "$OUT/baseline" 0d3eb331c7e65a857e24c1695fd4ea00d4d5b256
(
  cd "$OUT/baseline"
  bun install --frozen-lockfile
  bun run check
  RANGBOT_ENGINE=reference node docs/experiments/log-world/release.mjs
)
bun run check
node docs/experiments/log-world/release.mjs
```

The resulting reference and current bundles can be compared without adding the reference source to the application. For the original paired suite and cost commands, read `$OUT/baseline/docs/engine-replacement.md` and run its reproduction block from the baseline directory with a separate output directory.

#### Additional routed ACT recordings

The [R12S attachment to cactbot issue 958](https://github.com/OverlayPlugin/cactbot/issues/958) was recorded on 2026-01-17 with Chinese FFXIV_64 2025.12.23.0000.0000 and plugin 2.7.5.0. SHA-256 of the [original attachment](https://github.com/user-attachments/files/24692584/20260117_200626.232_9m.log) is `0771eac7e446c6f8a9c8d1176d7d4e768ff84ff38de10ea8a603005c2a88f985`. Use unknown language and preserve source names verbatim. This sample does not establish current-build or Chinese localization support.

Of 38,258 rows, 266 type 31 rows had four empty gauge fields and failed normalization on both sides. Of the remaining 37,992 inputs, 249 preceded routing and 37,743 selected R12S. The two release builds agreed on parsing, route, action observations, shared state, owners and ordered outputs including 413 rule trace entries and seven alerts. No changes, queries or failures occurred. All 4,177 type 21 and 1,228 type 22 rows parsed. An independent count using raw source ID, ability ID and action sequence (one-based columns 3, 5 and 45) found 179 groups with multiple distinct target IDs (column 7). In all 179, indices in column 46 ran from zero through the count in column 47 minus one, in file order.

The 1,190 multi-target rows yielded 25 groups with exactly one execution observation each and 154 with none. Execution materialization depends on timeline and rule subscriptions. No group produced two observations. No type 21 or 22 row directly emitted a rule trace or alert. Keep the independent synthetic multi-target alert tests and require a recent supported-language capture with a matching rule before claiming end-to-end coverage.

The [short English R8S fixture](https://github.com/xpdota/event-trigger/blob/c9c1896f52f66cf2ba2a893003fbc6d85fc64b2e/triggers/triggers-dt/src/test/resources/m8s_anon_min.log) from client 2025.03.27.0000.0000 and plugin 2.7.3.1 provided a separate routing check. All 251 rows parsed or were ignored, 228 selected R8S, and one eight-target group produced no subscribed execution. Six rule trace entries matched. No alerts occurred.

Run the comparator on a local ACT text file after building both release engines. It clamps regressing timestamps in file order, appends a placeholder for a missing trailing checksum, and omits invalid rows before assigning session sequence numbers. Use one pull per file when interpreting group counts since action identities can recur across resets. Keep original logs outside git.

```sh
LOG=/absolute/path/to/recording.log LOG_LANGUAGE=unknown node docs/experiments/log-world/compare-recording.mjs
```

### 6. Switch over and remove the old path

Switch consumers together after phase 5. Rehearse rollback to the last known-good revision with preserved user data. Verify a single source of alerts, speech and host requests. Run a live smoke test covering entry, a mechanic, reset and a second pull. Keep deletion in a separate commit after the new default is verified.

Remove the old executor, temporary switches, dual-run adapters and superseded declarations. Retain independent regression fixtures and the evidence needed to reproduce comparisons against the pinned reference. Update [authoring guidance](content-authoring.md), engine documentation and examples. Verify a clean checkout without prototype patches or local caches.

**Exit** — One production execution path remains. The full registry, test suite, browser build, applicable host checks and live smoke test pass on that path. Any unverified release gate stays open.

#### Verification and rollback

The user confirmed that the Windows package from `0d3eb331` worked. A possible OverlayPlugin conflict was reported separately. Its cause is unknown. The report did not enumerate individual smoke steps or client versions. The automated checks cover entry, a mechanic, wipe, second pull, ordered speech and host requests. The post-removal build still needs independent Windows verification.

[CombatSession](../src/engine/session/CombatSession.res) owns observation, timeline advancement and delivery. [PlannedRules](../src/engine/plan/PlannedRules.res) executes the compiled plan. There is one persistent instance store and no runtime or build selector. Registry probes still compare routed and direct execution against independent expectations. The four duplicate pilot comparisons and the adapter-selection test were retired.

A fresh checkout of `bf6bc182` passed the browser build, 8,037 tests across 354 files, 158 Chromium cases and the host packet replay. The .NET and ACT checks passed on Linux. Comparing the removed executor from `0d3eb331` with the single-path build reproduced the same ordered alerts and traces on 70,517 accepted Zeromus inputs and 37,992 R12S inputs. The same 34,227 and 266 rows respectively remained excluded. R12S had 25 multi-target groups with one execution each and none with more than one. No position requests or failures occurred in those recordings.

To roll back, close ACT, back up the WebView2 profile and follow the [upgrade procedure](windows-act-plugin.md#upgrades-settings-and-rollback). Use the tested `0d3eb331` package for the prior planned build or `5a3deffe` for the last reference default. In an isolated Chromium profile the pinned release, planned default, reference build, pinned release and planned default retained the same serialized settings, including hidden Timeline and R12S Replication 2 set to DN.

## Existing verification entry points

Run from the repository root with the project's reference assets configured. Record tool versions, commands and fixture identifiers alongside each result.

| Command                                                      | Scope                                                         |
| ------------------------------------------------------------ | ------------------------------------------------------------- |
| `bun run check`                                              | ReScript build, format verification and project checks        |
| `bun run test:content`                                       | Encounter, content, timeline and selected session contracts   |
| `bun run test --run`                                         | Full suite, including tests outside the content subset        |
| `bun run build`                                              | Browser bundle                                                |
| `bun run measure:session <capture-path>`                     | Existing ordered-session measurement on a local capture       |
| `bun run measure:startup <baseline-dist> <precompiled-dist>` | Existing content startup comparison                           |
| `bun run check:dotnet` and `bun run check:act`               | Host and ACT build and formatting checks on supported systems |

Run the [reference checks](#reproducing-the-reference) before comparing candidates and after each migration batch.
