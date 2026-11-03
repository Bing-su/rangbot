# Structured timeline runtime

`src/engine/timeline/timeline-runtime.ts` is a portable, immutable executor for documents returned by `timelineDocument.read`. The shared session accepts an opt-in structured source and uses this executor for host input and ordered replay.

| Boundary                     | Contract                                                                                                                                                                                                                                                                                                |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `create(document, bindings)` | Accept a structurally validated document; return an idle, frozen frame. Retain the complete structured document.                                                                                                                                                                                        |
| `step(frame, input)`         | Validate external input with Zod; reject nonfinite, negative or regressing time. No timers, host queries, rendering or game-state inference.                                                                                                                                                            |
| Advance input                | `{ kind: "advance", atMs, signals: [{ kind, fields }] }`; exact string fields come from the caller's verified input profile. An empty signal array advances time.                                                                                                                                       |
| Same original timestamp      | Supply observations in received order in one advance input. All control and synchronization runs before equal-time cues. Never group distinct times because they round to the same tenth.                                                                                                               |
| Source ownership             | The ordered input adapter enforces source identity and contiguous receive order. This clock executor does not independently subscribe to or identify a source.                                                                                                                                          |
| Reset / loss                 | Pass an input with `kind: "reset"` or `kind: "sourceLost"` and `atMs`. Clear all scopes and pending occurrences; wait for a new start observation.                                                                                                                                                      |
| Time                         | Preserve observation milliseconds. Window comparisons round relative clock time to the nearest 100 ms, ties upward. Earlier deadlines run before observations; equal-time deadlines run afterward.                                                                                                      |
| Identity                     | Cue IDs include pull generation, scope entry, loop iteration and event ID. Repeated start is ignored during a fight. Processed events and completed iterations cannot replay after backward synchronization.                                                                                            |
| Results                      | Each frame exposes only this step's cues, diagnostics, a root-clear flag and cancelled scopes with their logical cancellation times, alongside current execution state. Cue timestamps distinguish predicted due time from logical delivery time. Sparse ticks visit earlier deadlines chronologically. |
| Work limit                   | An advance permits 10,000 deadline/iteration transitions. Larger intervals throw without changing the previous frame; replay callers must split the interval.                                                                                                                                           |

| Implemented                                                                           | Remaining                                                   |
| ------------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| Lifecycle priority, fight/phase clocks, phase windows and ambiguity                   | Representative candidate migration and richer actor inputs  |
| Literal/whole-field regex matching and inclusive sync windows                         | General authored hooks and typed host queries               |
| Forward skips, backward deduplication and scoped occurrence identities                | Measured wait semantics and candidate migration             |
| Branch/merge origins, latest-prior prerequisites and unresolved choices               | Windows/game conformance and cross-engine regex equivalence |
| Repeating scoped clocks, early exits, parent cancellation and concurrency diagnostics | Real input evidence for supported encounters                |

Branches support half-open selection windows, unresolved closure, shared-clock option/merge origins, latest-prior prerequisites and scope cancellation. Choices survive boss completion and phase re-entry, but reset with the fight. Zero-offset events activated at 1051 ms run after all signals in that batch even when their rounded marker is 1100 ms.

A phase-local sequence starts at the raw timestamp of a matching `on` signal. One observation can start multiple sequences, once per sequence, unless phase or fight lifecycle control consumes it. Each execution gets its own clock and occurrence IDs. A new match replaces its previous schedule, and the same signal cannot also synchronize that execution. Sequence syncs compete with other eligible syncs under the normal ambiguity rules. Once all its events have been processed the sequence stops listening for sync. Phase closure cancels its outstanding work.

Loops watch exits before starting. Each iteration owns an independent clock; corrections move later iteration origins without moving the parent phase or its exit windows. Parent-clock corrections move waiting loops but preserve running iteration origins. Missing finite exit windows report unresolved without manufacturing an exit. A second simultaneous body is blocked in document order and reported as a violation. Completed body scopes are removed; branch history remains until fight reset.

| Verification                                          | Evidence                                                                                                                    |
| ----------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| `src/engine/timeline/timeline-runtime.test.ts`        | Lifecycle, phase transitions, synchronization, input validation and cancellation                                            |
| `src/engine/timeline/timeline-branch-runtime.test.ts` | Selection, merging, prerequisites, precision and ambiguous control                                                          |
| `src/engine/timeline/timeline-loop-runtime.test.ts`   | Published synthetic trace, sparse advancement, iteration correction, missing evidence, early exit, concurrency and rollback |

Run `bun run test run src/engine/timeline/timeline-runtime.test.ts src/engine/timeline/timeline-branch-runtime.test.ts src/engine/timeline/timeline-loop-runtime.test.ts`. Fictional signals establish portable execution rules, not real encounter support.

## Cue scheduling and display

Pass the scheduling fields from authored trigger bindings to `create`: `{ id, beforeMs, on: { eventId, kind: "timelineCue" } }`. Both `eventId` and `kind` accept a scalar or nonempty array. Extract these fields explicitly from the published example; alert/resolver objects belong to the trigger executor and are rejected by the clock scheduler. The plan rejects duplicate binding IDs, unknown event IDs (including inactive alternatives), invalid values, and lead points before the event's owning scope can exist.

Every occurrence emits its base event cue and each explicitly bound lead cue independently. Cues carry `bindingId`, `beforeMs`, `eventDueMs`, `dueMs`, `atMs`, `scopeId` and `occurrenceId`. Consumers dispatch a warning only for the matching binding; the base cue does not fire every warning again. Forward correction skips crossed pending lead points, backward correction cannot repeat them, and phase/merge/loop closure cancels them with their scope.

`upcoming(frame, limit)` projects currently active scopes without changing execution. Hidden rows are omitted; predicted duration remains a display interval. It does not generate speculative branch choices or future loop scopes. All definitions remain available through `timelinePlan.definitions` for static authoring checks. The cue tests also cover the published binding fragment, display duration, cancellation and option-owned loop traversal.

## Selected parser profile

Execution identity: shared typed events retain `Ability` (21 / ActionEffect) and `NetworkAOEAbility` (22 / AOEActionEffect) separately. The KDL `Ability` matcher intentionally accepts both at target index zero, matching the pinned cactbot helper's existing behavior. This is an explicit matching alias, not a reinterpretation of the source records as a new game-action category. See the [identity mapping](input-inventory.md#execution-record-identity).

`timelineInput.observation` maps validated events from the existing shared ACT parser. It preserves names and text literally, uppercases hexadecimal identifiers while retaining padding, and maps only target index zero of an action to shared timeline control. It returns no invented observations for party or unavailable actor-state events. The owning session handles zone/reset/loss separately and preserves receive order on source-local elapsed time. Explicit normalized recordings retain their declared signal groups.

| Timeline signal                              | Available fields                                                                                                             |
| -------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `StartsUsing`, `Ability`, `Tether`           | `id`, `sourceId`, `source`, `targetId`, `target`                                                                             |
| `WasDefeated`                                | `sourceId`, `source`, `targetId`, `target` (the defeated actor)                                                              |
| `NetworkCancelAbility` (line 23)             | `id`, `name`, `reason`, `source`, and `sourceId`                                                                             |
| `InCombat`                                   | `inACTCombat`, `inGameCombat`, each as `0` or `1`. Only numbered line 260 also carries `isACTChanged` and `isGameChanged`.   |
| `ActorControl` (Director line 33)            | `instance`, `command`, `data0`, `data1`, `data2`, `data3` as hexadecimal strings                                             |
| `ActorControlExtra`, `ActorControlSelfExtra` | `id`, `category`, `param1`–`param4` as uppercase hexadecimal. Only the self record carries `param5` and `param6`.            |
| `ChangeZone`                                 | `id` (uppercase hexadecimal), `name`                                                                                         |
| `MapEffect` (line 257)                       | `flags`, `location`, and `instance` when present, as uppercase hexadecimal                                                   |
| `NpcYell` (line 266)                         | `npcId`, `npcNameId`, `npcYellId` as uppercase hexadecimal                                                                   |
| `BattleTalk2` (line 267)                     | `instance`, `npcId`, `npcNameId`, and `instanceContentTextId` as uppercase hexadecimal. `displayMs` is decimal milliseconds. |
| `Countdown`, `CountdownCancel`               | `id`, `worldId`, `name`. Countdown also carries decimal `countdownTime` in seconds and hexadecimal `result`.                 |
| `HeadMarker`                                 | `id`, `targetId`, `target`                                                                                                   |
| `GameLog`                                    | `code`, `line`                                                                                                               |

`timelineInput.inspect(document)` walks every lifecycle, phase, alternative, merge, loop, exit and event-sync requirement. It reports unsupported kinds and fields rather than treating them as absent predicates. Exact literal GameLog subscriptions use the same bounded schema as the current host filter; regex, missing/unbounded chat requirements and excessive subscription lists remain unsupported. Any diagnostic suppresses the entire generated subscription list. An empty diagnostic list describes parser/profile capability only, not verified transport, region, lifecycle or game support.

## Regression boundaries

Status profile update (2026-11-03): `GainsEffect` and `LosesEffect` map `effectId`, `sourceId`, `source`, `targetId`, `target` and `count`. Hexadecimal identifiers/parameters normalize to uppercase; names remain literal. Numeric duration and HP predicates are not exposed by this string-field profile. Gain duration/HP remain available in the shared typed event, while removal's opaque fields acquire no inferred meanings. Synthetic status controls establish parser/session behavior, not complete effect state or live transport support.

| Reproduced boundary                                               | Required result                                                                                                         |
| ----------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| Wipe and restart in one timestamp group                           | Old root cancellation and new root cues have different scope IDs.                                                       |
| Option-owned `start=0` loop selected at 1049 / 1051 ms            | First zero cue runs at the selection observation; subsequent iteration uses the rounded shared origin (2000 / 2100 ms). |
| Selection and parent backward sync at the same original timestamp | Process the parent correction before starting the new loop; do not leak a zero cue at the obsolete origin.              |
| Predicted event time outside JavaScript's safe numeric range      | Throw without mutating the previous frame.                                                                              |

## Shared session and host integration

| Boundary               | Implemented behavior                                                                                                                                                                                                                                                                                                                                                   |
| ---------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Encounter definition   | Provide either legacy `entries` or structured KDL text in `timeline`, plus `zoneId`. Mixed formats and legacy clock controls are rejected.                                                                                                                                                                                                                             |
| Fixed timeline alerts  | Existing `timelineTriggers` bind `entryId`, `beforeMs`, optional `delayMs`, message/severity/display/sound/speech and duration to scoped occurrences. Measured waits and legacy direct-trigger families are rejected for structured definitions until their executor is integrated.                                                                                    |
| Registration           | Validate every signal and inactive alternative against the selected parser profile before routing or subscribing. Exact GameLog rules join the host's deduplicated bounded subscription list.                                                                                                                                                                          |
| Clock/order            | Live and `replay.runOrdered` use one transaction per received source record, on source-local monotonic `elapsedMs`. Original log timestamps/text remain parser data; they do not supply a guessed date or reorder the received stream.                                                                                                                                 |
| Equal timestamps       | Separate source records, including ticks, remain separate transactions even with equal elapsed milliseconds. A later record cannot retract an already delivered cue. Explicit normalized batches passed directly to `timelineRuntime.step` retain their all-signals-before-cues behavior. These two input boundaries do not establish btimeline recording equivalence. |
| Delay and cancellation | Retain scope/occurrence identity with pending alerts. Compare logical delivery deadlines against cancellation times; closure wins at equal time. Earlier logical deliveries survive a later phase/iteration closure in a sparse tick. A root clear drops old-pull output.                                                                                              |
| Lifecycle              | Explicit reset, loss, source gap, changed territory or invalidated player clears structured work. A same-territory notification is available as ChangeZone. An authored zone-exit can clear the timeline on that notification.                                                                                                                                         |
| Diagnostics            | Ambiguous control/sync and concurrent-loop violations fail the live session closed. Unresolved choices and skipped predictions appear as localized warnings, without raw names or log values.                                                                                                                                                                          |
| Display/catalogs       | `session.upcoming` projects active structured scopes. Authoring verification checks labels in inactive alternatives and loop exits as well as all bound alert/speech keys.                                                                                                                                                                                             |

`src/engine/timeline/timeline-session.test.ts` exercises this path through the real ordered adapter and encounter router. The browser fixture mounts the production app with fictional exact echoes and verifies subscription, live rows, delayed alerts, cancellation, localization and incomplete-evidence diagnostics. Windows/ACT and real-game behavior remain separate validation gates.

The unmodified Sandoria KDL from btimeline `39f6308` was checked through the ordered session with synthetic ACT display records. An Omega `ActionEffect` (`AD2B`) entered the duo phase. A `Death` record selected the surviving boss, then its `StartsCasting` record started the forecast. A second `Death` record closed the survivor phase before the forecast was due.

| Survivor | Starting cast | Forecast ID                        | Delay | Survivor defeat    |
| -------- | ------------- | ---------------------------------- | ----- | ------------------ |
| Ultima   | `AD09`        | `ultima-solo-mana-screen`          | 3.0 s | Forecast cancelled |
| Ultima   | `AD08`        | `ultima-solo-energy-orb`           | 3.0 s | Forecast cancelled |
| Omega    | `AD23`        | `omega-solo-trajectory-projection` | 3.5 s | Forecast cancelled |

This check covers the two survivor transitions and the three sequence forecasts. Full encounter timing and live signal availability require recorded or live ACT evidence.

If the host loses access to the game combat flag after a successful read, it emits `combatStateUnavailable` once. The session drops the cached combat observation and keeps the timeline running. The next readable pair of flags is published as a fresh line 260.
