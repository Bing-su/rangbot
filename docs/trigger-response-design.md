# Trigger response design

**Status: implemented and tested; live ACT/game validation pending.** Ordinary log triggers and event-group handlers support `response`. R1N uses the six shared factories below; encounter-specific output still uses `alert`, `postRun` and `callout`.

## Problem and scope

Previously, R1N repeated the wiring for reusable responses: a static callout created an alert object, while a targeted response needed both `outputMessages` and a `postRun` wrapper. The encounter had to know details such as which messages a tankbuster could select. The trigger-level `response` field moves those decisions into reusable pure definitions.

Declare `response` on ordinary log triggers and event-group handlers. A response selects output using observed evidence; the trigger retains matching, scheduling and mechanic state. The compiler lowers this declaration into the existing execution path without another scheduler or runtime registry. Timeline cues remain outside this implementation.

## Authoring

```ts
// The trigger owns the cast; the response owns target/role-dependent wording.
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
{
  id: "bloody-scratch",
  eventKind: "StartsUsing",
  match: { abilityId: "9340", source: "Black Cat" },
  // Preserve this mechanic's info severity when adopting the shared response.
  response: responses.aoe({ severity: "info" }),
},
```

Use named factories such as `tankBuster()` and `stack()` instead of exposing `targeted("tankBuster", context)` to content authors. Each factory returns a response definition; it does not execute during declaration. Static and dynamic responses share one contract. Factory options cover the existing alert fields `durationMs`, `severity` and `speechKey`. Omitted fields preserve response defaults; supplied fields replace the selected alert's corresponding settings. Explicit `undefined` clears a field: no speech key requests no speech, while no duration or severity retains host presentation defaults. This preserves the existing silent SS hunt warning without adding a separate audio mode. A distinct speech key joins the validated output dependencies. Do not add a general override or strategy system in advance.

| Factory                                             | Default severity                                                                        | Default duration |
| --------------------------------------------------- | --------------------------------------------------------------------------------------- | ---------------- |
| `aoe()`                                             | `info`                                                                                  | 3000ms           |
| `knockback()`, `leftThenRight()`, `rightThenLeft()` | `alert`                                                                                 | 3000ms           |
| `stack()`                                           | `alert` in every branch                                                                 | 3000ms           |
| `tankBuster()`                                      | Self or untargeted tank/healer: `alert`; named target or other untargeted roles: `info` | 3000ms           |

| Owner    | Responsibility                                                                                                       |
| -------- | -------------------------------------------------------------------------------------------------------------------- |
| Trigger  | Event matching, condition, delay, suppression, scope, query/watch lifecycle, cancellation and state updates          |
| Response | Output selection, message parameters, severity, duration and requested audio                                         |
| Catalog  | Translatable messages and literal name aliases; `global.` remains reserved across local dictionaries                 |
| Compiler | Bind response dependencies, validate authoring combinations and lower into the existing execution path               |
| Engine   | Invoke the compiled behavior, validate results, cancel work and deliver alerts through the same live/replay pipeline |

## Module layout

The former `src/content/global/responses.ts` implementation is now a directory grouped by behavior. `messages.ts` and the existing TOML catalogs stay in their original locations.

```text
src/content/global/
├── messages.ts
└── responses/
    ├── index.ts
    ├── static.ts
    └── targeted.ts
```

| File                    | Responsibility                                                                                                         |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `responses/index.ts`    | Import the public factories and export the `responses` object; keep evaluation logic out of this entry point           |
| `responses/static.ts`   | AoE, knockback and left/right sequence factories, plus the existing callout construction helper                        |
| `responses/targeted.ts` | Tankbuster and stack factories with shared target/identity/role selection; reuse callout construction from `static.ts` |

The entry point exports the factories as:

```ts
import { aoe, knockback, leftThenRight, rightThenLeft } from "./static";
import { stack, tankBuster } from "./targeted";

export const responses = {
  aoe,
  knockback,
  leftThenRight,
  rightThenLeft,
  stack,
  tankBuster,
};
```

Content imports `responses` from `$src/content/global/responses`; it does not depend on the internal file split. The entry point also exports `callout` and `isYou` for encounter-specific logic. The old `targeted` and `targetedMessages` exports and the forwarding `responses.ts` file are absent; the selection helper is private to `targeted.ts`.

Keep the shared response contract in the authoring layer and target-only helpers local to `targeted.ts`. Do not create one file per response or introduce a shared utility module in advance. Add another behavior group only when actual responses need separate logic, such as position or distance selection.

## Response contract

Import `ResponseDefinition<Event, State>` from `$src/content/authoring` for a local response. It declares `outputMessages` and an `evaluate` function whose context reuses the existing continuation evidence and whose result reuses the existing decision-alert schema. Omit the type arguments for a response that does not require particular event fields or encounter state. Declare structural event fields when needed, and supply the concrete state type when a local response reads encounter state.

| Contract part   | Requirement                                                                                                                                                                                                        |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Definition      | Declare possible output message keys and a pure evaluation function                                                                                                                                                |
| Input           | Read-only event, world queries and relevant state/evidence already available at the execution stage                                                                                                                |
| Event typing    | Require fields structurally: a targeted response must only be assignable to handlers whose events provide its target/source evidence. Do not restrict reusable behavior to a single event-kind name unnecessarily. |
| Output          | Zero, one or several existing decision alerts; optionally the existing `insufficientEvidence` diagnostic                                                                                                           |
| No output       | An empty alert list is a valid decision, distinct from an exception or invalid result                                                                                                                              |
| Effects         | No timers, I/O, delivery, state writes, task creation or cancellation inside a response                                                                                                                            |
| Dependencies    | Every selected message/speech key and required parameter must pass the existing catalog/output validation                                                                                                          |
| Local responses | Encounter-specific responses may implement the same contract without registration in a global name-to-function map                                                                                                 |

A response may read encounter state when a concrete consumer requires it, but must not own or mutate that state. Initial global responses need only event and world evidence. Do not add a complicated generic framework for unused capabilities.

Ordinary rules and event-group handlers must retain their existing scope restrictions. In particular, a `territory` response has no shared encounter state, and its completion hook cannot return encounter state. Reusing the response contract must not widen either permission.

## Execution and composition

| Stage               | Behavior                                                                                                                                                                                                        |
| ------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Admission           | Preserve existing matching, conditions, suppression, state hooks and ownership semantics                                                                                                                        |
| Waiting             | Preserve existing delay, query/watch, guard and cancellation behavior; never evaluate the response at initial admission merely to cache its output                                                              |
| Output decision     | Evaluate once when the existing invocation reaches its output stage, using the context available then                                                                                                           |
| Completion hook     | If present, run `postRun` after response selection. It sees the existing stage context, not a state produced by the response. It may update state or cancel work but cannot produce alerts in this combination. |
| Validation/delivery | Validate the combined decision and completion result using the existing output contract before applying that result. Do not promise rollback of state changes from earlier execution stages.                    |

`compile-response.ts` adapts `response` plus an optional completion-only `postRun` into the existing `postRun` execution path. It validates selection and completion results separately, then combines them. The engine's `prepareDecision` validates the combined transition and output dependencies before `applyDecision` emits alerts or applies retractions and task cancellation. If either callback throws or returns an invalid result, none of the combined decision is applied. Exceptions remain `exception` content failures; invalid returns remain `invalidResult`. Each callback runs at most once per decision, and the completion runs only after a structurally valid selection. This boundary does not roll back earlier state hooks.

| Authored combination                                | Rule                                                                                                                                         |
| --------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| `response` alone                                    | Supported                                                                                                                                    |
| `response` + condition/delay/suppression/guard      | Supported; the trigger controls whether and when evaluation occurs                                                                           |
| `response` + query/watch/state hooks                | Supported under existing lifecycle rules; the response adds no independent waiting or mutation                                               |
| `response` + `alert`                                | Reject: choose one output declaration                                                                                                        |
| `response` + alert-specific `resolve`/`outputId`    | Reject: use response evaluation and existing decision-alert fields for dynamic output                                                        |
| `response` + `postRun` returning state/cancellation | Supported through a completion-only hook type                                                                                                |
| `response` + `postRun` returning alerts             | Reject in TypeScript and validate the completion's return at execution; never execute callbacks during compilation to discover their outputs |
| No `response`                                       | Preserve current authoring and behavior                                                                                                      |

The response carries all possible display and speech keys, including a `speechKey` that differs from `messageKey`. Authors should not repeat `targetedMessages` or another dependency list. The compiler binds these keys to the existing `outputMessages` parameter contracts, including required interpolation parameters for each key. Explicit trigger dependency declarations, if otherwise present, must not hide or replace response dependencies. Keep `outputMessages` for existing dynamic decisions; removing that API is outside this proposal. Do not execute callbacks during compilation to discover their possible outputs.

Response keys and additional trigger dependencies use the engine's nonempty, 64-character key schema at compilation, so an invalid response registration fails before session creation. Targeted factories define each branch's message key once and derive their dependency lists from those same keys.

Preserve decision-alert ownership: an alert without `id` remains a new one-time output; an alert with `id` remains owned by the invocation's existing scope and can be updated or retracted. Global factories must not invent a fixed ID from the response name, which would turn repeated independent warnings into updates. Keep duplicate-ID and emit/retract conflict validation, ordering and correction-audio behavior on the existing path.

## Localization, evidence and failures

| Concern           | Policy                                                                                                                                                                  |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Global ownership  | Put reusable behavior under `src/content/global/`; keep R1N IDs, source predicates, tiles and timing decisions in the encounter                                         |
| Text              | Return keys and parameters rather than translated strings; preserve independent UI, combat-content and game-log languages                                               |
| Identity          | Use observed actor IDs for self decisions. Character names are display evidence, not proof of local identity.                                                           |
| Missing evidence  | Use a response-specific generic fallback only where defined, or emit no output with `insufficientEvidence`; never invent a target or role                               |
| Targeted defaults | Preserve the currently ported self/other/no-target and tank/healer/DPS branches, full observed target names, 3s source default duration and explicit mechanic overrides |
| Audio             | Preserve current requested speech behavior and Rangbot delivery settings; adding `response` must not implicitly enable another audio path                               |
| Catalog errors    | Report missing keys, incompatible locale parameters and undeclared dynamic output using existing validation                                                             |
| Callback errors   | Report exceptions/invalid results through existing content failures; do not silently substitute a generic alert                                                         |
| Imported source   | Continue static inspection and reviewed adaptation. A response field does not make arbitrary upstream callbacks safe to execute during conversion.                      |

The global catalog already includes imported cactbot messages through `global/messages.ts`. Reuse those keys and parameter contracts rather than creating a second response translation catalog. Add text only when an actual response needs a missing message, preserving provenance and locale validation.

Keep the following evidence cases distinct when moving the existing target selection behind named factories. Classify no-target casts first, as the current helper does; identity branches require a nonempty target name and a target ID different from the source ID.

| Observed evidence                                    | Required behavior                                                                                     |
| ---------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Target ID matches the known local player             | Select the self warning by actor ID, even when names differ                                           |
| Target ID differs from the known local player        | Select the named-target warning using the full observed name                                          |
| Target is observed but local identity is unavailable | Preserve the existing named-target warning; do not claim the target is confirmed to be another player |
| Target name is empty or target ID equals source ID   | Preserve the response's generic no-target branch                                                      |
| No target and no local role observation              | Preserve generic info-level tankbuster or alert-level stack output; do not infer a role               |

## Implementation and acceptance

### Existing content adoption

| Content                                      | Adoption decision                                                                                                                                                                                                     |
| -------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R1N                                          | Already uses all six shared factories; mechanic-specific decisions keep their existing hooks                                                                                                                          |
| SS hunt, Arch Aethereater                    | All four raidwide cast IDs now use `responses.aoe({ severity: undefined, durationMs: undefined, speechKey: undefined })`, preserving the existing text, silent output, host display duration and unspecified severity |
| Forecaster, Heshuala, Mica, Pkuucha and Rrax | Retain mechanic-specific stored directions, board/sequence decisions and positional text; none matches one of the six shared factories                                                                                |
| Summerford and timeline-authoring examples   | Retain cue-specific text, separate speech and timeline ownership; timeline cues are outside the response contract                                                                                                     |
| Complex-mechanic pilots                      | Retain owned alert IDs, local wording and multi-alert decisions; a shared static preset would change update/retraction or output semantics                                                                            |

The SS replay verifies all four cast IDs and both output languages. Factory tests cover clearing presentation fields and declaring distinct speech dependencies; compiler/replay coverage rejects a speech override whose required parameters are unavailable. Contract fixtures that exercise static alerts remain on that path.

| Step                            | Change                                                                                                                                    | Required evidence                                                                                                                                 |
| ------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1. Contract and lifecycle tests | Implemented in `authoring.ts` and `response.test.ts`: mutually exclusive output forms, ordinary/group rules and territory restrictions    | Type checks reject incompatible event evidence, conflicting outputs and state access; replay covers delayed evaluation, cancellation and failures |
| 2. Compiler adapter             | Implemented in `compile-response.ts` and `compile-encounter.ts`: bind display/speech dependencies and lower into the preparation boundary | Zero/multiple alerts, distinct speech keys and parameters, completion state changes, and no partial output on invalid results                     |
| 3. Global responses             | Implemented in `responses/` with the documented behavior groups and six factories                                                         | Independent default/override, target and identity tests; existing R1N tests cover role branches                                                   |
| 4. R1N adoption                 | Implemented for reusable responses; Mouser and other encounter-specific decisions retain their existing path                              | Existing replay expectations preserve keys, values, severity, duration, speech, source filters and suppression                                    |
| 5. Tooling and documentation    | Inspection/reporting recognizes six upstream factory names and points to their Rangbot equivalents                                        | Unknown factories, dynamic expressions, optional calls and argument-bearing calls retain explicit adaptation guidance; no upstream execution      |

Regression coverage includes cancellation during delay, source loss, wipe, territory exit, unknown identity/role, latest evidence at execution, and completion hooks running once. It also covers default versus explicit severity and duration, repeated unkeyed warnings, owned alert updates/retractions, duplicate IDs, correction audio, condition/guard/suppression, query/watch retries, task cancellation, and completion failures suppressing the combined decision. Existing R1N replay expectations remain the behavior baseline rather than being generated by the factories.

Inspection recognizes source syntax only. Verify the imported `Responses` binding against the pinned source before adopting a suggested factory. Argument-bearing calls need explicit review: upstream `tankBuster(targetSev, otherSev)` overrides individual branches, while Rangbot's `severity` option replaces the selected alert's severity in every branch. Do not translate one into the other mechanically.

| Validation              | Result                                                                                                                                                                 |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `bun run check:content` | Passed: formatting, lint, types, Svelte, generated types and 634 content tests                                                                                         |
| `bun run test run`      | Passed: 1375 tests across 84 files                                                                                                                                     |
| `bun run build`         | Passed; bundle-size warning above 500 kB remains                                                                                                                       |
| Commit reviews          | Checked contracts, engine preparation/application boundaries, callers, R1N parity and static inspection; corrected AoE's default severity to `info` against the source |

The pinned-source inspection command and its `--check` rerun both passed with `docs/imports/cactbot.toml`: three generated files, twelve global texts and three encounter inventories, with no upstream code executed. Disposable reports remain under the ignored `.cache/cactbot-response-inspection/` directory.

These checks exercise the shared engine and bundled content. They do not establish live ACT/game compatibility or Windows speech delivery.

This implementation does not change combat-end/clear policy or implement the source's missing Predaceous Pounce and Leaping Black Cat Crossing reactions. See [R1N coverage](r1n-reactions.md), [content authoring](content-authoring.md) and [migration ownership](cactbot-migration.md).
