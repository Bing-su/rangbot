# Content authoring

The [complex trigger contract](trigger-execution-contract.md) adds the required scalar/multiple-value matching, message variables, staged condition/preRun/postRun behavior, keyed tasks and parallel mechanic ownership. Its revised schema remains a proposal; the current runtime API below is unchanged.

New structured timelines use btimeline’s KDL 2 `timeline 1`. The registry loads a sibling `timeline.kdl` and passes it to the shared session. See the [timeline contract](timeline-contract.md) for grammar and migration.

The checked [synthetic KDL](examples/timeline-authoring/timeline.kdl), [cue bindings](examples/timeline-authoring/trigger-bindings.ts), and [English](examples/timeline-authoring/en.toml) and [Korean](examples/timeline-authoring/ko.toml) catalogs exercise cross-file references and scoped execution in `bun run check:content`. The example is outside the encounter registry.

## Adopted content layout

The content layout is **expansion → content category → encounter directory** under `src/content/encounters`. Each directory contains the runtime inputs for one registered encounter. Keep reusable examples under `src/content/examples`, offline studies under `src/content/studies`, and content tests, fixtures, and source verification manifests under `tests/unit/content`. Record attribution in [Content provenance](content-provenance.md).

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

Export a single named `encounter` value checked with `satisfies EncounterDefinition`. Give it a stable `id`, the game's `zoneId`, and an optional ordered `triggers` array. Rule IDs are unique within the encounter. Omit `triggers` for a timeline that only displays rows. The registry validates the bundled definitions and catalogs before routing and associates each definition with its sibling `en.toml`, `ko.toml`, and optional `timeline.kdl`.

| Import target                                                   | Authoring contract                                                                                                                   |
| --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| `$src/content/authoring`                                        | Public types and authoring helpers as they become available. Use `import type` for types.                                            |
| Sibling TOML and `timeline.kdl`                                 | The registry loads these files by convention. Use message keys and event IDs in rules.                                               |
| Local `./assets/`                                               | Import only resources the encounter uses. Pass images through the public authoring API once asset-backed instructions are available. |
| Other encounters, engine internals, host, UI, and test fixtures | Outside the authoring import boundary. Keep encounter-local helpers in `encounter.ts`.                                               |

The current public type supports `timelineCue` rules with optional lead time and alert delivery settings. A cue may use `alert.resolve(world)` to return the declared message key and its required translation values from local job and role at the cue deadline. Use `world.localJob()` to read the last job sample or `world.localJob(maxAgeMs)` to distinguish available, stale and unobserved evidence. In Summerford, start the opening and enter `/echo sf role` to exercise the resolver. Log rules declare a top-level `eventKind` and match normalized scalar fields. Alternatives within one field are ORed; different fields are ANDed. For GameLog rules, give a code and bounded `match.text` alternatives. Use a literal string or list for exact matching, or `text: { logText: "laughDummy", mode: "suffix" }` for a catalog alias with a player-name prefix. Use `value` in place of `logText` for literal alternatives with an explicit mode. Use `mode: "prefix"` when the log must start with a known phrase followed by variable text. The default mode is `exact`. The compiler uses the same resolved filter for host subscriptions and replay. The rule's `initialState`, `condition`, `preRun` and `resolve` hooks run synchronously. Their context includes the read-only `world` after applying the triggering record. Declare `scope: "fight"` or `scope: "phase"`. State and suppression are private to the rule and its active owner. Log rules run after timeline processing, and alerts from the same receipt with equal deadlines use declaration order. See [Summerford](../src/content/encounters/00-misc/summerford-test/encounter.ts) for a counter and five-second suppression example. The engine owns timing, scope cancellation, and input processing. Put starts, resets, synchronization, branches, and repeats in KDL.

For a rule with multiple event handlers, declare a group type once, such as `type EventGroups = { rot: "GainsEffect" | "LosesEffect" }`. Use `satisfies EncounterDefinition<FightState, EventGroups>` on the encounter. A rule with `eventGroup: "rot"` declares one `events` handler for each member. Its common condition sees the event union. Handler hooks see only their own event. The runtime dispatches from handler keys and applies both common and handler-specific filters. Each GameLog handler declares its own bounded code and text or catalog alias. A `match.phase` name or list selects KDL phases. The optional `scope` still controls state and task lifetime and defaults to the fight.

Declare `initialFight` once for state shared by multiple rules. `updateFight` returns the complete next record, and a rule may update it without producing an alert. Later rules see committed updates in declaration order. Delayed guards and resolvers read fight state at their logical deadline. A new fight creates a fresh record. If initialization fails, the timeline can continue and log hooks wait for the next fight. See the [mixed Rot fixture](../src/content/encounter-groups.test.ts) for a phase transition and wipe example.

For delayed log rules, use a fixed `delayMs` or compute it from the triggering event, updated rule state and `capture`. Capture returns a plain string/number record at receipt. At the deadline, `guard` and `resolve` see the original event and capture alongside the current state and world view. A false guard drops the alert.

An optional `instance(event)` separates state within the rule's fight or phase. A `task.key` replaces pending work with the same key within that instance. Use `task.cancelOn` with a typed log matcher and a predicate over the cancellation event, original event, key and capture to cancel matching work. Ending the fight or phase discards its pending work. Positive delays at the exact timestamp remain open to ordered input until a tick closes that instant. Earlier deadlines use the previous observation snapshot. Equal deadlines run in rule declaration order, then invocation order.

A log rule may use `request` to ask for a batch of actor positions after its delay and guard. Return `actorIds`, `maxAgeMs`, and `timeoutMs` to issue the request, or `undefined` to continue directly. The continuation receives `query` as positions, unavailable evidence, stale evidence, or timeout. Replies must follow issuance in the source stream. Scope closure, replacement, and source loss discard the request. The timeout budget is 1–10 seconds on the source clock and includes ACT input batching. Replay consumes recorded replies through the same ordered input path.

Use `outputId` to give an alert an identity within its active fight or phase. Later decisions with the same ID update that alert silently. `postRun` may return next `state` or `fight`, IDs to `retract`, and pending task keys to `cancelTasks` for the same rule instance. The engine validates the complete decision before applying any of these changes. Owner closure retracts its keyed alerts. If a continuation fails, previously committed evidence is retained.

For a decision with several alerts, declare its message and speech keys in `outputMessages` and return keyed `alerts` from `postRun`. A missing argument or repeated ID rejects the whole decision. A keyed structured timeline cue can also set `alert.outputId` so its row stays owned by the cue's scope. Use `scope: "territory"` for immediate observation rules such as Hallowed Ground damage evidence that must survive a fight wipe. These rules do not schedule tasks, queries or alerts.

The app loads all discovered registrations and can connect to the host with an empty registry. The acceptance pilot is available through `?pilot-test`. Runtime loading of external user-authored files is not implemented.

## Summerford Farms test

Enter Middle La Noscea (territory `86`) and send the following echoes. Times are approximate seconds after starting. Run the tour again with the other route to see both alternatives. The fight-wide alerts include a stack warning, a speech-only cue, a timed castbar, a final-sting warning, and an alarm on a hidden event.

| Time                         | English echo                        | Korean echo                                      | What to watch                                                                   |
| ---------------------------- | ----------------------------------- | ------------------------------------------------ | ------------------------------------------------------------------------------- |
| 0 s                          | `/echo testNetRegexTimeline`        | `/echo 여름여울 타임라인 시작`                   | The fight starts and enters the opening phase.                                  |
| 2 s                          | `/echo sf sync`                     | `/echo 여름여울 동기화`                          | The opening phase clock aligns to its 2-second checkpoint.                      |
| 3 s                          | `/echo sf reaction`                 | `/echo 여름여울 반응`                            | An independent sequence adds a pulse after half a second.                       |
| 4 s                          | `/echo sf left` or `/echo sf right` | `/echo 여름여울 왼쪽` or `/echo 여름여울 오른쪽` | Only the selected route executes.                                               |
| 6 s                          | `/echo sf merge`                    | `/echo 여름여울 합류`                            | A shared row appears when the routes converge.                                  |
| 9 s                          | `/echo sf cycle`                    | `/echo 여름여울 반복`                            | The cycle phase starts and pulses repeat every two seconds.                     |
| 4 s after entering the cycle | `/echo sf exit`                     | `/echo 여름여울 반복 종료`                       | The loop exits after two pulses. Without this echo it runs at most three times. |
| 15 s                         | `/echo sf complete`                 | `/echo 여름여울 구간 완료`                       | The cycle phase closes while the fight remains active.                          |
| 16 s                         | `/echo sf finish`                   | `/echo 여름여울 시연 종료`                       | The fight ends and clears its timeline.                                         |

Send `/echo testNetRegexTimelineReset` or `/echo 여름여울 타임라인 초기화` at any time to exercise the wipe path. See the [definition](../src/content/encounters/00-misc/summerford-test/encounter.ts) and [timeline](../src/content/encounters/00-misc/summerford-test/timeline.kdl).

For the original dummy interaction test, enable emote messages in the game log and target the striking dummy.

| Input                             | Expected result                                                                                                                        |
| --------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `/bow`                            | Start the timeline and enter the opening phase.                                                                                        |
| `/clap` during the opening phase  | Play the chime and speak the localized clap line.                                                                                      |
| `/psych` during the opening phase | Show an alert and speak its localized line.                                                                                            |
| `/poke` during the fight          | Count pokes from the start of this fight.                                                                                              |
| `/laugh` during the fight         | Show and speak a warning at most once per five seconds.                                                                                |
| `/goodbye`                        | Clear the timeline and pending work.                                                                                                   |
| `/countdown 5`                    | Start the same timeline when the input source supplies a successful countdown record. A countdown cancellation record clears the test. |

The English and Korean aliases include both punctuation variants. Poke and laugh use suffix matching for actor-prefixed emotes. The compressed timeline also includes the original Almagest and Dummy Stands Still rows.

### Localized log text

Put GameLog input strings and patterns in each catalog's optional `[logText]` table. A value may be a string or a nonempty list of aliases. In a `GameLog` signal, reference the key with a sole `field "line" "@logText:startTimeline"` value. The registry requires the key in both catalogs and expands the reference to alternatives before validating the timeline and building host subscriptions. Both languages are accepted regardless of UI, content, or game-log language settings. Keep channel and any supported source conditions in KDL. Prefer stable event IDs when the input provides them. For an emote, use `regex "line" "@logText:bowToDummy"` and write a complete pattern in each catalog. The registry inserts each value unchanged, so each language can use its own pattern structure. Use TOML literal strings to keep regex backslashes readable, for example `bowToDummy = '.*나무인형에게 공손하게 인사합니다\.?'`. External KDL tools need the expanded text to replay these signals.

## Legacy engine definitions and fixtures

The [synthetic test fixture](../tests/fixtures/synthetic-example/encounter.ts) exercises the encounter definition contract. It demonstrates the current, deliberately limited authoring contract.

| File                                                              | Purpose                                                                                               |
| ----------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| `encounter.ts`                                                    | Zone ID, initial cast anchor, timeline entries, and cast-triggered alerts.                            |
| `en.toml`, `ko.toml`                                              | Human-authored messages. Timeline entry IDs and alert message keys refer to `[messages]` keys.        |
| [Replay fixture](../tests/fixtures/synthetic-example/replay.toml) | Ordered synthetic log, tick, and source-loss inputs with explicit elapsed times and sequence numbers. |

These fixtures exercise the lower-level session interface. Write timeline rows in KDL using the structured timeline schema. Give each timeline entry an offset in milliseconds; use the structured executor for new KDL timing controls. Add alert triggers with ability IDs, delays, and message keys. For a grid instruction, specify both the display-relative cell and the edge that points north, and write a text message that describes the same destination.

The portable schedule uses `event "id" seconds name="English label"` inside `timeline 1`. Use `duration` for a row that stays active and `visible=#false` for a hidden row.

A timeline entry may also specify a positive `durationMs`, for example `{ id: "longCastbar", offsetMs: 10_000, durationMs: 10_000 }`. At its offset, the upcoming row becomes an active row that counts down to the end and shows progress; it disappears after the duration. This is separate from a trigger's alert display duration.

Set `hidden: true` on a timeline entry to omit its row while allowing its timeline triggers to fire. The structured equivalent is `visible=#false`, as used by the Summerford `death` event.

A timeline trigger can specify `delayMs` to schedule its alert after matching. For a measured wait, add positive `waitMs` and an `elapsedValueKey`; the engine starts measuring when it processes the delayed work and supplies the actual elapsed milliseconds under that key when a later input reaches the wait. Ticks in a replay must include both boundaries. Reset, zone change, and source loss cancel pending work. This is a deterministic clock-driven primitive, not support for arbitrary asynchronous callbacks.

An entry may specify `roles: ["tank", "healer"]` to limit both the row and its timeline-triggered alerts. The role comes from the local player stats record; an unknown, unavailable, or non-combat job selects no role-specific entries. A zone change, player change, or source loss clears the role until a new stats record arrives. Job IDs follow the historical cactbot table and still require live verification.

An entry may specify `requiresPlayer: true` to use `{{player}}` in its translated label and timeline alert. It is omitted until the local player name is known, and the name is cleared on zone change or source loss. The name is kept in session memory for presentation and is not written to settings or diagnostics.

All times below are milliseconds and message keys refer to the encounter's TOML catalogs.

| Definition                                                | Meaning and constraint                                                                                                                                                                                                       |
| --------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `syncAbilityId`, `syncOffsetMs`                           | Initialize the timeline from a cast-start record.                                                                                                                                                                            |
| `syncAbilityExecutionId`, `abilityResyncs`                | Initialize or resynchronize from ability-execution records. Only target index zero synchronizes, so a multi-target action does not synchronize once per target.                                                              |
| `chatSync`, `chatResyncs`, `chatJumps`, `chatResets`      | Match a GameLog code and exact text, or an explicitly declared prefix or suffix. Resync and jump windows are checked against the active timeline. Jumps rearm timeline alerts at or after their destination.                 |
| `timelineTriggers`                                        | Schedule a translated alert before an entry; the referenced entry must exist and the lead time cannot precede timeline zero. Repeated entries with the same ID are separate occurrences.                                     |
| `chatTriggers`                                            | Schedule an alert from a matching GameLog; optional `suppressMs` and `suppressionKey` suppress repeated matches, while `counterKey` increments a named counter and supplies `{{count}}` to the translation.                  |
| `severity`, `speechKey`, `sound`, `display`, `durationMs` | A trigger can declare severity, a translated speech key, a sound (`powerUp`), and a positive display duration. Chat and timeline triggers may set `display: false` for audio-only output. The default duration is 4 seconds. |

The experimental host receives the registered encounters' deduplicated exact, prefix, suffix and regex GameLog rules when the input session starts, and forwards only matching messages. Rules are bounded to 256 entries in total, 256 UTF-16 code units per text, and eight hexadecimal code digits; invalid rules fail the input session closed. The router selects one encounter per territory and rejects ambiguous registrations. Other parsed events, complete party details, and arbitrary user-supplied code loading are not yet supported. A reset, zone change, or source loss clears pending alerts, counters, and suppression state. Use fixture replay to verify a new definition before relying on it; the host filter protocol and territory switching still require Windows verification.

A chat trigger may use a synchronous `resolve(context, event, player)` to produce a record of translation values or return `undefined` to skip the event. `context.logLanguage` is explicitly selected or `unknown`; it is never inferred from the display language. `context.options` contains bounded string preferences keyed by encounter-qualified IDs. The third argument has the currently known local player ID, name and job, and party IDs; unavailable values remain undefined. The resolver receives frozen objects, and values are validated before scheduling. `counterKey` and a resolver cannot be combined on one trigger.

### Translation values and name aliases

The [combat-content translation contract](translation-contract.md) records the cactbot source comparison, dictionary boundaries, alias semantics, common-catalog precedence, diagnostics, and current implementation gaps. The examples below describe the implemented per-encounter API; common inheritance and automatic name/parameter coverage checks are not implemented yet.

Encounter catalogs accept a nonempty string or a nonempty array of nonempty strings in both `[messages]` and the optional `[names]` dictionary. `[messages]` uses existing message/event IDs; `[names]` uses canonical English names so triggers and displays can share a translation without inventing a message key for each occurrence. Distinct English keys may have identical translated values.

```toml
[messages]
move = ["북쪽으로 이동", "위쪽으로 이동"]

[names]
"Charge" = ["돌진", "충전"]
"Heavy Strike" = "강타"
"Power Strike" = "강타"
```

| Operation                                | Rule                                                                                                                                          |
| ---------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Display, speech, and nested translations | Use the string or first array item; existing interpolation and English fallback still apply                                                   |
| Name matching                            | Match any array item or the single string, with exact comparison                                                                              |
| Validation                               | Reject empty arrays, empty strings, and non-string elements; do not require translations to be unique                                         |
| Log/display language separation          | Name matching uses the log language, independently of the display language; it does not use English display fallback for missing parser rules |

Read catalogs once with `content.readCatalog(source)`. Use `content.translate(i18n, "Charge", { namespace: "names", language: "ko" })` to display `돌진`. To match a parsed name, use `content.matchesName(catalogs, "Charge", { candidate: event.source, logLanguage: context.logLanguage })`, where `catalogs` contains the parsed catalogs keyed by language. Both `돌진` and `충전` match Korean input. Missing keys and unsupported log languages do not match. For an explicitly `unknown` log language, the helper checks all supplied catalogs without changing or inferring the language; this preserves E3N's existing English/Korean source-name matching. Ability IDs and other trigger conditions still apply, since translated names need not be unique. These aliases are literal names, not regular expressions or full chat-log patterns.

Store translated source names in the encounter catalogs. Management UI catalogs keep their separate existing schema.

When a TOML message nests another i18next translation, specify the nested `lng` in each language's template. Without that option, nested text can use the instance's default language instead of the requested content language. Dynamic nested keys must come from a bounded, validated set and have a catalog test.

For a one-shot sequence, a `chatActions` rule may set a named flag. A cast trigger can declare `requiresFlag` and `consumeFlag: true`; it then fires for the first matching cast and clears the flag. A trigger without an ability ID must require a flag. Flags are cleared on reset, zone change, and source loss. This observes future cast-start logs only; it cannot query a combatant already casting.

A `proximityWatches` rule can start an optional local-player proximity watch from a matching GameLog. Supply `targetNames` for English and Korean game-log languages, a positive `distance`, `timeoutMs`, and `messageKey`. Unknown log language uses the English name. The host polls at most once per second, reports only distance, and emits an alert once when the nearest named target is strictly closer than the threshold. A new watch replaces the old one; reset, any zone record, a newly known or changed player ID, source loss, and timeout cancel it. Missing or incompatible combatant data produces no distance. These game-world coordinates are used only for distance and do not define screen-space instructions. Live plugin compatibility remains unverified.

Pass `{ logLanguage: "ko" }` as the optional context argument to `replay.run` or `replay.runOrdered` to reproduce language-dependent triggers; omitted context uses `unknown`.

For other diagrams, use `instruction: { kind: "canvasScene", reference: { kind: "screen" }, elements: [...] }`. Elements are drawn in array order using normalized coordinates from 0 to 1, with the origin at the top left. Supported kinds are `rect`, `circle`, `line`, `polygon`, `sector`, `image`, semantic `marker`, and directional `path`; see [the synthetic scene](../tests/fixtures/synthetic-example/scene.ts) and [dynamic example](../tests/fixtures/dynamic-instructions/encounter.ts). Markers and paths use the roles `safe`, `danger`, or `neutral`, whose colors are selected by the renderer. Use `{ kind: "arena", north: "top" }` as the reference when the north edge is known; coordinates remain display-relative and are not rotated automatically. Colors are hexadecimal RGB or RGBA. Images must be embedded PNG, JPEG, or WebP data URLs, at most 100,000 characters and 2,048 pixels per side; network URLs are rejected. Scenes contain at most 32 elements. The translated alert must describe the instruction in text, and a missing or undecodable image is reported instead of guessed.

A semantic marker can carry a short symbol such as `label: "A"` or `label: "12"`. Labels accept one to three ASCII letters or digits and require a radius of at least 0.09; they are symbols rather than localized prose. Include the same meaning in the translated text alternative.

A `sector` element describes a safe, danger, or neutral wedge with a `center`, `radius`, `startDegrees`, and `endDegrees`. Angles are screen-relative: zero points up and increases clockwise. For example, `startDegrees: 315, endDegrees: 45` covers the upper quarter across zero. Both angles must be below 360 and different; use a circle for a full disk. The sector is a display instruction, not a projection of a game-world effect.

Add a replay fixture and tests that assert the timeline, alerts, and reset behavior for the mechanic. Call `verifyContent.verify` with the definition and catalogs to detect missing English keys; Korean may fall back to English. Run `bun run test` and `bun run check`. Input and translated text must be reviewed against real evidence before content is listed as supported.

Use `verifyContent.inspect(encounter, { en, ko })` to get separate arrays of missing keys for each catalog. Korean entries can still fall back at runtime; this report makes that fallback visible during authoring. The automated tests check both catalogs of the bundled candidates. Dynamic nested translation keys still need explicit tests because they are chosen at runtime.

An optional synchronous `condition(event, context)` receives a read-only parsed cast event and the frozen session context and must return a boolean. Existing one-argument conditions remain valid. Use the context's independent `logLanguage` with `content.matchesName` when a name condition is needed; keep ability-ID matching as the primary discriminator. It runs as project-owned TypeScript, so authors should keep it pure. Exceptions and non-boolean results reject the input.

For example, a trigger may include `condition: (event: { castSeconds: number }) => event.castSeconds >= 3`. Actor instance IDs can change between encounters, so do not assume a captured source ID is permanent.

A trigger may use a synchronous `resolve(event)` instead of a fixed `instruction`. It returns `{ messageKey, instruction, values }` for a known result or `undefined` for the trigger's default text-only `messageKey`. List all other possible keys in `messageKeys`; the content verifier checks them, and the engine rejects undeclared keys, invalid instructions, or invalid interpolation values. Resolution runs once using the matched cast, before any delay, so its result does not track later events. See [the synthetic example](../tests/fixtures/dynamic-instructions/encounter.ts): its durations select directions only to demonstrate the API, not a real game mechanic. Resolvers run as trusted TypeScript and should be pure. Player-specific state, arbitrary accumulated encounter state and live actor positions are not available to them yet. Live ACT integration and event availability still require verification for each encounter.

See [content provenance](content-provenance.md) for partially migrated historical candidates and their limitations.

## Repeatable encounter acceptance

Run `bun run check:content` after editing content. It uses the existing Vite+ test runner and validates every registered encounter through `session.create`, both catalog key sets, parameter parity for every message alternative, encounter-specific behavior tests, and execution-window regression tests. Expected result: all listed tests pass with no missing translation arrays or mismatched parameter diagnostics. `bun run check` also checks TypeScript/Svelte and formatting; `bun run build` proves raw KDL/TOML imports bundle without access to the upstream checkout.

| Step                    | Example / acceptance                                                                                                                                                                                                                                           |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Create a directory      | `encounters/05-shadowbringers/raids/<encounter>/`; export a registration and import the catalogs. Do not modify the engine for an already supported input.                                                                                                     |
| Declare the encounter   | `zoneId: "353"` is hexadecimal; cast triggers use IDs and explicit delays/severity. Put localized source-name aliases in `[names]`, separate from output `[messages]`.                                                                                         |
| Add runtime rows        | Pass raw `timeline 1` KDL as `timeline` for structured execution.                                                                                                                                                                                              |
| Add execution anchors   | Declare synchronization and lifecycle signals in the portable timeline document.                                                                                                                                                                               |
| Check source conditions | `abilityCondition(event, context)` gates execution synchronization, including the initial anchor. Keep it pure and independent of display language. Only target index zero can synchronize. Cast-trigger conditions remain separate.                           |
| Add targeted markers    | `target: "any"` supplies `values.target` from the input name or actor ID. Optional `selfMessageKey`/`selfSeverity` apply only with a known matching local ID; the verifier includes self-message keys. Use `target: "self"` when other targets must not alert. |
| Record provenance       | Include source revision, file paths/hashes, license, row mapping and explicit lifecycle differences. Keep original notices under docs/licenses. Source coverage does not imply live support.                                                                   |
| Add replay evidence     | Store synthetic inputs and expected keys, clearly labelled synthetic; include delay boundaries, wrong sources, self/other/unknown identity, resets, region/zone changes, source loss and repeated replay. Use recorded redacted fixtures only with permission. |
| Opt into registration   | Add `index.ts` satisfying `EncounterRegistration`. The registry discovers it and tests territory uniqueness, session validation and both catalogs. No central list edit is needed.                                                                             |
| Check presentation      | Run `bun run test:browser`; verify language independence, concurrent alerts and narrow width. Canvas instructions require text alternatives and orientation tests; missing images must retain text.                                                            |

`content.inspectParameters({ en, ko })` returns `{ locale, key, alternative, expected, actual }` for each placeholder mismatch. No game values or raw messages are included. `content.translate` returns `kind: "missing"`, `reason: "parameters"`, the key/locale/namespace and missing parameter names when interpolation fails (including nested messages), rather than reporting unresolved text as successful output. Existing missing-key behavior and English fallback remain in force.

### Report an unsupported dependency

For the new TypeScript schema's writing experience, see the [human-authored trigger interface](trigger-authoring-api.md) and its checked cookbook. Those declarations are not yet the registered live-content schema.

Run `bun run check:content` for the combined authoring checks: project types/lint/format, stale generated KDL/message types, declaration inspection and content/replay tests. The [authoring guide](trigger-authoring-api.md#validate-and-replay) describes diagnostics and short input → expected-output examples.

For staged mechanics, see the [Black Hole / Grand Cross / Hello World authoring pilots](complex-mechanic-pilots.md). They include real source-derived TypeScript, KDL reference clocks, bilingual catalogs, generated key/variable types, normalized replay fixtures and explicit missing input dependencies. They use the ordered session. The opt-in acceptance route exposes Hello World; ordinary territory routing does not load these game encounters.

Open the normal app with `?pilot-test` to exercise the Hello World and Hallowed Ground modules together using synthetic ordered input. The fixture uses territory `123` and English mechanic interpolation. Automatic game routing excludes this acceptance definition.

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
