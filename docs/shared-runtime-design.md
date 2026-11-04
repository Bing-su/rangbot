# Shared runtime and content SDK design

Status: planned architecture, updated 2026-11-03. This document records the redesign direction for a shared raidboss and oopsy foundation, including input processing and the information supplied to triggers. It does not describe completed implementation or supported live content. Public names and exact TypeScript signatures remain provisional until the acceptance slices below exercise them.

The design extends the [ultimate architecture decision](ultimate-architecture-decision.md) from encounter mechanics to raidboss and oopsy. The [trigger execution contract](trigger-execution-contract.md) remains the detailed requirements baseline for ordering, hooks, cancellation and queries; simplifying the authoring surface must preserve those requirements. Implementation is tracked in the [implementation plan](implementation-plan.md#shared-runtime-and-content-sdk-redesign).

## Decision and scope

Build an ordered, deterministic game-observation runtime. Raidboss and oopsy are content modules using that runtime. Use immutable state and pure transitions; keep host communication, native timers, persistence, rendering and audio in adapters. Declarative rules and explicit reducers use one execution model.

| Decision        | Contract                                                                                                                                                   |
| --------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Input and types | Validate external inputs with Zod and derive event types from schemas. Live input and replay use the same normalization and execution path.                |
| Content         | TypeScript owns behavior, KDL owns timeline predictions, and TOML owns translations and metadata.                                                          |
| Compatibility   | Use existing cactbot behavior as a requirements inventory. Original `data`, `matches`, plugin APIs and user-trigger source compatibility are not promised. |
| Release scope   | First release remains raidboss-first. An oopsy acceptance slice validates the shared design.                                                               |
| Dependencies    | Reuse installed tools and existing code where their contracts fit. No new runtime framework, plugin installation system or general DSL is required.        |

```mermaid
flowchart TD
    A[ACT input adapter] --> C[Validation and normalization]
    B[Recorded input adapter] --> C
    C --> D[Shared runtime: world, clock, ownership and scheduled work]
    D --> E[Raidboss: mechanics and timelines]
    D --> G[Oopsy: damage and mistake judgments]
    E --> H[Semantic output and output changes]
    G --> H
    H --> I[Presentation: Svelte, Canvas and audio]
    D --> J[Host query effects]
    J --> K[Live query adapter or recorded outcomes]
    K --> C
```

## Author-facing interface

| Concept           | Meaning                                                                      | Invariant                                                                                               |
| ----------------- | ---------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `event`           | The observation that caused this invocation; replaces the role of `matches`. | Immutable, typed by event kind, retained unchanged for delayed work.                                    |
| `world`           | Current shared observations of player, party, actors and effects.            | Read-only; observed facts, missing data and expired evidence are distinguishable.                       |
| `state`           | Private history and decisions owned by this content instance.                | Updated through transitions; scope end disposes owned state and work.                                   |
| `settings`        | Validated strategy and relevant preferences.                                 | Changes have an explicit position in the input stream; replay retains the relevant values and versions. |
| `clock`           | Source-local logical time and a continuation's scheduled deadline.           | Replay advances the same clock; wall time is not a domain input.                                        |
| `invocation`      | Owner, mechanic instance and invocation identity.                            | Cancellation, replacement and query results refer to the correct owner generation.                      |
| `capture`         | Explicit receipt-time evidence retained by this invocation.                  | Available only when declared and produced; no automatic copy of the whole world.                        |
| `results`         | Outcomes of declared host queries.                                           | Available only to the relevant continuation; unavailable/failed/timed-out outcomes remain explicit.     |
| Transition result | State changes, semantic output changes, scheduling and query effects.        | The runtime validates and commits each transition atomically.                                           |

Use `event` for the role previously described as `matches`, and `state` for content-owned `data`. Do not introduce parallel aliases or combine shared observations and private content history into a mutable context. Hook types expose only values available at that stage: admission cannot read a capture that preRun has not produced or a query result that has not arrived. This extends the [checked authoring prototype](trigger-authoring-api.md); it does not make that prototype a production executor.

Simple declarations should remain short, for example matching one cast and returning one message. Complex collection and assignment should use ordinary pure TypeScript. A declarative rule lowers to the same transitions, owner identities and effects as an explicit reducer; it must not create an independent scheduler or an advanced execution path.

Existing hook requirements such as `condition`, `preRun`, delayed `resolve`, `postRun`, `onCancel` and `onError` must be expressible through this model. Earlier successful collection remains committed if a later continuation fails; that continuation's state and output changes commit together or neither commits. Explicit reducers do not bypass validation, ownership or diagnostics.

## Events and observations

Create one canonical event catalog shared by parsing, authoring, mechanic execution and replay. The first cast migration (2026-11-03) replaces parsed `cast`/`castSeconds` with `StartsUsing`/`castTimeMs`; both network and display forms convert seconds at ingress, and the example SDK derives its cast fields from the same schema. Other parsed families and pilot declarations still require an explicit migration mapping. Select canonical names and units before migrating callers; do not permanently maintain parallel handwritten catalogs.

The catalog defines source records, typed events and their explicit interpretation mappings; it does not flatten every source into one event shape. Preserve `Ability` (21) and `NetworkAOEAbility` (22) as distinct source identities and event discriminants. Common fields may share a schema, and a common action matcher may select an explicit union. Neither operation redefines a source type. An effect word is not automatically damage, and an effect parameter is not automatically a stack count.

| Layer               | Responsibility                                                                               | Example                                                    |
| ------------------- | -------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| Source record       | Preserve original name/code, timestamp, text, fields, unnamed positions and repeated groups. | Ability line 21 and its eight effect slots.                |
| Typed event         | Validate known meanings and convert documented representations/units once.                   | StartsUsing with `abilityId` and `castTimeMs`.             |
| Interpretation      | Derive only facts justified by source fields; preserve evidence and uncertainty.             | Damage/healing interpretation of an action's effect slots. |
| Shared observations | Apply explicit updates, removals and invalidation to the world.                              | Last observed actor position or status application.        |

Events retain references to their source evidence for diagnostics and optional author inspection. A delayed invocation keeps its referenced evidence alive until completion/cancellation; release it when no owner needs it. This does not require indefinite log history. One input may support several interpretations, but interpretations must not accidentally invoke the same source-event rule again. Separate source-event subscriptions from explicitly declared derived-event subscriptions and test fanout.

| Input role          | Examples                                                   | Processing policy                                                                                      |
| ------------------- | ---------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Occurrence          | StartsUsing, Ability, WasDefeated, Tether                  | Deliver each admitted occurrence; identical text is not sufficient evidence of duplication.            |
| Change              | AddedCombatant, RemovedCombatant, GainsEffect, LosesEffect | Apply source-defined add/update/remove rules.                                                          |
| Snapshot            | StatusEffect, PartyChanged, EnmityTargetData               | Replace only the documented coverage; omission means deletion only under a complete-snapshot contract. |
| Control/environment | ChangeZone, ChangedPlayer, Version, LineRegistration       | Update identity, lifecycle or parser availability under explicit rules.                                |
| Opaque evidence     | NetworkWorld, Debug, PacketDump                            | Expose preserved records without inventing game-state meaning.                                         |

These roles may overlap. For each source, specify coverage, ordering, lifecycle and competing-source policy. In particular, receiving the same fact through a numbered log and a host message requires an explicit state precedence and occurrence-delivery policy; never deduplicate by text alone. Host receipt sequence provides replay order, not proof of actual game-time order across channels.

| Concern          | Required behavior                                                                                                                                                                              |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Envelope         | Preserve source-session identity, receive sequence, source-local elapsed time and original timestamps/source provenance for diagnostics. Observations do not acquire a guessed game timestamp. |
| Fields           | Document identifiers, units, optional fields, regional/version dependencies and producer meaning in the input inventory. Normalize supported representations at ingress.                       |
| Type inference   | Matching one event family narrows hook input to that family. Matching several families yields a discriminated union; a field from one family cannot become mandatory on all others.            |
| Parsing failures | Recognized malformed input rejects the transaction and causes the owning live adapter to invalidate uncertain state. Unsupported input is identified separately from malformed input.          |
| Capabilities     | A known event schema does not imply a working producer. Content declares needed capabilities; unavailable dependencies are reported before activation and when capabilities are lost.          |
| Retained input   | Delayed work reads its original `event` and the current valid `world`/owner state. Captured evidence is explicit when a decision requires a historical snapshot.                               |

Initial release requires independent support for every OverlayPlugin event format and its meaningful fields and behavior, including numbered logs and non-log event messages. This release requirement was updated on 2026-11-03. Reconcile the complete inventory against an explicitly pinned release baseline; implement each independent producer and validate its normalization, ordering, lifecycle and failure behavior in every declared supported environment. Missing or unverified formats block release. Incremental slices determine implementation order, not permission to ship a subset. The full oopsy product and third-party overlay/API compatibility remain outside this input requirement.

Target the latest game client and matching parser for each declared supported region. Historical client/log-layout compatibility is outside scope; pin and verify the current release contract rather than retaining legacy parsing branches.

## World and content state

| State               | Owner and lifetime                                                                      | Example                                                                     |
| ------------------- | --------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| Shared observations | Source session; individual facts retain provenance/freshness and explicit invalidation. | Player identity, party membership, actor position, observed status effects. |
| Encounter state     | Encounter/pull scope, with declared retained history across phases.                     | Boss identity, selected branch, pull generation.                            |
| Mechanic state      | Mechanic instance and its child scopes.                                                 | Collected tethers, assignment round, evidence deadline.                     |
| Oopsy state         | Judgment window/encounter as declared by the rule.                                      | Damage evidence, mitigation context, deduplicated mistake records.          |

Unknown actor fields remain unknown. A missing status event proves absence only when a trustworthy complete snapshot or source contract establishes completeness. Separate party membership from encounter participation. Distinguish job eligibility for an action from current availability, which may also require level, cooldown, charges and game-version evidence.

Different memory polls, queries and log callbacks are not an atomic world snapshot. Queries carry sample time, coverage and source identity; content must check the evidence its decision requires. Wipe clears pull-owned work, while zone/player/source changes invalidate the appropriate broader state.

### Observation queries and retained evidence

World queries expose availability at the lookup boundary rather than wrapping every validated event scalar. The exact result union is provisional; it must distinguish the following cases and retain source sequence/sample time, coverage and invalidation reasons where applicable.

| Query outcome | Meaning                                                       | Example                                               |
| ------------- | ------------------------------------------------------------- | ----------------------------------------------------- |
| Available     | Evidence satisfies the requested freshness and coverage.      | A position sampled within the mechanic's allowed age. |
| Unobserved    | Required evidence has not been received.                      | No known job for a party member.                      |
| Stale         | Historical evidence exists but fails the requested freshness. | A position older than the query permits.              |
| Invalidated   | A lifecycle boundary made previous evidence unusable.         | Source loss invalidated actor snapshots.              |
| Conflicting   | Evidence conflicts without an established resolution policy.  | Competing sources disagree on a field.                |

Track field-level evidence: HP and position on one actor need not share a sample time. Preserve known zero and known empty separately from unavailable. A complete effect snapshot can establish absence within its coverage; an elapsed duration establishes an estimated expiry, not receipt of a removal event. Missing gauge layout identity remains unavailable rather than decoding an assumed layout.

| Information               | Owner     | Example                                                           |
| ------------------------- | --------- | ----------------------------------------------------------------- |
| Current shared facts      | `world`   | Party membership, observed effects, actor position.               |
| Content history/decisions | `state`   | First marked target, selected branch, assignments for this round. |
| Invocation evidence       | `capture` | Round revision, fixed target IDs and evidence references.         |
| Triggering observation    | `event`   | Original target, effect and duration for a delayed reminder.      |

Do not mirror world fields into content state just to read them later. Capture only the past evidence a decision actually requires. Invocation-owned events, captures and requests end with that invocation; mechanic termination cancels descendants without clearing unrelated module state. An effect reminder must correlate target, effect, source and application evidence. If the producer cannot uniquely identify an application, document the replacement/removal policy and uncertainty; a refresh must not silently attach an old reminder to a new application.

## Runtime and effects

The conceptual pure interface is `step(previous, input) -> { next, effects, diagnostics }`. Exact types are to be proven by the acceptance slices. The runtime owns subscriptions, routing and lifecycle policy internally; content returns effects rather than calling the host or native timers.

| Responsibility | Contract                                                                                                                                                                                                                        |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Ordering       | Preserve received-record order and advance logical deadlines explicitly. Keep the existing distinction between ordered source records and explicitly grouped normalized batches until conformance tests justify a change.       |
| Time           | Earlier deadlines execute before an observation; equality, cancellation priority and timestamp closure follow an explicit tested policy. No ambient `Date.now()` in domain decisions.                                           |
| Ownership      | Identify source, pull, owner, invocation and continuation revisions. Parent termination cancels descendants; stale results cannot mutate a replacement owner.                                                                   |
| Scheduling     | Represent delays, keyed coalescing/replacement and measured waits as owned records. Define bounds and fail explicitly rather than silently dropping work.                                                                       |
| Queries        | Emit typed requests; accept validated available/unavailable/failed/timed-out outcomes as ordered inputs. Check request identity, revision, actor coverage and freshness. Replay uses recorded outcomes, never the current game. |
| Commit         | Validate state/effect/output contracts before committing a transition. A failed continuation emits diagnostics without leaking partial state or output.                                                                         |
| Loss           | Source discontinuity cancels uncertain work and invalidates affected observations. Recovery requires an explicit valid session/reset path.                                                                                      |
| Diagnostics    | Preserve rule/owner/invocation, logical time, stage, evidence and failure/cancellation reason. Oopsy judgment evidence is a domain result, distinct from an engine error.                                                       |

KDL execution participates in the runtime through scoped predictions and timeline cues. A predicted cast cannot establish that an actor actually cast or that status evidence is complete. Keep branch, loop, synchronization and cancellation semantics from the existing timeline contract.

### Observation and trigger execution sequence

The following order refines the existing hook contract. Native timers and I/O remain adapter effects. Earlier deadlines, equal-time inputs, cancellation and timestamp closure retain the detailed [execution contract](trigger-execution-contract.md); this table does not introduce a new tie-breaking policy.

| Stage | Work                                                | Visibility and commit boundary                                                                                                                                    |
| ----- | --------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1     | Validate input and produce typed events/evidence.   | Malformed input cannot partially update observations.                                                                                                             |
| 2     | Apply shared observation and lifecycle transitions. | Validated world changes become visible to content; lifecycle termination cancels affected owners before their rules execute.                                      |
| 3     | Match and run `condition`.                          | Read the triggering event, updated world and current owner state. Process matching rules in declaration order; later rules see earlier committed content changes. |
| 4     | Run `preRun`.                                       | Validate and commit immediate collection and explicit capture before continuation coalescing.                                                                     |
| 5     | Schedule owned continuations.                       | Preserve the original event; apply declared once/replace policies without discarding admitted collector facts.                                                    |
| 6     | Check `guard` and prepare declared queries.         | Read current world/state; freeze request coverage and revision before emitting I/O.                                                                               |
| 7     | Run `resolve` with applicable query outcomes.       | Original event, current world/state, explicit captures and correlated results have distinct meanings.                                                             |
| 8     | Run `postRun`, validate and commit.                 | That continuation's state/output/effect changes commit together; postRun is neither presentation completion nor guaranteed cleanup.                               |

A content exception does not roll back a valid shared observation or an earlier committed preRun. Reject only the failing content transition and report the failure with its stage/owner/evidence. Handle cancellation and errors through the existing owned cleanup contract. Query replies must match request identity, owner generation, frozen actor coverage, freshness and revision; a newly expanded target collection cannot reuse an older partial reply as complete evidence.

### Authoring examples

These examples illustrate the proposed context, not implemented world-query APIs. A simple rule retains the checked prototype's short form:

```typescript
rule({
  id: "raidwide",
  on: { kind: "StartsUsing", abilityId: ["BB14", "C24A"] },
  alert: text("raidwide"),
});
```

An identity helper accepts the event and player evidence explicitly and returns `"yes" | "no" | "unknown"`. Missing identity must not satisfy a negative self-target condition.

```typescript
rule({
  id: "personal-reminder",
  on: { kind: "GainsEffect", effectId: "D71" },
  condition: ({ event, world }) => identity.targetIsSelf(event, world.player) === "yes",
  delayMs: ({ event }) => Math.max(0, event.durationMs - 3000),
  // Recheck current identity because the original event survives the delay.
  guard: ({ event, world }) => identity.targetIsSelf(event, world.player) === "yes",
  resolve: ({ event }) => text("personal", { target: event.targetId }),
});
```

The second example demonstrates identity and time visibility only. A production effect-expiry reminder additionally needs the application correlation and early-removal cancellation contract above; identity alone does not establish that the effect is still active. Message keys/variables come from the content's TOML catalogs.

## Shared utilities and semantic output

| Work             | Design and verification                                                                                                                                                                                                                                                                                                                                                                        |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Job role table   | In `src/resources/ffxiv/jobs.ts`, key the existing ID and role mapping by stable abbreviations such as `PLD: { id: 19, role: "tank" }`. Derive the reverse lookup used by `jobRole(id)` from the table. Preserve every current role and the unknown-ID result. Read localized job names from the generated resource snapshots.                                                                 |
| Party selections | Add pure selectors in `src/engine/world/party.ts` with the first encounter that uses them. Expose them through `world.queries()` and use the existing membership and roster observations. For example, `partyMembersByRole("healer")` distinguishes a known empty result from missing or incomplete evidence. Verify membership changes, missing job data, and invalidation in ordered replay. |
| Domain helpers   | Use the upstream party and utility modules as a capability inventory. Implement job, action, party, and geometry helpers in their respective modules as content requires them. Expose the supported subset through the content authoring interface.                                                                                                                                            |

Store observations separately by actor or source and compose them at query time. This uses the ECS-style separation of entity identity from its data. Ordered input events update the immutable world snapshot, and mechanics read the snapshot at the execution point defined by the runtime. Use the existing world and scheduler for both live input and replay.

### Job classification and action eligibility

| Interface                                                                 | Implementation and checks                                                                                                                                                                                                                                                    |
| ------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Role enumeration and `isTankJob`, `isHealerJob`, `isDpsJob`               | Expose a read-only role list when a caller needs enumeration. Derive role predicates from the same lookup as `jobRole(id)`. Test that current IDs retain their roles and unknown IDs match no role.                                                                          |
| `isMeleeDpsJob`, `isPhysicalRangedDpsJob`, `isCasterDpsJob`               | Use an explicit DPS category. Test that each classified DPS job matches its category and that tanks and healers match none.                                                                                                                                                  |
| `isCraftingJob`, `isGatheringJob`, `isCombatJob`, `isLimitedJob`          | Use explicit job categories and an independent limited-job flag. Unrecognized IDs match none of these predicates.                                                                                                                                                            |
| `canStun`, `canSilence`, `canSleep`, `canCleanse`, `canFeint`, `canAddle` | Map each effect to its applicable actions and check job eligibility using shared action data. Include level and edition when they affect eligibility. Return an explicit unknown result when required evidence is unavailable. Test eligible, ineligible, and unknown cases. |

Eligibility expresses whether a job can learn or access an applicable action. Current availability depends on observations such as cooldowns or the equipped actions of a limited job. Keep these observations separate from the eligibility query. Use validated game data and project-owned rules for the classification and action mappings.

| Module                | Shared behavior                                                                | Constraint                                                                                                                       |
| --------------------- | ------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------- |
| Jobs/actions          | Job and role mapping, action properties, versioned eligibility rules.          | Unknown job/version is explicit; static eligibility does not imply current usability.                                            |
| Party/actors          | ID lookup, role selection, identity and completeness checks.                   | Stable actor IDs drive identity; localized names are display or explicit parser input.                                           |
| Geometry              | Distance, heading, rotation, direction and ordering.                           | Coordinate origin, axis orientation and reference frame are explicit.                                                            |
| Combat interpretation | Damage-field interpretation and status/immunity predicates.                    | Preserve producer semantics and uncertainty; test real field mapping before claiming live support.                               |
| Messages              | Common TOML catalogs, typed keys/variables and reusable response constructors. | Keep parser language, content language and UI language independent. Preserve semantic values until localization where practical. |
| Replay/testing        | Ordered input, logical time, expected state/output and diagnostics.            | Tests cross the same execution interface as live consumers.                                                                      |

Extract utilities from migrated consumers and the upstream feature inventory. Avoid requiring every utility to access a large mutable context; pure calculations accept only the facts they need.

Identity predicates use explicit unknown results; party partner selection reports missing or ambiguous candidates rather than choosing arbitrarily. Coordinate functions declare axes/reference frames. Static job/action eligibility does not promise cooldown, charges or current usability. Raidboss and oopsy use the same event interpretation, world queries and logical scheduler rather than private parsers, caches or timers.

| Consumer | Semantic output                                                            |
| -------- | -------------------------------------------------------------------------- |
| Raidboss | Alerts, arena instructions and timeline rows/cues.                         |
| Oopsy    | Subject, judgment kind, severity, supporting observations and uncertainty. |

Outputs have stable owner-qualified identities and explicit update/retract semantics. Presentation chooses layout and localization; adapters handle audio. Reopening a view or silently correcting an output must not replay sound. A new semantic occurrence can announce according to preferences. Owner cancellation, output expiry and retained historical judgments require separate explicit policies.

## Migration and acceptance

The [Rot scheduling fixture](../src/content/pilots/complex/hello-world-scheduling.test.ts) makes the TypeScript inference tradeoff concrete. In TypeScript 6.0.3 scratch probes, a nested event discriminator in a plain union array left an inline callback untyped. A flat discriminant in a mapped union inferred single-family fields. A generic helper inferred capture types, but a consumer before its producer exposed property-order dependence. Explicit capture typing or separate inference stages avoided that ordering constraint. Compare a direct warning, cross-family OR and the delayed Rot guard before choosing a public surface. Preserve one invocation per rule when OR clauses overlap, and preserve runtime validation, replacement and stale-application guards.

| Existing code                                                    | Treatment                                                                                                                                                  |
| ---------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `protocol-log.ts`, `log-input.ts`, `input-protocol.ts`           | Reuse validated parsing and transport checks; map into the common event catalog and test all current representations.                                      |
| `session.ts`, `trigger-authoring.ts`, test reference executor    | Converge on one runtime and author interface. Preserve supported hook behavior and failure handling while retiring duplicate execution paths after parity. |
| `timeline-runtime.ts` and KDL readers                            | Reuse execution semantics; connect ownership, cues and cancellation to the shared runtime.                                                                 |
| Registry, settings, TOML catalogs, Svelte/Canvas and C# adapters | Preserve current behavior and user data; change their contracts only as required by a complete migrated slice.                                             |

| Acceptance slice | Required evidence                                                                                                                                                       |
| ---------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Raidboss         | Delayed personal alert, changing evidence, timeline cue and wipe/source-loss cancellation; repeatable state and output.                                                 |
| Oopsy            | One damage/immunity judgment with explicit attribution, evidence and incomplete-data behavior.                                                                          |
| Shared behavior  | Both slices coexist without private log parsers or schedulers; settings and query outcomes replay deterministically; update/retract never repeats old audio.            |
| Regression       | Current structured Summerford behavior, timeline tests and complex pilot decisions retain their documented semantics or receive an explicit reviewed migration mapping. |
| Cost and host    | Measure sustained representative input, queued work, retained state and output updates. Windows/ACT/region checks remain separate release gates.                        |

| Cross-cutting acceptance    | Required proof                                                                                                                                                  |
| --------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Source identity and routing | Ability/AOE remain distinct; source rules are not invoked again by interpretation fanout; dual-channel occurrence policy is tested.                             |
| Observation queries         | Zero/empty versus unavailable, field-level age, partial versus complete snapshots, source conflict and invalidation.                                            |
| Hook visibility and failure | Updated world at admission, declaration-order state visibility, retained event versus current state/capture, and valid world updates surviving content failure. |
| Ownership and evidence      | Removal/refresh/reapplication, overlapping mechanics, player changes, stale query replies, cancellation and release of retained evidence.                       |
| Uncertainty and predictions | Unknown identity does not match negative self-targeting; estimated effect expiry and KDL predictions never become observed removal/cast evidence.               |

Start with a pinned upstream inventory covering `data`, `matches`/`NetMatches`, matchers, party helpers, conditions, responses, outputs, utility functions and actual oopsy consumers. Record implement/change/defer status, dependencies and test evidence for each capability. The inventory is a behavior checklist, not a mandate to copy the original architecture.

Implement complete slices incrementally; keep existing consumers operational until replacements pass parity checks. Temporary adapters must have a named removal milestone. Delete superseded catalogs, schedulers and adapters once their consumers migrate. This design does not authorize a destructive rewrite or claim that existing Windows evidence validates the replacement.
