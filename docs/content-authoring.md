# Content authoring

The [trigger authoring proposal](trigger-authoring-design.md) designs a compact rule form and mechanic-local reducers from [pinned source research](trigger-authoring-research.md). It is under review and does not change the current executable definition schema described below.

The [complex trigger contract](trigger-execution-contract.md) adds the required scalar/multiple-value matching, message variables, staged condition/preRun/postRun behavior, keyed tasks and parallel mechanic ownership. Its revised schema remains a proposal; the current runtime API below is unchanged.

The target timeline contract is now btimeline's KDL 2 `timeline 1`; see [the document contract](timeline-contract.md) for types, validation, execution rules and migration. `timelineDocument.read` validates that structured format without executing it. The flat `version 1` / `entry` workflow below remains the current runtime path until the session engine is migrated; the two formats are intentionally separate APIs.

The [timeline authoring design and example](timeline-authoring-design.md) connects the target KDL, proposed TypeScript cue bindings and English/Korean catalogs. Its example is structurally checked by `bun run check:content`; it is not registered as live content.

## Adopted content layout

The content layout is **expansion → content category → encounter directory** under `src/content/encounters`. Keep each encounter's logic, timeline, translations, provenance, assets, and tests together so contributors can review its behavior and evidence in one place. Existing candidates and synthetic content now use this layout; shared engine code and engine contract tests remain in `src/engine`.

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
src/content/
├── encounters/
│   ├── 00-misc/
│   │   └── summerford-test/
│   ├── 02-a-realm-reborn/
│   ├── 03-heavensward/
│   ├── 04-stormblood/
│   ├── 05-shadowbringers/
│   │   └── raids/
│   │       └── e3n/
│   ├── 06-endwalker/
│   │   └── trials/
│   │       └── hydaelyn-ex/
│   │           ├── index.ts
│   │           ├── encounter.ts
│   │           ├── timeline.kdl
│   │           ├── en.toml
│   │           ├── ko.toml
│   │           ├── source.toml
│   │           ├── encounter.test.ts
│   │           ├── fixtures/
│   │           │   ├── route-a.json
│   │           │   └── route-b.json
│   │           └── assets/
│   │               └── arena.webp
│   ├── 07-dawntrail/
│   └── 08-evercold/
└── registry.ts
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

| Encounter file                   | Contract                                                                                                                                           |
| -------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| `index.ts`                       | Live registration: stable ID, encounter definition, English/Korean catalogs, and UI description key; omit for offline-only studies                 |
| `encounter.ts`                   | Encounter identity, input rules, trigger logic, alert delivery requests, and Canvas instructions                                                   |
| `timeline.kdl`                   | Target `timeline 1` document: events, synchronization, phases, branches, and merges; execution still requires the engine migration described above |
| `en.toml`, `ko.toml`             | Localized timeline labels, alerts, speech, and text alternatives for Canvas instructions                                                           |
| `source.toml`                    | Provenance, pinned source revisions, and license references for migrated content                                                                   |
| `encounter.test.ts`, `fixtures/` | Recorded or synthetic inputs and assertions for timeline, alerts, and reset behavior; identify synthetic evidence explicitly                       |
| `assets/`                        | Encounter-specific images and other required assets; omit when unused                                                                              |

Keep Canvas instructions in `encounter.ts` initially; split them into a sibling `instructions.ts` only when their complexity warrants it. Instructions compose shapes, images, markers, and paths with an explicit coordinate reference and translated text alternative; a 3×3 grid is one example. Image files in `assets/` must be converted to the validated embedded data form before entering the instruction contract; this layout does not enable filesystem or network image URLs.

Each executable encounter exports its registration from a local `index.ts`, checked with `satisfies EncounterRegistration` from [`registration.ts`](../src/content/registration.ts). Import catalogs with `?raw`; see the [Summerford registration](../src/content/encounters/00-misc/summerford-test/index.ts) for an example. [`src/content/registry.ts`](../src/content/registry.ts) collects default exports with `import.meta.glob("./encounters/**/index.ts", { eager: true, import: "default" })` and validates all definitions and unique encounter/territory IDs through the engine router before selection. The glob generic describes trusted project modules; it does not validate external user content.

`src/main.ts` keeps E3N as the default candidate and Summerford as the test candidate; automatic host mode includes all discovered registrations. Adding an encounter index therefore requires no central import or list edit. Hydaelyn remains an unregistered offline timeline study without an `index.ts`, with `preview.ts`, preview/timeline tests, and four route fixtures in its encounter directory; it has no combat-trigger definition yet. Synthetic preview and Canvas examples live in `00-misc/synthetic-example` and `00-misc/dynamic-instructions` without live registration. Engine contracts, renderers, and shared UI remain outside `src/content`; content must not depend on the Windows host. Runtime loading of external user-authored files is not implemented. The tree above illustrates optional files for a complete encounter; empty expansion directories are not created.

## Current runtime authoring

The example under `src/content/encounters/00-misc/synthetic-example` is synthetic and is not a supported game encounter. It demonstrates the current, deliberately limited authoring contract.

| File                   | Purpose                                                                                               |
| ---------------------- | ----------------------------------------------------------------------------------------------------- |
| `encounter.ts`         | Zone ID, initial cast anchor, timeline entries, and cast-triggered alerts.                            |
| `en.toml`, `ko.toml`   | Human-authored messages. Timeline entry IDs and alert message keys refer to `[messages]` keys.        |
| `fixtures/replay.toml` | Ordered synthetic log, tick, and source-loss inputs with explicit elapsed times and sequence numbers. |

To add content, create a TypeScript definition and TOML catalogs following the example. Write timeline rows in KDL following the Summerford candidate. Give each timeline entry an offset in milliseconds; define the initial synchronization cast and any later time-windowed resynchronizations in TypeScript. Add alert triggers with ability IDs, delays, and message keys. For a grid instruction, specify both the display-relative cell and the edge that points north, and write a text message that describes the same destination.

The experimental ACT tab obtains compiled candidates from [`src/content/registry.ts`](../src/content/registry.ts). Add an `index.ts` beside the encounter definition that exports its ID, definition, catalogs, and localized description key. The automatic host mode discovers it at build time; its encounter and territory IDs must be unique. Keep offline studies without an index until they are ready for live registration. Runtime loading of user-authored files is not implemented.

The Summerford candidate now keeps its timeline rows in [KDL](../src/content/encounters/00-misc/summerford-test/timeline.kdl), imported as raw text and read through `timelineKdl.read`. A document starts with `version 1`; each `entry` takes an offset in milliseconds and a `key` for the message catalog. Optional properties are `durationMs`, `hidden`, and `requiresPlayer`; a `roles` child can list one or more combat roles. Duplicate properties, unknown fields and nodes, unsupported annotations, and invalid values are rejected. The KDL reader supports timeline rows only: synchronization, jumps, triggers, and dynamic logic remain in TypeScript. KDL branches and repeats in the format comparison are examples, not implemented functionality.

A timeline entry may also specify a positive `durationMs`, for example `{ id: "longCastbar", offsetMs: 10_000, durationMs: 10_000 }`. At its offset, the upcoming row becomes an active row that counts down to the end and shows progress; it disappears after the duration. This is separate from a trigger's alert display duration.

Set `hidden: true` on a timeline entry to omit its row while allowing its timeline triggers to fire. For example, the Summerford test hides the original `Death` row but still uses it to schedule its alarm.

A timeline trigger can specify `delayMs` to schedule its alert after matching. For a measured wait, add positive `waitMs` and an `elapsedValueKey`; the engine starts measuring when it processes the delayed work and supplies the actual elapsed milliseconds under that key when a later input reaches the wait. Ticks in a replay must include both boundaries. Reset, zone change, and source loss cancel pending work. This is a deterministic clock-driven primitive, not support for arbitrary asynchronous callbacks.

An entry may specify `roles: ["tank", "healer"]` to limit both the row and its timeline-triggered alerts. The role comes from the local player stats record; an unknown, unavailable, or non-combat job selects no role-specific entries. A zone change, player change, or source loss clears the role until a new stats record arrives. Job IDs follow the historical cactbot table and still require live verification.

An entry may specify `requiresPlayer: true` to use `{{player}}` in its translated label and timeline alert. It is omitted until the local player name is known, and the name is cleared on zone change or source loss. The name is kept in session memory for presentation and is not written to settings or diagnostics.

The partial [Summerford candidate](../src/content/encounters/00-misc/summerford-test/encounter.ts) demonstrates additional features. All times below are milliseconds and message keys refer to the encounter's TOML catalogs.

| Definition                                                | Meaning and constraint                                                                                                                                                                                                       |
| --------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `syncAbilityId`, `syncOffsetMs`                           | Initialize the timeline from a cast-start record.                                                                                                                                                                            |
| `syncAbilityExecutionId`, `abilityResyncs`                | Initialize or resynchronize from ability-execution records. Only target index zero synchronizes, so a multi-target action does not synchronize once per target.                                                              |
| `chatSync`, `chatResyncs`, `chatJumps`, `chatResets`      | Match a GameLog code and exact text, or an explicitly declared prefix or suffix. Resync and jump windows are checked against the active timeline. Jumps rearm timeline alerts at or after their destination.                 |
| `timelineTriggers`                                        | Schedule a translated alert before an entry; the referenced entry must exist and the lead time cannot precede timeline zero. Repeated entries with the same ID are separate occurrences.                                     |
| `chatTriggers`                                            | Schedule an alert from a matching GameLog; optional `suppressMs` and `suppressionKey` suppress repeated matches, while `counterKey` increments a named counter and supplies `{{count}}` to the translation.                  |
| `severity`, `speechKey`, `sound`, `display`, `durationMs` | A trigger can declare severity, a translated speech key, a sound (`powerUp`), and a positive display duration. Chat and timeline triggers may set `display: false` for audio-only output. The default duration is 4 seconds. |

The experimental host receives the registered encounters' deduplicated exact, prefix and suffix GameLog rules when the input session starts, and forwards only matching messages. Rules are bounded to 256 entries in total, 256 UTF-16 code units per text, and eight hexadecimal code digits; invalid rules fail the input session closed. The router selects one encounter per territory and rejects ambiguous registrations. Other parsed events, complete party details, and arbitrary user-supplied code loading are not yet supported. A reset, zone change, or source loss clears pending alerts, counters, and suppression state. Use fixture replay to verify a new definition before relying on it; the host filter protocol and territory switching still require Windows verification.

A chat trigger may use a synchronous `resolve(context, event, player)` to produce a record of translation values or return `undefined` to skip the event. `context.logLanguage` is explicitly selected or `unknown`; it is never inferred from the display language. `context.options` contains bounded string preferences keyed by encounter-qualified IDs. The third argument has the currently known local player ID, name and job, and party IDs; unavailable values remain undefined. The resolver receives frozen objects, and values are validated before scheduling. `counterKey` and a resolver cannot be combined on one trigger. See the Summerford language, configuration, and output-string tests for examples.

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

The [E3N definition](../src/content/encounters/05-shadowbringers/raids/e3n/encounter.ts) uses this helper for its source-name condition. Its translated names live in the encounter catalogs instead of the trigger code. Management UI catalogs keep their separate existing schema.

When a TOML message nests another i18next translation, specify the nested `lng` in each language's template. Without that option, nested text can use the instance's default language instead of the requested content language. Dynamic nested keys must come from a bounded, validated set and have a catalog test.

For a one-shot sequence, a `chatActions` rule may set a named flag. A cast trigger can declare `requiresFlag` and `consumeFlag: true`; it then fires for the first matching cast and clears the flag. A trigger without an ability ID must require a flag. Flags are cleared on reset, zone change, and source loss. This observes future cast-start logs only; it cannot query a combatant already casting.

A `proximityWatches` rule can start an optional local-player proximity watch from a matching GameLog. Supply `targetNames` for English and Korean game-log languages, a positive `distance`, `timeoutMs`, and `messageKey`; see the Summerford test for an example. Unknown log language uses the English name. The host polls at most once per second, reports only distance, and emits an alert once when the nearest named target is strictly closer than the threshold. A new watch replaces the old one; reset, any zone record, a newly known or changed player ID, source loss, and timeout cancel it. Missing or incompatible combatant data produces no distance. These game-world coordinates are used only for distance and do not define screen-space instructions. Live plugin compatibility remains unverified.

Pass `{ logLanguage: "ko" }` as the optional context argument to `replay.run` or `replay.runOrdered` to reproduce language-dependent triggers; omitted context uses `unknown`.

For other diagrams, use `instruction: { kind: "canvasScene", reference: { kind: "screen" }, elements: [...] }`. Elements are drawn in array order using normalized coordinates from 0 to 1, with the origin at the top left. Supported kinds are `rect`, `circle`, `line`, `polygon`, `sector`, `image`, semantic `marker`, and directional `path`; see [the synthetic scene](../src/content/encounters/00-misc/synthetic-example/scene.ts) and [dynamic example](../src/content/encounters/00-misc/dynamic-instructions/encounter.ts). Markers and paths use the roles `safe`, `danger`, or `neutral`, whose colors are selected by the renderer. Use `{ kind: "arena", north: "top" }` as the reference when the north edge is known; coordinates remain display-relative and are not rotated automatically. Colors are hexadecimal RGB or RGBA. Images must be embedded PNG, JPEG, or WebP data URLs, at most 100,000 characters and 2,048 pixels per side; network URLs are rejected. Scenes contain at most 32 elements. The translated alert must describe the instruction in text, and a missing or undecodable image is reported instead of guessed.

A semantic marker can carry a short symbol such as `label: "A"` or `label: "12"`. Labels accept one to three ASCII letters or digits and require a radius of at least 0.09; they are symbols rather than localized prose. Include the same meaning in the translated text alternative.

A `sector` element describes a safe, danger, or neutral wedge with a `center`, `radius`, `startDegrees`, and `endDegrees`. Angles are screen-relative: zero points up and increases clockwise. For example, `startDegrees: 315, endDegrees: 45` covers the upper quarter across zero. Both angles must be below 360 and different; use a circle for a full disk. The sector is a display instruction, not a projection of a game-world effect.

Add a replay fixture and tests that assert the timeline, alerts, and reset behavior for the mechanic. Call `verifyContent.verify` with the definition and catalogs to detect missing English keys; Korean may fall back to English. Run `bun run test` and `bun run check`. Input and translated text must be reviewed against real evidence before content is listed as supported.

Use `verifyContent.inspect(encounter, { en, ko })` to get separate arrays of missing keys for each catalog. Korean entries can still fall back at runtime; this report makes that fallback visible during authoring. The automated tests check both catalogs of the bundled candidates. Dynamic nested translation keys still need explicit tests because they are chosen at runtime.

An optional synchronous `condition(event, context)` receives a read-only parsed cast event and the frozen session context and must return a boolean. Existing one-argument conditions remain valid. Use the context's independent `logLanguage` with `content.matchesName` when a name condition is needed; keep ability-ID matching as the primary discriminator. It runs as project-owned TypeScript, so authors should keep it pure. Exceptions and non-boolean results reject the input.

For example, a trigger may include `condition: (event: { castSeconds: number }) => event.castSeconds >= 3`. Actor instance IDs can change between encounters, so do not assume a captured source ID is permanent.

A trigger may use a synchronous `resolve(event)` instead of a fixed `instruction`. It returns `{ messageKey, instruction, values }` for a known result or `undefined` for the trigger's default text-only `messageKey`. List all other possible keys in `messageKeys`; the content verifier checks them, and the engine rejects undeclared keys, invalid instructions, or invalid interpolation values. Resolution runs once using the matched cast, before any delay, so its result does not track later events. See [the synthetic example](../src/content/encounters/00-misc/dynamic-instructions/encounter.ts): its durations select directions only to demonstrate the API, not a real game mechanic. Resolvers run as trusted TypeScript and should be pure. Player-specific state, arbitrary accumulated encounter state and live actor positions are not available to them yet. Live ACT integration and event availability still require verification for each encounter.

See [content provenance](content-provenance.md) for partially migrated historical candidates and their limitations.

## Repeatable encounter acceptance

Run `bun run check:content` after editing content. It uses the existing Vite+ test runner and validates every registered encounter through `session.create`, both catalog key sets, parameter parity for every message alternative, encounter-specific behavior tests, and execution-window regression tests. Expected result: all listed tests pass with no missing translation arrays or mismatched parameter diagnostics. `bun run check` also checks TypeScript/Svelte and formatting; `bun run build` proves raw KDL/TOML imports bundle without access to the upstream checkout.

| Step                    | Example / acceptance                                                                                                                                                                                                                                                                                                             |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Create a directory      | `encounters/05-shadowbringers/raids/<encounter>/`; copy the synthetic-example's small definition and catalogs. Do not modify the engine for an already supported input.                                                                                                                                                          |
| Declare the encounter   | `zoneId: "353"` is hexadecimal; cast triggers use IDs and explicit delays/severity. Put localized source-name aliases in `[names]`, separate from output `[messages]`.                                                                                                                                                           |
| Add runtime rows        | Use flat `version 1` / `entry` KDL through `timelineKdl.read`, as in E3N. The richer `timeline 1` document remains validation/display-only. Do not claim its phases/branches execute in a live session.                                                                                                                          |
| Add execution anchors   | E3N's `synchronization.toml` is parsed as data and validated by the session schema. `windowMs` is the before-window; optional `windowAfterMs` defaults to the same width. Optional `targetMs` jumps after matching and rearms timeline alerts at/after the destination. For example, E3N matches 543400ms and jumps to 283800ms. |
| Check source conditions | `abilityCondition(event, context)` gates execution synchronization, including the initial anchor. Keep it pure and independent of display language. Only target index zero can synchronize. Cast-trigger conditions remain separate.                                                                                             |
| Add targeted markers    | `target: "any"` supplies `values.target` from the input name or actor ID. Optional `selfMessageKey`/`selfSeverity` apply only with a known matching local ID; the verifier includes self-message keys. Use `target: "self"` when other targets must not alert.                                                                   |
| Record provenance       | Include source revision, file paths/hashes, license, row mapping and explicit lifecycle differences. Keep original notices under docs/licenses. Source coverage does not imply live support.                                                                                                                                     |
| Add replay evidence     | Store synthetic inputs and expected keys, clearly labelled synthetic; include delay boundaries, wrong sources, self/other/unknown identity, resets, region/zone changes, source loss and repeated replay. Use recorded redacted fixtures only with permission.                                                                   |
| Opt into registration   | Add `index.ts` satisfying `EncounterRegistration`. The registry discovers it and tests territory uniqueness, session validation and both catalogs. No central list edit is needed.                                                                                                                                               |
| Check presentation      | Run `bun run test:browser`; verify language independence, concurrent alerts and narrow width. Canvas instructions require text alternatives and orientation tests; missing images must retain text.                                                                                                                              |

`content.inspectParameters({ en, ko })` returns `{ locale, key, alternative, expected, actual }` for each placeholder mismatch. No game values or raw messages are included. `content.translate` returns `kind: "missing"`, `reason: "parameters"`, the key/locale/namespace and missing parameter names when interpolation fails (including nested messages), rather than reporting unresolved text as successful output. Existing missing-key behavior and English fallback remain in force.

### Report an unsupported dependency

For the new TypeScript schema's writing experience, see the [human-authored trigger interface](trigger-authoring-api.md) and its checked cookbook. Those declarations are not yet the registered live-content schema.

Run `bun run check:content` for the combined authoring checks: project types/lint/format, stale generated KDL/message types, declaration inspection and content/replay tests. The [authoring guide](trigger-authoring-api.md#validate-and-replay) describes diagnostics and short input → expected-output examples.

For staged mechanics, see the [Black Hole / Grand Cross / Hello World authoring pilots](complex-mechanic-pilots.md). They include real source-derived TypeScript, KDL reference clocks, bilingual catalogs, generated key/variable types, normalized replay fixtures and explicit missing input dependencies. They are not live registry entries.

| Field                                 | Example                                                                  |
| ------------------------------------- | ------------------------------------------------------------------------ |
| Encounter and source revision         | E3N, source.toml revision                                                |
| Required event / fields / units       | InCombat line 260, inGameCombat boolean                                  |
| Intended behavior                     | Start timeline or cancel pending alerts on game combat end               |
| Producer, game/plugin version, region | OverlayPlugin historical producer; independent host source unverified    |
| Current behavior                      | Wait for 3FC4 execution; require explicit reset after a wipe             |
| Reproduction                          | Minimal synthetic or consented redacted fixture plus expected output     |
| Safe authoring decision               | Document unavailable dependency; never infer game combat from ACT combat |

Do not add a guessed ID, timing, coordinate or source-field value to make verification pass. An encounter requiring an unsupported input remains a candidate or offline study until that dependency is independently implemented and verified.

## Structured session sources

The shared session accepts a structured KDL `timeline 1` source instead of flat `entries`:

```typescript
// Fictional echo signals in the KDL select scopes; bind warnings to stable event IDs.
const encounter = {
  timeline: source,
  timelineTriggers: [
    { entryId: "opening", beforeMs: 1000, delayMs: 500, messageKey: "openingWarning" },
  ],
  zoneId: "123",
};
```

The [shared runtime contract](timeline-runtime.md#shared-session-and-host-integration) defines supported fields, received-record timing, subscription checks, cancellation and remaining trigger-stage limits. The [synthetic fixture](../tests/fixtures/structured-timeline.kdl) demonstrates a full branch/merge/loop source. Every required input must pass the selected parser profile, including inactive paths; the session rejects unsupported requirements instead of executing a subset. Hydaelyn's InCombat/ActorControl requirements still prevent live registration.
