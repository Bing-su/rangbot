# Trigger authoring design

Status: **proposal for review**, 2026-11-02; not an exported interface or a production-engine migration. The execution direction in [the architecture decision](ultimate-architecture-decision.md) remains selected. This document makes the author-facing shape and previously unresolved timing choices concrete. The code below is proposed TypeScript notation; the named types and new fields do not exist yet.

The [complex trigger contract](trigger-execution-contract.md) refines this proposal for demanding fights: uniform scalar/array matching, explicit message variables, condition/preRun/resolve/postRun stages, parallel state, replaceable keyed decisions and typed request continuations. It defines the revised behavior where this earlier proposal was intentionally limited.

The [three executable mechanic pilots](complex-mechanic-pilots.md) now test the core synchronous/delayed rule shape, typed KDL/message bindings, owned alert updates/retraction, causal traces and assignment invariants. These are offline candidates; use their coverage/limits table rather than treating all notation in this proposal as an exported production API.

The [human-authored interface and cookbook](trigger-authoring-api.md) place rule objects directly in one ordered `triggers` array, with optional hook properties and a standard TypeScript data annotation only when needed. There is no per-trigger variable/export list or staged/build chain. Message helpers still omit empty variable objects and preserve one normalized output contract. The complete source-event catalog remains a schema goal independent of the current log parser.

## Recommendation

Use one rule object, optionally owned by a mechanic with private state for collection and later decisions. Small and complex rules consume the same validated events and return the same semantic effects. Optional hooks lower to named runtime stages; state changes belong to their owning mechanic, not a shared mutable global dictionary. Rules must not become a separate timer engine.

Authors write event matching, actual mechanic state and the decision. The runtime owns ordering, deadlines, instance identities, cancellation, request correlation and replay. Keep ordinary TypeScript for geometry and assignments, KDL for the adopted timeline contract, and TOML for translations and metadata. No new execution-framework dependency is proposed.

| Source evidence                                                                                                                                                                                                                                                                      | What to adopt                                                                                                            | What needs a different implementation here                                                                                                                  |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [cactbot guide](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/docs/RaidbossGuide.md), [P7N collector](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/06-ew/raid/p7n.ts)            | Concise event/response declarations and reusable localized messages; collection and delayed calls are real author needs. | Do not expose shared mutable encounter data, native timers or host promises as the default interface. A collection timeout does not establish completeness. |
| [BossMod components](https://github.com/awgil/ffxiv_bossmod/blob/4707e49c27caabc56a52a21826cc46272c09fbf1/BossMod/BossModule/BossComponent.cs)                                                                                                                                       | Name a mechanic, give it private state and an explicit lifetime.                                                         | Adapt the decomposition to pure transitions, rather than copy mutable callbacks or Dalamud data assumptions.                                                |
| [BigWigs boss module](https://github.com/BigWigsMods/BigWigs/blob/d8a51d2fb631d457276fa22677c5c1d0bce56d68/Core/BossPrototype.lua), [DBM encounter](https://github.com/DeadlyBossMods/DBM-WotLK/blob/71dc6a891b03b59f07ac8f45573b6443d9d2ab4b/DBM-Raids-WoTLK/Coliseum/Anubarak.lua) | Event registration, reusable warnings and module-owned cleanup.                                                          | Replace callback timers and manual phase cleanup with inspectable task data and cancellation scopes. Their WoW inputs are not ACT capabilities.             |
| [Elm effects](https://guide.elm-lang.org/effects/)                                                                                                                                                                                                                                   | Return descriptions of effects; execute I/O outside the transition.                                                      | We still need domain-specific input, scheduling and lifetime contracts; Elm itself does not define those.                                                   |

These are our design inferences from the inspected sources, not claims of equivalent behavior or measured author productivity. [The research note](trigger-authoring-research.md) records the detailed observations and limits.

## Fit to the current repository

Inspection baseline: Rangbot `c568cb6`; the working tree was clean before this design work.

| Owning source                                                                                                        | Already available                                                                                                     | Gap the design must address                                                                                                                                                                                                                        |
| -------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [session.ts](../src/engine/session/session.ts)                                                                       | Pure next-state steps, cast/marker/chat/timeline declarations, pending alerts, flags/counters and reset/loss cleanup. | No general mechanic state or named delayed decision. Cast `resolve` runs at receipt; pending alerts contain that result. The step applies an input before delivering all overdue work, so it does not implement the proposed catch-up order below. |
| [input-adapter.ts](../src/engine/input/input-adapter.ts), [input-protocol.ts](../src/engine/input/input-protocol.ts) | Source identity, contiguous transport sequence, monotonic elapsed time, import filtering and explicit loss.           | General effects/tethers/actor observations and correlated host replies are absent. Local setting changes are not currently a replayed context history.                                                                                             |
| [replay.ts](../src/engine/replay.ts)                                                                                 | Live-session/input-adapter functions also execute fixtures and retain frames.                                         | No full-world reconstruction, checkpoints or replayed general host results. Retaining frames is not proof that every nested object is frozen.                                                                                                      |
| E3N (historical candidate)                                                                                           | Seven cast rules, six marker rules, en/ko text, execution synchronization and synthetic tests.                        | Source IDs for individual rules are implicit; per-event families have separate arrays. Real InCombat/wipe and midfight phase acquisition remain unavailable.                                                                                       |
| [timeline-document.ts](../src/engine/timeline/timeline-document.ts), [timeline contract](timeline-contract.md)       | Adopted structured KDL reader and structural validation.                                                              | No structured execution, phase-entry/iteration identity or canonical timeline-cue inputs. Current flat KDL must not be advertised as the new executor.                                                                                             |
| [content.ts](../src/engine/content.ts), [verify-content.ts](../src/engine/authoring/verify-content.ts)               | Catalog validation, English fallback, literal name aliases, missing-value reporting and parameter-parity checking.    | Common response inheritance and declared input/name-requirement reports remain unimplemented. Reuse these checks rather than introduce inline translated text.                                                                                     |
| [instruction.ts](../src/engine/instruction.ts), presentation                                                         | Validated Canvas instructions, text alternatives, independent audio and display, stale-alert expiry.                  | Actor-relative geometry still requires actual observations and a declared transform; an alert cannot invent a safe position.                                                                                                                       |
| [registration.ts](../src/content/registration.ts), [registry.ts](../src/content/registry.ts)                         | Encounter-local registration, build-time discovery and unique encounter/territory validation.                         | New definitions must eventually be validated through the registry and replay, not just a separate demo loader. External user-file compatibility is not promised.                                                                                   |

Keep the existing encounter directory layout. Do not require a separate file per trigger. Split a mechanic into a sibling file when its state/solver/tests form a useful module. The author's interface should hide runtime machinery; the test seam should remain the same advancement interface used by live input.

## Alternatives considered

| Authoring form                                 | Simple warning                                    | Collection / historical state                                                         | Decision                                                                                              |
| ---------------------------------------------- | ------------------------------------------------- | ------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Extend only the current trigger objects        | Smallest immediate edit.                          | Accumulates flags, special fields and callback-stage conventions in a shared session. | Keep current content working during the pilot, but do not make this the final complex-mechanic model. |
| Require a reducer/state machine for everything | One execution form.                               | Explicit and expressive.                                                              | Use this internally; avoid forcing the full notation onto E3N's static warnings.                      |
| Rules plus mechanic-local reducers             | Short direct alerts; explicit state where needed. | One runtime and effect model, with private mechanic state.                            | **Recommended.** The rule adapter must lower to the same runtime records.                             |
| Async/generator workflow or stream DSL         | Sequential examples can read naturally.           | Needs continuation, cancellation, replay and concurrent-collection semantics.         | Do not introduce before the selected reducer model has been tested against the demanding corpus.      |

## 1. Direct rules

A rule declares `id`, a typed scalar/array `on` matcher, optional `condition` and pre/post hooks, and either a static `alert` or pure `resolve`. The revised pipeline runs condition/preRun at receipt, waits for top-level `delayMs`, then queries/resolves against current permitted state before postRun. Capture event-time data explicitly in preRun when it must survive the wait. See the [stage contract](trigger-execution-contract.md#3-rule-stages-and-hook-context); current session resolvers still run at receipt until migration.

```typescript
// Proposed notation: retain the two distinct warnings from the same Tidal Wave cast.
const waveRules = [
  {
    id: "tidal-wave-look",
    on: { kind: "cast", abilityId: "3FD2", sourceName: "Leviathan" },
    delayMs: 3000,
    alert: { messageKey: "lookForWave", severity: "info" },
  },
  {
    id: "tidal-wave-knockback",
    on: { kind: "cast", abilityId: "3FD2", sourceName: "Leviathan" },
    delayMs: 8000,
    alert: { messageKey: "knockback", severity: "alert" },
  },
] satisfies readonly ProposedRule[];
```

| Field / behavior              | Proposed contract                                                                                                                                                                                                                                                                                     |
| ----------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `id`                          | Nonempty, unique within the encounter. Runtime identity also includes encounter, source/pull generation and triggering input/occurrence. IDs are diagnostic/settings references, not translated text.                                                                                                 |
| `on.kind`                     | Use normalized event kinds, initially the existing `cast`, `ability`, `headMarker`, `gameLog`. Scalar/array kind matching narrows callbacks to the selected event union; use OR clauses for family-specific fields. No casts to a broad untyped event bag.                                            |
| IDs and `sourceName`          | Match IDs in the parser's normalized representation. `sourceName` references the canonical key in `[names]`; the selected log-language aliases are used. Missing known-language aliases do not borrow display fallback. Preserve the explicit experimental `unknown` policy until separately changed. |
| `condition`                   | Pure, boolean, receipt-time eligibility. It cannot collect evidence or consume a mutable flag. Cross-event state belongs in a mechanic.                                                                                                                                                               |
| Dynamic `resolve`             | Receives retained event/capture and current owner/observation/query context at its due stage; returns semantic alerts, unknown/fallback or no output. It must not return a Promise.                                                                                                                   |
| `delayMs` versus `durationMs` | Integer milliseconds. Top-level delay waits before query/resolve; duration controls presentation lifetime. Capture a precomputed output explicitly for receipt-time selection. No countdown is implicitly drawn on an alert.                                                                          |
| Marker target                 | `target: "self"` requires known matching actor identity. An any-target rule can bind target values and optional self wording. Retain current ID-based self tests; never compare display nicknames.                                                                                                    |
| Output multiplicity           | Separate rules can match one event, as above; one computed result may also return an ordered array for genuine concurrent outputs. The runtime supplies distinct output IDs.                                                                                                                          |
| Suppression                   | Separate whole-invocation admission suppression from output-only cooldown as defined in the complex trigger contract. Collection must remain independent of output policy.                                                                                                                            |
| Lifetime                      | Pull by default; an explicitly phase-owned rule is canceled on that phase's exit. Pending output and cooldown state never survive their owning pull.                                                                                                                                                  |

Reuse current message keys, severity values, speech/sound choices, display duration and instruction validation. Do not add a response-helper catalog until actual migrated rules establish recurring meanings. A future `raidwide()` helper must lower to an ordinary semantic alert and declared TOML keys, not hide host calls or conditional state.

## 2. Stateful mechanics

A mechanic declares `id`, `scope`, a `start` matcher, subscribed event matchers, instance correlation, a pure `initial` function and a pure `reduce`. Reducer input is a discriminated union of start, subscribed event, named decision, correlated request result/failure, and relevant lifecycle notification. Reducers return **next private state + effect data**.

The following synthetic example has a verified start signal and exactly two distinct marker targets in its fixture. The fixture contains one occurrence and explicitly supplies only markers belonging to it; this is not a way to infer correlation in live data. Those assumptions are part of that fixture, not an assertion about P7N or a supported live mechanic. No early completion is enabled: contradictory evidence can still arrive before the deadline.

```typescript
// Proposed notation: a start event defines one collection window; a timeout does not create targets.
type PairState = Readonly<{ casterId: string; targets: readonly string[] }>;

const pair = {
  id: "synthetic-target-pair",
  scope: "pull",
  start: { kind: "cast", abilityId: "ABCD" },
  on: [{ kind: "headMarker", markerId: "00A9" }],
  concurrency: "single",
  messages: ["pairTargets", "pairUnknown"],
  initial: (event) => ({ casterId: event.sourceId, targets: [] }),
  reduce: (state, input) => {
    if (input.kind === "start") {
      return {
        state,
        effects: [
          { kind: "schedule", id: "resolve-pair", key: "main", mode: "once", afterMs: 500 },
        ],
      };
    }
    if (input.kind === "event") {
      const target = input.event.targetId;
      return {
        state: { ...state, targets: [...new Set([...state.targets, target])] },
        effects: [],
      };
    }
    if (input.kind === "decision" && input.id === "resolve-pair") {
      if (state.targets.length !== 2) {
        return {
          state,
          effects: [
            {
              kind: "unknown",
              code: "incomplete-or-conflicting-targets",
              fallback: { messageKey: "pairUnknown", severity: "info" },
            },
            { kind: "complete" },
          ],
        };
      }
      return {
        state,
        effects: [
          {
            kind: "alert",
            messageKey: "pairTargets",
            values: { targets: state.targets.join(", ") },
            severity: "alert",
          },
          { kind: "complete" },
        ],
      };
    }
    return { state, effects: [] };
  },
} satisfies ProposedMechanic<PairState>;
```

This intentionally emits supplied actor IDs in a synthetic fixture. Real content would use a pure party/member-description projection with explicit unknown identity and localized formatting. It must not translate log matching through those display names.

| Concern                   | Proposed contract                                                                                                                                                                                                                                                                                                                                                                                              |
| ------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| State                     | Owned by one instance. Store plain immutable data and actor IDs, not live host objects, closures, Promise handles or references to mutable world state. Previous replay frames must retain their values. Immer is available for a complex update; it is not required to author a reducer.                                                                                                                      |
| Start dispatch            | Create initial state from the start event, then deliver `kind: "start"` once to schedule initial work. Do not also deliver that record as a normal subscribed event to the new instance. Existing instances still receive it if explicitly subscribed.                                                                                                                                                         |
| `concurrency: "single"`   | At most one active instance per definition/parent. An identical start with a verified action identity is a duplicate; a different start while active is a correlation error, not an implicit reset. Cancel ambiguous work and report unavailable correlation.                                                                                                                                                  |
| Parallel instances        | Require author-supplied pure start/event keys backed by actual data, with unambiguous event routing. Runtime identity adds parent generation. If a marker has no usable occurrence/caster key, overlapping windows cannot be assigned by guesswork. Do not broadcast it into every instance.                                                                                                                   |
| Successive instances      | Single active ownership is not proof of correlation either: a late marker from finished A can arrive after B starts. Require occurrence/source evidence or a source-grounded bounded-window policy with its documented limitation. Ambiguous facts remain unknown; a matching count of mixed/stale facts cannot prove a valid assignment. The synthetic example does not establish that policy for real input. |
| Collection                | Deduplicate by the fact's semantic key, e.g. target ID within this occurrence, not just transport sequence. Same-key conflicting values remain conflicting evidence; do not silently overwrite to obtain an assignment. Matching expected cardinality alone is not a general completeness proof.                                                                                                               |
| Named decisions           | `schedule` stores ID, due logical time, owning instance and optional plain captured data. The reducer function is looked up from the definition when it executes. It is never stored in the queue as a closure.                                                                                                                                                                                                |
| Task keys and replacement | Multiple keyed decisions can coexist. Pending once mode retains the first deadline; replace mode increments revision and invalidates old continuations. Different actors/waves use distinct keys, with explicit cancellation and stale-result rejection. See the revised task contract.                                                                                                                        |
| Current versus captured   | Reducer state/scheduled data contains explicitly captured facts such as caster ID. A decision's read-only observation view is the view at its logical execution, not a retained mutable reference or later host world.                                                                                                                                                                                         |
| Completion                | `complete` removes state, pending tasks, cooldowns and outstanding requests. Alerts already emitted by successful completion retain their independent display duration.                                                                                                                                                                                                                                        |
| Invalidation              | Parent exit/reset/loss cancels work and retracts that scope's active presentation/audio. It is distinct from successful completion. Late facts do not reopen a completed instance; only a verified new start can.                                                                                                                                                                                              |
| Sharing facts             | Actor observations are shared read-only. Mechanic history stays private. Facts intentionally retained across phases must have a pull-owned lifetime or be explicitly handed off; no global encounter scratch dictionary.                                                                                                                                                                                       |

## 3. Logical time and equal-time order

The input adapter's sequence is receive order, not proof of game-time ordering. Retain original source timestamps for diagnostics; never backdate a late record into a resolved decision. Keep the monotonic session clock separate from corrected KDL phase/loop clocks. Resynchronizing a timeline does not move an event-relative 500ms evidence deadline.

**Recommended transaction for one validated input at time T:**

| Order | Operation                                                                                                                                                                                                                                                                                      |
| ----- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1     | Validate the transport envelope and continuity before executing any work. A known loss/discontinuity invalidates the uncertain interval: cancel pending work and observations instead of replaying decisions through missing input. Reject malformed input without partially committing state. |
| 2     | For continuous input, execute tasks/cues strictly before T in logical due-time order. Each runs with the observations available before this new input; an observation arriving at T cannot affect a decision at T−1.                                                                           |
| 3     | Apply the recorded context snapshot effective for this input, update normalized actor observations, and apply lifecycle/phase/branch decisions. Retain the timeline contract's lifecycle priority. Scope cancellation happens before equal-time work.                                          |
| 4     | Deliver the normalized event and any newly produced timeline signals to eligible rules/mechanics in stable definition order. All see the same shared observations; one mechanic cannot mutate another's state or change its eligibility midway through dispatch.                               |
| 5     | Execute tasks/cues due exactly at T, including zero-delay static alert delivery. Ties use creation ordinal after the timeline executor has applied its control priorities and source-order rules. Commit state/effects atomically.                                                             |

There is **no implicit grouping of all future records with the same millisecond**. An event at T arriving before a tick at T can affect the decision; an event at T arriving after that tick cannot. The journal's sequence makes that distinction reproducible. Promising “all equal-time input before timers” would require an explicit batch-end/watermark contract the current transport does not provide.

Named decisions require positive `afterMs`; use an immediate effect for immediate work. Decisions do not recursively schedule zero-time decisions. If a reducer/contract fails, discard that step's tentative effects/state and let the existing caller fail the live session closed; do not keep a half-updated collector.

| Example journal                                                                      | Required result                                                                                                                                    |
| ------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| Start at 1000; target A at 1200; target B at 1500; decision due 1500                 | B is visible before the equal-time decision in that input's transaction.                                                                           |
| Start at 1000; A at 1200; tick at 1500; B at 1500 with a later sequence              | Decision reports incomplete; B cannot retroactively change the emitted result.                                                                     |
| Start at 1000; next continuous input is a position update at 2000; decision due 1500 | Decision sees the previously observed position. Do not read the 2000 position as if known at 1500.                                                 |
| Explicit reset at 1500, decision due 1500                                            | Scope canceled; no decision output. Older continuous work strictly before reset follows its original logical time, then reset clears presentation. |
| Gap/source loss at 2000 after last known input 1000, decision due 1500               | Do not evaluate through the uncertain interval; cancel and report loss.                                                                            |
| Large continuous tick reaches several decisions                                      | Evaluate them at their deadlines, in order; presentation may skip expired alerts but domain updates still occur.                                   |

These rules intentionally differ from the current flat session's overdue-delivery behavior and from its measured `waitMs` example. They require explicit migration fixtures; changing `delayMs` or `waitMs` silently is not allowed.

## 4. Observation, options and effect contracts

| Interface                       | Required behavior                                                                                                                                                                                                                                                                                                                                                                                                              |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Observation                     | A typed known value with provenance/sample time, or unavailable with a reason. A known empty membership/effect set requires actual coverage evidence; an unobserved field cannot become `false` or zero.                                                                                                                                                                                                                       |
| Freshness                       | A mechanic declares any maximum acceptable age in milliseconds. A last-known position is not the actor's guaranteed position now. Sample-time uncertainty is itself unavailable when the mechanic needs precise time.                                                                                                                                                                                                          |
| Participant sets                | Immediate party, alliance, observed combatants and encounter participants remain separate. The line-11 parser's 24-ID bound is not a world/participant limit.                                                                                                                                                                                                                                                                  |
| Missing or conflicting evidence | Return an `unknown` effect with a stable reason and an optional honest basic warning. No fabricated partner, destination, role, complete collection or phase. Persistent diagnostics contain keys/counts, not raw names/logs.                                                                                                                                                                                                  |
| External requests               | Return a typed request effect with ID, registered query and positive timeoutMs. A host adapter returns a validated ordered result/failure carrying source generation, pull generation, mechanic instance and request ID. Validate correlation before updating any observations. Timeout is a scheduler-owned failure input; a result after timeout or scope termination cannot revive the request or update a new instance.    |
| Unsupported capabilities        | A declaration lists required event families/fields, name rules and requests. Registration/authoring reports show unsupported requirements. Offline examples may be inspected, but missing input cannot be replaced by unrelated ACT state.                                                                                                                                                                                     |
| Context history                 | Record the initial parser/options context and the context effective for subsequent accepted inputs. The adapter can attach a changed snapshot to the next input without consuming a host transport sequence. Catch-up work strictly before that input uses the previous context. Replay must read the recorded context, never the current UI's settings. This is a replay-interface extension, not an existing protocol field. |
| Strategy settings               | Validate external options with Zod. Capture a mechanic's strategy selection on instance start, so an edit does not change an assignment midway through collection. New instances use the new selection. Simple rules read receipt-time options.                                                                                                                                                                                |
| Languages                       | UI/content selection is presentation-only. Log-language changes affect subsequent matching through the recorded context. An already captured output is not rematched; its message key can be rendered in a newly selected content language.                                                                                                                                                                                    |
| Catalog references              | Static alerts expose their keys directly; dynamic rules/mechanics declare every possible message/speech/fallback key. Reuse current missing-key, fallback and parameter-parity checks. Common inheritance is a separate follow-up, not implied by this design.                                                                                                                                                                 |
| Images/Canvas                   | Reuse validated instructions with an explicit reference frame and a translated text equivalent. Rendering or image-load failure cannot change the mechanic's state or advance a timeline.                                                                                                                                                                                                                                      |
| Presentation/replay             | Emit stable output IDs and logical due times. Display/audio controls cannot suppress collection, counters or decisions. Historical replay/seek rebuilds semantic state without replaying old audio or sending live requests.                                                                                                                                                                                                   |

Effects include alerts, keyed scheduling/replacement/cancellation, completion, unknown results and typed requests/facts/child-lifetime commands where the complex contract defines ownership. Host requests still require real adapters and fixtures. Parent cancellation is runtime-owned; arbitrary execute-function effects and untracked rule-to-rule mutation remain excluded.

## 5. Timeline and lifetime ownership

The [timeline authoring design](timeline-authoring-design.md) develops the KDL file layout, clock origins, signal profile, catalog bindings and occurrence/cue ownership together. Its [synthetic example bundle](examples/timeline-authoring/timeline.kdl) is parsed and cross-reference checked; the structured executor and proposed TypeScript bridge remain unimplemented.

| Concern                        | Proposed integration with the adopted KDL contract                                                                                                                                                                                                                                                                                                                                                                                 |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Author reference               | TypeScript names a stable KDL event ID and optional `beforeMs` cue. Do not match translated labels or screen rows.                                                                                                                                                                                                                                                                                                                 |
| State-driving cue              | The structured timeline executor emits a canonical cue consumed by rules/mechanics, even with no renderer attached. Each cue has an occurrence identity, not just a label.                                                                                                                                                                                                                                                         |
| Occurrence identity            | Includes pull generation, phase-entry generation, loop iteration and selected/merged/exited scope path as applicable, plus event-definition ID. Re-entering a phase is a new occurrence.                                                                                                                                                                                                                                           |
| Re-crossing                    | A backward correction cannot refire an already processed cue in the same occurrence. A new loop iteration can fire the same definition again.                                                                                                                                                                                                                                                                                      |
| Forward correction             | Mark intervening unprocessed cues skipped; do not synthesize old alerts or missing collector facts. Exactly-at-destination cues run after the controlling input.                                                                                                                                                                                                                                                                   |
| Scope activation and lead time | A cue cannot execute before its owning phase/option/iteration exists. If its event time minus beforeMs is strictly before scope activation, record it skipped instead of emitting retroactively; a cue exactly at activation runs after control selection. For example, an option event at +1s with a 4s lead cannot warn 3s before the option was known. Report the unusable lead time during authoring when statically apparent. |
| Upcoming warnings              | Recompute unprocessed timeline-relative cue deadlines after resync. Keep already delivered cue identity; do not move ordinary event-relative mechanic decisions.                                                                                                                                                                                                                                                                   |
| Phase authority                | The adopted timeline executor owns its phase/control transitions. A mechanic cannot independently rewrite that phase. Its internal stages are its own state, not a second competing timeline.                                                                                                                                                                                                                                      |
| Parent scopes                  | Pull is the root. An explicitly phase-owned mechanic is canceled when that phase entry ends. Branch/loop-owned work follows the timeline scope tree. Pull-owned retained mechanics are deliberate exceptions, not an automatic preservation of all state.                                                                                                                                                                          |
| Current gap                    | Structured phase/loop execution does not exist. Do not enable phase/branch/loop features through a partial flat adapter. Pilot pull-scoped mechanics first; integrate the structured executor before claiming the full scope contract.                                                                                                                                                                                             |

The current E3N flat jump intentionally rearms later flat timeline alerts. It is not the new occurrence model, and the richer KDL format does not expose that same arbitrary jump primitive. Convert it with source evidence and replay tests rather than treating array index or jump count as an occurrence ID.

## 6. Validation through the same seam

The runtime module should expose creation and one advancement operation returning the next immutable state plus effect data; observation normalization and effect adapters sit outside that seam. Live delivery and fixture replay call the same advancement operation. Do not add a test-only mechanism that bypasses collection, cancellation or scheduling.

| Acceptance case                   | Assertion                                                                                                                                                                                                           |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| E3N simple warning                | Wave calls at +3000/+8000ms, source-name language is independent of display language, reset/loss cancels both; no new statechart boilerplate.                                                                       |
| Synthetic pair collector          | Duplicate target remains one target, third conflicting target is unknown, missing target is unknown, equal-time order follows the journal, reset cancels.                                                           |
| Sequential correlation            | Complete A, start B, then deliver a late A marker. Verified correlation routes/rejects it correctly; without correlation evidence the test must remain unknown, even if two mixed targets would satisfy the count.  |
| P7N-style first-marker collection | If no separate start/correlation is established, document the bounded first-marker window and its limits; never invent a live start signal or completeness proof. Keep collection separate from output suppression. |
| P10S / TOP evidence decisions     | Preserve captured trigger IDs but use current permitted observations at the decision. Negative role/absence decisions need completeness evidence. The Koota fixture's `topComplete` cannot become a game event.     |
| Demanding acceptance corpus       | Continue the architecture decision's Black Hole/Grand Cross, FRU, TOP and DSR chains, including silent collectors, strategies and overlapping instances; one pair example is not whole-ultimate acceptance.         |
| Host response                     | Valid, missing, failed, timed-out, late and previous-pull replies; replay consumes recorded results without querying the game.                                                                                      |
| Timeline                          | Same-ID definition in two loop iterations calls twice; correction in the same occurrence does not. Run without rendering and retain earlier frames.                                                                 |
| Newly selected timeline scope     | Select an option whose warning lead time already elapsed. Record that cue skipped, emit no retroactive output/counter, and still process a cue exactly at activation after the selection.                           |
| Options and language              | Replaying under different current UI settings does not change the recorded domain result. Mid-instance strategy edit applies only to the next instance.                                                             |
| Failure atomicity                 | Resolver error, invalid return or impossible correlation cannot partially mutate state or leak a pending alert.                                                                                                     |
| Author review                     | An author can locate the input requirement, collection owner, deadline, missing-data fallback and cleanup from the encounter module and diagnostics. Record findings; line count alone is not an ergonomics result. |

## Migration and review status

| Slice                           | Changes that must land together                                                                                                                                                                                                | Exit evidence                                                                                                                              |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------ |
| 1. Pull-scoped pilot            | Mechanic definition/validation, instance state, logical task records, continuity/cancellation and shared advancement. Keep it isolated from live registration until complete.                                                  | Direct E3N-equivalent warnings and synthetic collector through the same runtime seam; current/captured/late/equal-time/old-frame fixtures. |
| 2. Observation/effect expansion | Typed input families and world observations, explicit unavailable/freshness, request schemas and replayed results/context.                                                                                                     | One real source-grounded collector/decision, capability report and stale-result/failure tests.                                             |
| 3. Structured timeline          | Execute the adopted document with occurrence/scope identities, cue dispatch and cancellation. Update session/router/content verification/presentation/replay together.                                                         | Branch/loop/phase/resync fixtures and no renderer-dependent behavior.                                                                      |
| 4. Content adoption             | Update registry validation and migrate E3N/Summerford definitions, catalogs and tests. Preserve behaviors or document intentional changes; remove obsolete special-case execution rather than maintain two permanent runtimes. | Existing browser/audio/settings checks plus new semantic replay; a reviewed source-to-rule/collector mapping.                              |
| 5. Complex mechanics            | Extract helpers only when the demanding corpus demonstrates repeated author work.                                                                                                                                              | Whole-chain fixtures and human author review, followed separately by real Windows input validation.                                        |

No existing definition or runtime behavior is changed by this proposal. Review should first settle the two-form author surface, per-record equal-time ordering, and explicit observation/instance ownership. Exact helper names, generic type inference and common-response convenience functions should be evaluated in the pilot, not frozen into a compatibility promise now.

Source/design review identified two cases that the first draft left implicit: a late marker from a completed instance entering its successor, and a warning deadline preceding a newly selected timeline scope. Both now have explicit unknown/skipped behavior and acceptance cases above. These corrections were reviewed as contracts, not executed against a new runtime.

This task validates the design against inspected source and current contracts. It does not establish a working scheduler, full-encounter replay, benchmark, author study or Windows support. Unknown input units/capabilities in [the inventory](input-inventory.md) remain unknown.
