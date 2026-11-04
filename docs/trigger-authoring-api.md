# Writing triggers

Status: **checked authoring-schema prototype**, 2026-11-02. For the registered encounter path, start with the [content authoring guide](content-authoring.md) and [engine guide](engine.md#registered-trigger-execution). Author trigger objects directly inside one ordered `triggers` array. Add or remove an array entry without declaring a separate variable and registering it again. There is no staged/build chain or separate advanced execution model. The [checked example module](examples/trigger-authoring/rules.ts) exports only its state factory and trigger array.

The initial release requires the complete OverlayPlugin event catalog. The [example SDK profile](examples/trigger-authoring/profile.ts) now selects cast and status-effect fields from the actual shared log-event schemas; its timeline/query profile is still illustrative, and it is not the final catalog or a production executor. Status `count` is a hexadecimal effect parameter, not an inferred numeric stack count. Current producer availability is tracked separately in the input inventory.

## Start small

```typescript
const { text } = sdk;
const { initialState, rule } = sdk.mechanic(() => ({ count: 0 }));

const encounter = {
  initialState,
  outputDefaults: { durationMs: 5000, speech: true },
  triggers: [
    rule({
      id: "raidwide",
      on: { kind: "StartsUsing", abilityId: ["BB14", "C24A"] },
      alert: text("raidwide"),
    }),
    rule({
      id: "tether-reminder",
      on: { kind: "GainsEffect", effectId: ["D71", "DAF"] },
      preRun: ({ state }) => ({ state: { ...state, count: state.count + 1 } }),
      delayMs: ({ event }) => event.durationMs - 8750,
      resolve: ({ event, state }) =>
        text("personal", { action: event.targetId, order: state.count }),
    }),
  ],
};
export { encounter };
```

`rule(...)` returns the object unchanged and checks event/state types; it does not register or execute it. The engine-facing value is an array of objects. A typed object using `satisfies Rule<...>` can be placed directly in the same array. Shared constants and helper functions are optional; no per-trigger variable or `examples = { ... }` aggregation is required. The checked module uses `as const` once on the array to retain fixture entry types, not a cast on every event or hook.

| Writing task              | Rule                                                                                                                                                                                                              |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Match inputs              | `on` ANDs fields, ORs alternatives within each field. Every scalar field accepts a single value or a nonempty list. OR clauses match different event families without duplicate invocation. Strings are literals. |
| Write messages            | `text(key, values)` checks generated message keys and required variables. Omit the values argument for messages without variables.                                                                                |
| Use state                 | Bind a state factory once per mechanic. Event and state types follow automatically; callbacks return transitions instead of mutating shared data.                                                                 |
| Add behavior              | Put `condition`, `preRun`, `delayMs`, `guard`, `request`, `resolve`, `postRun`, `onCancel` and `onError` in the same object. No empty hooks are required.                                                         |
| Read original input later | Use `event`: the runtime retains it for the invocation. Do not copy target IDs or durations into capture just to read them after a delay.                                                                         |

## Add hooks to an array entry

These source-inspired IDs illustrate writing hooks; the complete source-derived [Hello World pilot](../src/content/pilots/complex/hello-world.ts) owns its actual mechanic decisions. Runtime hook order is fixed by the [execution contract](trigger-execution-contract.md), regardless of object-property order. `condition` checks admission, `preRun` changes owner state immediately, and delayed `resolve` reads current state and the retained event. `postRun` receives the canonical semantic outcome before atomic commit; it is not UI completion or guaranteed cleanup.

## Type advanced data once

Extra captured data and query slots sometimes need an explicit type. Use ordinary TypeScript `satisfies`, rather than introducing another registration API or relying on property-order-sensitive inference.

```typescript
type State = ReturnType<typeof initialState>;
type SnapshotRule = Rule<"StartsUsing", State, { capture: { round: number } }>;

const encounter = {
  initialState,
  triggers: [
    {
      id: "round-snapshot",
      on: { kind: "StartsUsing" },
      preRun: ({ state }) => ({ capture: { round: state.count } }),
      delayMs: 500,
      guard: ({ state, capture }) => state.count === capture.round,
      resolve: ({ event, capture }) =>
        text("personal", { action: event.targetId, order: capture.round }),
    } satisfies SnapshotRule,
  ],
};
```

| Advanced data         | Declaration / guarantee                                                                                                                                                                     |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Receipt-time snapshot | Declare `capture` in the rule type. The preRun hook and its capture result become required. The snapshot is separate from later current state.                                              |
| Named query results   | Declare `queries: { positions: "combatantsById" }` in the rule type. The request hook is required; input/result types come from the registered query kind. No handwritten result interface. |
| Request-time evidence | Declare `requestCapture` in the same type. The request hook must produce it; `resolve` can compare the reply with that frozen evidence.                                                     |
| Failures              | `onError` allows missing capture when a hook failed before committing it. Query failure/unavailable/timeout outcomes must be handled before reading their value.                            |
| Data integrity        | Captures are plain replayable data. Mutable source facts, executable closures, empty alternative lists, wrong-family matcher fields and missing producer hooks fail type checking.          |

The [position-query entry](examples/trigger-authoring/rules.ts) is also one inline object containing request and resolve. Its one `PositionRule` type names query slots and frozen evidence. It checks returned actor coverage; types alone cannot prove freshness, completeness or correlation. There are no per-hook generic parameter lists or broad event casts. Array declaration order is retained; registered trigger IDs must be unique. Test-only entry aliases are not part of the authored module's exports.

## Keep defaults predictable

| Concern              | Default / explicit option                                                                                                                                                                                |
| -------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Output               | `alert` for a static message, `resolve` for dynamic output; mutually exclusive. Return one message directly, `undefined` for no output, or an explicit unknown outcome with optional localized fallback. |
| Multiple outputs     | Give each a stable local ID. Array order must not become update/retraction identity. The engine qualifies IDs by owner and supplies ordinary single-output identity.                                     |
| Output validation    | The existing pure normalizer uses Zod to reject nonfinite variables, invalid durations, unknown properties and duplicate/unnamed concurrent IDs. Catalog validation remains separate.                    |
| Parallel invocations | Omitting task keeps invocations independent. Explicit task opts into key-based once/replace policies; required collection still happens before coalescing.                                               |
| Suppression          | None unless declared. Admission suppression skips hooks; it is not an output-only cooldown.                                                                                                              |
| Timeline             | Use generated event IDs under `on: { kind: "timelineCue", eventId: [...] }`. Put beforeMs outside on; raw-input rules cannot use it. KDL owns predictions, not evidence completeness.                    |
| State lifetime       | The runtime creates private state per mechanic instance and cancels descendants on owner end. The schema helper itself does not activate a mechanic or execute its hooks.                                |

Declare `outputDefaults` once on the encounter. The pure normalizer accepts it as its third argument: `authoring.normalize(result, invocationId, encounter.outputDefaults)`. An alert's explicit fields override the encounter values, including every named alert and an unknown outcome's fallback. Defaults never manufacture output for `undefined`, `none`, or an unknown outcome without a fallback. Input objects remain unchanged.

| Output field                 | Meaning / override                                                                                                                                               |
| ---------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `durationMs`                 | Nonnegative safe integer milliseconds; `0` is an explicit zero duration, not inheritance.                                                                        |
| `severity`                   | `info`, `alert`, or `alarm`.                                                                                                                                     |
| `speech`                     | Speak the localized alert message when enabled; `false` disables inherited speech. User audio preferences still take precedence in the eventual display adapter. |
| `sound`                      | `powerUp`, or `null` to disable inherited sound.                                                                                                                 |
| Omitted or `undefined` field | Inherit the encounter value; with no encounter value, leave the field absent.                                                                                    |

The defaults are checked and lowered by the schema prototype. The registered session and offline mechanic pilot have different output contracts; these flags do not activate audio or alter those executors.

## Validate and replay

Run **`bun run check:content`** after editing content. It fails on the first failed stage:

| Stage                         | Coverage / expected result                                                                                                                                                                                                                 |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Project checks                | Formatting, lint, TypeScript and Svelte checks, including matcher fields, callback contracts and generated message argument types.                                                                                                         |
| Generated contracts           | KDL/TOML validation and stale generated types; prints `Pilot types match 20 KDL event IDs and bilingual message variables.` for the current sources. To refresh, run `bun run generate:pilot-types` and `bun run format`.                  |
| Content tests                 | Registered content, catalogs, timeline binding checks, normalized mechanic replays and schema output tests pass.                                                                                                                           |
| Author declaration inspection | Checks the inline cookbook against its event schemas, bilingual catalogs and KDL IDs; reports source file, trigger index/ID and field. Duplicate IDs, invalid alternatives, wrong-family fields and static message variables are rejected. |

`inspect-authoring.ts` inspects data without calling hooks. Its event schemas, catalogs and KDL IDs are supplied by the content's test, not a second handwritten field inventory. Dynamic resolver results must be exercised by replay or hook tests; static inspection cannot prove every branch of executable TypeScript.

The [short replay examples](../src/content/pilots/complex/replay-examples.ts) keep ordinary `input` arrays beside complete `expected` alerts. They demonstrate an immediate timeline label and a color decision after collecting four observations and waiting 500 ms. Their [test](../src/content/pilots/complex/replay-examples.test.ts) calls the existing pilot's `run`, which uses the same `step` boundary as the longer mechanic fixtures. It also checks cancellation and repeated replay. These are synthetic normalized inputs, not captured raw OverlayPlugin logs. No separate example registration object or replay language is needed.

`bun run test run src/engine/authoring/trigger-authoring.test.ts` exercises pure hooks, retained input versus snapshots, query outcomes and output normalization. Existing source-derived mechanic replays remain the behavioral evidence.

This change simplifies writing the schema. It does not extend the log parser or connect the prototype to the live registry/async executor. The [full execution contract](trigger-execution-contract.md) still governs scope ownership, replay, cancellation, query correlation and further capabilities; appropriate Zod validation is required at external data and commit interfaces.
