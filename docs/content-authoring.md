# Content authoring

Use TypeScript for encounter reactions, KDL for predicted timelines and control flow, and TOML for localized content. Live input and replay use the same engine. Runtime loading of external user-authored files is not supported; content is compiled with the project.

| Reference                                                                   | Owns                                                                     |
| --------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| This guide                                                                  | Encounter structure, rule authoring, ownership and verification workflow |
| [Timeline format](timeline-contract.md)                                     | KDL grammar, synchronization and execution                               |
| [Translation](translation-contract.md)                                      | Catalog tables, matching, interpolation and fallback                     |
| [Authoring API](../src/content/api.ts)                                      | Public imports for types, responses, geometry, memory and state updates  |
| [Checked example](../tests/fixtures/timeline-authoring/trigger-bindings.ts) | Real cue declarations compiled and tested with the project               |

## Encounter files

Place an encounter under `src/content/encounters/<expansion>/<category>/<encounter>/`. Follow existing names, such as `07-dt/raids/r1n`; use lowercase kebab-case and distinguish difficulties. Create directories when they contain content. Miscellaneous training lives under `00-misc`.

| File                 | Purpose                                                                     |
| -------------------- | --------------------------------------------------------------------------- |
| `encounter.ts`       | Export the result of `defineEncounter(...)` as `encounter`                  |
| `en.toml`, `ko.toml` | Required sibling catalogs; empty tables are allowed where no text is needed |
| `timeline.kdl`       | Optional schedule, lifecycle signals, synchronization, phases and branches  |
| `*.test.ts`          | Encounter-specific replay and regression cases                              |
| `assets/`            | Resources used by this encounter, when needed                               |

The [registry](../src/content/registry.ts) discovers `encounter.ts` and supplies the sibling catalogs and timeline. The [content compiler](../src/compiler/compile-content.ts) merges the catalogs with global text, derives message parameters and compiles the optional KDL. This runs in Vite for production builds and during encounter registration on the development server. Trigger binding and i18n use the resulting catalogs directly. Use a unique stable encounter ID and unique rule IDs. `zoneId` is one hexadecimal territory ID or a nonempty list. Several definitions may operate in the same territory.

```ts
import { type EncounterDefinition, defineEncounter } from "$src/content/api";

// Fictional ability and territory IDs demonstrate a cast-triggered warning.
export const encounter = defineEncounter({
  id: "example-cast",
  zoneId: "123",
  triggers: [
    {
      id: "cast-warning",
      eventKind: "StartsUsing",
      match: { abilityId: "A001" },
      alert: { messageKey: "move", severity: "alert" },
    },
  ],
} satisfies EncounterDefinition);
```

Add `move` to each catalog's `[messages]`. No KDL timeline or local-player combat flag is required for an ordinary log rule. Import shared authoring types and functions from `$src/content/api`; keep encounter-local helpers/resources in nearby files. Keep host and presentation effects outside content callbacks.

Use `satisfies EncounterTriggers<State>` for a separate trigger array, or `EncounterTriggers<State, Groups>` when it contains event groups. Inline callback types are inferred. For extracted callbacks, `RuleContext<"Tether", State>` supplies the narrowed event and read-only state. `updateState` returns the next snapshot; `postRun` returns a decision. For nested updates, `produce` is optional:

```ts
import { produce } from "$src/content/api";

// Return a new state while keeping the engine's original snapshot unchanged.
updateState: ({ state }) => produce(state, (draft) => {
  draft.flesh.splits += 1;
}),
```

Keep state as serializable data. Actor views and other query objects belong to callbacks; retain IDs and computed assignments in state rather than methods, Map/Set instances or mutable query objects. Pure domain calculations can continue returning their next data directly.

## Matching and lifecycle

Use stable event IDs when available. String alternatives within one field are ORed; distinct fields are ANDed. Event-family fields and callback values are narrowed by `eventKind`; consult the authoring type rather than copying fields from another family.

| Declaration                                        | Meaning                                                                                 |
| -------------------------------------------------- | --------------------------------------------------------------------------------------- |
| `match: { abilityId: ["A001", "A002"] }`           | Either ability                                                                          |
| `match.phase`                                      | Restrict to canonical progression IDs such as `fight/opening` (steps or choice options) |
| `eventKind: "gameLog"`                             | Require a channel `code` and bounded `match.text`                                       |
| `match.text: { logText: "start", mode: "suffix" }` | Read aliases from `[logText]`, allowing a character-name prefix                         |
| `match.text: { value: "start", mode: "prefix" }`   | Explicit literal with variable trailing text                                            |
| `eventGroup` with `events`                         | One rule instance handles multiple declared event families                              |

GameLog matching defaults to exact. Other modes must be explicit; use catalog patterns for localized text. [Translation](translation-contract.md#matching-game-input) defines name replacement and KDL `@logText` expansion. The compiled filters are shared with host subscription, so unsupported input requirements fail preparation instead of silently executing a subset.

Use `matchTable("abilityId", [["A001", "left"], ["A002", "right"]])` when a trigger both matches IDs and looks up a value from each ID. The table exposes a nonempty `keys` tuple and `get(id)` for lookup. Tables for `abilityId`, `markerId`, status `count`, and MapEffect `flags` and `location` use the same hexadecimal value comparison as event matchers. Two keys that differ only in case or leading zeroes are an authoring error.

The log schema marks fields that compare as hexadecimal values, including status `count` and `effectId`, ability IDs, head markers, and actor IDs. Write either `"02"` or `"2"` in a `match` or `cancelOn` filter. Trigger callbacks receive uppercase hexadecimal strings in a consistent form. Status `count` and ability IDs use the shortest spelling, such as `"2"`; head markers use at least four digits and actor IDs use at least eight. Use `matchTable` to look up a value regardless of the spelling of its key. Empty values stay distinct from zero. Name and chat text comparisons use their own matching rules, and GameLog codes retain their host-filter spelling.

Use [`criterionActionTable`](../src/content/criterion-action-table.ts) with explicit pairs when a shared Criterion rule matches and looks up different action IDs in each difficulty. Each row contains the normal ID, the Savage ID, and the mechanic value for both. Spells observed with a common ID can use an ordinary match field.

For match-only rules, `criterionActionMap` binds the difficulty to an explicit map of normal and Savage IDs. Its selector accepts only declared pairs. Write a verified common ID directly in the match.

For a simple cast warning, pass a shared response or fixed `callout(...)` to `onCast("actualize", { abilityId: "9398", source: boss }, responses.aoe())`. Pass `{ condition }` as the fourth argument to gate the warning at receipt. Use a trigger object when you need timing, state updates or other hooks.

When several simple casts share a source and receipt condition, bind them once with `const cast = castsFrom(boss, { condition })`. Each `cast(id, abilityId, output)` produces a trigger in declaration order.

Use `ActionEffect` for each affected target and `ActionExecution` for one observation per action. An execution carries the caster and ability fields from the first received 21 or 22 row, including when the first target row is missing. Target fields belong to `ActionEffect`. The same source, ability and packet sequence identify a single action until the next territory entry or source reset. Choosing which executions belong to a mechanic round still belongs to the encounter.

| Scope                                      | State and pending-work lifetime                                                                      |
| ------------------------------------------ | ---------------------------------------------------------------------------------------------------- |
| `encounter` (default for log rules/groups) | Starts lazily on matching input; closes on encounter reset                                           |
| `phase`                                    | Requires an active phase and closes with it                                                          |
| `territory`                                | Survives encounter resets, receives no shared encounter state, closes with territory/source lifetime |
| Timeline cue                               | Inherits its KDL occurrence's ownership                                                              |

An encounter can declare `resetOn` using log matchers or an observed game-combat transition. Use `{ combatTransition: "entered" }`, `"left"`, or `"changed"` to reset on one or both edges. Numbered combat logs and Overlay callbacks share the same rule. Initial, repeated and restored snapshots establish no transition.

On a combat-entry reset, the same observation can start a fresh KDL timeline after encounter state and pending work are cleared. A matching explicit log reset takes precedence if both reset rules match the input.

Declare `rootActor(event)` only when a single persistent primary actor defines the encounter lifetime; omit it for multi-boss or intentional replacement actors. It receives the same normalized event fields as trigger callbacks. Source loss clears pending work. Replays must exercise resets and actor replacement, not just the successful mechanic.

## State and delayed rules

Callbacks are synchronous and receive read-only observations. Return replacement data; do not mutate snapshots, perform I/O or introduce ambient timers/randomness.

| Stage / field                 | Responsibility                                                                    |
| ----------------------------- | --------------------------------------------------------------------------------- |
| `condition`                   | Admit or reject an observation                                                    |
| `initialState`, `updateState` | Initialize/replace encounter-wide JSON state                                      |
| `initialLocalState`, `preRun` | Initialize/replace private rule-instance state                                    |
| `capture`                     | Retain plain values from receipt for later use                                    |
| `delayMs`                     | Schedule work on the engine clock                                                 |
| `guard`                       | Recheck before execution, replies and timeouts; false drops the continuation      |
| `resolve`                     | Supply values for a static log alert                                              |
| `postRun`                     | Return a validated decision: output, next state, retractions or task cancellation |

For shared state, give `EncounterDefinition<State>` a concrete state type and definition-level `initialState`. Later rules see committed replacements in declaration order. For example, `updateState: ({ state }) => ({ ...state, count: state.count + 1 })` increments a shared counter.

Delayed work sees the original event/capture with state and world at its logical deadline. Receipt hooks run before pending-task policy is applied. `instance(event)` separates private state. A task policy applies to one pending invocation per rule or event group, owner, and instance. Use `task.key` when several pending invocations within that scope need separate identities.

For instance-wide cleanup, return `{ localState: {}, cancelTasks: true }` from `postRun`. This clears that instance's facts and cancels all its pending work, including unnamed tasks and queries, without touching other instances or groups. Use `cancelTasks: ["key"]` to select named tasks instead. For example, R1N's Mouser group joins teleport, cast and actor-lifetime handlers by actor ID: removal cancels the old actor's casts before a replacement actor can provide new tile evidence. Stateless groups can use `EncounterDefinition<SharedState, Groups>` without adding an empty shared-state initializer.

For an encounter-scoped group with repeating rounds, declare `round: { startOn: "round-opener", endOn: "round-resolution" }`. The names refer to other accepted encounter triggers or groups. `endOn` is optional when the next opener already supplies the boundary. A boundary discards that group's local state and pending tasks or queries. Only a start makes its handlers active. Declare boundary rules before dependent handlers if both can accept the same observation. Each `events` entry can be one handler or an ordered list of handlers of the same event kind. Use named task keys for distinct deadlines in one group. Encounter-wide state and output retractions are controlled separately.

`capture` returns a record of JSON values: strings, finite numbers, booleans, `null`, arrays, and nested records. The engine validates, copies, and deeply freezes it before scheduling; later changes to the returned data cannot change the captured snapshot. Use `null` for absent values rather than sentinel numbers. Functions, actor views, `undefined`, and non-JSON objects are not capture data. Private `localState` and resolved message parameters remain flat string/number records.

Declare a capture on the individual trigger with `satisfies EncounterTrigger<State, Capture>`. A named type, an inline object type, or an entry from a local type map all work. The type name does not need to match the trigger ID.

```ts
type Captures = {
  landing: { castEnd: number };
};

const landing = {
  id: "reign-landing",
  eventKind: "StartsUsing",
  capture: ({ nowMs, event }) => ({ castEnd: nowMs + event.castTimeMs }),
  delayMs: ({ capture, nowMs }) => capture.castEnd - nowMs,
  postRun: ({ capture }) => ({
    alerts: [callout("warning", { expiresAtMs: capture.castEnd + 3000 })],
  }),
} satisfies EncounterTrigger<State, Captures["landing"]>;

const triggers = [
  landing,
  { id: "simple-warning", eventKind: "StartsUsing", alert: { messageKey: "warning" } },
] satisfies EncounterTriggers<State>;
```

Only capture-consuming declarations need the individual annotation; ordinary triggers need no type-map entries or `null` placeholders. `EncounterTrigger<State>` remains available for the general JSON record contract. A concrete capture shape requires a producer, and optional fields must be omitted when absent rather than set to `undefined`.

For a grouped trigger, annotate each capture-consuming handler inside `events`:

```ts
StartsUsing: {
  capture: ({ event }) => ({ castEnd: event.castTimeMs }),
  delayMs: ({ capture }) => capture.castEnd,
} satisfies EncounterHandler<State, "StartsUsing", Captures["landing"]>
```

Use `undefined` as the handler's state type for territory groups. Each handler retains its own event and capture types; `ActionEffect` accepts both action-effect protocol kinds. `EncounterDefinition<State, Groups>` and `EncounterTriggers<State, Groups>` compose these declarations directly, including spreads from other modules. Their second argument maps event-group names to event kinds; no capture map is needed on the collection.

The declared, deeply readonly capture reaches `delayMs`, `guard`, `request`, watch callbacks, task keys/cancellation, `resolve`, `outputId`, `response.evaluate`, and `postRun`, regardless of property order. Receipt hooks still see state/event only. Collection types store the individually checked callbacks without exposing a common capture shape; add the individual annotation before reading capture fields in an inline trigger or handler.

`defineEncounter` checks that the declared options and produced captures satisfy reusable callbacks, including grouped handlers. Use `satisfies` on definitions and extracted trigger lists so TypeScript retains the concrete types for this check. A broad annotation such as `: EncounterDefinition` or `: EncounterTriggers` can erase the types needed to detect a mismatch. Use `EncounterTrigger<State, Capture>` or `EncounterHandler<State, Kind, Capture>` to type an inline callback's capture.

| Task policy                | Repeated receipt in the same scope and with the same key, if supplied                                                              |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `replacePending` (default) | Replace the pending invocation and deadline                                                                                        |
| `keepPending`              | Keep the existing pending invocation; later receipt hooks still run. After completion/cancellation, another task can be scheduled. |

Use `task: { cancelOn: { triggerId: "phase" } }` to cancel older pending invocations when the named trigger or event group accepts an observation and commits its receipt work. An array of trigger IDs accepts several boundaries. Suppressed, condition-rejected or invalid receipt hooks do not cancel anything. Cancellation occurs at receipt, without waiting for a delayed callback; work admitted by the same input belongs to the new invocation and remains pending. References use the authored trigger/group ID and must exist in the encounter.

With neither a policy nor a key, receipts queue independently, including alongside policy-managed invocations in the same event group. A key without a policy defaults to replacement. Selective cancellation by key applies to explicitly keyed tasks.

In a round group, `task: { key: () => "reminder", oncePerRound: true }` admits one successful schedule per instance and key until the group starts a new round. Later accepted observations can still update state and collect facts. Finishing or canceling that task does not reopen its key. Use a pending policy for decisions that should accept another schedule after the previous invocation completes.

For raw observations that do not need another trigger's admission rules, use `cancelOn: { on, matches }`. Its matcher uses the same name translations as trigger matchers. Both forms cancel pending queries and watches, but do not erase shared facts, reset suppression/local state, or retract already displayed advice. Positive delays at the exact timestamp remain open to ordered input until a tick closes that instant. Earlier deadlines use the previous observation snapshot; equal deadlines use rule declaration order, then invocation order.

## Actor and query evidence

Use `world.player` for local-player evidence and `world.actor(event.targetId)` for a particular recipient. Their `job(maxAgeMs?)` result distinguishes available, stale and unobserved data. `isJob("BLU")`, `isRole`, `isCategory` and `hasCapability` return true only for available, known metadata. Static capability membership does not establish level, cooldown or target susceptibility.

Use `world.player.matches(event.targetId)` for self checks and `world.actor(event.sourceId).matches(otherId)` for identity comparisons. The view handles case and padding; `.id` returns the canonical actor ID or `undefined`. Missing identities and sentinel IDs never match each other. A valid ID does not require a job or position observation. These methods compare identity, not actor generation.

`world.partyRoster()` and `world.partyMembership()` use canonical actor IDs so content can use them as keys alongside log event IDs. Position and status snapshot lookups accept equivalent ID spellings.

Use `classifyTarget({ event, world })` when a callout needs both target identity and wording. Its `relation` is `self`, `other`, or `unknown` based on actor IDs. Its optional display name is independent of that relation and excludes empty names and casts targeting their own source.

`world.combatStart()` returns the receipt `{ elapsedMs, sequence }` of an observed out-of-combat to in-combat transition, or `undefined`. Numbered logs and host callbacks use the same transition rule as timeline startup. First/restored in-combat snapshots do not establish a start; repeated snapshots preserve the original receipt. Leaving combat, unavailable combat data, source loss or an encounter invalidation makes that start unavailable to the encounter. This is historical evidence, not a game-measured pull timestamp or proof that every subsequent mechanic was received.

`world.latestStatusApplication(targetId, effectIds)` finds the latest observed application among the supplied status IDs on one actor. The result carries the gain or its observed removal. The query follows observed applications across encounter resets in the same territory. Use it for status-derived facts such as the current Phantom Job, where the application remains useful independently of an estimated duration.

Actor views belong to one callback snapshot. After a delay, read a new view. If the original actor must still be present, capture its `generation` and compare it in `guard`; a reused ID must not inherit the previous actor's warning. Identify actors by their IDs rather than translated names.

| Query feature                                        | Contract                                                                                                |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `request` with `actorIds`, `maxAgeMs`, `timeoutMs`   | Request a batch of actor position evidence after delay/guard                                            |
| `request` with `targetName` instead                  | Request distance to the nearest exact-name combatant from the local player                              |
| `request` with `bnpcId` instead                      | Discover all actors of a numeric game BNpcID in the current snapshot; returned samples include `bnpcId` |
| `watch: { intervalMs, timeoutMs, until, onExpire? }` | Repeat requests within a total budget; success runs normal output hooks, expiry runs only `onExpire`    |
| Query outcome                                        | Distinguish fresh, stale, unavailable and timed-out evidence; do not manufacture coordinates or HP      |

Position samples can include `heading`, `health` and `z`. The `z` field is the actor's height from ACT's `PosZ`. Heading uses ACT radians (south zero, east π/2). Both use the sample's `sampledAtMs`, preserve zero, and are omitted when unavailable or nonfinite. Actor position queries reuse a fresh, complete host snapshot or request a shared memory scan. If it is still stale or missing requested coordinates, acquisition waits for subsequent periodic samples within the original `timeoutMs` budget (clamped by `watch`). The engine reports timeout at that deadline; it rechecks freshness when a reply arrives. A stale actor/NPC reply is traced but keeps the same request pending for subsequent periodic samples. The host stops after the engine accepts a reply and sends cancellation, or when the original deadline or owner ends. Repeated observations of the same host snapshot are not resent; no additional scan frequency is introduced. Consequently, missing evidence can delay a fallback until timeout instead of failing immediately. Keep a generic early warning separate when it must not wait for positional evidence. Use optional `notBeforeMs` to require a sample at or after a mechanic boundary, and `required: ["heading"]`, `["health"]`, or both for actor/NPC queries. Omitted requirements preserve position-only behavior. `missingPositionRequest` forwards its heading and lower-time requirements automatically. These conditions are checked by both host acquisition and engine reply validation. This does not guarantee a sample within a tight age budget. Named-target distance queries retain their separate measurement path and do not wait for periodic actor samples. A delayed actor-dependent calculation must also check actor generation and that its mechanic still owns the result.

Query support depends on the active region/build; a distance result does not establish native heading or HP support. A watch must issue a request on each attempt. Its next interval begins after a reply or attempt timeout, and only successful `until` evaluation runs output/completion hooks. Scope closure, task replacement and source loss cancel it. See the [Summerford implementation](../src/content/encounters/00-misc/summerford-test/encounter.ts) for concrete distance and HP queries; [query schemas](../src/engine/input/position-query.ts) own batch and timing limits.

NPC discovery uses a positive integer `bnpcId` (for example, `17327`), not an actor ID or BNpcNameID. An empty `positions` result means a valid snapshot contained no matches; an unavailable snapshot or a matching actor with unreadable coordinates yields `unavailable`. Empty results require a batch `sampledAtMs` so their freshness can be checked too. The host supplies this timestamp for every batch; nonempty replay results may instead carry only the individual sample timestamps. The engine checks every supplied timestamp and rejects duplicate actors, mismatched or missing NPC kinds, and stale/future samples. Content must validate the count and layout its mechanic needs; an empty discovery does not prove mechanic completion.

The total watch budget starts at its scheduled first request time, after `delayMs`. If the next interval would reach or cross the deadline, the task waits for the deadline without issuing another request. Optional `watch.onExpire` runs once with `nowMs` set to that deadline and `lastQuery` set to the latest validated outcome (including `stale`, `unavailable` or `timeout`), or `undefined` if no request ran. It receives the original event/capture and current owned state, but no `query`, and returns the same validated decision shape as `postRun`. Expiry does not execute the success `alert`, `response`, `resolve` or `postRun`; omitting `onExpire` keeps expiry silent. A false guard or owner/task cancellation cancels expiry too. A successful reply exactly at the deadline wins if processed before a tick closes that instant; failed replies at that instant expire. Late ticks retain the logical expiry time rather than moving it to receipt time.

Use `eventKind: "ActionEffect"` when a reaction should accept both single-target line 21 and multi-target line 22. The compiler shares the rule's suppression, local state and task ownership across both families. Callbacks retain the original `event.kind` (`Ability` or `NetworkAOEAbility`) and snapshots. The physical `Ability` and `NetworkAOEAbility` matchers remain available for rules requiring one family. `StartsUsing` exposes optional `x`, `y`, `z` and `heading` values; blank producer fields stay blank, and an unavailable coordinate must not become zero.

When a mechanic handles one action across multiple target rows, use `actionExecutionKey(event)` to compare packet identities. It normalizes hexadecimal case and leading zeroes in the source ID, ability ID and action sequence. Keep the lifetime of the mechanic's evidence local to its trigger.

## Alerts and shared responses

Use a static `alert` for a fixed message, `postRun` for encounter-specific decisions, or a reusable `response`. Compilation derives the allowed display/speech keys and required substitution values from the merged encounter and global catalogs. Dynamic decisions are validated before any state or output is committed; callbacks are never evaluated during compilation.

| Alert field                               | Meaning                                                                                             |
| ----------------------------------------- | --------------------------------------------------------------------------------------------------- |
| `messageKey`, `speechKey`                 | Exact catalog IDs for visible text and optional speech                                              |
| `severity`, `durationMs`, `sound`, `icon` | Presentation settings validated by the shared schemas                                               |
| `display: false`                          | Audio-only output; requires speech or sound                                                         |
| `outputId` or decision alert `id`         | Update an owned alert silently; retract it explicitly or when its owner closes                      |
| `instruction`                             | Diagram paired with a translated text alternative                                                   |
| `countdownMs`                             | Optional positive integer duration for a visual countdown, starting at the alert's logical due time |

Replay diagnostics distinguish the first issuance of an owned alert, updates, withdrawals and restoration after withdrawal. Updating or restoring the same output ID is silent while its owner is still active.

With sound effects enabled, newly displayed alerts are eligible for the cue for their severity. An unspecified severity uses `info`. An authored `sound` overrides the cue and can also play on an audio-only alert. When multiple cues are eligible in one batch, the first alert at the highest severity supplies the effect.

The engine handles receipt, waiting and completion separately: receipt hooks collect state and capture a snapshot; delayed/query tasks retain that capture; completion evaluates against the logical deadline's state and world. Static alerts, responses and direct decisions become one output batch internally. All alerts are constructed before applying retractions, cancellation or completion state. A failure does not roll back receipt hooks already committed. Return a nonempty diagnostic identifier such as `"insufficientEvidence"` or `"position.beforeWindow"` when evidence is missing; it records a reason without retrying or emitting an alert. Keep names and captured values out of diagnostic identifiers.

Import `responses` from `$src/content/api`. The trigger still owns matching and timing:

```ts
// Reuse output selection while keeping the mechanic's fictional cast ID local.
{
  id: "raidwide",
  eventKind: "StartsUsing",
  match: { abilityId: "A002" },
  response: responses.aoe(),
}
```

Shared factories include `aoe`, `bigAoe`, `spread`, `knockback`, `goLeft`, `goRight`, `getBehind`, direction sequences, `stopMoving`, tankbusters and stacks. `sharedTankBuster` distinguishes self, known tank/healer sharing and known DPS avoidance; an unavailable role retains a general information callout. `awayFrom(fallback)` identifies whether to move away from the group or a named target and uses the supplied alert when the target is unknown. `interruptOrOut()` adds the cast interruption option when the player's job supports it. Their [implementation](../src/content/global/responses/index.ts) and tests define branch/default behavior. Omitted options preserve defaults; explicit `speechKey: undefined` disables speech. A `response` cannot be combined with static `alert`, `resolve` or `outputId`; its `postRun` may complete state/cancellation work but cannot emit additional alerts. Local `ResponseDefinition` values provide a pure `evaluate` returning alerts/diagnostics, without state changes.

For local decisions, `callout("warning", { severity: "info", durationMs: 10000 })` creates an alert with the same display and speech key. Its default is `alert` for 3000 ms; its options accept the decision alert fields, including values and explicit speech suppression.

`responses.tankBusterSwap()` gives tanks a swap alarm when the cast targets another actor. The target and non-tanks get a buster alert. A missing recipient or a cast that targets its own caster gets a general buster alert. Use `swapWithoutTarget: true` to retain an established swap alarm for tanks when the recipient is unavailable.

Reuse `global.getOut`, `global.sides`, `global.healerGroups`, `global.getTowers`, `global.stackWithPartner`, and `global.tankCleaveOnYou` when both the meaning and wording match. Sharing a message does not change target selection, severity or timing. Dynamic local message families can reference these with `$t(global.getOut)` instead of adding branches just to select a shared key. Keep differing translations and mechanic-specific composite instructions local.

`responses.spread()` defaults to `info`, matching the source response. Use an explicit severity when the mechanic needs it, for example `responses.spread({ severity: "alert" })` for R6S Lightning Storm.

Use `responses.stun()` for stun-only mechanics and `responses.interrupt()` for interrupt-only mechanics. Both name the observed cast source and emit a warning only when the local job has the corresponding capability. Use `responses.stunOrInterrupt()` when either action works. It prefers interrupt when the job has both capabilities.

The global catalog also provides `getUnder`, `stacks`, `cardinals`, `intercards`, `clockwise`, `counterclockwise`, `outSpread`, `tankTethers`, `baitPuddles`, `protean`, `move`, `spreadThenStack`, `defamationOnYou`, `rolePositions`, `getIn`, `near`, `far`, and `avoidTankCleaves`. Preserve singular/plural wording and full/abbreviated compass names when choosing a shared key.

Use `world.player.role()` or `world.actor(id).role()` when branching on a combat role; an unavailable or unknown job returns `undefined`. The optional maximum age has the same meaning as `job(maxAgeMs)`. Use `isRole` for a positive role check; negating it does not establish another role.

For receipt-relative warnings, `delayMs: beforeEffectExpires(5000)` warns five seconds before the received effect duration ends, and `delayMs: beforeCastEnds(2000)` warns two seconds before the received cast time ends. Both clamp shorter durations to zero. They do not query remaining time, change cancellation, or move the trigger's receipt clock.

Geometry exports `cardinals` (N/E/S/W), `intercardinals` (NE/SE/SW/NW), and `isCardinal`. Both lists start at their northernmost clockwise entry; keep mechanic-specific orderings local.

Decision alerts from `postRun`, `response.evaluate` or `watch.onExpire` can use `expiresAtMs` instead of `durationMs` to preserve an absolute end time across delayed queries or sparse input. For example, `callout("warning", { expiresAtMs: originalDueMs + 8000 })` does not receive the default 3000 ms duration. The fields are mutually exclusive. The engine preserves the alert's logical `dueMs` and derives its duration so that `dueMs + durationMs` equals `expiresAtMs`. If the expiry is at or before the current input time, the alert produces neither display nor audio; a keyed replacement retracts its previous output. Valid state updates and task completion still commit. Invalid alert fields still reject the entire decision, including when the alert has expired. Static alerts and timeline cues continue to use relative durations.

For a numeric screen countdown, use `callout("warning", { durationMs: 8000, countdownMs: 5100 })`. The overlay shows a Lucide Clock icon and a fixed-width number such as `5.1` beside the translated text, updates at 100 ms intervals, and holds `0.0` if the alert remains visible after the countdown ends. Numbers follow the UI language; the speech text remains unchanged. Omit `countdownMs` to disable the icon and numeric display. It does not extend `durationMs`: set the display duration explicitly if the countdown must remain visible to its deadline. Delayed delivery uses the original `dueMs + countdownMs` deadline rather than restarting the timer. Keyed replacements supply their own countdown; retraction, wipe and source loss remove it with the owning alert. Static log alerts, decision alerts, shared responses and timeline cue alerts accept the same field.

## Coordinates and memory evidence

Content and world share the memory-field readers in `engine/log/memory-fields.ts`: missing and duplicate fields stay unavailable, and finite ACT numbers include exponent notation. Content's `memoryPosition` requires X/Y; a world position observation still requires X/Y/Z/heading from one record. Shared field parsing does not merge partial coordinate updates or relax each consumer's evidence requirements.

| Helper                                                        | Contract                                                                                                                       |
| ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| [`bearingRadians(origin, point)`](../src/content/geometry.ts) | Finite game coordinates: +x east, +y south; north is zero and angles increase clockwise. Coincident points return `undefined`. |
| `headingBearingRadians(heading)`                              | Converts log heading (south zero, east π/2) into the bearing convention.                                                       |
| `direction8`, `direction16`                                   | Nearest compass direction; exact half-sector ties turn clockwise.                                                              |
| `rotate8`, `rotate16`                                         | Integer steps, positive clockwise; `rotate8("N", 2)` is `"E"`.                                                                 |
| `distance2d`, `directionMessageKey`                           | Planar distance and the corresponding global localized compass key.                                                            |
| [`readMemoryField(event, key)`](../src/content/memory.ts)     | Distinguishes `missing`, `duplicate`, and `value`, including an empty value.                                                   |
| `memoryPosition`, `memoryNpcId`                               | Narrow decoders; invalid or duplicate fields return `undefined`. Positions require both coordinates in the same record.        |

Keep arena centers, exclusion radii and mechanic slot projections local. Use `world.actorPosition(id, { maxAgeMs })` for current actor evidence rather than assembling partial memory deltas. The default `scope: "encounter"` rejects observations from before the latest encounter invalidation with `{ kind: "invalidated", reason: "encounter" }`. It retains pre-pull observations received after that boundary, even when the timeline has not started yet. Sequence numbers distinguish observations received at the same timestamp. Wipes, encounter completion/root replacement, explicit resets and player replacement advance the boundary independently for each session.

Spawn and memory observations retain a complete `x`/`y`/`z` group even when heading is unavailable. `world.actorPosition` therefore returns `heading: number | undefined`; check it before calculating facing. A newer coordinate-only observation replaces the previous pose without borrowing its heading. Partial coordinate deltas do not establish a fresh position.

Use `positionEvidence(world, actor, { maxAgeMs, notBeforeMs?, required? }, query)` from the content API to select between encounter-scoped observations and the current callback's validated query result. Use a captured actor reference for delayed work so the lookup rejects reused actor IDs. An actor ID is enough when the current identity is sufficient. The helper returns one complete sample with `sampledAtMs` or `undefined`. Observations win timestamp ties. `required: "heading"` requires a complete heading sample, and `notBeforeMs` is an inclusive lower bound for both sources. `maxAgeMs` applies to world observations. The session validates query freshness against the request's separate budget. Keep task guards, request timing and batch selection explicit in the trigger.

`inspectPositionEvidence` uses the same selection rules but returns `{ kind: "available", sample }` or `{ kind: "missing", reason }`. Reasons distinguish invalid actor IDs, changed generations, unobserved, invalidated or stale positions, samples before the requested window and missing headings. A usable sample always wins over a rejected alternative; rejection reasons describe the evidence, while query timeout/unavailability is recorded separately by the session.

Capture `world.actor(id).reference` when a delayed mechanic depends on that actor's lifetime. It is a JSON-compatible `{ id, generation }` snapshot, or `null` for an invalid/missing ID or an actor observed removed. Recheck with `world.actor(id).matchesReference(capture.actor)` in a guard. An actor ID with no observed lifetime uses `generation: null`; a later add/remove invalidates that reference. Removal retains a lifecycle marker until reobservation or world reset, so an earlier unobserved reference cannot become valid again. Invalid job data and party-roster withdrawal remove job knowledge without erasing the actor's identity.

In a request hook, `missingPositionRequest(world, references, evidenceOptions, queryTiming)` selects only actors without usable observed evidence and deduplicates normalized IDs. It returns no request when all evidence is available or any reference is invalid/replaced. Use a guard to drop replaced actors. The observation age/window and host reply age/timeout remain separate explicit budgets; this helper describes a request and never performs I/O.

Use `positionLookup({ maxAgeMs: 1000 })` to share observation criteria across callbacks. Its `sample(world, actor)` accepts an actor ID for current observations. Add `.withQuery({ maxAgeMs: 500, timeoutMs: 500 })` to request evidence for one actor. Pass the captured actor reference to `request(world, capture.actor)` and `sample(world, capture.actor, query)` so both methods check the actor's lifetime against their callback's world snapshot.

Use `world.actorPosition(id, { maxAgeMs, scope: "territory" })` explicitly when field content needs observations across encounter lifetimes. Trigger scope does not select position scope automatically. Territory/source loss still clears the shared evidence; actor removal/reuse and freshness checks apply to both scopes. Neither scope assembles partial memory deltas into a new observation.

## Timeline cues

KDL owns timing/control flow; TypeScript binds warnings to stable event IDs. `on.beforeMs` schedules lead time, while `alert.delayMs` defers delivery after the cue. KDL seconds and TypeScript milliseconds are different units.

```ts
// Warn before this event's predicted occurrence, independently of translated text.
{
  id: "opening-warning",
  on: { kind: "timelineCue", eventId: "opening-roar", beforeMs: 3000 },
  alert: { messageKey: "raidwideSoon", severity: "alert" },
}
```

Use [the checked bindings](../tests/fixtures/timeline-authoring/trigger-bindings.ts) with their sibling KDL/catalogs for a complete example. Bind canonical v2 event references; cue lead time cannot precede scope activation. Each loop/reaction occurrence is separate. Preview events reject bindings; shared cue leads must follow choice-window closure. A hidden row can still synchronize and fire cues.

Cue `alert.resolve(world, state)` resolves its declared message and values at the cue deadline, using the same world and committed state as the cue condition. Delay and measured wait defer delivery. Use `satisfies EncounterDefinition<State>` when an inline resolver needs the encounter's state fields. The resolver accepts an absent state and returns the declared message with its values. A measured wait requires both `waitMs` and `elapsedValueKey`. Replay must supply input at wait start and completion.

An optional cue `condition: ({ state }) => boolean` reads committed encounter state at the cue deadline. Use it for variant-specific advice, such as a warning that depends on the observed Quantum offering total. A false condition skips the alert and leaves the row, sync and cooldown available. Cues crossed by a sparse input see rule work from earlier deadlines and observations available before that input. At the input's own timestamp, a cue sees initial state and receipt-time log rule updates. Scheduled tasks at the exact cue deadline run after the cue.

Use `on.suppressMs` to share a cooldown across the event IDs of one cue rule. A value of zero disables the cooldown. It compares logical cue times and starts only after a cue passes ownership and output validation. Timeline reset clears the cooldown.

## Diagrams

Import `diagram` from `$src/content/api`. Use `diagram.screen(elements)` for screen-relative guidance or `diagram.arena("right", elements)` to mark the right edge as north. Both create an instruction with a `reference` and an ordered array of `elements`. Coordinates run from 0 to 1 across the displayed square. Set the position of each element as it should appear on screen.

Use `diagram.grid3x3({ row: 2, column: 2, north: "right" })` for the 3×3 preset. Rows run from top to bottom and columns from left to right, both starting at zero. This example highlights the bottom-right cell and places north at the right edge.

Scenes support rectangles, circles, lines, polygons, sectors, embedded images, semantic markers and paths. Sector angles start at the top of the screen and increase clockwise, independently of the arena's north marker. A sector from 315° to 45° spans the top of the screen. Use a circle for a full disk because equal angles are invalid. Markers and paths use safe, danger or neutral roles. Every instruction needs an equivalent localized text message. [Instruction schemas](../src/engine/instruction.ts) own accepted elements, resource bounds and image formats. Network image URLs are rejected. See the [synthetic scene](../tests/fixtures/synthetic-example/scene.ts) for executable data.

## Content options

Declare optional `settings` alongside an encounter's triggers. The shared **Encounter → Combat** panel reads registrations; adding another encounter does not require a panel or controller branch. Labels and descriptions belong to the sibling TOML `[settings]` table and follow interface language.

| Declaration            | Contract                                                                                                      |
| ---------------------- | ------------------------------------------------------------------------------------------------------------- |
| `titleKey`             | Required encounter section heading                                                                            |
| `groups`               | Optional unique `id`/`labelKey` groups, with optional `descriptionKey`                                        |
| `options`              | Unique `id`, `labelKey`, optional `descriptionKey`/`groupId`; at most 64 options                              |
| `kind: "select"`       | Nonempty unique choices with `value`/`labelKey`; explicit `defaultValue` must match a choice                  |
| `kind: "boolean"`      | Boolean `defaultValue`; persisted values use `"true"` or `"false"`                                            |
| `unavailableReasonKey` | Optional on an option or choice; disables that control/choice and explains why                                |
| Storage key            | `encounterId.optionId`, using the existing 64-character key limit; local IDs use letters, digits, `_` and `-` |

For example, a select option `{ id: "strategy", kind: "select", labelKey: "strategy", defaultValue: "south", choices: [{ value: "north", labelKey: "north" }, { value: "south", labelKey: "south" }] }` uses `[settings]` keys `strategy`, `north` and `south`. It can omit `groupId`, and its default need not be `none`.

Declare `settings` with `as const satisfies ContentSettingsDefinition` and pass it to the encounter. An encounter with inline triggers can use `EncounterDefinition<State, never, typeof settings>`. For a multi-file encounter, bind `type Settings = typeof settings` once and export local `Definition`, `Triggers`, or `Trigger<Capture>` types as needed. Use `satisfies Triggers` on a trigger array and `satisfies Trigger<Capture>` on an independently declared trigger. See the [R12S settings declaration](../src/content/encounters/07-dt/raids/r12s/settings.ts) and [Curtain Call triggers](../src/content/encounters/07-dt/raids/r12s/doorboss-triggers.ts).

In a hook, `context.options.strategy` gives the choice union inferred from the declaration. Boolean options give actual booleans. The compiler checks that the final encounter's settings supply the options required by concretely typed hooks, including group conditions and handlers. Prefer `satisfies` to retain those hook types for this check.

A grouped handler can use both the encounter's options and its own capture. In the group's `events` object, pass the encounter's `Settings` type as the fourth type argument.

```ts
StartsUsing: {
  capture: ({ nowMs, event }) => ({ castEnd: nowMs + event.castTimeMs }),
  delayMs: ({ capture, context, nowMs }) =>
    context.options.strategy === "north" ? capture.castEnd - nowMs : 0,
} satisfies EncounterHandler<State, "StartsUsing", { castEnd: number }, Settings>
```

Compilation validates metadata and translations; sessions add declared defaults for missing values and reject malformed supplied values. Routed encounters resolve their defaults independently. Unrelated stored keys remain intact. UI changes save the candidate first, then commit and propagate it; a failed write preserves the previous selection. Choose strategies before combat; there is no combat-specific pending state or lock.

R12S exposes Curtain Call (`none`/`ns`), optional Slaughtershed immunity timing, Replication 2 (`none`/`dn`/`banana`/`nukemaru`), Replication 4 (`none`/`dn`/`em`/`caro`/`nukemaru`) and Portent (`none`/`dn`/`zenith`/`nukemaru`). Basic guidance keeps normal mechanic alerts enabled. The encounter includes a reviewed phase-based prediction timeline. These paths have synthetic-input coverage; all 64 Slaughtershed combinations have synthetic coverage. Actual ACT combat remains unverified.

R11S includes both source strategy settings, the source reaction calculations and a timeline with axe/scythe and comet-order branch previews. Ultimate Trophy Weapons includes numeric visual countdowns; additional source locales remain outside the current contract.

R10S includes all source reaction declarations, English/Korean text and the fixed fight timeline. Its source has no strategy settings or virtual preview branches.

R9S includes all 25 source reaction declarations and English/Korean text. Its two independent Ultrasonic order choices replace virtual timeline jumps and repeated preview rows with branch previews. Both flails use their own distance; an empty coffin candidate set displays unknown instead of a false inside instruction. Actual ACT combat remains unverified.

## Verify and contribute

1. Add both catalogs, source attribution and a replay fixture for the mechanic.
2. Run `bun run check:content` using the [development commands](development.md#commands).
3. Test successful output, missing/stale evidence, wrong sources, repeat occurrences, reset/source loss and delayed boundaries.
4. Check translated text, concurrent output, diagrams and narrow layouts in the browser when presentation changes.
5. Verify changed host dependencies with real ACT input before describing them as supported.

Verification operates on compiled registrations and their composed catalogs. `verifyContent.inspect` reports missing alert/speech keys; `inspectTimeline` reports unmatched visible event labels; translation checks include all authored alternatives and inactive paths. [Translation diagnostics](translation-contract.md#validation) describes coverage and its limits. Replay establishes fixture behavior, not complete encounter or regional support.

The encounter test driver exposes `records`, using the same `executionRecord(frame)` projection as live diagnostic logs: receipt sequence/time, logical rule times, request IDs and issue sequence, alert keys/deadlines, retractions and failures. It omits raw logs, actor names, captured values and world snapshots. Live diagnostics retain the latest 100 normal execution entries and, independently, the latest 100 error/connection/other diagnostic entries and include these records when copied. Tests retain their full frame history. Use `run.request(run.tick(...))` or a saved originating frame to select a query; parameterless `run.request()` requires exactly one request across the scenario and rejects ambiguity. A reply uses the returned request object rather than reconstructing its ID.

Record adapted sources and licenses in the [third-party attributions](licenses/third-party-attributions.md). Test intentional behavior differences and the limits of recovery, including later guidance and its original timing. Label evidence as synthetic, derived from recorded logs, or observed in live ACT. The [registry tests](../src/content/registry.test.ts) demonstrate ordered replay. Pass an explicit log-language context when testing language-dependent rules. See the [Windows guide](windows-act-plugin.md#summerford-test) for live training commands.
