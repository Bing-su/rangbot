# Content authoring

Use TypeScript for encounter reactions, KDL for predicted timelines and control flow, and TOML for localized content. Live input and replay use the same engine. Runtime loading of external user-authored files is not supported; content is compiled with the project.

| Reference                                                          | Owns                                                                     |
| ------------------------------------------------------------------ | ------------------------------------------------------------------------ |
| This guide                                                         | Encounter structure, rule authoring, ownership and verification workflow |
| [Timeline format](timeline-contract.md)                            | KDL grammar, synchronization and execution                               |
| [Translation](translation-contract.md)                             | Catalog tables, matching, interpolation and fallback                     |
| [Authoring API](../src/content/authoring.ts)                       | Accepted TypeScript fields and callback types                            |
| [Checked example](examples/timeline-authoring/trigger-bindings.ts) | Real cue declarations compiled and tested with the project               |

## Encounter files

Place an encounter under `src/content/encounters/<expansion>/<category>/<encounter>/`. Follow existing names, such as `07-dt/raids/r1n`; use lowercase kebab-case and distinguish difficulties. Create directories when they contain content. Miscellaneous training lives under `00-misc`.

| File                 | Purpose                                                                     |
| -------------------- | --------------------------------------------------------------------------- |
| `encounter.ts`       | Export a named `encounter` satisfying `EncounterDefinition`                 |
| `en.toml`, `ko.toml` | Required sibling catalogs; empty tables are allowed where no text is needed |
| `timeline.kdl`       | Optional schedule, lifecycle signals, synchronization, phases and branches  |
| `*.test.ts`          | Encounter-specific replay and regression cases                              |
| `assets/`            | Resources used by this encounter, when needed                               |

The [registry](../src/content/registry.ts) discovers `encounter.ts` and its sibling catalogs/timeline. Do not add a separate registration file or central list entry. Use a unique stable encounter ID and unique rule IDs. `zoneId` is one hexadecimal territory ID or a nonempty list; several definitions may operate in the same territory.

```ts
import type { EncounterDefinition } from "$src/content/authoring";

// Fictional ability and territory IDs demonstrate a cast-triggered warning.
export const encounter = {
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
} satisfies EncounterDefinition;
```

Add `move` to each catalog's `[messages]`. No KDL timeline or local-player combat flag is required for an ordinary log rule. Import authoring types from `$src/content/authoring`, shared responses from `$src/content/global/responses`, and encounter-local helpers/resources from nearby files. Keep host and presentation effects outside content callbacks.

## Matching and lifecycle

Use stable event IDs when available. String alternatives within one field are ORed; distinct fields are ANDed. Event-family fields and callback values are narrowed by `eventKind`; consult the authoring type rather than copying fields from another family.

| Declaration                                        | Meaning                                                         |
| -------------------------------------------------- | --------------------------------------------------------------- |
| `match: { abilityId: ["A001", "A002"] }`           | Either ability                                                  |
| `match.phase`                                      | Restrict to one or more active KDL phases                       |
| `eventKind: "gameLog"`                             | Require a channel `code` and bounded `match.text`               |
| `match.text: { logText: "start", mode: "suffix" }` | Read aliases from `[logText]`, allowing a character-name prefix |
| `match.text: { value: "start", mode: "prefix" }`   | Explicit literal with variable trailing text                    |
| `eventGroup` with `events`                         | One rule instance handles multiple declared event families      |

GameLog matching defaults to exact. Other modes must be explicit; use catalog patterns for localized text. [Translation](translation-contract.md#matching-game-input) defines name replacement and KDL `@logText` expansion. The compiled filters are shared with host subscription, so unsupported input requirements fail preparation instead of silently executing a subset.

| Scope                                      | State and pending-work lifetime                                                                      |
| ------------------------------------------ | ---------------------------------------------------------------------------------------------------- |
| `encounter` (default for log rules/groups) | Starts lazily on matching input; closes on encounter reset                                           |
| `phase`                                    | Requires an active phase and closes with it                                                          |
| `territory`                                | Survives encounter resets, receives no shared encounter state, closes with territory/source lifetime |
| Timeline cue                               | Inherits its KDL occurrence's ownership                                                              |

An encounter can declare `resetOn` using log matchers. Declare `rootActor(event)` only when a single persistent primary actor defines the encounter lifetime; omit it for multi-boss or intentional replacement actors. Source loss clears pending work. Replays must exercise resets and actor replacement, not just the successful mechanic.

## State and delayed rules

Callbacks are synchronous and receive read-only observations. Return replacement data; do not mutate snapshots, perform I/O or introduce ambient timers/randomness.

| Stage / field                 | Responsibility                                                                    |
| ----------------------------- | --------------------------------------------------------------------------------- |
| `condition`                   | Admit or reject an observation                                                    |
| `initialState`, `updateState` | Initialize/replace encounter-wide JSON state                                      |
| `initialLocalState`, `preRun` | Initialize/replace private rule-instance state                                    |
| `capture`                     | Retain plain values from receipt for later use                                    |
| `delayMs`                     | Schedule work on the engine clock                                                 |
| `guard`                       | Recheck evidence at execution; false drops the continuation                       |
| `resolve`                     | Supply values for a static log alert                                              |
| `postRun`                     | Return a validated decision: output, next state, retractions or task cancellation |

For shared state, give `EncounterDefinition<State>` a concrete state type and definition-level `initialState`. Later rules see committed replacements in declaration order. For example, `updateState: ({ state }) => ({ ...state, count: state.count + 1 })` increments a shared counter.

Delayed work sees the original event/capture with state and world at its logical deadline. Receipt hooks run before pending-task policy is applied. `instance(event)` separates private state, and `task.key` identifies pending work inside that instance.

| Task policy         | Repeated receipt with the same key                                                                                                 |
| ------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `replace` (default) | Replace the pending invocation and deadline                                                                                        |
| `once`              | Keep the existing pending invocation; later receipt hooks still run. After completion/cancellation, another task can be scheduled. |

Use `task.cancelOn` for matching cancellation observations. Positive delays at the exact timestamp remain open to ordered input until a tick closes that instant. Earlier deadlines use the previous observation snapshot; equal deadlines use rule declaration order, then invocation order.

## Actor and query evidence

Use `world.player` for local-player evidence and `world.actor(event.targetId)` for a particular recipient. Their `job(maxAgeMs?)` result distinguishes available, stale and unobserved data. `isRole`, `isCategory` and `hasCapability` return true only for available, known metadata. Static capability membership does not establish level, cooldown or target susceptibility.

Actor views belong to one callback snapshot. After a delay, read a new view. If the original actor must still be present, capture its `generation` and compare it in `guard`; a reused ID must not inherit the previous actor's warning. Use canonical identity comparison, not translated names.

| Query feature                                      | Contract                                                                                           |
| -------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| `request` with `actorIds`, `maxAgeMs`, `timeoutMs` | Request a batch of actor position evidence after delay/guard                                       |
| `request` with `targetName` instead                | Request distance to the nearest exact-name combatant from the local player                         |
| `watch: { intervalMs, timeoutMs, until }`          | Repeat requests within a total budget until a fresh result satisfies the predicate                 |
| Query outcome                                      | Distinguish fresh, stale, unavailable and timed-out evidence; do not manufacture coordinates or HP |

The host may supply valid health alongside positions. Query support depends on the active region/build; a distance result does not establish native HP support. A watch must issue a request on each attempt. Its next interval begins after a reply or attempt timeout, and only successful `until` evaluation runs output/completion hooks. Scope closure, task replacement and source loss cancel it. See the [Summerford implementation](../src/content/encounters/00-misc/summerford-test/encounter.ts) for concrete distance and HP queries; [query schemas](../src/engine/input/position-query.ts) own batch and timing limits.

## Alerts and shared responses

Use a static `alert` for a fixed message, `postRun` for encounter-specific decisions, or a reusable `response`. Every possible dynamic display/speech key must be declared in `outputMessages`; responses carry their own dependencies.

| Alert field                               | Meaning                                                                        |
| ----------------------------------------- | ------------------------------------------------------------------------------ |
| `messageKey`, `speechKey`                 | Exact catalog IDs for visible text and optional speech                         |
| `severity`, `durationMs`, `sound`, `icon` | Presentation settings validated by the shared schemas                          |
| `display: false`                          | Audio-only output; requires speech or sound                                    |
| `outputId` or decision alert `id`         | Update an owned alert silently; retract it explicitly or when its owner closes |
| `instruction`                             | Diagram paired with a translated text alternative                              |

Decisions are validated before applying output/state/retractions together. A failure does not roll back receipt hooks already committed. Return `diagnostic: "insufficientEvidence"` when evidence is missing; this does not itself retry or emit an alert.

Import `responses` from `$src/content/global/responses`. The trigger still owns matching and timing:

```ts
// Reuse output selection while keeping the mechanic's fictional cast ID local.
{
  id: "raidwide",
  eventKind: "StartsUsing",
  match: { abilityId: "A002" },
  response: responses.aoe(),
}
```

Shared factories include AoE, knockback, direction sequences, tankbusters and stacks. Their [implementation](../src/content/global/responses/index.ts) and tests define branch/default behavior. Omitted options preserve defaults; explicit `speechKey: undefined` disables speech. A `response` cannot be combined with static `alert`, `resolve` or `outputId`; its `postRun` may complete state/cancellation work but cannot emit additional alerts. Local `ResponseDefinition` values declare dependencies and a pure `evaluate` returning alerts/diagnostics, without state changes.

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

Use [the checked bindings](examples/timeline-authoring/trigger-bindings.ts) with their sibling KDL/catalogs for a complete example. Cue lead time cannot precede its scope activation; each loop/sequence occurrence is separate. A hidden KDL row can still synchronize and fire cues.

`timelineAudience` can restrict an event's rows and cues by observed player role or `requiresPlayer`. Missing required evidence suppresses the row/cue without changing synchronization. Cue `alert.resolve(world)` resolves its declared message and values at delivery. A measured wait requires both `waitMs` and `elapsedValueKey`; replay must supply input at wait start and completion.

## Diagrams

Use `arenaGrid3x3` for a cell instruction or `canvasScene` for ordered shapes. A scene declares `reference: { kind: "screen" }` or an arena reference with explicit north. Coordinates are normalized to the displayed square; they are not game-world positions and do not rotate automatically.

Scenes support rectangles, circles, lines, polygons, sectors, embedded images, semantic markers and paths. For example, a sector from 315° to 45° crosses north; equal angles are invalid, so use a circle for a full disk. Markers/paths use safe, danger or neutral roles. Every instruction needs an equivalent localized text message. [Instruction schemas](../src/engine/instruction.ts) own accepted elements, resource bounds and image formats; network image URLs are rejected. See the [synthetic scene](../tests/fixtures/synthetic-example/scene.ts) for executable data.

## Verify and contribute

1. Add both catalogs, source attribution and a replay fixture for the mechanic.
2. Run `bun run check:content` using the [development commands](development.md#commands).
3. Test successful output, missing/stale evidence, wrong sources, repeat occurrences, reset/source loss and delayed boundaries.
4. Check translated text, concurrent output, diagrams and narrow layouts in the browser when presentation changes.
5. Verify changed host dependencies with real ACT input before describing them as supported.

Verification operates on compiled registrations and their composed catalogs. `verifyContent.inspect` reports missing alert/speech keys; `inspectTimeline` reports unmatched visible event labels; translation checks include all authored alternatives and inactive paths. [Translation diagnostics](translation-contract.md#validation) describes coverage and its limits. Replay establishes fixture behavior, not complete encounter or regional support.

Record adapted sources and licenses in [provenance](content-provenance.md). Imported drafts become ordinary maintained content; tests verify behavior rather than requiring identical generator output. The [registry tests](../src/content/registry.test.ts) demonstrate ordered replay; pass an explicit log-language context when testing language-dependent rules. User-facing training commands are maintained only in the [Windows guide](windows-act-plugin.md#summerford-test).
