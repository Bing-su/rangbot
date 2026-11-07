# Content authoring

The current runtime supports scalar/multiple-value matching, message variables, staged condition/preRun/postRun behavior, keyed tasks and parallel mechanic ownership. The [encounter lifecycle design](encounter-lifecycle-design.md) explains how ordinary log observations, territory rules and optional KDL timelines share one authoring surface.

Ordinary log triggers and event-group handlers can declare a reusable `response`; see [shared responses](#shared-responses) below and the [trigger response contract](trigger-response-design.md). Static `alert` and encounter-specific `postRun` decisions remain available.

Reference reusable alert text directly as `global.aoe` or `global.knockback`. The compiler includes global messages and terms in both registration catalogs; no per-encounter declaration is needed. Use `$t(terms.key)` for file-local reuse and `$t(global.key)` for common terms. The `global.` prefix is reserved in every encounter table, and common messages and terms cannot export the same key. Use the registration's compiled catalogs for verification and translation. Keep mechanic IDs and state local; see the [translation contract](translation-contract.md) and [cactbot migration plan](cactbot-migration.md).

New structured timelines use btimeline’s KDL 2 `timeline 1`. The registry loads a sibling `timeline.kdl` and passes it to the shared session. See the [timeline contract](timeline-contract.md) for grammar and migration.

## Player jobs

Use `world.player` for the current player and `world.actor(event.targetId)` for an explicitly identified event recipient. These read-only views join observed job IDs to static metadata, so conditions do not need to extract and pass a job number. The event recipient is independent of the player's selected target.

| Actor view                             | Meaning                                                                                                                                        |
| -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| `id`, `generation`                     | Canonical actor identity and the beginning sequence of its current observation continuity; either can be unavailable                           |
| `job(maxAgeMs?)`                       | Available/stale/unobserved evidence; available evidence includes the numeric job, source, receipt sequence/time and optional static definition |
| `isRole(role, maxAgeMs?)`              | True only for available, known metadata with the requested combat role                                                                         |
| `isCategory(category, maxAgeMs?)`      | True only for available, known metadata with the requested category                                                                            |
| `hasCapability(capability, maxAgeMs?)` | True only for available, known metadata with the requested static capability                                                                   |

For standalone job references, import `jobIds` from `$src/resources/ffxiv/job-ids` and `jobs` from `$src/resources/ffxiv/jobs`. For example, `job === jobIds.PLD` compares the protocol number `19`. Do not translate abbreviations or use displayed names to identify jobs.

| Lookup field   | Meaning                                                                                |
| -------------- | -------------------------------------------------------------------------------------- |
| `abbreviation` | Stable English abbreviation, including base classes and crafting/gathering classes     |
| `category`     | `tank`, `healer`, `melee`, `physicalRanged`, `magicalRanged`, `crafter`, or `gatherer` |
| `combatRole`   | `tank`, `healer`, `dps`, or undefined for crafting/gathering                           |
| `limited`      | Independent classification, currently BLU and BST                                      |
| `capabilities` | Static `stun`, `silence`, `sleep`, `cleanse`, `feint`, and `addle` membership          |

Write ordinary conditions directly against the actor view:

```ts
condition: ({ world }) => world.player.hasCapability("silence"),
```

`jobs.get(id)` returns undefined for ID 0 and unknown IDs; the original numeric observation is preserved. Known crafting/gathering jobs still have definitions. Pass `maxAgeMs` to the view's job or predicate methods when a condition needs bounded freshness. Without a limit, the last retained evidence is used. A stale or unknown job produces false in predicates; use `job()` to distinguish the reason. Capability membership does not establish current level, skill selection, cooldown, or target susceptibility.

Actor views belong to one callback's snapshot and perform no host I/O. Re-read from the next callback's world after a delay. Capture a target's `generation` and compare it in `guard` when the original actor must still be present: a reused ID must not inherit the old actor's alert. Store only the numeric generation and event ID, never a view in state/capture. See the [complete delayed trigger example](actor-job-observation-design.md#3-같은-보조-알림을-지연할-때-대상-교체-방어).

`world.jobDiagnostics()` reports validation issues from the most recent actor-job observation processing; it is not an accumulating history or a per-tick availability signal. The app records issues from the current receipt once in its bounded Plugin Log history, so later observations cannot erase the user-facing error. A bad roster withdraws roster-dependent job observations and reports the issue while preserving independent observations. There is no fallback to an older job after the latest source is withdrawn.

Compare actor identities with `sameActor` from `$src/engine/actor-id`, for example `sameActor(event.targetId, world.player.id)`. It treats `AB` and `000000ab` as the same actor and never equates two missing/sentinel IDs. Direct string equality can disagree with the normalized actor view.

In Summerford, `/echo rangbot silence` or `/echo 여름여울 침묵` exercises this condition. Only jobs in the static silence set produce the probe alert. Existing `job.<ID>` translations, `unknown` values and numeric/string message variables remain available. UI language, content language and game-log language stay independent. See the [job data design](player-jobs-design.md) for ownership and validation.

## Encounter declarations

Declare `zoneId` as one canonical ID or a nonempty list, for example `zoneId: "123"` or `zoneId: ["123", "124"]`. The compiler validates and normalizes the list. Log triggers need no KDL file or player-combat flag: matching observations initialize encounter state lazily, including before a timeline starts. Log rules/groups default to `scope: "encounter"`; declare `"phase"` or `"territory"` for another lifetime. Timeline cues inherit their KDL ownership.

An optional `resetOn` list uses the log-rule matcher notation and resets only encounter/phase ownership. Optional `rootActor(event)` identifies a single persistent primary actor for death/removal/replacement handling. Omit it for multi-boss or actor-replacement encounters so ordinary actor changes preserve shared state.

The checked [synthetic KDL](examples/timeline-authoring/timeline.kdl), [cue bindings](examples/timeline-authoring/trigger-bindings.ts), and [English](examples/timeline-authoring/en.toml) and [Korean](examples/timeline-authoring/ko.toml) catalogs exercise cross-file references and scoped execution in `bun run check:content`. The example is outside the encounter registry.

## Adopted content layout

The content layout is **expansion → content category → encounter directory** under `src/content/encounters`. Each directory contains the runtime inputs and encounter-specific `*.test.ts` files for one registered encounter. Split tests spanning several encounters into their respective directories; shared test helpers may live in the nearest common category directory. Keep reusable examples under `src/content/examples`, offline studies under `src/content/studies`, and conversion-tool tests and shared fixtures under `tests/unit/content` and `tests/fixtures`. Existing source verification manifests remain alongside their generated content. Record attribution in [Content provenance](content-provenance.md).

| Directory            | Scope                                                        |
| -------------------- | ------------------------------------------------------------ |
| `00-misc/`           | Test encounters and content not tied to an expansion         |
| `02-a-realm-reborn/` | A Realm Reborn, 2.x                                          |
| `03-heavensward/`    | Heavensward, 3.x                                             |
| `04-stormblood/`     | Stormblood, 4.x                                              |
| `05-shadowbringers/` | Shadowbringers, 5.x                                          |
| `06-endwalker/`      | Endwalker, 6.x                                               |
| `07-dawntrail/`      | Dawntrail, 7.x                                               |
| `08-evercold/`       | Evercold, 8.x; future content namespace, not a support claim |

Expansion prefixes follow the game's major version rather than a contiguous directory count. Do not create a `01-legacy` directory; version 1.x content is outside this layout. Evercold is the expansion following Dawntrail, announced for 2027; see the [official announcement](https://press.na.square-enix.com/en-US/SQUARE-ENIX-ANNOUNCES-EVERCOLD-LATEST-FINAL-FANTASY-XIV-EXPANSION-SET-). Release dates and available encounters do not determine whether a directory's content is supported.

```text
src/content/encounters/
└── 05-shadowbringers/
    └── raids/
        └── e3n/
            ├── encounter.ts
            ├── en.toml
            ├── ko.toml
            ├── timeline.kdl
            └── assets/          # Optional, when the encounter uses assets
```

| Category          | Content                          |
| ----------------- | -------------------------------- |
| `dungeons/`       | Dungeons                         |
| `trials/`         | Trials, including extreme trials |
| `raids/`          | Normal and savage raids          |
| `alliance-raids/` | Alliance raids                   |
| `ultimates/`      | Ultimate raids                   |
| `hunts/`          | Hunt encounters                  |

Use lowercase kebab-case names. Place content under the expansion that introduced it, and distinguish difficulties in the encounter directory name, such as `e3n` and `e3s`. Miscellaneous tests may live directly under `00-misc`. Create category and encounter directories only when they contain content; the tree is a layout contract, not an instruction to add empty directories or fabricate unreleased encounters.

| Encounter file       | Contract                                                                                      |
| -------------------- | --------------------------------------------------------------------------------------------- |
| `encounter.ts`       | Required. Exports the typed encounter identity and reaction rules.                            |
| `en.toml`, `ko.toml` | Required. Localized timeline labels, alerts, speech, text alternatives, and log name aliases. |
| `timeline.kdl`       | Optional. Authored schedule and, for structured timelines, synchronization and flow.          |
| `assets/`            | Optional. Images or other resources referenced by the encounter.                              |

Canvas instructions use an explicit coordinate reference and a translated text alternative. Convert images in `assets/` to the validated embedded data form before passing them to the instruction contract.

### Encounter definition

Export a single named `encounter` value checked with `satisfies EncounterDefinition`. Give it a stable `id`, the game's `zoneId`, and an optional ordered `triggers` array. `zoneId` accepts one hexadecimal ID, such as `"4A8"`, or a nonempty array, such as `["4A3", "4A4"]`. Different definitions may share a region. Rule IDs are unique within the encounter. Omit `triggers` for a timeline that only displays rows. The registry associates each definition with its sibling `en.toml`, `ko.toml`, and optional `timeline.kdl`. A matching ordinary log runs without local-player combat or a KDL start signal.

| Import target                                                   | Authoring contract                                                                                                                   |
| --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| `$src/content/authoring`                                        | Public types and authoring helpers as they become available. Use `import type` for types.                                            |
| `$src/content/global/responses`                                 | Shared `responses` factories and the existing `callout`/`isYou` helpers; keep mechanic IDs and timing local                          |
| Sibling TOML and `timeline.kdl`                                 | The registry loads these files by convention. Use message keys and event IDs in rules.                                               |
| Local `./assets/`                                               | Import only resources the encounter uses. Pass images through the public authoring API once asset-backed instructions are available. |
| Other encounters, engine internals, host, UI, and test fixtures | Outside the authoring import boundary. Keep encounter-local helpers in `encounter.ts`.                                               |

The current public type supports `timelineCue` rules with optional lead time and alert delivery settings. A cue may use `alert.resolve(world)` to return the declared message key and its required translation values from local job and role at the cue deadline. Use `world.player.job()` to read the last job sample or `world.player.job(maxAgeMs)` to distinguish available, stale and unobserved evidence. In Summerford, start the opening and enter `/echo rangbot role` to exercise the resolver. Log rules declare a top-level `eventKind` and match normalized scalar fields. Alternatives within one field are ORed; different fields are ANDed. For GameLog rules, give a code and bounded `match.text` alternatives. Use a literal string or list for exact matching, or `text: { logText: "laughDummy", mode: "suffix" }` for a catalog alias with a player-name prefix. Use `value` in place of `logText` for literal alternatives with an explicit mode. Use `mode: "prefix"` when the log must start with a known phrase followed by variable text. The default mode is `exact`. The compiler uses the same resolved filter for host subscriptions and replay. The rule's `initialLocalState`, `condition`, `preRun` and `resolve` hooks run synchronously. Their context includes the read-only `world` after applying the triggering record. Omit `scope` for encounter ownership; declare `"phase"` or `"territory"` when needed. Local state and suppression are private to the rule and its active owner. Log rules run after timeline processing, and alerts from the same receipt with equal deadlines use declaration order. See [Summerford](../src/content/encounters/00-misc/summerford-test/encounter.ts) for a counter and five-second suppression example. The engine owns timing, scope cancellation, and input processing. Put starts, resets, synchronization, branches, and repeats in KDL.

For a rule with multiple event handlers, declare a group type once, such as `type EventGroups = { rot: "GainsEffect" | "LosesEffect" }`. Use `satisfies EncounterDefinition<SharedState, EventGroups>` on the encounter. A rule with `eventGroup: "rot"` declares one `events` handler for each member. Its common condition sees the event union. Handler hooks see only their own event. The runtime dispatches from handler keys and applies both common and handler-specific filters. Each GameLog handler declares its own bounded code and text or catalog alias. A `match.phase` name or list selects KDL phases. The optional `scope` controls state and task lifetime for the whole group; it defaults to `"encounter"`.

Declare definition-level `initialState` once for state shared by multiple rules. `updateState` returns the complete next record, and a rule may update it without producing an alert. Later rules see committed updates in declaration order. Delayed guards and resolvers read `context.state` at their logical deadline. The first matching encounter rule initializes this state; the first KDL start preserves it. A wipe, explicit `resetOn` match or known `rootActor` loss closes its owner. Leave `rootActor` unset for multi-boss encounters or planned boss replacements. If initialization fails, report the content failure rather than inventing state. See the [mixed Rot fixture](../src/content/encounter-groups.test.ts) for a phase transition and wipe example.

Hook observations are deeply read-only, including nested encounter arrays and records. Return replacement state or use `produce`; for example, return `{ ...state, count: state.count + 1 }` instead of assigning to `state.count`.

| State owner            | Initial value                   | Hook observation | Replacement                      |
| ---------------------- | ------------------------------- | ---------------- | -------------------------------- |
| Shared encounter state | Definition-level `initialState` | `state`          | `updateState` or `postRun.state` |
| Private rule instance  | Rule-level `initialLocalState`  | `localState`     | `preRun` or `postRun.localState` |

For example, `updateState: ({ state }) => ({ ...state, count: state.count + 1 })` updates the shared record without a destructuring alias. `preRun: ({ localState }) => ({ count: Number(localState.count ?? 0) + 1 })` counts accepted matches for just that rule instance.

| Setting              | Execution contract                                                                                                                                                                                                                                                                                                                                                          |
| -------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `scope`              | Optional for log rules and groups; defaults to `"encounter"`: `"territory"`, `"encounter"` or `"phase"`. Territory rule state and effects survive encounter resets, receive `state: undefined`, and support delays, queries and alarms. Encounter rules observe matching logs before KDL starts. Phase rules require an active KDL phase. Cues inherit their KDL ownership. |
| `suppressMs`         | A fixed duration or receipt-context callback, for example `({ event }) => event.durationMs`. The accepted event sets the suppression deadline.                                                                                                                                                                                                                              |
| `task.policy`        | Defaults to `"replace"`. `"once"` keeps an existing pending task with the same key in the same rule instance. It does not mean once per fight: after completion or cancellation, a later event may schedule again.                                                                                                                                                          |
| `postRun.diagnostic` | `"insufficientEvidence"` records missing evidence in the execution trace. It does not automatically create an alert, retry, or cancel a transition. Return `undefined` when the result is known and no call is needed.                                                                                                                                                      |

For delayed log rules, use a fixed `delayMs` or compute it from the triggering event, updated rule state and `capture`. Capture returns a plain string/number record at receipt. At the deadline, `guard` and `resolve` see the original event and capture alongside the current state and world view. A false guard drops the alert.

An optional `instance(event)` separates state within the rule's fight or phase. A `task.key` replaces pending work with the same key within that instance. Use `task.cancelOn` with a typed log matcher and a predicate over the cancellation event, original event, key and capture to cancel matching work. Ending the fight or phase discards its pending work. Positive delays at the exact timestamp remain open to ordered input until a tick closes that instant. Earlier deadlines use the previous observation snapshot. Equal deadlines run in rule declaration order, then invocation order.

Receipt hooks (`condition`, `preRun`, `updateState`, `capture`) run before pending-task policy is applied. For example, with `delayMs: 500` and `task: { key: () => "round", policy: "once" }`, matches at 0 and 100 ms both collect evidence, while the first task still runs at 500 ms. With the default `"replace"`, the second match moves that task to 600 ms.

A log rule may use `request` to ask for a batch of actor positions after its delay and guard. Return `actorIds`, `maxAgeMs`, and `timeoutMs` to issue the request, or `undefined` to continue directly. The continuation receives `query` as positions, unavailable evidence, stale evidence, or timeout. A position sample includes `health: { current, maximum }` when both HP values were available and valid in the same snapshot. Replies must follow issuance in the source stream. Scope closure, replacement, and source loss discard the request. The timeout budget is 1–10 seconds on the source clock and includes ACT input batching. Replay consumes recorded replies through the same ordered input path.

Add `watch: { intervalMs, timeoutMs, until }` to repeat a request until a fresh result meets a condition, such as a known boss reaching 85% HP. A watch must return a request each time. Its interval starts after each reply or attempt timeout and must be at least 100 ms. The watch's overall timeout starts at the scheduled first request. Unavailable and stale replies can be retried within that budget. Only a successful `until` decision runs the rule's alert and post-run hooks. The rule's guard, scope, and task cancellation still apply.

Use `targetName` in place of `actorIds` to request the distance from the local player to the nearest exact-name combatant in the current territory. A successful reply has `kind: "distance"`, `distance`, and `sampledAtMs`. Summerford uses this reply to verify the distance to a striking dummy.

Use `outputId` to give an alert an identity within its active fight or phase. Later decisions with the same ID update that alert silently. `postRun` may return next `localState` or `state`, IDs to `retract`, and pending task keys to `cancelTasks` for the same rule instance. The engine validates the complete decision before applying any of these changes. Owner closure retracts its keyed alerts. If a continuation fails, previously committed evidence is retained.

Declare the message and speech keys in `outputMessages` to return alerts from `postRun` without a `response`. Shared responses supply their own keys automatically. Include an `id` to update an owned alert, or omit it to display a new alert each time. Dynamic alerts support the same `display`, `durationMs`, `severity`, `sound` and `speechKey` settings as static alerts. For example, `{ messageKey: "warning", display: false, speechKey: "warning", durationMs: 2500 }` speaks without adding a visible row. Invisible alerts require speech or sound; durations must be positive. A missing argument, invalid setting or repeated ID rejects the whole decision. A keyed structured timeline cue can also set `alert.outputId` so its row stays owned by the cue's scope. Use `scope: "territory"` in the same trigger array for observations and effects that must survive an encounter reset. Territory hooks receive no shared encounter state, but support alarms, queries and delays.

### Shared responses

Import `responses` from `$src/content/global/responses`. The trigger owns matching and timing; the response selects message keys, parameters, severity, duration and speech requests. For example, these R1N rules preserve mechanic-specific timing and severity:

```ts
// Keep cast IDs and source filters local; share only output selection.
{
  id: "biscuit-maker",
  eventKind: "StartsUsing",
  match: { abilityId: "934A", source: "Black Cat" },
  response: responses.tankBuster(),
},
{
  id: "paw-left-right",
  eventKind: "StartsUsing",
  match: { abilityId: "9309", source: "Black Cat" },
  response: responses.leftThenRight({ durationMs: 9500 }),
},
```

| Factory                              | Behavior and default severity                                                                            |
| ------------------------------------ | -------------------------------------------------------------------------------------------------------- |
| `aoe()`                              | Generic AoE, `info`                                                                                      |
| `knockback()`                        | Generic knockback, `alert`                                                                               |
| `leftThenRight()`, `rightThenLeft()` | Direction sequence, `alert`                                                                              |
| `tankBuster()`                       | Self: `alert`; named target: `info`; no target: `alert` for observed tank/healer roles, otherwise `info` |
| `stack()`                            | Self, named-target or generic stack warning, always `alert`                                              |

By default, all six factories request speech with the selected message key and display for 3000ms. Options accept the existing alert fields `durationMs`, `severity` (`"info"`, `"alert"` or `"alarm"`) and `speechKey`. Supplied fields replace the selected branch's defaults; omitted fields preserve them. Explicit `speechKey: undefined` disables speech, and explicit `durationMs: undefined` or `severity: undefined` leaves that field to the host, matching an alert that never specified it. For example, the SS hunt's existing silent, unstyled warning uses `responses.aoe({ severity: undefined, durationMs: undefined, speechKey: undefined })`. A distinct speech key is included automatically in the response's validated dependencies. Player identity comes from observed actor IDs. If local identity is unavailable but the target name is observed, the response can name that target without claiming it is confirmed to be another player. It never invents a role or party display name.

`condition`, `delayMs`, `suppressMs`, `guard`, `request`, `watch`, state hooks and ownership keep their existing semantics. Evaluation happens at the output stage using the original event, captured values and evidence available at that stage. A `response` cannot be combined with `alert`, `resolve` or `outputId`. Its optional `postRun` is a completion-only hook: it may return state, retractions, task cancellation and diagnostics, but no alerts. Invalid response or completion results reject the combined decision before output or completion state is applied; earlier admission state hooks are not rolled back.

For a local response, import `ResponseDefinition<Event, State>` from `$src/content/authoring`. Declare every possible display and speech key in its `outputMessages`, and implement a pure `evaluate(context)` returning existing decision alerts and optionally `diagnostic: "insufficientEvidence"`. An empty alert list is valid. The compiler binds all response dependencies alongside any explicit trigger dependencies, so callers do not repeat them. A response may read state but cannot return state changes, retractions or task cancellation. Territory responses receive `state: undefined`. The response field is supported on event-group handlers as well as ordinary log rules; timeline cues retain their separate alert API.

The app loads all discovered registrations and can connect to the host with an empty registry. The acceptance pilot runs from the browser fixture. Runtime loading of external user-authored files is not implemented.

## Summerford Farms test

Enter Middle La Noscea (territory `86`) and send the following echoes. Times are approximate seconds after starting. Run the tour again with the other route to see both alternatives. The Rangbot training schedule covers gathering at 3 s, spreading at 6 s, a practice cast at 8 s, a raidwide at 13 s, an audio-only checkpoint and completion at 28 s.

| Time                         | English echo                                  | Korean echo                                      | What to watch                                                                   |
| ---------------------------- | --------------------------------------------- | ------------------------------------------------ | ------------------------------------------------------------------------------- |
| 0 s                          | `/echo rangbot start`                         | `/echo 여름여울 타임라인 시작`                   | The fight starts and enters the opening phase.                                  |
| 2 s                          | `/echo rangbot sync`                          | `/echo 여름여울 동기화`                          | The opening phase clock aligns to its 2-second checkpoint.                      |
| 3 s                          | `/echo rangbot reaction`                      | `/echo 여름여울 반응`                            | An independent sequence adds a pulse after half a second.                       |
| 4 s                          | `/echo rangbot left` or `/echo rangbot right` | `/echo 여름여울 왼쪽` or `/echo 여름여울 오른쪽` | Only the selected route executes.                                               |
| 6 s                          | `/echo rangbot merge`                         | `/echo 여름여울 합류`                            | A shared row appears when the routes converge.                                  |
| 9 s                          | `/echo rangbot cycle`                         | `/echo 여름여울 반복`                            | The cycle phase starts and pulses repeat every two seconds.                     |
| 4 s after entering the cycle | `/echo rangbot exit`                          | `/echo 여름여울 반복 종료`                       | The loop exits after two pulses. Without this echo it runs at most three times. |
| 15 s                         | `/echo rangbot complete`                      | `/echo 여름여울 구간 완료`                       | The cycle phase closes while the fight remains active.                          |
| 30 s                         | `/echo rangbot finish`                        | `/echo 여름여울 시연 종료`                       | The fight ends and clears its timeline.                                         |

Send `/echo rangbot reset` or `/echo 여름여울 타임라인 초기화` at any time to exercise the wipe path. See the [definition](../src/content/encounters/00-misc/summerford-test/encounter.ts) and [timeline](../src/content/encounters/00-misc/summerford-test/timeline.kdl).

Game emote probes require emote messages in the game log and a targeted striking dummy. Echo probes do not require a target.

| Input                                                         | Expected result                                                                                                                        |
| ------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `/bow`                                                        | Start the timeline and enter the opening phase.                                                                                        |
| `/echo rangbot audio` / `/echo 여름여울 소리` during opening  | Play the chime and speak the audio-check instruction.                                                                                  |
| `/echo rangbot spread` / `/echo 여름여울 산개` during opening | Show and speak the spacing instruction.                                                                                                |
| `/poke` during the fight                                      | Count pokes from the start of this fight.                                                                                              |
| `/laugh` during the fight                                     | Show and speak a warning at most once per five seconds.                                                                                |
| `/goodbye`                                                    | Clear the timeline and pending work.                                                                                                   |
| `/countdown 5`                                                | Start the same timeline when the input source supplies a successful countdown record. A countdown cancellation record clears the test. |

The English and Korean aliases include both punctuation variants. Poke and laugh use suffix matching for actor-prefixed emotes. The training schedule and instructions are authored for Rangbot; job, HP and distance probes remain independent.

### Localized log text

Put GameLog input strings and patterns in each catalog's optional `[logText]` table. A value may be a string or a nonempty list of aliases. In a `GameLog` signal, reference the key with a sole `field "line" "@logText:startTimeline"` value. The registry requires the key in both catalogs and expands the reference to alternatives before validating the timeline and building host subscriptions. Both languages are accepted regardless of UI, content, or game-log language settings. Keep channel and any supported source conditions in KDL. Prefer stable event IDs when the input provides them. For an emote, use `regex "line" "@logText:bowToDummy"` and write a complete pattern in each catalog. The registry inserts each value unchanged, so each language can use its own pattern structure. Use TOML literal strings to keep regex backslashes readable, for example `bowToDummy = '.*나무인형에게 공손하게 인사합니다\.?'`. External KDL tools need the expanded text to replay these signals.

### Localized timeline names

Name conditions such as `sync 58.9 "Ability" id="9317" source="Copy Cat"` use `[names]` regex replacement rules. English `'Copy Cat' = '$&'` preserves the source; Korean `'Copy Cat' = '카피 캣'` translates it. Arrays supply alternative patterns. The registry escapes literal conditions into pattern sources, retains explicit regex sources, and applies each catalog's rules with `gi`. Translated conditions become whole-field regexes with `i`; undeclared literals retain their meaning. If one catalog translates a source but another has no applicable rule, compilation fails. This applies to source/target/name/ability/effect, including lifecycle, phase, branch and sequence signals. IDs remain unchanged. Duplicate conditions remain errors. External KDL tools need the expanded document, including the generated `ignore-case=#true` regex property.

### Measured timeline waits

A structured timeline cue can specify `delayMs` to defer its alert. To report how long a wait actually took, add `waitMs: 3000` and `elapsedValueKey: "elapsed"` to the cue's alert and use `{{elapsed}}` in its catalog messages. The first input at or after the delay starts the wait. The first later input at or after the wait completes it and provides the measured milliseconds. Replays need input at both points. Closing the cue's scope cancels the wait.

### Player-specific timeline rows and alerts

Set `timelineAudience` in the encounter definition and key it by KDL event ID. For example, `timelineAudience: { tankbuster: { roles: ["tank", "healer"] }, death: { requiresPlayer: true } }`. The role comes from the local player stats record. The `requiresPlayer` option supplies `{{player}}` to the row label and cue messages. A missing role or player name hides the corresponding row and suppresses its cues. KDL synchronization still uses the event.

## Structured replay fixture

The [synthetic test fixture](../tests/fixtures/synthetic-example/encounter.ts) exercises the shared session contract.

| File                                                              | Purpose                                                                                               |
| ----------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `timeline.kdl`                                                    | Initial cast anchor and timeline rows.                                                                |
| `encounter.ts`                                                    | Zone ID and the shared cast rule that schedules a diagram.                                            |
| `en.toml`, `ko.toml`                                              | Timeline name replacements in `[timeline]`; exact alert/speech IDs in `[messages]`.                   |
| [Replay fixture](../tests/fixtures/synthetic-example/replay.toml) | Ordered synthetic log, tick, and source-loss inputs with explicit elapsed times and sequence numbers. |

Write timeline rows in KDL using offsets in seconds. For a grid instruction, specify both the display-relative cell and the edge that points north, and write a text message that describes the same destination.

The portable schedule uses `event "id" seconds name="English label"` inside `timeline 1`. Use `duration` for a row that stays active and `visible=#false` for a hidden row.

At its offset, a row with a duration becomes an active row that counts down and shows progress. It disappears when the duration elapses. The row duration and alert duration are independent.

The Summerford `death` event uses `visible=#false` to hide the row while allowing its cue to fire.

Use KDL `start`, `wipe`, and event `sync` signals for GameLog-driven timing. A repeatable segment can live in a `sequence` with its own GameLog `on` signals. Starting the sequence again creates fresh occurrences for that segment and keeps the parent clock and its cue history.

Use `Ability` for execution anchors. For example, `sync 10 "Ability" id="BBBB" sourceId="40000001" before=1 after=2` accepts the first target record from that source in the start-inclusive/end-exclusive window. The KDL clock preserves the received millisecond time without rounding.

## Alert delivery

All times below are milliseconds and message keys refer to the encounter's TOML catalogs.

| Definition                                                | Meaning and constraint                                                                                                                                                                                                       |
| --------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `on: { kind: "timelineCue", eventId, beforeMs }`          | Schedule a translated alert for a KDL event. The lead time cannot precede scope activation. Each loop iteration or sequence restart owns its occurrences.                                                                    |
| `severity`, `speechKey`, `sound`, `display`, `durationMs` | A trigger can declare severity, a translated speech key, a sound (`powerUp`), and a positive display duration. Chat and timeline triggers may set `display: false` for audio-only output. The default duration is 4 seconds. |

The experimental host receives the registered encounters' deduplicated exact, prefix, suffix and regex GameLog rules when the input session starts, and forwards only matching messages. Rules are bounded to 256 entries in total, 256 UTF-16 code units per text, and eight hexadecimal code digits; invalid rules fail the input session closed. The router selects one encounter per territory and rejects ambiguous registrations. Other parsed events, complete party details, and arbitrary user-supplied code loading are not yet supported. A reset, zone change, or source loss clears pending alerts, counters, and suppression state. Use fixture replay to verify a new definition before relying on it; the host filter protocol and territory switching still require Windows verification.

Use a `gameLog` rule to schedule chat-driven alerts. A rule can skip receipt with `condition`, suppress repeated matches with `suppressMs`, or count accepted matches with `preRun` state or `updateState`. The synchronous hooks receive the frozen `context` alongside `event` and `world`. Read the explicitly selected log language from `context.logLanguage` and encounter-qualified preferences from `context.options`. Read player identity, job, and party observations through `world`. The alert's `resolve` returns translation values when the scheduled rule runs.

### Timeline text, name patterns, and alert messages

The [translation contract](translation-contract.md) defines separate paths. Timeline event IDs identify execution; event `name` supplies the display source. Alerts keep messageKey/speechKey and exact message lookup. Both paths can reference reusable terms.

```toml
[terms]
meteor = '메테오'

[timeline]
'Meteor' = '$t(terms.meteor)'
'\(cast\)' = '$t(global.cast)'

[messages]
move = ['{{player}}: 북쪽으로 이동', '{{player}}: 위쪽으로 이동']

[names]
"Charge" = ["돌진", "충전"]
```

| Operation        | Rule                                                                                                                           |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| Timeline display | Apply ordered partial gi replacements to name. First array alternative displays; leave unmatched text unchanged                |
| Alert/speech     | Exact ID lookup, English fallback, first array alternative, named interpolation and Korean particle formatters                 |
| Name patterns    | Apply gi replacements to authored pattern source; combine array alternatives with scoped OR; final whole-field matching uses i |
| Validation       | Check every array alternative, terms/nested references, alert parameters, final patterns and pre/post-replacement collisions   |
| Language         | Display language never changes matching. Compiled conditions retain the en/ko alternatives policy                              |

Read catalogs once with `content.readCatalog(source)`. Render timeline names with `content.translateTimeline(i18n, event.name, { language: "ko", values })`; render alerts with `content.translate(i18n, messageKey, { language: "ko", values })`. Declare name conditions in KDL or trigger `match`; the compiler expands their patterns through `[names]`. Never display the names regex as a representative label or translate received names into actor identities.

Store translated source names in the encounter catalogs. Management UI catalogs keep their separate existing schema.

Use literal TOML strings for regex backslashes. Tables, dotted assignments and inline rule tables are accepted, including numeric keys. Rules must pass the order-conflict check; declaration order is not a priority mechanism. Array alternative order remains significant. Specify nested message `lng` when required; nested options support language and translation namespace. Dynamic nested keys require a bounded set and catalog tests. Missing/circular static references fail preparation, and missing dynamic references return an explicit missing result without the interpolated key value.

For a one-shot cast watch, use a GameLog rule to arm a boolean in fight state. In a `CombatantMemory` rule, check that the watch is armed and that the record has `IsCasting1` set to `"1"` with a `CastBuffID`. Return the alert and clear the flag together in `postRun`. The watch ends when the fight scope closes. This uses arriving line 261 observations and can fire only when the input source supplies both fields.

A `proximityWatches` rule can start an optional local-player proximity watch from a matching GameLog. Supply `targetNames` for English and Korean game-log languages, a positive `distance`, `timeoutMs`, and `messageKey`. Unknown log language uses the English name. The host polls at most once per second, reports only distance, and emits an alert once when the nearest named target is strictly closer than the threshold. A new watch replaces the old one; reset, any zone record, a newly known or changed player ID, source loss, and timeout cancel it. Missing or incompatible combatant data produces no distance. These game-world coordinates are used only for distance and do not define screen-space instructions. Live plugin compatibility remains unverified.

Pass `{ logLanguage: "ko" }` as the optional context argument to `replay.run` or `replay.runOrdered` to reproduce language-dependent triggers; omitted context uses `unknown`.

For other diagrams, use `instruction: { kind: "canvasScene", reference: { kind: "screen" }, elements: [...] }`. Elements are drawn in array order using normalized coordinates from 0 to 1, with the origin at the top left. Supported kinds are `rect`, `circle`, `line`, `polygon`, `sector`, `image`, semantic `marker`, and directional `path`; see [the synthetic scene](../tests/fixtures/synthetic-example/scene.ts) and [dynamic example](../tests/fixtures/dynamic-instructions/encounter.ts). Markers and paths use the roles `safe`, `danger`, or `neutral`, whose colors are selected by the renderer. Use `{ kind: "arena", north: "top" }` as the reference when the north edge is known; coordinates remain display-relative and are not rotated automatically. Colors are hexadecimal RGB or RGBA. Images must be embedded PNG, JPEG, or WebP data URLs, at most 100,000 characters and 2,048 pixels per side; network URLs are rejected. Scenes contain at most 32 elements. The translated alert must describe the instruction in text, and a missing or undecodable image is reported instead of guessed.

A semantic marker can carry a short symbol such as `label: "A"` or `label: "12"`. Labels accept one to three ASCII letters or digits and require a radius of at least 0.09; they are symbols rather than localized prose. Include the same meaning in the translated text alternative.

A `sector` element describes a safe, danger, or neutral wedge with a `center`, `radius`, `startDegrees`, and `endDegrees`. Angles are screen-relative: zero points up and increases clockwise. For example, `startDegrees: 315, endDegrees: 45` covers the upper quarter across zero. Both angles must be below 360 and different; use a circle for a full disk. The sector is a display instruction, not a projection of a game-world effect.

Add a replay fixture and tests that assert the timeline, alerts, and reset behavior for the mechanic. Call `verifyContent.verify` with the definition and catalogs to detect missing English keys; Korean may fall back to English. Run `bun run test` and `bun run check`. Input and translated text must be reviewed against real evidence before content is listed as supported.

Use `verifyContent.inspect(encounter, { en, ko })` for missing alert/speech keys and timeline collision rejection. `verifyContent.inspectTimeline(encounter, { en, ko })` separately reports visible event IDs whose names have no matching timeline rule. Korean alerts may fall back at runtime; timeline unmatched text remains English. Both reports include inactive authored paths. Dynamic nested keys still need explicit tests.

An optional synchronous `condition(event, context)` receives a read-only parsed cast event and the frozen session context and must return a boolean. Existing one-argument conditions remain valid. Declare translated name conditions in `match`; keep ability-ID matching as the primary discriminator. The callback runs as project-owned TypeScript, so authors should keep it pure. Exceptions and non-boolean results reject the input.

For example, a trigger may include `condition: (event: { castSeconds: number }) => event.castSeconds >= 3`. Actor instance IDs can change between encounters, so do not assume a captured source ID is permanent.

A rule can declare a fixed `alert.instruction` or return an alert with an `instruction` from `postRun`. Declare each possible message key in `outputMessages`. The engine validates those keys, interpolation values, and instructions together. A delayed decision can use the original event and values saved by `capture` at receipt. Use `guard` to check world evidence again when the decision runs. The [synthetic example](../tests/fixtures/dynamic-instructions/encounter.ts) selects a direction from the original cast duration and supplies a text-only alert for other durations.

See [content provenance](content-provenance.md) for partially migrated historical candidates and their limitations.

## Repeatable encounter acceptance

Run `bun run check:content` after editing content. It uses the existing Vite+ test runner and validates every registered encounter through `session.create`, both catalog key sets, parameter parity for every message alternative, encounter-specific behavior tests, and execution-window regression tests. Expected result: all listed tests pass with no missing translation arrays or mismatched parameter diagnostics. `bun run check` also checks TypeScript/Svelte and formatting; `bun run build` proves raw KDL/TOML imports bundle without access to the upstream checkout.

| Step                    | Example / acceptance                                                                                                                                                                                                                                           |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Create a directory      | `encounters/05-shadowbringers/raids/<encounter>/`; export a registration and import the catalogs. Do not modify the engine for an already supported input.                                                                                                     |
| Declare the encounter   | `zoneId: "353"` is hexadecimal; cast triggers use IDs and explicit delays/severity. Put localized source-name aliases in `[names]`, separate from output `[messages]`.                                                                                         |
| Add runtime rows        | Pass raw `timeline 1` KDL as `timeline` for structured execution.                                                                                                                                                                                              |
| Add execution anchors   | Declare synchronization and lifecycle signals in the portable timeline document.                                                                                                                                                                               |
| Check source conditions | Put source predicates on the KDL signal, for example `sourceId="40000001"`. Use log rule conditions for alert logic.                                                                                                                                           |
| Add targeted markers    | Use a `headMarker` log rule with `match: { markerId: "00A9" }`. Compare `event.targetId` with `world.primaryPlayer()?.id` in `condition` for a self alert. Use a separate rule for other targets and `resolve` to supply `event.target                         |     | event.targetId`. |
| Record provenance       | Include source revision, file paths/hashes, license, row mapping and explicit lifecycle differences. Keep original notices under docs/licenses. Source coverage does not imply live support.                                                                   |
| Add replay evidence     | Store synthetic inputs and expected keys, clearly labelled synthetic; include delay boundaries, wrong sources, self/other/unknown identity, resets, region/zone changes, source loss and repeated replay. Use recorded redacted fixtures only with permission. |
| Opt into registration   | Add `index.ts` satisfying `EncounterRegistration`. The registry discovers it and tests territory uniqueness, session validation and both catalogs. No central list edit is needed.                                                                             |
| Check presentation      | Run `bun run test:browser`; verify language independence, concurrent alerts and narrow width. Canvas instructions require text alternatives and orientation tests; missing images must retain text.                                                            |

`content.inspectParameters({ en, ko })` returns `{ locale, key, alternative, expected, actual }` for each placeholder mismatch. No game values or raw messages are included. `content.translate` returns `kind: "missing"`, `reason: "parameters"`, the key/locale/namespace and missing parameter names when interpolation fails (including nested messages), rather than reporting unresolved text as successful output. Existing missing-key behavior and English fallback remain in force.

### Report an unsupported dependency

Run `bun run check:content` for project types/lint/format, stale generated KDL/message types and content/replay tests. Authoring type tests exercise `EncounterDefinition` directly; replay tests check executable hooks and their outputs.

For staged mechanics, see the [Black Hole / Grand Cross / Hello World authoring pilots](complex-mechanic-pilots.md). They include real source-derived TypeScript, KDL reference clocks, bilingual catalogs, generated key/variable types, normalized replay fixtures and explicit missing input dependencies. They use the ordered session. The browser acceptance fixture exercises Hello World; ordinary territory routing does not load these game encounters.

Open `/tests/browser/structured-timeline.html?acceptance` on the Vite development server to exercise the Hello World and Hallowed Ground modules together using synthetic ordered input. The fixture uses territory `123` and English mechanic interpolation. Automatic game routing excludes this acceptance definition.

| Field                                 | Example                                                                  |
| ------------------------------------- | ------------------------------------------------------------------------ |
| Encounter and source revision         | Record the encounter and pinned upstream revision                        |
| Required event / fields / units       | InCombat line 260, inGameCombat boolean                                  |
| Intended behavior                     | Start timeline or cancel pending alerts on game combat end               |
| Producer, game/plugin version, region | OverlayPlugin historical producer; independent host source unverified    |
| Current behavior                      | Wait for 3FC4 execution; require explicit reset after a wipe             |
| Reproduction                          | Minimal synthetic or consented redacted fixture plus expected output     |
| Safe authoring decision               | Document unavailable dependency; never infer game combat from ACT combat |

Do not add a guessed ID, timing, coordinate or source-field value to make verification pass. An encounter requiring an unsupported input remains a candidate or offline study until that dependency is independently implemented and verified.

## Structured session sources

The following sibling `timeline.kdl` declares a short sequence in an active phase.

```kdl
timeline 1 "Fictional training encounter" {
    start "GameLog" code="0038" line="start-training"
    phase "training" {
        enter "GameLog" code="0038" line="start-training"
        sequence "reaction" {
            on "GameLog" code="0038" line="begin-reaction"
            event "opening" 3.0 name="Training attack"
        }
    }
}
```

Each `begin-reaction` echo in the active phase schedules the attack three seconds later. A repeated echo replaces the previous schedule. Bind the warning to the event ID so it follows the current execution.

```typescript
import type { EncounterDefinition } from "$src/content/authoring";

export const encounter = {
  id: "fictional-training",
  zoneId: "123",
  triggers: [
    {
      id: "opening-warning",
      on: { kind: "timelineCue", eventId: "opening", beforeMs: 1000 },
      alert: { delayMs: 500, messageKey: "openingWarning" },
    },
  ],
} satisfies EncounterDefinition;
```

The [shared runtime contract](timeline-runtime.md#shared-session-and-host-integration) defines supported fields, received-record timing, subscription checks, cancellation and remaining trigger-stage limits. The [synthetic fixture](../tests/fixtures/structured-timeline.kdl) demonstrates a full branch/merge/loop source. Every required input must pass the selected parser profile, including inactive paths; the session rejects unsupported requirements instead of executing a subset. Windows ACT and real encounter timing remain to be verified.
