# Replacing the encounter engine

**Status** — Phase 1 selected persistent occurrence records and an explicit schedule. Phase 2 starts with ordered observations and World views. The current engine remains the reference and the only production path. The starting revision is `d195426c`. The [ECS experiments](encounter-ecs.md) include scratch patches. Their test totals describe those builds.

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

Use [CombatSession](../src/engine/session/CombatSession.res), [SessionRules](../src/engine/session/SessionRules.res) and [RuleTransition](../src/engine/session/RuleTransition.res) to derive executable examples. These are observable constraints on the new implementation.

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

Only three encounters have mechanic inputs in this first ledger. The other 198 have entry coverage. No candidate parity or live coverage is implied. When the candidate changes storage, project both implementations to the same named gameplay facts before comparing them. Keep strict structural checks for repeated runs of the same implementation. Compare independent parser results and rejected input counts separately during migration.

### 1. Choose the architecture

Implement the smallest comparable A, B and C trials that cover an R12S assignment, a repeatable counter with a scheduled clear, and a retained branch. Include a group whose second handler receives the first event. Test direct locals and record-only ordinary responses. Compare declaration edits and runtime measurements. Document the chosen representation, rejected alternatives, ownership rules and equal-time table before widening the migration.

**Exit** — Select one implementation for the full engine. Every disputed behavior has a checked example or a named unresolved decision. Archive or remove the other prototypes.

#### Decision and equal-time requirements

The [five storage trials](encounter-ecs.md#phase-1--where-does-entity-storage-pay-for-itself) select C with Belt.Map.String for the first integration. Carry the mechanic definition and its lazy factory through compilation. A scope instance, definition and optional authored key address the value. The session manages lifetime, suppression, task competition and outputs. Only the observation layer updates actor evidence. Existing ReScript declarations remain the starting point.

| Boundary                                               | Required behavior                                                                                                | Evidence                                                                                                                           |
| ------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| Work due before an input                               | Use the previous World and eligible owners. Drain successive crossed deadlines.                                  | Existing session tests and the Byakko and R12S branches                                                                            |
| Log at a deadline, followed by a tick at the same time | The log can read the old value. The tick settles surviving equal-time work.                                      | Two-key ownership probe with a read at 50 ms                                                                                       |
| Owner closes or cancellation arrives at the deadline   | Drop the old work. Same-input admissions belong to the new invocation.                                           | Existing cancellation and query lifecycle tests                                                                                    |
| Reply at the request deadline                          | Accept a still-active request. A reply one millisecond later cannot revive it.                                   | Existing query lifecycle tests                                                                                                     |
| Timeline cue and task at the same instant              | Preserve the tested loop scope and keyed cue ordering.                                                           | Existing position query and timeline tests                                                                                         |
| Multiple matching handlers                             | Maintain source order and visibility of earlier committed writes. Preserve the existing task order for due work. | Existing [session execution](../src/engine/session/SessionRules.res) and [task comparator](../src/engine/session/RuleSchedule.res) |

The trial uses a small subset of these boundaries. Port the remaining contract tests before replacing their execution paths. Keep the direct record model unless a concrete counterexample or a measured workload warrants a revision.

### 2. Build the independent engine

Deliver in dependency order. Keep the old implementation callable from the comparison harness. The candidate must execute its own transitions.

1. Normalize ordered input and build immutable World views. Reuse verified actor storage. Check parser output, target rows, execution identity and query results independently.
2. Compile typed observations and ordered mechanic definitions. Derive storage contracts from owners. Validate hand-written groups, ordinary triggers, ambiguous ownership and invalid completions.
3. Implement the instance store, shared fight state and sequential admission, collection and decision. Preserve independent suppression and task identity.
4. Add scheduling, timeline synchronization, cancellation, round and phase cleanup, retries and position replies. Verify atomic replacement and same-time cases.
5. Connect presentation effects, localization, replay, seek, preview and a live-input adapter. Run a complete fight through each applicable path. During comparison only one engine may send external requests or user-visible alerts.

**Exit** — A full encounter runs from zone entry through reset and a second pull without calling the old rule executor. A retained frame can branch independently. The candidate has no dependency on the Windows host for combat decisions.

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

### 4. Migrate the complete registry

Batch by execution behavior. Start with simple calls and timeline-only content, then grouped responses, stateful collectors, scheduled mechanics and multi-file fights. Count pilot encounters once. Automate mechanical changes only after inspecting representative matches. Review gameplay choices by hand and keep translations, settings identifiers and timelines with their content.

For each batch, load every affected definition, run targeted tests and compare all available traces. Keep the migration status separate from recording coverage. An encounter without a recording needs a deterministic scenario with independent expected behavior. Mark live coverage as unknown. Reconcile the ledger with the current registry after each batch.

**Exit** — Every registered ID loads and runs on the candidate. All routes resolve. Each ID has an executed scenario, and the candidate runs without a per-encounter fallback.

### 5. Verify behavior and cost

Compare at the first divergent input. Align by logical encounter, occurrence, rule purpose and output identity. Preserve event order and multiplicity. Where storage layouts differ, compare named facts such as assigned direction, pending deadline and active owner. Keep original traces for investigation. Never sort away a difference in delivery order.

- **Inputs** — Report source rows, accepted observations, rejected rows by reason, missing spans and exercised branches. The [recorded ECS replay](encounter-ecs.md#engine-decision--persistent-actors-in-world) excluded 34,227 rows. Matching its 82 alerts alone cannot establish full coverage.
- **Outputs** — Compare logical time, order, audience, message key and parameters, severity, speech, duration, replacement, withdrawal, queries and failures. Check localized rendering separately.
- **Cost** — Run identical release builds on the same machine with the same recordings, warm-up, retained frames and branch points. Report cold startup, bundle size, throughput, median and p95 step latency, peak and retained memory, seek time and variance. Measure raw ingestion and prepared-input execution separately. Establish tolerances from reference noise before comparing candidates.
- **Integration** — Exercise live input, replay, seek, preview, overlay and host boundaries. Verify persisted settings and externally visible identifiers. Record the actual client, log language and host versions tested. Keep live ACT verification distinct from synthetic and recorded playback.

**Exit** — No unexplained gameplay differences or unreviewed coverage losses. End-to-end throughput and latency meet the reference within the predeclared noise bounds. Investigate memory or startup regressions before rollout. Record unsupported environments and any remaining release blockers.

### 6. Switch over and remove the old path

Switch consumers together after phase 5. Rehearse rollback to the last known-good revision with preserved user data. Verify a single source of alerts, speech and host requests. Run a live smoke test covering entry, a mechanic, reset and a second pull. Keep deletion in a separate commit after the new default is verified.

Remove the old executor, temporary switches, dual-run adapters and superseded declarations. Retain independent regression fixtures and the evidence needed to reproduce comparisons against the pinned reference. Update [authoring guidance](content-authoring.md), engine documentation and examples. Verify a clean checkout without prototype patches or local caches.

**Exit** — One production execution path remains. The full registry, test suite, browser build, applicable host checks and live smoke test pass on that path. Any unverified release gate stays open.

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
