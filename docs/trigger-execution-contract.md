# Complex trigger execution and authoring contract

Status: **target contract**. See [registered trigger execution](engine.md#registered-trigger-execution) for current behavior and the [release workstream](implementation-plan.md#encounter-trigger-workstream) for remaining adoption. The examples here describe target semantics.

The accepted tooling/output/diagnostic/invariant additions now have [executable Black Hole, Grand Cross and TOP P3 Hello World pilots](complex-mechanic-pilots.md). That document distinguishes tested behavior from the wider unimplemented contract; the [source audit](complex-mechanic-source-audit.md) pins the reference algorithms and known defects.

The [human-authored interface](trigger-authoring-api.md) uses one object per rule, optional hooks, optional TypeScript data contracts and concise output forms. There is no builder chain or second runtime. It refines the notation below without tying schema scope to current parser support. The intended event catalog still covers all OverlayPlugin logs.

## Required capabilities

| Requirement                   | Contract                                                                                                                                                                                                                                              |
| ----------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Match one or many values      | Every scalar event field admitted by its schema supports the same `OneOrMany<Value>` matcher. `eventId`, ability/marker IDs, source/target IDs, names, booleans, numbers and `kind` are not separate special cases.                                   |
| Parameterized output          | Alerts carry a message key and explicit named `values`; variables can come from the triggering event, captured data, current mechanic state, validated settings or query results. Translation never changes matching.                                 |
| Before/after behavior         | Provide `condition`, `preRun`, delayed decision, optional typed requests, `resolve` and `postRun`, plus distinct cancellation/failure handling. Hooks return data/state transitions, not hidden mutable host effects.                                 |
| Complex state and concurrency | Support private mechanic state, nested stage/instance lifetimes, multiple simultaneous invocations, keyed collection, history, strategies, task replacement/cancellation and correlated asynchronous results.                                         |
| One execution model           | Short rules, staged rules and full reducers share logical time, input normalization, scope identities, effects, diagnostics and replay. No separate callback-timer interpreter for simple content.                                                    |
| Typed author tooling          | Generate and validate all KDL event-ID references, message keys and required interpolation variables across locales. Include phase/branch/loop/merge definitions and reject stale generated contracts.                                                |
| Owned output updates          | Stable output IDs support upsert and explicit retraction. Corrections to an occurrence do not replay audio; a new semantic instruction owns a new occurrence ID. Scope invalidation cancels tasks and retracts its outputs.                           |
| Causal traces                 | Expose logical time, owner/rule/invocation and stage outcomes: matching, admission/condition, collection, scheduling/coalescing, guard/query/resolve, commit/error/cancel. Make missing evidence diagnosable without guessing successful assignments. |
| Assignment invariants         | Solvers declare their expected roster, valid slots/capacities, role/strategy constraints and evidence requirements. Report missing/duplicate/foreign players, contradictory evidence and invalid assignments before output.                           |

### Pilot decisions that constrain further implementation

| Area                          | Validated refinement                                                                                                                                                                                                                                                                                                                                          |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Admission versus continuation | Whole-invocation suppression precedes condition/preRun; once coalescing follows collection. TOP vulnerability bursts require the former, color collection the latter.                                                                                                                                                                                         |
| Deadline ties                 | The pilot closes earlier deadlines before an observation, admits equal-time observations until an explicit tick closes that instant, and orders equal-deadline tasks by rule declaration then invocation. Collectors precede dependent resolvers. Structured KDL activation/zero-offset events still need the separate occurrence-executor conformance suite. |
| Output identity               | Include stage/cycle in a new instruction's output ID; do not mute all ten Black Hole instructions by reusing one once-announced ID. Upsert remains appropriate for later corrections within that stage.                                                                                                                                                       |
| Unknown data                  | Do not infer TOP Get Rot, Grand Cross filler/Motion/fake Fluid or Black Hole geometry from missing observations. Require real coverage evidence for negative facts.                                                                                                                                                                                           |
| Experimental boundary         | The portable pilot runner proves these three source-derived chains. It does not establish the request-correlated async contract, live packet support, structured timeline execution or production migration.                                                                                                                                                  |

## 1. Uniform matching

```typescript
// Proposed type: one value and a nonempty list have identical membership semantics.
type OneOrMany<Value> = Value | readonly [Value, ...Value[]];

// Each field is ANDed; alternatives within a field are ORed.
const networkMatch = {
  kind: ["cast", "ability"],
  abilityId: ["3FD0", "3FCF"],
  sourceName: "Leviathan",
};

// The same rule can observe either event definition on each definition's own clock/scope.
const timelineMatch = {
  kind: "timelineCue",
  eventId: ["left-cleave", "right-cleave"],
};
```

| Case                                               | Meaning / validation                                                                                                                                                                                                                                       |
| -------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `field: value`                                     | Exact match against one typed value.                                                                                                                                                                                                                       |
| `field: [a, b]`                                    | Any-of match on that field in **one input**, not waiting for both inputs. A singleton array is equivalent to its scalar.                                                                                                                                   |
| Multiple fields                                    | All specified field predicates must match that input. Omitted fields are unconstrained.                                                                                                                                                                    |
| Multiple matcher objects                           | `on: [matcherA, matcherB]` is OR over complete clauses, useful for unlike event families. Even if several clauses match, invoke the rule only once for that input.                                                                                         |
| `kind` arrays                                      | The callback receives the union of selected event types. Fields in one clause must be supported by every selected family; use separate OR clauses for family-specific fields. Narrow `event.kind` inside the callback before reading family-specific data. |
| IDs named `id`, `abilityId`, `markerId`, `eventId` | The generic matcher applies equally wherever the event schema declares the field. Do not invent a universal `id` alias that ambiguously means an ability, actor or marker. The KDL signal profile's `id` is its own declared field.                        |
| Duplicate alternatives                             | Normalize duplicate literals; they do not create duplicate invocations.                                                                                                                                                                                    |
| Empty/mixed/invalid alternatives                   | Reject empty arrays, values of the wrong field type, unknown fields and unsupported event families. Do not silently drop the invalid entries and run a weaker rule.                                                                                        |
| Unknown versus known absence                       | Missing/unavailable data does not match. A nullable field can match literal null only when that schema represents a known null value; missing data cannot be made true by negation.                                                                        |
| Case and formatting                                | Apply the documented input normalization, then exact typed equality. Do not silently coerce strings/numbers or infer units. `sourceName` uses declared name aliases for the selected log language, including each supplied alternative key.                |
| Regex / ranges / relationships                     | Strings are literals, unlike cactbot's regex fragments. Use explicit KDL `regex`, or pure typed `condition` functions for patterns, durations, geometry and relationship constraints. Do not hide regex interpretation inside ordinary strings.            |
| Collection fields                                  | A matcher alternatives array is not the observed array value or an all-of collection query. Use `condition` or a mechanic reducer for membership, ordered groups, graphs and complete evidence checks.                                                     |
| Rule metadata                                      | The declaration's own `id`, `beforeMs`, `delayMs`, scope and policy are configuration, not event predicates. Keep them outside `on`; their presence does not restrict the uniform matcher.                                                                 |

For KDL, `id="A001"` and `field "id" "A001"` are equivalent literal forms; `field "id" "A001" "A002"` supplies alternatives. The same syntax applies to every signal field. This does not introduce array-valued KDL properties or a new document grammar.

Derive matchable field keys and their scalar types from the normalized event schemas and registered derived selectors. Do not maintain an eventId-only array branch or a hand-written list of fields allowed to use alternatives. The checked CueRule fragment intentionally models only timeline cues; it is not the generic matcher implementation.

For a timeline rule, place `beforeMs` on the rule, e.g. `{ on: { kind: "timelineCue", eventId: [...] }, beforeMs: 1000, ... }`. Expand binding validation over every selected definition, including inactive alternatives and follow-up phases. Each matching occurrence has its own warning identity/deadline; matching two IDs does not merge their clocks or suppress one another.

## 2. Alert messages and variables

```typescript
// Proposed resolver result: interpolation is explicit data, not string concatenation.
{
  kind: "resolved",
  alerts: [{
    messageKey: "stackWithPartner",
    values: { player: playerName, partner: partnerName, count: stackCount },
    severity: "alert",
  }],
}
```

```toml
# English catalog: an author declares the variable names once in the source message.
[messages]
stackWithPartner = "{{player}}: stack with {{partner}} ({{count}})"
```

```toml
# Korean catalog: word order can change while parameter names remain the same.
[messages]
stackWithPartner = "{{player}}: {{partner}}와 집합 ({{count}})"
```

| Concern                        | Contract                                                                                                                                                                                                                                                                                                                  |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Current scalar support         | `content.translate` already accepts string/finite-number `values`, English fallback, and missing-value reporting. The checked example now passes a player variable through this function in en/ko.                                                                                                                        |
| Source of values               | Select known data explicitly. A timer or timeline prediction cannot supply a missing actor, partner, direction, count or role. Unknown required values produce an honest fallback/unknown result.                                                                                                                         |
| Evaluation time                | Resolve values at the resolver's logical time. Use `capture` when event-time values must be retained; never pass a mutable actor object that changes underneath a delayed alert.                                                                                                                                          |
| Dynamic keys                   | Declare every possible visible/speech/fallback message key on the rule/mechanic. Validate all keys, all alternatives and all selected timeline IDs.                                                                                                                                                                       |
| Parameter contract             | Compare parameter names across all translation alternatives. Validate required values before committing output. Do not present unresolved placeholders as successful text.                                                                                                                                                |
| Renderer isolation             | Keep values separate from i18next options; caller parameter names must not override language, namespace, return details or internal interpolation callbacks. Add collision cases to acceptance tests; ordinary scalar tests do not establish this isolation for every reserved name.                                      |
| Rich values for complex fights | Extend through an explicit tagged value schema for actor references, localized job/direction/message references and localized lists, rather than arbitrary objects/functions or implicit `toString`. Scalar values remain the first implemented form. Rich formatting is proposed, not supported by the current renderer. |
| Lists                          | A future `{ kind: "list", items: [...] }` value preserves order and locale-aware separators. It is different from any-of matcher arrays. Retain required snapshot/identity data and define unknown items; never silently omit a missing player to make an assignment look complete.                                       |
| Output channels                | Visible text, speech, sound and Canvas alternatives may have separate declared keys and values. Muting/hiding output cannot skip domain state updates. A Canvas destination needs known geometry and a matching localized text alternative.                                                                               |
| Privacy                        | Diagnostics store rule/key/stage/parameter names and counts, not replacement values, raw names, logs or full external responses. Recorded fixtures follow explicit redaction/consent rules.                                                                                                                               |

## 3. Rule stages and hook context

At cactbot revision `e79ea7f`, matching precedes whole-trigger suppression, condition, preRun, timing-field evaluation, delay, promise, output, and run. Output preferences still permit logic callbacks. The final run hook follows output processing without waiting for alert expiry or audio completion. The condition is evaluated once before the wait. Later callbacks read current data with the original matches. Timer cleanup alone does not correlate or cancel an outstanding host reply. String matcher fields are regex fragments and array fields are alternatives. [Pinned executor](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/popup-text.ts) and [matcher implementation](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/resources/netregexes.ts).

Use the following explicit pipeline here. `postRun` is our proposed name for the successful post-resolution hook; no ambiguous simultaneous `run` alias is introduced.

| Stage                      | When / reads                                                                                                           | Result and skip behavior                                                                                                                                                                                                   |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Match and route            | Receive an input; normalize/deduplicate, apply the field/OR-clause matcher and correlate its owning instance.          | Create at most one invocation per rule/input. Unknown occurrence routing cannot update a convenient active collector.                                                                                                      |
| Admission suppression      | Before condition, only when explicitly declared.                                                                       | A whole-invocation `suppressMs` skips all hooks. Output cooldown is a different policy. Do not put a required collector behind whole-invocation suppression.                                                               |
| `condition`                | Once at receipt with original event and current read-only owner/world view.                                            | Strict boolean. False admits no invocation and runs no pre/post hook. It can inspect rich state but cannot mutate/collect.                                                                                                 |
| `preRun`                   | Immediately after condition.                                                                                           | Pure transition returning next owner state, optional plain `capture`, and declared effect data. It can collect/increment/reserve before later decisions. No native I/O.                                                    |
| Timing preparation         | After successful preRun, against its updated state/capture.                                                            | Evaluate static or pure dynamic `delayMs` and admission cooldown once; validate safe integer units. Store the invocation/stage/capture as data. Output duration can be resolved with the alert when appropriate.           |
| Wait                       | Logical clock until the continuation is due.                                                                           | Intervening events can update the same mechanic. Scope invalidation or task replacement cancels this invocation. No Promise closure holds a mutable state snapshot.                                                        |
| Optional `guard`           | On resumption, before requests and again before resolution if an asynchronous request intervened.                      | Pure explicit recheck for continuing relevance, distinct from the receipt-only condition. False cancels this invocation; cancellation policy applies.                                                                      |
| Optional `request`         | After delay, using retained event/capture and current permitted state.                                                 | Returns a pure request-stage plan with queries (one or many), optional next owner state and immutable requestCapture. Commit that stage before I/O; resume from correlated ordered results/failures. No arbitrary Promise. |
| `resolve` / static `alert` | When due and required requests have settled; reads fresh owner state/world view plus captured event and query results. | At most one of static alert or resolver; neither is shorthand for no output, still followed by postRun. Resolver returns resolved alerts (possibly several), explicit unknown/fallback or none, without state mutation.    |
| `postRun`                  | After semantic outputs are computed, in the same successful continuation transaction.                                  | Pure owner-state/effect transition; can advance a stage, clear a completed collector or schedule next decisions. Runs for resolved, unknown and no-output outcomes, even when UI/audio is muted.                           |
| Commit                     | After effect/output validation and successful postRun.                                                                 | Atomically commit this step's owner state, task changes and semantic outputs. Rendering/audio occurs afterward. A failed postRun cannot leak the tentative alert.                                                          |

With no wait/request, the admitted invocation completes within the input transaction. If delay is positive, the future stage is a named continuation record. The live path and replay use exactly the same stage advancement. A static alert is shorthand for a pure resolver, not another engine.

### Context and ownership

| Context member              | Contract                                                                                                                                                                                                                                                                                        |
| --------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `event`                     | Immutable normalized triggering input, retained across waits. It is not replaced by the most recent log.                                                                                                                                                                                        |
| `capture`                   | Plain immutable data explicitly selected by preRun, e.g. caster ID, triggering duration, original position or a precomputed alert.                                                                                                                                                              |
| `state`                     | Current state of the owning mechanic, refreshed on each resumption. Top-level rules have invocation-local capture but no mutable global encounter dictionary.                                                                                                                                   |
| `world` / local-player view | Read-only typed observations with availability/provenance/sample time. Current means currently known at this logical point, not guaranteed actual game state.                                                                                                                                   |
| `nowMs`                     | Logical execution time, including an overdue continuation's own deadline rather than a future tick's timestamp.                                                                                                                                                                                 |
| `options`                   | Validated recorded domain context: a simple invocation retains its admission-time options; long mechanic instances capture their strategy at start. Newly admitted work uses the latest effective context. UI/content display language does not change domain matching.                         |
| `results`                   | Typed query outcomes indexed by declared request key, including unavailable/failed/timed-out outcomes. These expected outcomes reach resolve for fallback handling, not onError. Reserve onError for hook/schema/runtime contract failures. Never query the live game during historical replay. |
| `requestCapture`            | Immutable selected IDs, evidence revision and required facts frozen when a request plan is prepared. Distinct from the original preRun capture. Query results cannot be treated as covering actors added to the collector afterward.                                                            |
| Identity                    | Source/pull generation, parent scope, mechanic instance, rule, invocation, task/request revision. None is inferred from a display row.                                                                                                                                                          |
| `outcome` in postRun        | Semantic resolution and declared output intents. It is not confirmation of a displayed frame, a successful speaker or an expired alert. Presentation mute/failure does not alter postRun's domain decision.                                                                                     |

Within one owner, rules run in stable declaration order and see prior committed/tentative owner transitions in that ordered transaction. Across owners, all rules see the same immutable shared observations; they cannot mutate another mechanic. Explicit published facts are delivered as ordered internal inputs after the current dispatch, not as hidden mid-callback state changes.

A mechanic can use staged rules as a concise implementation or write its own reducer for a complex state machine. Do not require both representations of the same transition. Both lower to the same owner state, named continuations and effect records. The public helper/type names should be proven against real mechanics before freezing compatibility.

### Delayed values and failure semantics

| Case                                                 | Required result                                                                                                                                                                                                                                                                            |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Event-time target, later collected partners          | Capture/retain the target; resolve against the collector at the deadline.                                                                                                                                                                                                                  |
| Freeze the entire warning at receipt                 | Compute its plain alert data in preRun/capture, then return that captured result when due. This preserves receipt-time selection without mislabeling all delayed decisions as delivery-only.                                                                                               |
| Original condition becomes false after admission     | It is not silently rerun. Use guard or explicit mechanic cancellation when the continued predicate matters.                                                                                                                                                                                |
| PreRun fails                                         | Roll back that input step's tentative state/effects; do not enqueue its continuation or emit output.                                                                                                                                                                                       |
| Resolve/postRun fails after a previous preRun commit | Roll back the failing continuation step, not earlier valid history or intervening events. Mark the invocation failed/owner knowledge invalid as required; previously collected facts are not magically rewound.                                                                            |
| `onCancel`                                           | A separate optional terminal handler may release this invocation's reservations while its owner is still active. If the owner has ended, discard its state and runtime-owned work; do not resurrect it for cleanup.                                                                        |
| `onError`                                            | A separate pure failure handler may clear reservations or mark incomplete state in an active owner. No successful postRun. A failing error handler uses deterministic fail-closed policy and cannot leak output.                                                                           |
| Coalesced continuation                               | PreRun still commits each admitted event's collection. An invocation absorbed by a pending once key has terminal status coalesced: no resolve/postRun/onCancel for that absorbed continuation. The retained invocation alone resolves/posts; coalescing must not release its reservations. |
| Whole-scope cleanup                                  | Guaranteed by runtime scope ownership for tasks, requests and active output; it does not depend on any postRun/onCancel callback.                                                                                                                                                          |
| Muted/no text/unknown output                         | PostRun still processes the semantic outcome. A silent collector is a first-class rule with no alert, not an accidental side effect of an interpolation function.                                                                                                                          |

Hooks cannot call Date.now, Math.random, setTimeout, rendering or host APIs. Real random policy needs an explicit recorded seed/result. Pure TypeScript, immutable records/maps and optional Immer recipes can express arbitrary geometry, graphs, history and strategies without adding a framework-specific action for every mechanic.

Global input/schema/continuity failures never enter content onError hooks; the source session fails closed. An owner-local hook/effect failure can invoke an explicitly declared recovery handler after discarding the failing stage's tentative effects. That recovery may leave the owner incomplete/failed and cancel its work; it does not resume the failed invocation or manufacture successful output. Without a valid recovery policy, retain fail-closed behavior. Earlier committed preRun history is not reversed, and one failed owner's recovery cannot mutate siblings or rewrite validated source facts.

## 4. Suppression, task keys and replacement

| Operation                            | Contract                                                                                                                                                                                                                                                        |
| ------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `suppressMs`                         | Whole-invocation admission cooldown keyed by rule/owner and an explicit semantic key. Start at the accepted preRun transaction's receipt time. It can intentionally skip logic, including silent rules; the author must not rely on it for complete collection. |
| `outputCooldownMs`                   | Deterministic output-only rate limit. Condition/preRun/resolve/postRun and collection still run; presentation mute/hide remains outside the domain. Measure accepted output cooldown at semantic resolution time, not speaker completion.                       |
| Transport versus semantic duplicates | Reject duplicate/regressing transport sequence. Separately deduplicate known action/fact identities per mechanic; a repeated status refresh or new cast with the same ability ID is not automatically a duplicate.                                              |
| Schedule                             | Registered task/decision ID, explicit key, owner, positive `afterMs` or session-clock `dueMs`, and serializable data. Relative and absolute due fields are mutually exclusive. Immediate work returns an immediate effect.                                      |
| `mode: "once"`                       | Default coalescing while that key is pending: keep the first due time/captured task data. Collect all evidence separately in owner state. After completion a later legitimate invocation may reuse the key with a new revision.                                 |
| `mode: "replace"`                    | Replace that pending key, increment revision and invalidate the old continuation/request tokens. Useful for a quiet-period debounce or renewed debuff deadline; no stale result can finish the replacement.                                                     |
| Parallel work                        | Use distinct keys, e.g. actor ID plus wave/decision step. Many named decisions can coexist in one mechanic and many instances can coexist under a parent. No arbitrary one-task-per-mechanic restriction.                                                       |
| Cancel                               | Target a task key/revision or an explicitly owned scope. A stale cancellation must not cancel a replacement under a newer token. Canceling a child does not destroy sibling mechanics.                                                                          |
| Partial completion                   | A collector can resolve early only when its required evidence policy actually establishes completeness; otherwise keep collecting until the deadline. Timeout alone is not completeness.                                                                        |
| Runtime validation                   | Enforce task identity, finite safe times, effect schemas and registered handler/result types. Check source/external boundaries with Zod; do not redundantly parse every already-guaranteed internal field in each hook.                                         |

For an evidence deadline fixed by the first event use once. For “wait until no relevant update for 500ms” use replace, with a separate maximum deadline so continuous updates cannot postpone forever. Fanout such as FRU Return can schedule independent keyed steps at several offsets without sharing mutable closures.

Authoring default: omitting `task` keeps each invocation independent. Explicit `task` opts into key-based coalescing/replacement; if its key is omitted, use the owner/rule's default local key, and if its mode is omitted, use once. Do not silently merge distinct targets or timeline occurrences just because they use the same rule. Query entries are authored as a record keyed by result name, so writers do not repeat a separate `key` property.

## 5. Complex encounter structure

| Capability                 | Authoring responsibility                                                                                                                                            | Runtime guarantee / caveat                                                                                                                                                                                   |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Nested lifetimes           | Declare pull → phase/stage → mechanic instance → substep ownership where the mechanic actually needs it.                                                            | Parent end cancels descendants; phase entry/iteration generations distinguish re-entry. Retained state is deliberately pull-owned or handed off.                                                             |
| State machines             | Model valid mechanic stages and parallel submechanics with typed state.                                                                                             | No mandatory global XState/ECS; no stage can read another instance's private mutable store.                                                                                                                  |
| Collectors and histories   | Keep facts by actor/action/occurrence, ordering, contradictions and coverage; preserve historical assignments after effects disappear when the mechanic needs them. | Do not turn unobserved players into unmarked players or overwrite conflicts simply to meet a count. Cardinality and packet correlation are different requirements.                                           |
| Cross-mechanic cooperation | Use declared read-only facts or typed internal messages, with explicit publisher/consumer ownership and provenance.                                                 | Deliver deterministically after current dispatch; derived facts are labelled derived, never presented as observed ACT packets. Detect nonterminating same-time feedback rather than run unbounded recursion. |
| Query plans                | Declare requested actors/fields, sample freshness, unique query keys and failure/timeout handling.                                                                  | The stage waits for all declared results or individual failures/timeouts. Early/quorum decisions can be written in a mechanic reducer with keyed results, without forcing every rule into another async DSL. |
| Assignment/strategy        | Pure solver over explicit party/world/history and a validated strategy snapshot.                                                                                    | Preserve alternatives/unknown when assignments cannot be uniquely established. No fallback to an arbitrary party order or guessed geometry.                                                                  |
| Lifecycle authority        | KDL controls its timeline phase/branch/loop clocks; a supervisor may own combat-mechanic stages and child activation.                                               | Keep the two roles explicit. A reducer cannot secretly rewrite KDL time; a declared derived signal can enter its typed signal profile through the canonical path when that integration is implemented.       |
| Timeline bindings          | Match scalar or multiple event IDs, keep per-occurrence cue identity and use the same hooks.                                                                        | Predicted cues cannot establish marker/effect/position facts. Per-binding lead time is outside the matcher. Structured execution is still absent.                                                            |
| Replay/seek                | Record normalized inputs, context changes, query outcomes, source/pull generations and content/strategy versions.                                                   | Rebuild through advancement/checkpoints without old audio or live queries. Equal-time, late-input and finer-precision KDL grouping conformance still need the explicit tests in the timeline design.         |

No proposed surface is limited to a fixed party size, a single collector, one phase counter or one active delayed decision. Source capabilities and trustworthy correlation still determine which real mechanics can be implemented.

The adopted portable KDL still restricts loop nesting and simultaneous loop bodies. That is a timeline representation limit, not a ban on concurrent mechanic instances or their independent event-relative tasks. Report a fight's unrepresentable timeline portions explicitly; do not erase the limit or prohibit otherwise expressible trigger logic to make the design appear complete.

### Representative staged rule

The example below is synthetic proposed notation inside a mechanic that owns round, stage, targets and evidenceRevision. Matching several kinds is unnecessary here, but several IDs use the same matcher. The helper solver is ordinary pure TypeScript, not an engine primitive. This example closes collection at its first 500ms deadline and freezes the evidence before querying; a real implementation must establish expected evidence and input/query capabilities.

```typescript
// Proposed owner-scoped workflow: collect before waiting, decide using current evidence, then advance.
{
  id: "pair-assignment",
  on: { kind: "headMarker", markerId: ["00A9", "0082"] },
  messages: ["partnerAssignment", "assignmentUnknown"],
  condition: ({ state }) => state.stage === "collecting",
  preRun: ({ state, event }) => ({
    state: collectTarget(state, event),
    capture: { triggeringTargetId: event.targetId, round: state.round },
  }),
  delayMs: 500,
  // The key admits one resolve continuation while all marker inputs still reach preRun.
  task: { key: ({ capture }) => `assignment:${capture.round}`, mode: "once" },
  guard: ({ state, capture }) => state.round === capture.round,
  request: ({ state }) => ({
    state: { ...state, stage: "querying" },
    capture: { targetIds: [...state.targets], evidenceRevision: state.evidenceRevision },
    queries: {
      positions: {
        query: { kind: "combatantsById", ids: state.targets },
        timeoutMs: 1000,
      },
    },
  }),
  resolve: ({ state, capture, requestCapture, results, world }) =>
    assignPartners({ state, capture, evidence: requestCapture, results, world }),
  postRun: ({ state, outcome }) => advanceAssignment(state, outcome),
  onCancel: ({ state, invocation }) => releaseReservation(state, invocation.id),
}
```

Here `task.mode: "once"` coalesces continuations **after** each admitted event's preRun collection. It is not the whole-invocation suppression gate. Two matching marker clauses, repeated marker IDs, task coalescing and semantic fact deduplication each have different purposes. A new round needs its own instance/key and evidence correlation; a late marker from the previous round remains a problem unless the input supplies that distinction.

When request preparation changes stage to querying, later marker records fail the collecting condition. The solver uses frozen target IDs and coverage revision, not a later expanded targets array. A missing target at cut-off remains unknown even if a marker arrives during I/O. At exactly the deadline the canonical input order decides whether the marker was processed before closure. A rolling collector can instead cancel/replace and replan under a fresh request revision.

Required acceptance trace: marker A at 0, deadline/query at 500, marker B at 600, reply at 700. The fixed-window example remains incomplete for a two-target assignment; a rolling policy must issue a query covering B under a new revision or return unknown. Neither policy may combine fresh targets with an old partial position response as a complete assignment.

## 6. Acceptance against demanding source mechanics

Test a late marker from a completed instance after its successor starts. If source evidence cannot correlate the marker to the right owner, keep the decision unknown even when the combined counts would satisfy the collector. Capture strategy on instance start and preserve the options effective at each replayed input. An author should be able to locate the owner, deadline, evidence requirements, fallback, and cleanup in the declaration and trace.

| Source requirement / case                              | Required proof before declaring this implemented                                                                                                                                                        |
| ------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Scalar versus singleton array for every declared field | Identical results for eventId, ability/marker/raw profile id, source/target, kind, numeric and boolean fields; invalid empty/mixed arrays fail. Two OR clauses matching one record invoke once.         |
| Message variables                                      | Dynamic key/value binding, missing target/parameter, both languages, fallback, variable reordering, all alternatives, reserved-option collisions; rich values require their own schema/formatter tests. |
| Hook order                                             | Exact synchronous and delayed traces for condition false, preRun updates, current versus captured state, request continuation, postRun and no-output resolution.                                        |
| Failure/cancellation                                   | Exceptions at each hook, source loss/phase exit, failed/timed-out query, replacement race, guard failure, onCancel/onError, and no half-committed output.                                               |
| P7S preRun/query and P7N collect/call/cleanup patterns | PreRun collection visible before requests/resolve; cooldown does not discard collector facts; cleanup lifetime is explicit rather than a guessed postRun guarantee.                                     |
| DM Black Hole / Grand Cross                            | Multi-actor collection, position/history/heading and strategy choices, incomplete/conflicting evidence, successive rounds and retained facts.                                                           |
| FRU Ultimate Relativity / Return / Darklit             | Per-target multi-offset fanout, overlapping scopes, event removal/history and graph assignments; later steps canceled/replaced independently.                                                           |
| TOP Hello World / Omega / P6                           | Concurrent collectors/decisions and current query outcomes; coverage proof for negative/absence reasoning; no fixture-only completeness signal becomes game input.                                      |
| DSR DFG / Gigaflare                                    | Ordered historical observations, actor position freshness and input-order variants allowed by the source contract.                                                                                      |
| Whole encounter interaction                            | Repeated pulls, phase re-entry, silent collectors, checkpoint replay, old-frame retention and output projection without rendering driving state.                                                        |

The offline mechanic pilots implement matching and a limited synchronous/delayed hook runner. The checked authoring prototype adds selected-event/state inference, explicit optional capture/query data contracts and shorthand output validation. Neither establishes full production execution of this contract. Extend definition validation, typed observations, continuation/effect records, replay and registration together; then migrate real content against the corpus above. The goal is expressive, deterministic complex mechanics, not just making one short synthetic rule look concise.
