# Growing an encounter rule

A copied rule usually answers the first sentence of the guide. What must the author change to express the next one? Start with the [copy exercise](content-authoring.md#start-by-copying-a-hunt) or use the [declaration guide](content-authoring.md#choose-the-declaration-for-a-step) for a finished rule.

See the [research conclusion](encounter-design.md#research-conclusion) and [integration review](encounter-experiments.md#integration-review) for the decisions that follow from these trials.

## One edit across eleven warning forms

At `3bda0b79` we compiled eleven independent ReScript modules against the frozen API. Each began with a fixed `callout("probe")`. All eleven compiled. We then tried two independent edits to the same call, first `~condition=_ => true`, then `~updateState=_ => 1` from the original baseline. These probes check accepted parameters only. A real state update also needs a compatible initializer.

| Starting call                    | Add a condition | Add a state update | If the warning must also remember                                                         |
| -------------------------------- | --------------- | ------------------ | ----------------------------------------------------------------------------------------- |
| Function returned by `castFrom`  | No              | No                 | Keep the source, use `boss.cast` for a named caster.                                      |
| `onCast`                         | Yes             | No                 | Keep the cast match in `bindAbility` with `StartsUsing`.                                  |
| `onActionEffect`                 | Yes             | No                 | Keep the effect row in `bindAbility` with `ActionEffect`.                                 |
| `onActionExecution`              | Yes             | No                 | Keep the execution match in `bindExecution`.                                              |
| `onGainsEffect`, `onLosesEffect` | Yes             | No                 | Use `bindEffect` with the original event kind.                                            |
| `onHeadMarker`, `onTether`       | Yes             | No                 | Use `bindMarker` or `bindTether`. Keep personal filters.                                  |
| `boss.cast`                      | Yes             | Yes                | Add the update in place.                                                                  |
| `boss.execute`                   | Yes             | No                 | Use `boss.decideExecution` for a computed result or `bindExecution` for a receipt update. |
| `boss.hit`                       | No              | No                 | Preserve the effect row and any target index in `bindAbility`.                            |

Nine accepted a condition. Only `boss.cast` accepted the update. Replacing the call is one way to put the update on that rule. An independent reader can often observe the same event while leaving the preview alone. Moving a receipt update into a delayed decision can change which state it reads.

## What survives a change of spelling?

The [Rrax reconstruction](encounter-experiments.md#can-a-copied-cast-grow-its-first-memory) exposed two edits at once. The outer `casts` has no initial state and the inner `castFrom` has no update. Starting a known stateful hunt with `HuntCasts.encounter` and `boss.cast` avoids both edits. Fixed attacks unrelated to the new memory can keep their existing form.

The [R2S puddle](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) exposed a different cost. We rewrote just its personal marker warning, retaining the ID and marker match, and ran [HoneySavageCalls](../tests/rescript/encounters/HoneySavageCalls_test.res) through encounter registration each time.

| Temporary change                                                                           | Result                                                                                                                      |
| ------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------- |
| Put `callout("puddle")` in the binding's `response` field                                  | Compiled. Runtime validation expected `evaluate` and rejected the static alert. All 58 cases failed at the shared boundary. |
| Use `alert: authoredAlert("puddle")` and keep `condition: Fight.personal`                  | 58 passed.                                                                                                                  |
| Pass `callout("puddle")` through `warningRule` inside `bindMarker` with the same condition | 58 passed.                                                                                                                  |
| Remove only the personal condition from the static alert binding                           | 57 passed. The partner's marker incorrectly produced a personal warning.                                                    |

The 58 validation failures share one cause. No existing encounter used that invalid draft. The compiler accepts a wider output type than the runtime accepts in that field. The [warning adapter](../src/content/EncounterDefinition.res) distinguishes a static alert from an evaluated response. Keep the concise warning when its options suffice. When expanding a fixed message, use the explicit alert field. Preserve dynamic responses as responses.

## Can the first call grow all the way to a delayed decision?

At `b9193776` we tried three ways of adding a condition, a receipt update, a computed answer and a delay to a fixed call. **Keep the event selector stable. Put the facts about when to run next to the answer.** The record draft did this with ordinary ReScript. Its apparent compatibility with existing calls depended on changing what `callout` returned. The public API remains frozen.

### Three drafts

These are experimental excerpts. Only the first uses the current API. The short callback names stand for the same functions across drafts.

**Existing binding.** Start with `alert: authoredAlert("puddle")`. Replace that field with `postRun` when the answer becomes conditional. The full rule already has a place for every edit.

```rescript
bindMarker({
  id: "trial-marker",
  eventKind: HeadMarker,
  match: {markerId: One("0F02")},
  condition: allow,
  updateState: record,
  delayMs: Fixed(500.0),
  postRun: choose,
})
```

**Pipeline.** Start with `warn(callout("puddle"))`. Each function updates a description that the event helper eventually binds.

```rescript
onHeadMarker(
  "trial-marker",
  One("0F02"),
  decide(choose)->onlyIf(allow)->remember(record)->after(500.0),
)
```

Reading left to right suggests that the answer comes first. At runtime the condition runs first and the decision runs last. The functions also introduce new words for fields that already exist.

**Record.** Start with `callout("puddle")`, then `{...callout("puddle"), condition: allow, updateState: record}`. Replace the spread with an explicit answer when the message depends on state.

```rescript
onHeadMarker("trial-marker", One("0F02"), {
  condition: allow,
  updateState: record,
  delayMs: 500.0,
  answer: Decide(choose),
})
```

The record and pipeline used the same small adapter. Its answer was either `Warn(warning)` or `Decide(callback)`. The first went through the existing `warningRule` conversion. The second supplied `postRun`. The execution adapter retained the restriction to warnings that work without a target. Neither draft added scheduling logic.

### Replay protocol

Temporary rules and a counter were added to the [R2S encounter](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res). Five independent [driver cases](../tests/rescript/encounters/HoneySavageCalls_test.res) used a cast (`F101`), head marker (`0F02`), effect gain (`F03`), tether (`0F04`) and execution (`F105`). These are synthetic inputs that reuse two existing message keys. They isolate engine behavior and make no claim about a fight rotation.

| Edit                         | Check for each event family                                                                                                                                              |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Fixed warning                | One input at 100 ms announces `puddle`.                                                                                                                                  |
| Condition alone              | An always-false condition leaves that input silent.                                                                                                                      |
| Remember on receipt          | Start at zero. Admit while the counter is below two and increment once per admitted input. Events at 100 and 200 ms announce `puddle`. The event at 300 ms stays silent. |
| Decide from current state    | Choose `stacks` at two and `puddle` otherwise. The same inputs now produce `puddle`, `stacks`, silence.                                                                  |
| Delay the decision by 500 ms | All three inputs and the 599 ms tick are silent. Both the 600 and 700 ms ticks announce `stacks`. The 800 ms tick is silent.                                             |

The first delayed answer distinguishes the two clocks. Immediately after the first update the count was one. By delivery it was two. The third input was already blocked before either answer ran. Preserving the immediate message alone would miss both facts.

Each of the 15 drafts passed 63 tests (58 existing and five temporary). Reversing the final record's field order also passed 63. The same tests ran repeatedly. We checked alerts at the listed frames. We did not measure novice comprehension or verify live logs.

### Transfer to existing mechanics

The record draft also passed the 72 existing Rrax and R2S cases together after these edits.

- [Rrax](../src/content/encounters/07-dt/hunts/rrax/RraxEncounter.res) kept the fixed leap. Direction calls used `{...callout(key), updateState: ...}`. The release used `boss.cast("sequence", ["9132"], {answer: Decide(finish)})`. The same method covered all three instructions.
- [R2S](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) used the record for its personal puddle and `{answer: Warn(sharedTankBuster())}` for a shared response. The personal filter stayed visible. The latter needed an explicit wrapper.

Three limits matter before adopting this design.

1. The local `callout` wrapped the existing warning in a record. Identical spelling hid a different type. Existing consumers of a bare warning and helpers that return shared responses would need a migration strategy.
2. The trial used a fixed delay. The R2S heart debuff needs computed delay, computed suppression and cancellation on the next Beat. Its existing binding stayed intact. Copying those fields into another record would duplicate much of `logRule`.
3. The synthetic counter was present from the first draft. The [first-memory exercise](encounter-experiments.md#can-a-copied-cast-grow-its-first-memory) still applies when a copied encounter lacks an initializer. Stable event syntax alone cannot assign ownership.

Keep the existing short forms and bindings. The most useful result is the distinction between a fixed warning and a computed decision in one typed answer. A future prototype should demonstrate that distinction with the existing warning producers and the real heart deadline before adding a public method. All temporary modules, rules and tests were restored.

## Can the event helper fill in the existing rule?

At `7bcdb779` we started with the deadline the previous draft could not express. [R2S Heart](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) waits 17 seconds on the first Beat, gives immediate advice on the second, suppresses further gains according to the Beat, and cancels pending advice when either the cast or the execution advances the Beat. Its trackers select ability IDs without requiring a particular source name.

**The existing rule already carries all of this.** Four temporary adapters constructed an existing `decisionRule` (a specialization of `logRule`) from the event kind, ID and match. When supplied with an output, they used `warningRule` to distinguish a static alert from an evaluated response. All used the existing binders, scheduler and warning producers. None required a second rule record or an engine change.

### Four ways to supply the rest

These are trial spellings. The last draft expressed the Heart rule as follows.

```rescript
GrowthTrial.gain("heart-debuff", Many(["F52", "F53", "F54"]), ~edit=rule => {
  ...rule,
  condition: heartTarget,
  delayMs: Computed(heartDelay),
  suppressMs: Computed(heartSuppression),
  task: {cancelOn: {triggerId: Many(["beat-tracker", "beat-recovery"])}},
  postRun: warnHeart,
})
```

Compare the [current declaration](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res). The five gameplay fields are identical. The author trades the explicit event kind and match record for a callback and a record spread. The callback builds the rule once during registration. It never sees a combat event.

| Draft                    | How it works                                                | Cost visible in actual calls                                                                                         |
| ------------------------ | ----------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| Spread                   | `bindEffect({...gain(id, ids, ()), ...})`                   | The caller still pairs the event helper with its binder. A fixed marker needs both names too.                        |
| Required edit            | `gain(id, ids, rule => {...rule, ...})`                     | A fixed warning ends with `rule => rule`.                                                                            |
| Tagged choice            | `marker(id, ids, Warn(sharedTankBuster()))` or `Rule(edit)` | Requires an explicit choice. Combining a fixed output and a filter needs a way to apply the warning inside the edit. |
| Optional output and edit | `marker(id, ids, ~output=sharedTankBuster())`               | Fixed calls stay short. Omitting both arguments silently creates an ineffective rule.                                |

The last draft also used a temporary `boss.cast` method. The ordinary warning producers kept their original types.

```rescript
boss.cast("collective-agony", ["8E79"], ~output=stack())
boss.cast("convulsive-crush", ["8EA6"], ~output=tankBuster())
boss.cast("poison-heart", ["9421"], ~output=spread(), ~edit=rule => {
  ...rule,
  condition: isTarget,
  task: {cancelOn: DungeonArena.cancelOnOpening},
  delayMs: Fixed(3000.0),
})
```

In [Rrax](../src/content/encounters/07-dt/hunts/rrax/RraxEncounter.res) a direction used `~output=callout(key)` and an edit for `updateState`. The release needed `~edit=rule => {...rule, postRun: finish}` alone. That keeps the method name but adds a registration callback to the existing `boss.decideCast("sequence", ["9132"], finish)`. An edit can also overwrite the ID, match or output chosen by the helper. A stable method name gives no guarantee that those decisions have a single owner.

### Replay and counterexamples

All four drafts passed the same 126 cases across [R2S](../tests/rescript/encounters/HoneySavageCalls_test.res), [Rrax](../tests/rescript/encounters/HuntRrax_test.res), [R10N](../tests/rescript/encounters/RaidR10n_test.res) and [Origenics](../tests/rescript/encounters/DungeonOrigenics_test.res). They covered cast, execution, effect gain, marker and tether. The R10N checks distinguished fire and water tethers. The Origenics tests checked the player's personal stack and tankbuster messages, delayed spread and arena cancellation. This is a sample of actual fights, not full compatibility with every matcher or response.

| Deliberate change or drafting error                     | Result                                                                                                                          |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| Forward an absent source as an explicit undefined field | R2S validation rejected the matcher. Adding the field only for a supplied source preserved source-independent tracking.         |
| Remove Heart cancellation                               | Five pending-Beat cases failed, including recovery by execution.                                                                |
| Remove Heart suppression                                | Initially all 126 cases passed. With separate ticks for later deadlines the first-Beat test caught a second alert at 18,000 ms. |
| Omit both output and edit from the Rrax leap            | Build and registration succeeded. The immediate-call test for `91FC` alone failed because the expected alert was absent.        |

Keep the two test improvements. A gain at 100 ms should announce at 17,100 ms. Gains at 1,000 and 18,100 ms must stay silent through 18,000 and 35,100 ms respectively. Checking only the gain frames cannot establish that their delayed warnings never fire. A separate Origenics check exercises the actual shared responses against a player target.

**Decision under the freeze.** Retain the short calls and the direct record for Heart. A shared adapter can own matcher construction and output conversion. Giving its caller unrestricted access to rewrite that same record defeats much of the benefit. Before adding another public form, require a concrete edit that removes a duplicated gameplay decision and keeps a missing answer detectable. The trial adapters were removed. No live game or novice study was performed.

## What survives a change of method?

The [adapter trial](#can-the-event-helper-fill-in-the-existing-rule) kept the method name at the cost of exposing the whole rule. Here we allowed the name to change and held the gameplay decisions fixed. At `afc53573` a scan of literal `boss.cast(...)` and `boss.execute(...)` calls under `src/content/encounters` found 56 casts and two executions. Of the casts, 51 used none of the scheduling, condition or update labels, two used only `~at`, and three used a condition or update. Both executions used a condition. We exercised all five declarations with a condition or update. This count excludes aliases, other receivers and indirect calls. It counts source declarations, so the Rrax collector counts once.

A change to `decideCast` or `decideExecution` can retain the boss, rule ID, ability IDs, timing, suppression and cancellation arguments. The difficult part is preserving **when a condition runs, what still changes during silence, and who supplies the message defaults**.

| Rule                                                                                                        | What we tried to carry over                                                                                                  | Observable consequence                                                                                                                                                                                                         |
| ----------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [Nechuciho](../src/content/encounters/07-dt/hunts/nechuciho/NechucihoEncounter.res), two Whisper follow-ups | Move each `matchesWhisper` check inside `decideExecution`, keeping the 2.1 and 4.1 second delays and 4.1 second suppression. | Impact clears the order. The delayed callback can see an empty order or the next one. Four existing tests failed. Keep eligibility at impact.                                                                                  |
| [Mirror bait](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFrost.res)                     | Keep the Usurper, `9D0B` and one-second delay. Move the Mirror check inside the callback.                                    | A normal stable phase could not distinguish the readings. An artificial phase change during the wait suppressed an already admitted call. This isolates the clock and supplies no evidence that this overlap occurs in combat. |
| [Poison Heart](../src/content/encounters/07-dt/dungeons/origenics/OrigenicsHerpekaris.res)                  | Keep the target predicate, three-second delay and arena cancellation. Translate `spread()` to `announce("global.spread")`.   | The key and deadline matched. Severity changed from info to alert. Keeping `spread()` retains the shared default. Spelling out `~options=info` reproduces today's value but creates another owner.                             |
| [Rrax](../src/content/encounters/07-dt/hunts/rrax/RraxEncounter.res)                                        | Return the next direction array from the same decision as the immediate warning.                                             | The existing immediate cases passed. This says nothing about moving a receipt update into a delayed callback. A separate silence exercise below distinguishes the two responsibilities.                                        |

### Replays and controls

The four suites were [Urqopacha](../tests/rescript/encounters/HuntUrqopacha_test.res), [Futures Rewritten](../tests/rescript/encounters/UltimateFuturesRewritten_test.res), [Origenics](../tests/rescript/encounters/DungeonOrigenics_test.res) and [Rrax](../tests/rescript/encounters/HuntRrax_test.res). Each run included the temporary phase-change probe. We used constant answers where necessary to isolate a change of spelling before adding a new branch.

| Draft                                                                                                                            | Passed out of 79 |
| -------------------------------------------------------------------------------------------------------------------------------- | ---------------: |
| Original declarations                                                                                                            |               79 |
| Move predicates into delayed decisions and rebuild the messages by key                                                           |               73 |
| Existing `bindAbility` and `bindExecution` records with the original receipt fields and shared spread response                   |               79 |
| Keep the boss calls for Mirror and Rrax using `asResponse` with `announce`, use the preceding bindings elsewhere                 |               69 |
| Same, return only `{alerts: [authoredAlert(key)]}` from the response                                                             |               79 |
| Temporarily forward `~condition` on both decision methods and `~updateState` on `decideCast`, explicitly restore spread severity |               79 |

The last draft used the existing scheduler. It saved the manual translation of a receipt predicate into a binding, but exposed more optional parameters and still required a separate decision about shared output. The original engine and API were restored.

### A silent direction must still count

As an editing exercise, mute only `912E`. Replay `912C → 912E → 912D → 9132`. Expect left, silence, right and the full left-left-right sequence. This is an invented author request, not a proposed change to the hunt.

- Adding `~condition=audible` to `boss.cast` suppressed collection as well as speech. The release gave `unknown`.
- Keeping `~updateState` and selecting only alerts inside `asResponse` passed. A binding with `updateState` and a conditional `postRun` also passed.
- A single immediate `decideCast` passed when it computed the next array once and returned that state on **both** branches.

The [response validator](../src/content/ResponseCompiler.res) accepts only alerts and diagnostics from selection. The [declaration helper](../src/content/EncounterDefinition.res) `announce(key)` constructs a full decision whose generated JavaScript includes an own `state` field even when its value is undefined. In the focused replay, forwarding an omitted diagnostic through an optional parameter passed. Forwarding an omitted state through the same pattern failed. A literal record without the state field passed. This explains why a type-correct substitution can lose an alert. No production call was changed.

**Recommendation.** Use the decision method directly if only the answer changes and it can be computed at the scheduled instant. Keep the binding when receipt and delivery have different jobs. Before extending either method, address the narrower mismatch between a response selection and a full decision. Keep the Mirror source/deadline and Poison Heart severity checks. The synthetic overlap and silence probes remain research cases.

## Why do six forms produce the same message?

Start with the caller. A fixed rule takes a warning. A decision can also change state. A mechanic reader needs to know whether it obtained enough evidence. The display can look identical in all three cases.

At `50c4197d` we counted direct call expressions in 499 ReScript files under `src/content/encounters`. We excluded comments, strings and unrelated local names (the injected R12S Sobat `callout`, and `announce` in BlastBeat, MadBlackHoleAssignments and R4sRainingSwords). Counts describe source use, exclude indirect calls and do not measure learning effort.

| Form               | Calls | Files | What the receiving code needs                                                                                   |
| ------------------ | ----: | ----: | --------------------------------------------------------------------------------------------------------------- |
| `callout`          | 1,136 |   228 | A fixed warning in a slot that also accepts a shared response.                                                  |
| `authoredAlert`    | 1,569 |   306 | One alert to place in a record, decorate with values, or combine with other alerts.                             |
| `announce`         |   168 |    60 | A decision carrying one alert and optionally the next state and a diagnostic.                                   |
| `asResponse`       |     1 |     1 | A custom evaluator in a warning slot. Only alerts and diagnostics may leave the evaluator.                      |
| `Mechanic.show`    |    18 |    12 | A successful reader result. The other branches can explicitly signal silence or missing evidence.               |
| `Mechanic.outcome` |     1 |     1 | Convert the reader's result to an encounter decision and optionally attach the same next state across branches. |

### One instruction through six paths

In the [observation fixture](../tests/rescript/content/Observation_test.res), each temporary rule received a setup cast at 10 ms and the triggering cast at 20 ms. All six paths produced one alert with display and speech key `assignment`, info severity, a 3,000 ms duration and a 20 ms deadline. We checked the alert fields and absence of content failures. We did not compare audio playback.

The fixed call used `boss.cast`. The individual alert used `bindAbility.alert`. The decision used `boss.decideCast`. The evaluator returned an alert list through `asResponse`. An `onEach` reader returned `Mechanic.show`. The last decision used `Mechanic.outcome(Mechanic.show(...))`.

The [constructors](../src/content/EncounterDefinition.res) explain this agreement. Both `callout` and `announce` build an `authoredAlert`. [Mechanic.show](../src/content/MechanicInput.res) puts one in `Show`. There is already one place to construct the message. The surrounding result tells the receiver what else happened.

The difference matters most when the player hears nothing. The existing `Once` replay in the observation fixture retries after `MissingEvidence` and consumes the assignment after `Silent`. A plain empty alert list loses that distinction. Conversely, a [response batch](../tests/rescript/content/TriggerResponseContracts_test.res) can carry both alerts and a diagnostic. The alternatives `Show`, `Silent` and `MissingEvidence` cannot encode every such batch.

### Which boundaries can be removed?

**Orthos.** The only direct custom evaluator was [Winds of Winter](../src/content/encounters/06-ew/deepdungeons/eureka-orthos-71-80/Orthos7180Encounter.res). It chooses an instruction from the player's stun capability. We removed the `asResponse` declaration and its response type in a temporary build, kept the cast match, and changed `onCast` to the existing `onCastResult`. The callback returned a decision directly. The [Warrior and White Mage replays](../tests/rescript/encounters/OrthosUpper_test.res) checked both English and Korean messages, severity and timing. All 337 cases in seven test files passed. The shared response library and its evaluator stayed in use. Removing a custom adapter from this inventory says nothing about external callers.

**R2S.** With that edit still applied, we replaced the sole encounter call to `Mechanic.outcome` in [warnSpread](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) with a switch returning decisions and a final `{...result, state: next}`. The same 337 cases passed. Both forms clear the one-heart opportunity in one place. The spread can silently overwrite state supplied by a future branch. The original guidance type prevents a branch from choosing a conflicting next state. Keep the conversion available for this use.

### What should fail before replay?

The [response compiler](../src/content/ResponseCompiler.res) validates selection separately from completion. The authoring signature accepts a full decision for selection. We compiled and replayed four invalid selections. All produced `invalidResult` and no alert.

- `announce("assignment")` and `Mechanic.outcome(Mechanic.show("assignment"))` each supplied an own `state` property whose value was undefined.
- `{state: 1}` and `{retract: ["old"]}` requested work belonging to completion.

In a second temporary build we restricted the evaluator to a record with optional `alerts` and `diagnostic` fields. Defining the record at the top level made existing ReScript record labels ambiguous. Scoping it as `Selection.t` preserved existing call sites. All six valid paths and 279 existing cases passed. Each invalid example then failed compilation in isolation. This checks the selection boundary only. It cannot replace runtime checks on catalog keys, message parameters or input data.

**Decision under the freeze.** Teach the normal form for the caller. Show `authoredAlert` when composing a list and `outcome` when branches share a transition. Omit `asResponse` from the introductory path. If the API is reopened, the current in-tree callers support retiring that adapter in favor of `onCastResult`. If independent custom responses must remain supported, narrow their return type instead. We restored every experimental API and encounter edit and retained runtime tests for a present-but-undefined state field and an attempted retraction.

## Which decision types represent different gameplay?

A result can answer three independent questions. Did the mechanic resolve? What should the player hear? What can this handler change before the next event? At `fe84c22b` we traced the authoring types to their consumers and compared temporary implementations. The clearest counterexample to a single success flag was an audible fallback followed by a successful retry.

### Follow the result to its owner

| Author's result                                                                                                        | Who interprets it                                                                                           | Distinction that matters                                                                                                                                                                                       |
| ---------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [RaidTrigger.guidance](../src/content/RaidTrigger.res) and [Mechanic.guidance](../src/content/MechanicInput.resi)      | The raid cast adapter or the mechanic reader                                                                | Already the same variant. The former puts one alert in an array. The latter specializes the payload to an array. The reader also uses the distinction between `Silent` and `MissingEvidence`.                  |
| `RaidTrigger.decision`                                                                                                 | The narrow raid cast adapter used by [R12S Sobat](../src/content/encounters/07-dt/raids/r12s/R12sSobat.res) | Alerts and a restricted diagnostic. The generic alert type lets this module avoid depending on the full encounter definition.                                                                                  |
| [Mechanic.output](../src/content/MechanicHandler.res)                                                                  | A reader such as `Mechanic.rule`                                                                            | Alerts, diagnostic and retractions can coexist. The reader controls the stored observation. `output` cannot supply a replacement state.                                                                        |
| [EncounterDefinition.decision](../src/content/EncounterDefinition.res), `Mechanic.decision`, `Mechanic.sharedDecision` | A trigger, a local handler, or a handler with both owners                                                   | The common output fields are the same. `state` replaces encounter state and `localState` replaces one local value. Reading a shared fact does not require permission to replace it.                            |
| [Mechanic.Timed.output and decision](../src/content/MechanicMachine.res)                                               | The timed reducer and its listener                                                                          | A typed message can schedule, keep, replace or cancel future work. A timed decision may also replace local state.                                                                                              |
| [Mechanic.reaction](../src/content/MechanicInput.res)                                                                  | The observation adapter                                                                                     | `consume` can clear the reader's history without exposing the history representation. A queued check may still fire.                                                                                           |
| [RuleTask.decision](../src/engine/session/RuleTask.res)                                                                | The engine                                                                                                  | A validated transition can carry both state updates, output changes, cancellation and encoded timers. This is the engine's interchange format. It would give ordinary callbacks fields their rules cannot use. |

The [reader](../src/content/MechanicInput.res) converts guidance into alerts and diagnostics. For `onEach`, `Once` maps to `OnSuccess` and `Repeat` to `Never`. For `rule`, success means no diagnostic. A consume window can instead clear on every attempt. The [response validator](../src/content/ResponseCompiler.res) separately limits a custom response to alerts and diagnostics. In particular, `Mechanic.output` also permits retractions, so it would be too broad there.

At the engine boundary, [RuleCallbacks](../src/engine/session/RuleCallbacks.res) checks whether this rule may write shared state or issue timers. [RuleEffects](../src/engine/session/RuleEffects.res) plans timers before commit and applies alerts, retractions and task cancellation. [RuleTransition.complete](../src/engine/session/RuleTransition.res) preserves each state independently when its update is absent. The engine records the diagnostic in the trace. The reader has already decided whether to spend its evidence.

### What could be shared?

Each row describes a temporary build, not a public API. The first three ran 633 cases in 22 files covering observations, response contracts, hunts, R2S, R5S, R12S and Origenics. The last two added P7S and the new fallback case for 649 cases in 23 files. Counts overlap.

| Trial                                                                                                                                                                                | Result     | What it buys                                                                                                                                  |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ---------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Alias [R12sRules.localDecision](../src/content/encounters/07-dt/raids/r12s/R12sRules.res) to `Mechanic.sharedDecision<'local, state>`                                                | 633 passed | Removes a repeated record definition but keeps both write permissions.                                                                        |
| Also declare alerts, diagnostic and retractions once and reuse that record in both decision families                                                                                 | 633 passed | One field definition to maintain. No author needs to learn a new return type.                                                                 |
| Also replace the shared and local records with a generic result parameterized by both state types, using an abstract unavailable type for the unused slot                            | 633 passed | Keeps the public aliases. Adds a type parameter and a placeholder. No encounter expression became simpler.                                    |
| Instead narrow the R12S local result to `Mechanic.decision<'local>` and use `Mechanic.decision<dict<float>>` for [P7S fruit](../src/content/encounters/06-ew/raids/p7s/P7sFruit.res) | 649 passed | R12S can give up the shared write in these callbacks. P7S would acquire permission to retract alerts, which it does not need.                 |
| With the common fields and R12S shared alias, convert guidance directly to `Mechanic.output` before attaching any state                                                              | 649 passed | The reader avoids constructing a full encounter decision just to extract alerts and diagnostics. The public `outcome` can still attach state. |

[R12S Idyllic](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res) explains the narrower option. Receipt records a clone in encounter state. Delivery checks that list and writes only the local `announced` flag. The [doorboss](../src/content/encounters/07-dt/raids/r12s/R12sDoorboss.res) and [light tower](../src/content/encounters/07-dt/raids/r12s/R12sMeteorRules.res) also update only local notification history in these callbacks. Narrowing the return type leaves the receipt update available.

Some similar names describe different things. [PersonalTargetWindow.result](../src/content/encounters/PersonalTargetWindow.res) requires both a local update and an alert array. [Excitatron's frost result](../src/content/encounters/06-ew/maps/the-excitatron-6000/ExcitatronEncounter.res) can cancel tasks. [R12S guidance](../src/content/encounters/07-dt/raids/r12s/R12sState.res) tracks an output ID and expiry. None is a second spelling of the guidance variant.

### Which simplifications changed behavior?

- Clearing on the presence of an alert array instead of the absence of a diagnostic broke three of 649 cases. Silent success kept an assignment. A visible fallback spent one too early.
- Clearing on every attempt broke four of 649 cases. A later read lost information it still needed.
- Dropping the timer commands returned by timed listeners broke 30 of the original 633 cases, including 11 in [R12S first replication](../tests/rescript/encounters/RaidR12sReplicationOne_test.res). The reducer's immediate updates did not replace the scheduled checks.

[The new replay](../tests/rescript/content/Observation_test.res) stores left, shows unknown with insufficient evidence, retries successfully with left, then sees unknown after the successful read. [Ihnuxokiy](../src/content/encounters/07-dt/hunts/ihnuxokiy/IhnuxokiyEncounter.res) demonstrates why fallback and diagnostic must coexist, but deliberately uses `OnAttempt`. The new test exercises the independent `OnSuccess` policy.

**Recommendation.** Keep guidance, state ownership and typed timers visible at their respective boundaries. If changing implementation types, start with the common output fields and narrow the R12S callbacks. Keep the aliases authors already use. The generic two-state result gave no additional author benefit in this sample. All prototype code was restored. Only the new observation test remains alongside the research.

## Which result annotations can authors omit?

At `d837b7d3`, we scanned 499 encounter implementation files for explicit function returns of the form `): T =>` using the decision names below, including multiline types and optional results. We compiled each of the 246 matching modules unchanged, then removed one annotation per compile against the original dependencies with the project's warning settings. Inputs and annotations inside the function stayed in place.

| Return spelling                                               | Compiled without it | Failed |
| ------------------------------------------------------------- | ------------------: | -----: |
| Unqualified `decision`, including type arguments and options  |                 495 |    130 |
| `Rules.decision`, including options                           |                  47 |     25 |
| `Rules.result`                                                |                  21 |      7 |
| `Mechanic.decision`                                           |                   0 |     32 |
| `Machine.decision`                                            |                   0 |      8 |
| `Mechanic.guidance`                                           |                   0 |      2 |
| `tetherDecision` and qualified `EncounterDefinition.decision` |                   0 |      3 |
| Total                                                         |                 563 |    207 |

Removing all 563 together across 202 files passed `bun run test:content --maxWorkers=4` with 6,779 tests passed and 40 skipped. All 766 pre-existing `.res.js` files under `src` were byte-identical. We restored the sources and rebuilt. The 73% measures selected explicit returns. It excludes already inferred callbacks and other local type names. Identical JavaScript does not establish that every inferred signature stayed equally narrow.

### What changes when a callback gets a name?

In [R5S](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res), moving the unchanged body of `announceTwist` directly into `Mechanic.onEach` let the compiler resolve `Show` without a return annotation. Extracting it again lost that context. Keep `: Mechanic.guidance` on the named helper when the helper makes the list of attacks easier to read.

Three further compile probes show why a successful deletion can be misleading.

- [Rrax](../src/content/encounters/07-dt/hunts/rrax/RraxEncounter.res) ends `finish` with `announce`, which supplies the result type. Removing the input annotation from either `finish` or the inline `updateState` left the `state` label ambiguous.
- [R2S](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) ends `warnSpread` with `Mechanic.outcome`. Its return annotation could go. Separate attempts to omit the input type and the local guidance type failed at `oneHeartStart` and `MissingEvidence` respectively.
- [R12S](../src/content/encounters/07-dt/raids/r12s/R12sFirstReplication.res) needs the timed decision on both `layout` and `react` as written. Without it the compiler chose an encounter decision for one record and could not resolve `localState` for the other. Removing individual input types also lost the meaning of `fireActor`, `actorPosition` or `world`.

**Authoring decision.** Write the mechanic in guide order. When copying a helper, keep the type that identifies the record or variant being constructed. Let a typed call supply the return when it already expresses the action. Keep the frozen API and existing examples intact. These compiler probes measure what can be omitted, leaving the readability of shorter examples an open question.

## Why did all 40 mechanic returns need annotations?

The same function body compiled at all 40 sites once it received an expected result type. The caller can supply that context when the callback is written inside the rule. A separately defined function has to resolve its record labels before that later use.

At `89c904f2` we changed one site at a time, preserving inputs, branch order and result expressions. The numbers count successful module compiles with ReScript 12.3.1 and the repository's warnings as errors.

| Change after deleting the return annotation                               | Local (32) | Timed (8) |
| ------------------------------------------------------------------------- | ---------: | --------: |
| Leave the body alone                                                      |          0 |         0 |
| Open the corresponding module inside the body                             |          0 |         0 |
| Use `open!` to allow shadowing in the same experiment                     |          0 |         4 |
| Pass the body to an identity function expecting the generic decision type |         32 |         8 |
| Repeat with the original concrete type as the argument type               |         32 |         8 |

For the generic control the temporary function was `let probeResult = (value: Mechanic.decision<'a>) => value`, or its timed equivalent with two type parameters. This isolates the information needed to pick the record family. The compiler could infer the state and message arguments in these bodies. The wrapper adds a call and a name, so we discarded it.

### What belongs to the language and what belongs to this API?

- **Language context.** Thirteen of the 40 first errors concerned an empty record. In a minimal named function, `let probe = () => {}` failed under each of the three module opens. An empty record provides no label to select a record type. A type on a later use of `probe()` did not repair the definition.
- **API context.** In the same probe, `{alerts: []}` compiled as an encounter decision with `open EncounterDefinition`. With `open Mechanic` it selected `Mechanic.reaction`, which failed a subsequent local decision check. With `open MechanicMachine` the compiler reported ambiguous labels. The [local and shared decisions](../src/content/MechanicHandler.res) both have `localState`, and the [timed output and decision](../src/content/MechanicMachine.res) both have `timers`. Opening more names cannot specify which updates the rule permits.
- **Existing helpers.** [announce](../src/content/EncounterDefinition.res) already declares its return type. It explains individual successes such as Rrax. The earlier 495 successful unqualified returns cover many other expressions too. The two populations use different bodies, so their success rates alone cannot measure the cost of the API.

### Does the existing rule supply enough context?

We selected 21 direct references in 14 files where the named callback had one use and appeared by itself before a comma in `postRun` or `~react`. All 15 local and six timed callbacks compiled inline with their return annotations removed. This narrower sample excludes helpers called by other functions. We kept input annotations. With all 21 changes together, the content suite passed 6,779 tests with 40 skipped. Moving the functions changed generated JavaScript. We restored the sources and rebuilt. It tests the existing registration API without an extra constructor.

[Zurvan](../src/content/encounters/06-ew/trials/zurvan-un/ZurvanUnrealEncounter.res) moved seven lines into the rule. [R12S](../src/content/encounters/07-dt/raids/r12s/R12sFirstReplication.res) moved 46 lines of `react` into registration while `layout` still needed its own boundary. Both gained the same single omission. Keep short instructions beside their trigger and name a longer step when that helps the reader follow the guide. One explicit return type is a small price for that choice.

## What do authors actually put in decision records?

At `e03437c2`, the 499 encounter implementations contained **1,749 decision record expressions**. A branch that constructs a result counts once, even if a helper returns it to many triggers. A call to an existing helper, a forwarded variable and an absent option add no record. These are source counts. An alert expression can evaluate to an empty array, and an empty decision can still spend an observation.

We compiled each file with ReScript 12.3.1 and inspected `-dtypedtree`. For complete records we grouped the declared labels and counted supplied fields, excluding compiler-inserted absent options. For empty literals we tried explicit result types individually and reviewed unmatched uses. We checked record updates and encounter-specific handler types separately. This includes the result inside a timer wrapper, custom response selections typed as decisions, and narrow handler results. It excludes input patterns, state constructors, alert options, guidance variants and intermediate domain records such as Ketuduke's phase plus alerts.

### Encounter decisions

| Supplied action                                               |     Sites | What the author can already write                                                                                                                                    |
| ------------------------------------------------------------- | --------: | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| One direct `authoredAlert`, with no retraction                |       577 | 328 alert alone, 237 with state, 11 with diagnostic, one with both. See the response exception below.                                                                |
| Other alerts with optional state, no diagnostic or retraction |       395 | 234 other singleton expressions, 150 computed arrays, ten multi-alert literals and one empty array. Keep the array, or pass existing guidance to `Mechanic.outcome`. |
| Other alerts plus diagnostic                                  |         5 | Keep both fields. The fallback can be audible while evidence is missing.                                                                                             |
| Diagnostic without alerts                                     |       212 | 206 report `InsufficientEvidence`. Six preserve more specific diagnostics. 76 of the 212 also update state.                                                          |
| State alone                                                   |       164 | `{state: next}`                                                                                                                                                      |
| No fields                                                     |       235 | `{}`                                                                                                                                                                 |
| Retract with state                                            |         3 | Two also emit alerts.                                                                                                                                                |
| Extend a previous decision                                    |         2 | Atticus and R3S replace state while retaining the previous output.                                                                                                   |
| **Total**                                                     | **1,593** |                                                                                                                                                                      |

### Local, timed and specialized results

| Supplied action                                        |     Sites |
| ------------------------------------------------------ | --------: |
| Alerts alone or with local state                       |   14 + 50 |
| Local state alone                                      |        27 |
| Diagnostic, optionally with alerts or local state      |        16 |
| Timer commands alone, with local state, or with alerts | 6 + 4 + 1 |
| Retraction or task cancellation                        |     2 + 2 |
| Extend a previous decision with a diagnostic           |         1 |
| No fields                                              |        33 |
| **Total**                                              |   **156** |

This includes the narrower results in PersonalTargetWindow, Excitatron, P7S and R1N. The shared R12S records use three local updates with alerts and three diagnostics. Calling `announce` would produce an encounter decision even when the alert text is identical. A timer command is counted here only if the record supplies it directly. For example, [R12S schedule](../src/content/encounters/07-dt/raids/r12s/R12sRules.res) wraps an empty encounter decision and supplies the timers separately.

### How far does announce go?

We temporarily replaced the 577 direct single-alert expressions across 211 files with `EncounterDefinition.announce`, keeping the original key, options, state and diagnostic expressions. All compiled. One content test failed. The stun warning in [Orthos winds](../src/content/encounters/06-ew/deepdungeons/eureka-orthos-71-80/Orthos7180Encounter.res) disappeared. The other branch still returned a literal record.

The [declared evaluate result](../src/content/EncounterDefinition.res) accepts a decision. The [selection validator](../src/content/ResponseCompiler.res) permits only alerts and diagnostics. Generated `announce` includes a `state` property even when its value is undefined. This independently reproduces the [earlier response experiment](#a-silent-direction-must-still-count). The existing [contract tests](../tests/rescript/content/TriggerResponseContracts_test.res) already reject an explicitly absent state field.

Leaving only that selection unchanged, the remaining 576 replacements across 211 files passed the content suite. The other decision in the same Orthos file was included.

### What does outcome buy?

A second draft kept those 576 replacements and converted another 765 records using [Mechanic.outcome](../src/content/MechanicInput.res). We preserved the alert array with `Show`, mapped only literal `InsufficientEvidence` to `MissingEvidence`, and supplied the next state with `Silent` for state-only results. We kept fallback alerts paired with diagnostics out of this conversion. A single guidance variant cannot carry both.

| Replacement                              | Sites | Non-whitespace character change per site |
| ---------------------------------------- | ----: | ---------------------------------------: |
| `announce(key, ...)`                     |   576 |                               −19 to −15 |
| `Mechanic.outcome(Show(alerts), ...)`    |   395 |                               +14 to +23 |
| `Mechanic.outcome(MissingEvidence, ...)` |   206 |                                  0 to +1 |
| `Mechanic.outcome(Silent, ~state=next)`  |   164 |                               +23 to +24 |

These ranges compare the original expressions with the temporary rewrites before formatting. We counted the short spelling of `announce` to model an open module without name conflicts. The compiled draft used the qualified name to avoid shadowing. Character counts describe spelling only.

This time only the other Orthos capability case failed. The line-of-sight branch used `Mechanic.outcome(Show([staticAlert(...)]))`, which also emits a state property. The two experiments exercised opposite branches of one callback. Both confirm that the consumer matters even when the type checker accepts the replacement.

Leaving both selections intact, we ran `bun run test:content --maxWorkers=4` with 1,340 replacements across 272 files (576 announcements and 764 guidance conversions). The suite passed 6,779 tests and skipped 40. Generated JavaScript changed. This checks covered behavior only. We restored all encounter sources and rebuilt without changing the API.

**Authoring decision.** Prefer `announce` for a single keyed alert in an encounter decision. Use `Mechanic.outcome` when the mechanic already produces guidance and several branches share one state transition. If the guide just says to remember the next pattern, `{state: next}` expresses the entire operation. Keep an existing alert array as `{alerts}`. A new constructor for every field combination would give the reader another vocabulary to learn.

## Where does a callback get its input type?

At `e8b354ef`, we searched 499 encounter implementation files for functions taking one destructured record with plain field names. We counted patterns drawn from `state`, `localState`, `event`, `world`, `nowMs`, `capture`, `clock` and `context` with at least one of the first five. This sample excludes whole-context variables, aliases, nested patterns and multi-argument reducers. The counts describe what the callback unpacks. One field can hide an entire fight model.

| Fields unpacked | Patterns | Explicit input types | Compiled after removing just that input type |
| --------------- | -------: | -------------------: | -------------------------------------------: |
| One             |    1,139 |                1,106 |                                          138 |
| Two             |      907 |                  894 |                                          107 |
| Three           |      339 |                  334 |                                           42 |
| Four or five    |       40 |                   39 |                                            7 |
| Total           |    2,425 |                2,373 |                                          294 |

Across 326 files, 800 patterns unpacked only `state`. Even in R12S, 88 of 113 patterns unpacked at most two fields. A small pattern does not tell the compiler which record owns those fields. Of 794 explicit inputs on state-only patterns, 711 failed without the annotation. Across all patterns, 826 failures reported an ambiguous choice under the project's warning policy.

We compiled each module unchanged, then removed one annotation at a time. Only 34 of 1,592 annotated patterns immediately following `let name =` compiled without it, compared with 260 of the remaining 781. Removing the 294 together across 119 files passed the content suite and left all 766 existing generated JavaScript files under `src` byte-identical. This does not prove equal inferred signatures or measure how quickly a new author can write these callbacks.

### Does putting the condition beside the attack help?

We moved 188 single-use, one-line named functions into the rule field that referenced them. Each moved version first had to compile with its original input annotation. Two already compiled without it before moving. Of the remaining 186, moving enabled inference for 38.

| Destination             | Newly inferred | Previously failed |
| ----------------------- | -------------: | ----------------: |
| `condition`             |              0 |               113 |
| `updateState`           |             20 |                49 |
| `guard`                 |              3 |                 8 |
| `capture` and `request` |             11 |                11 |
| `postRun`               |              4 |                 5 |

For 67 conditions followed by a named `postRun`, moving the condition to the end of the rule still gave zero successes. Keep the check before the consequence when that matches the guide.

The [rule definition](../src/content/EncounterDefinition.res) relates the callbacks through a generic context. The registration function can know the event kind while leaving that context open. We supplied it explicitly in a temporary local function for each distinct combination of file, binding and context spelling. For example, in [R12S Meteors](../src/content/encounters/07-dt/raids/r12s/R12sMeteorRules.res) the same type covered both the personal check and the bait check.

```rescript
let bindPortent = (rule: effectRule<portentContext, _>) => bindEffect(rule)
```

All 42 conditions registered through `bindAbility` or `bindEffect` in this sample then compiled inline without an input annotation. Their bodies stayed the same. This required 35 local functions across 30 files. In 21 files the function served just one sampled condition. The combined draft changed generated JavaScript and passed the content suite. Both suite runs used `bun run test:content --maxWorkers=4` with 6,779 tests passed and 40 skipped. We restored the sources and rebuilt after each run.

### Can the same personal check always use isTarget?

We found 32 one-line named helpers destructuring `{event, world}` and calling `world.player.matches` on the target ID. Four explicitly wrapped the ID in `Some`. In separate module compiles none accepted replacing the body with `EncounterDefinition.isTarget((ctx :> EncounterDefinition.targetContext))` while retaining the original parameter type. The shared target context asks for a full query world. [R2S](../src/content/encounters/07-dt/raids/r2s/R2sState.res) declares only a player in its world. [R12S](../src/content/encounters/07-dt/raids/r12s/R12sState.res) also declares a matcher taking a string directly. A failed coercion says nothing about whether the player test itself is correct.

**Authoring decision.** Keep the input type when copying a condition. Destructure the facts mentioned by the guide. Reuse a fight's existing personal check when its event and player types match. A shared binding can supply context when several rules already form a group, but introducing a binding just to remove one annotation costs an extra name and definition. The frozen API stays unchanged.

## Can the boss supply the input context once?

At `9b69938f` we tested all six encounter calls to `.decideCast` and converted [R12S Mana](../src/content/encounters/07-dt/raids/r12s/R12sMana.res) Netherworld Near/Far from a source-matched `StartsUsing` rule. We preserved Lindwurm, both IDs, the mutation check, speech key and fallback. The additional 42 conditions below are a separate sample.

### Seven cast decisions

The existing [enemy](../src/content/EncounterDefinition.res) lets each `cast` and `decideCast` choose its own input type. A temporary module delegated to the same enemy and fixed the input type for those two methods together. It left execution checks, mapped casts and hits alone. The type annotation supplied compile-time information without a runtime context argument.

| Version                                           | Inline cast decisions compiled |
| ------------------------------------------------- | -----------------------------: |
| Existing enemy, remove input annotations          |                         0 of 7 |
| Existing enemy, keep the type beside each pattern |                         7 of 7 |
| One fixed cast context per enemy                  |                         6 of 7 |
| Allow a separately typed use of the same enemy    |                         7 of 7 |

We held return annotations fixed. Five decisions started as named functions. All five failed the separate check that kept the function in place and removed its input type. The compiler needed to see the body at the typed call. In Rrax the unannotated draft also removed the collector input, so its module result covers both sites.

- [Rrax](../src/content/encounters/07-dt/hunts/rrax/RraxEncounter.res) got the clearest reuse. Collecting directions in `cast` and announcing the sequence in `decideCast` both read the same state. Nechuciho, Lala, Geryon, Deceiver and R12S Mana each moved one annotation to a new location.
- [Fatebreaker](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFatebreaker.res) needs `Responses.context<Responses.target>` for Powder Mark Trail. Burnished Glory already takes `FruState.context` on the same enemy. Fixing the first type broke the second call. Giving only Powder Mark a typed view preserved both. Keeping the type on the callback achieves this with no additional binding.

### R12S also has rules with no source filter

The two [Portent rules](../src/content/encounters/07-dt/raids/r12s/R12sMeteorRules.res) match effect IDs 129E and 129F. Adding Lindwurm as a source would change the match. We tried a separate record of registration functions with one context parameter, delegating to `bindAbility` and `bindEffect`. The draft declared `let portent: BossProbe.rules<portentContext> = BossProbe.rules` once. The personal rule then used `condition: ({event, world}) => isEffectTarget({event, world})` and the bait rule used `condition: ({state}) => state.meteor.lightResistanceDown`.

Both conditions inferred their inputs while the existing delay, replacement policy, guard and suppression stayed on their respective rules. Repeating the [earlier 42-condition experiment](#does-putting-the-condition-beside-the-attack-help) took 33 typed bindings across 30 files, down from 35 local functions. We shared by file and input type across both event families. This small saving depends on already having the same context type. It says little about the value of a new public method.

### What did the type guarantee?

In compiler-only controls, both prototypes rejected reading an undeclared event. With an integer input state, the context-only enemy accepted returning a string state. Fixing the output state to `int` as a second parameter rejected it. Both accepted a made-up field if we declared it in the context ourselves. The annotation cannot establish which fields the engine actually delivers. We never sent the invalid controls to the engine.

The combined draft used the typed view for Fatebreaker and the source-independent bindings for the 42 conditions. Across 37 encounter files, `bun run test:content --maxWorkers=4` passed 6,779 tests with 40 skipped. The direct alternatives and stricter state parameter received compile checks only. We removed the prototype, restored the sources and rebuilt. No live game or novice study was involved.

**Decision.** Keep the existing `boss` methods polymorphic. Write the source once, then put the type beside the first pattern that needs it. Keep named decisions when they make the sequence of attacks easier to scan. The strongest candidate for sharing context is a set of rules that already read the same facts, such as the two Portent instructions. An enemy name alone does not identify that set.

## Can the event supply the input type?

At `71a80272` we repeated the seven cast cases above using the payload fields of `StartsUsing` and `GainsEffect` from [LogEventTypes](../src/engine/log/LogEventTypes.res). A temporary module extracted these two record shapes from the source for the experiment. It added `world: WorldState.queries`, `nowMs: float` and the encounter's state. It delegated to the existing enemy. A permanent implementation would need to share the event declarations with the decoder to prevent drift.

This was a view for stateful callbacks. [RuleTask](../src/engine/session/RuleTask.res) can carry absent state. The experiment assumed initialized state for the selected encounters and did not change delivery, model every possible context, or prove every handler receives state. Only `cast` and `decideCast` on the temporary enemy shared the state parameter.

### What could the author omit?

| Compile check on the same seven cast cases                                                     | Passed |
| ---------------------------------------------------------------------------------------------- | -----: |
| Use `EventProbe.castContext<state>` on the original callback, keeping named functions separate |    6/7 |
| Inline the decisions, put `EventProbe.t<state>` on the boss                                    |    6/7 |
| Inline the decisions, omit the boss type as well                                               |    4/7 |
| Adapt Fatebreaker, omit the boss type                                                          |    5/7 |
| Adapt Fatebreaker, infer state from the existing initializer                                   |    7/7 |

Only input annotations were targeted. Return annotations and types elsewhere in the fight could still guide inference. Deceiver and R12S Mana needed the state type to resolve `turrets` and `mutation` respectively. [Rrax](../src/content/encounters/07-dt/hunts/rrax/RraxEncounter.res) could drop its entire one-field context declaration. Here is the collection step from the initializer draft.

```rescript
let initialState = () => {safe: []}
let boss = EventProbe.forFight(initialState, "Rrax Yity'a")

let collect = (key, direction, ids) =>
  boss.cast(key, ids, callout(key), ~updateState=({state}) => {
    safe: HuntCasts.collectTriple(state.safe, direction),
  })
```

The factory accepted a function of type `unit => 's` and returned an enemy parameterized by `'s`. It never called the initializer. Rrax and Nechuciho had to define it before the boss. The encounter still registered its initializer separately, so the compiler could not check that both declarations referred to the same function.

In compiler-only controls, a cast rejected `event.effectId` and an invented input field. It also rejected converting the current integer state to a string and returning it. Without an external state constraint, returning just the ability ID compiled because the compiler could infer a string state. Explicitly fixing state to `int` rejected that case. A callback can be internally consistent while describing the wrong fight.

### Where did the work move?

[Fatebreaker](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFatebreaker.res) needed two edits. Powder Mark had to construct the target expected by [Responses](../src/content/Responses.res) from source ID, target ID and target name. A direct coercion failed because the cast requires `sourceId` and the response declares it optional. Burnished Glory still expected the old fight context. Inlining its update let the same typed enemy handle both attacks.

We also revisited the earlier 42 conditions. Two ActionEffect and one LosesEffect checks were outside the two modeled payloads. For each remaining condition we first compiled a copy with the new parameter type beside the original function, then replaced the original in its rule, leaving sibling callbacks intact.

| Payload     | Condition body alone | Integrated by changing only the condition |
| ----------- | -------------------: | ----------------------------------------: |
| StartsUsing |                20/22 |                                      0/22 |
| GainsEffect |                13/17 |                                      0/17 |

Three bodies used a one-argument player query where the shared world expected two arguments. One passed a string to a matcher accepting an option. Two needed narrower event records. The other 33 bodies compiled alone, but the existing rules shared one context across callbacks. Changing just one signature broke that agreement.

[R12S Portent](../src/content/encounters/07-dt/raids/r12s/R12sMeteorRules.res) worked when we changed the shared declaration for both rules together. It still needed the fight configuration for the strategy option and two explicit coercions to `targetedEffect` for the personal check and effect identity. The original reminder context already supplied the narrower event. Both versions retained the existing delay, guard, replacement and suppression.

**Verification.** Each draft covered seven cast files plus Portent. The first fixed the boss state explicitly for Deceiver and R12S Mana and inferred it for the other five. The second used initializers for all seven. Both included the Fatebreaker adaptations and passed `bun run test:content --maxWorkers=4` with 6,779 tests passed and 40 skipped per run. We restored sources and rebuilt after each. Other controls were compile-only. This measures compatibility with covered cases, not live game behavior or novice comprehension.

**Decision.** Keep the API frozen. An event-specific context works best when the callback reads the log directly. Keep a narrower input where the guide already leads to a response or reminder helper. The strongest remaining question is whether the encounter's existing initializer registration can supply the state type once, while preserving named steps and the order in which the guide introduces mechanics.

## Can one initializer type a fight across files?

At `15cf115b` we kept the named steps and trigger order in Rrax, Origenics, Futures Rewritten and R12S. We compared three temporary drafts. The multi-file encounters already have a state module that their mechanics import. Defining the typed fight there allowed mechanics and the final registration to import it independently. Putting it in the final encounter module would make the rules depend on the module that imports them.

### One registration, two places where types matter

The first draft used the [cast payload experiment](#can-the-event-supply-the-input-type) and captured the initializer once. The following fragments show the direction of the imports. The prototype names are not public API.

```rescript
// R12sState, after initialState
let fight = FightProbe.make(initialState)

// R12sMana
module Fight = R12sState
let boss = Fight.fight.enemy("Lindwurm")

// R12sEncounter, after assembling the same rules in the same order
let encounter = R12sState.fight.define({
  id: "dt-raid-r12s",
  zoneId: Zone("52F"),
  settings,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: rules,
})
```

The final call supplied the captured initializer to the existing `define`. It took no second initializer. Uses that actually reset state remained, including the Origenics room opening and Rrax's sequence reset. No additional state was allocated when constructing the fight.

A direct callback can see the expected type at `boss.cast`. A named function is compiled before the rule that uses it. We compared five decisions and four updates without moving any of their bodies into registration.

| Named step                                                                                                                                                                                                                                    | Sites |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----: |
| Rrax sequence and Origenics far-north recovery                                                                                                                                                                                                |     2 |
| Fatebreaker Powder Mark and Burnished Glory, Frost Diamond Dust and first slap                                                                                                                                                                |     4 |
| R12S [Netherworld](../src/content/encounters/07-dt/raids/r12s/R12sMana.res), [first clone replay](../src/content/encounters/07-dt/raids/r12s/R12sReplication.res) and [Cursed Coil](../src/content/encounters/07-dt/raids/r12s/R12sFlesh.res) |     3 |

All nine compiled when `fight.castDecision` or `fight.castUpdate` supplied the type at definition. These functions returned the callback unchanged. Removing that context and both input and return annotations failed at every site, even though the typed fight was still in scope. The same nine compiled using just the event-specific input alias with no explicit return. For example, the author could write the following in the third draft.

```rescript
let cursedCoilStart_updateState = ({event, state}: Fight.castInput) => {
  ...state,
  flesh: {...state.flesh, coilStart: Null.make(coilStarts.require(event.abilityId))},
}
```

The wrapper tells the reader whether the function updates or decides. The alias leaves that choice at the existing rule field. Both preserve a named step at the point where the guide introduces it. The alias also works without a new fight object.

### Two casts in the same R12S file

[Idyllic](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res) exposed a limit on reusing one context. For the actor casts we changed both the update and the optional decision to the shared cast input. The decoder represents a measured Y coordinate as `Some(LogEventTypes.Observed(y))` here. The existing encounter reads `CompassGeometry.Measured(y)`. We retained the fallback to the previous origin.

Twisted Vision failed with the same input at the call to [towerAssignment](../src/content/encounters/07-dt/raids/r12s/R12sMeteorRules.res). The helper expects the fight's world, while the shared input exposes `WorldState.queries`. Both callbacks worked with a local record combining the shared cast event, encounter state and `Fight.world`. This kept the strategy helper intact. Fatebreaker still needed the response target projection described in the previous experiment.

### What does registration guarantee?

A compile-only control used one fight with integer state and one with string state. The integer boss rejected the string callback. Once the string boss turned it into a [trigger](../src/content/EncounterDefinition.res), the integer fight accepted it in its trigger array. Registration captures the correct initializer, but the existing trigger type no longer carries the state parameter. The mixed cases were never executed.

### Replay comparison and decision

| Draft                                                  | Encounter files changed | Named callbacks tested                                                                      |
| ------------------------------------------------------ | ----------------------: | ------------------------------------------------------------------------------------------- |
| Typed fight with decision and update wrappers          |                      13 | Original nine                                                                               |
| Typed fight with input aliases                         |                      14 | Original nine, retaining explicit decision returns, plus two Idyllic actor callbacks        |
| Existing enemy and registration with only shared types |                      11 | Original nine with inferred returns, both actor callbacks and both Twisted Vision callbacks |

Each draft used one additional temporary module and passed `bun run test:content --maxWorkers=4` with 6,779 tests passed and 40 skipped. We restored the sources and rebuilt after each run. The drafts deliberately cover different numbers of callbacks. File counts describe scope, not comparative effort. We did not test live game delivery or observe new authors.

**Decision.** Keep the existing registration and `boss` methods. For a named step, start with a short input type from the fight's state module. Share the event shape where rules agree on the log fields. Keep a local projection where the mechanic depends on an existing world or response contract. A typed fight helped inline callbacks, but did not remove the need to type named functions at their definitions or protect the final trigger array. That benefit alone does not justify a second registration API.

## Which event and world types can encounters share?

We scanned all 499 encounter implementations at `366be1dd`. The [declaration inventory](encounter-input-views.csv) identifies 421 named inputs in 197 modules. An encounter that imports its types can use several inputs without declaring any. The unit here is a declaration, not a trigger or a log line.

| Input | Local records | Aliases | Total |
| ----- | ------------: | ------: | ----: |
| Event |           337 |       5 |   342 |
| World |            72 |       7 |    79 |

We inspected named records and aliases used in event and world fields, typed parameters, generic context arguments and instance selectors. We checked event and world names against their uses, excluding mechanic messages and stored state such as TOP's `helloWorld`. The scan counts named payloads for status and roster observations too. It does not infer a new declaration for unannotated callbacks, expand every imported type or count a field inherited through a spread as a new field declaration.

As a separate check, the source contained 329 explicit `event:` fields in record type declarations and 197 explicit `world:` fields. Of these, 281 and 114 respectively named inputs declared in the same module. The others include 12 event type parameters and direct uses of shared types such as `targetEvent`, `targetWorld` and `Evidence.world`. These field counts overlap the inventory.

### Event records often repeat a small fact

We compared field names, optionality and scalar types without regard to field order. We limited grouping to complete records of primitive values and their options. The 65 remaining event records include spreads, nested snapshots and coordinate representations. We did not assume they were interchangeable.

| Scalar event records | Shapes | Declarations |
| -------------------- | -----: | -----------: |
| Used once            |     42 |           42 |
| Repeated             |     36 |          230 |
| Total                |     78 |          272 |

The largest groups were ability ID alone (52), source ID alone (15), marker ID with target ID (13) and target ID with target name (11). A temporary module defined one record per repeated shape. All 230 local aliases compiled individually and passed together across 137 files. Keeping the local name tests type compatibility. It saves no declaration by itself.

We then removed the 52 local `{abilityId: string}` declarations and used the existing [castId](../src/content/EncounterDefinition.res) directly. Forty-three files accepted the short name and nine used the qualified name. The draft removed 52 lines net. In [Aglaia](../src/content/encounters/06-ew/alliance/aglaia/AglaiaEncounter.res), the guide still distinguishes Far Above from Hearth Above through their tables and decisions. Both read the same identifier. Keep the match and timing at the rule, since the identifier alone does not distinguish a cast from its execution.

A matching shape does not imply a good public name. For example, the target name alone fits `cleanseEvent` even when the mechanic has nothing to cleanse. Two matching declarations in [MechanicInput](../src/content/MechanicInput.res) are private to its [interface](../src/content/MechanicInput.resi). We did not export them to make the experiment pass.

### World records describe what the mechanic expects to call

Replacing each of the 72 local world records with [WorldState.queries](../src/engine/world/WorldState.res) gave three different outcomes.

| First boundary                                                              | Records |
| --------------------------------------------------------------------------- | ------: |
| Failed in the declaring module                                              |      53 |
| Declaring module compiled, dependent code failed                            |       8 |
| Whole project compiled individually and the combined draft passed the suite |      11 |

All eight downstream failures involved a string and an optional string somewhere in a query contract. [R10S Snaking](../src/content/encounters/07-dt/raids/r10s/R10sSnaking.res) passes a target ID directly to `matches`. [P10S](../src/content/encounters/06-ew/raids/p10s/P10sEncounter.res) narrows a world to position evidence, which also constrains the actor returned by a lookup. A successful build of the state file alone missed both. The compiler checks describe the declarations, not differences in the runtime player.

The spelling `{player: player}` occurred 28 times. Looking up the local `player` declaration gave 14 distinct spellings. Six repeated groups covered 20 sites. Sharing the player and world together within those six groups passed. The eight singletons kept distinct contracts. This comparison preserves method signatures, field order and aliases in the player declaration. It is deliberately conservative.

[R12S](../src/content/encounters/07-dt/raids/r12s/R12sState.res) combines several event families and supplies a fight-specific world. [Futures Rewritten](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruState.res) adds a status lookup to an existing world. For these fights, check the consumer before changing a declaration. The [Twisted Vision experiment](#two-casts-in-the-same-r12s-file) shows where a shared event can stop and a local world can begin.

### How to read the inventory

The module and line refer to the snapshot above. `same_shape` counts scalar event records or identical local player declarations within the 28 player-only cases. Blank cells mean untested or outside that comparison. `shared_test` labels the temporary event and player batches. `existing_type` records a separate substitution of an existing type. `module_compile` covers only the declaring module. `private` means the name was unavailable through the interface. `project_build` records the direct cast ID batch or the individual world builds. For failures, `first_failed_consumer` names one compiler-reported dependent.

Each of the four passing batches ran separately with `bun run test:content --maxWorkers=4` and passed 6,779 tests with 40 skipped. We restored and rebuilt the original sources between batches. These checks cover existing tests. They cannot prove that erasing distinctions between nominal record types preserves every future authoring error or that new authors find a shorter type easier to read.

**Decision.** Prefer the existing small event type when its name describes the fact the guide asks for. The strongest candidate is the ability ID. Leave the other shapes as evidence for future edits. Do not add 36 public names or widen every world. A narrow shared player contract earns its place when the same operations and signatures recur in related rules. Keep the frozen API.

## Why do world signatures disagree?

At `6f009b7c` we revisited the [72 local world records](encounter-input-views.csv). The previous experiment changed only a type declaration. This time we also changed how callers supplied arguments, preserving their checks and defaults. The [per-record results](encounter-world-contracts.csv) distinguish a failure in the declaring module from one in a dependent module.

### Follow a query into the engine

[SessionRules](../src/engine/session/SessionRules.res) and [RuleCallbacks](../src/engine/session/RuleCallbacks.res) obtain a [WorldState.queries](../src/engine/world/WorldState.res) value at the relevant session time. Its player and actor lookups use [ActorView](../src/engine/world/ActorView.res). Local record declarations do not create a different implementation. They tell the compiler which arguments and results the author expects.

| Author's call                             | Engine signature or equivalent call                       | What changes                                                                                                      |
| ----------------------------------------- | --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| `player.matches(event.targetId)`          | `player.matches(Some(event.targetId))` for a known string | Both emitted the same JavaScript argument in the tested calls. The wider signature also accepts an absent ID.     |
| `world.actor(id)`                         | `world.actor(Some(id))` for a known string                | An absent ID produces an unidentified actor. Matching requires both identities.                                   |
| `player.role()`                           | `player.role(None)`                                       | Omitted and explicit `undefined` both leave the observation age unrestricted.                                     |
| `player.isRole("tank")`                   | `player.isRole("tank", None)`                             | The same age default applies to job, category and capability checks. An explicit age limit can change the answer. |
| `Array.some(player.matches)` over strings | `Array.some(id => player.matches(Some(id)))`              | The callback must accept the array's element type. A wrapper makes the conversion at each use.                    |

In generated JavaScript we exercised the real query implementations with player and actor views for jobs 19, 24 and 23. Padded and unpadded IDs matched. A different ID, a missing ID and a missing player did not. At 2,000 ms since observation, omitted and explicitly undefined age arguments agreed. Role lookup succeeded at a 2,000 ms maximum and returned no role at 1,999 ms. Job lookup then reported stale. This follows the [inclusive freshness check](../src/engine/world/ObservationFreshness.res). The equivalence applies to these calls and the current compilation target. It does not make arbitrary option and value types interchangeable. In particular, the second argument to `statusEffect` identifies an application sequence.

### What did widening cost?

| Result with `WorldState.queries`                    | Records |
| --------------------------------------------------- | ------: |
| Passed without caller edits                         |      11 |
| Passed after caller edits                           |      42 |
| Stopped at another contract in the declaring module |      16 |
| Stopped in a consumer                               |       3 |

The combined draft retained the local type names as aliases. Substituting the 53 bodies touched 65 files including consumers. It took 91 ID conversions, 38 explicit age arguments, eight predicate wrappers and three qualified record labels. Of these 140 edits, 33 were in dependent modules. Only 26 of 766 generated source JavaScript files changed. This is a compatibility measurement. It does not show that deleting the local names or exposing all queries improves readability.

In the CSV, `unchanged` records the earlier project build without caller changes. `adapted` records the new project result or the first remaining boundary. The four edit counts cover passing cases only. `consumer_edits` is a subset. Each substitution was built separately before the passing set was tested together.

### Why the remaining 19 stopped

| First remaining boundary           | Records | Example                                                                                                                                                                                 |
| ---------------------------------- | ------: | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Position evidence actor            |       8 | A required string matcher prevents narrowing the engine actor to the position actor.                                                                                                    |
| Actor references                   |       3 | Generation-aware references and nullable references need their own conversions.                                                                                                         |
| Job, role or player representation |       4 | R12S compares a role variant with `Dps`. The engine exposes a string. R6S and R7S access job fields where the engine exposes a tagged result. R10S passes the player to a named helper. |
| Roster fields                      |       2 | Daivadipa reads `inParty` and Enuo reads `name`. The engine's declared roster member exposes only ID and job.                                                                           |
| Shared combat world                |       1 | Futures Rewritten passes its world to `CombatContext.localParty`.                                                                                                                       |
| Status result                      |       1 | Orthos reads a record field for status kind where the engine exposes a variant.                                                                                                         |

These are the first errors after the bounded edits. Some can be repaired by narrowing an input or matching a variant. A blanket widening would force the encounter author to resolve those differences.

### The cost of changing one shared matcher

A compile-only copy of [PositionEvidence.world](../src/engine/world/PositionEvidence.res) accepted a coercion from the engine world once `actor.matches` accepted `option<string>`. Changing only the reference alias did not help. Removing the matcher broke consumers, including Moonlight Wolves and CombatContext.

We then changed the shared matcher signature in a separate draft and followed it through the project. The draft changed 135 lines across 67 files including one test. It changed 14 of 1,184 generated source and test JavaScript files. In [R12S Idyllic](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res), passing the matcher directly to `Option.mapOr` changed the inferred type of the expected clone ID. A callback wrapping the ID in `Some` kept the caller's contract. This draft tested the signature change alone. It did not attempt to migrate the eight position worlds simultaneously.

### A roster mismatch worth fixing separately

The [overlay codec](../src/engine/overlay/OverlayCodecs.res) reads a numeric job and retains the member name and party flag. Replaying the [PartyChanged fixture](../tests/fixtures/overlay-events.json) through the overlay reader and world observation preserved those fields. [ActorJobs.rosterMember](../src/engine/world/ActorJobs.res) describes only ID and numeric job. In contrast, [CombatContext.member](../src/content/CombatContext.res) and [R4S partyMember](../src/content/encounters/07-dt/raids/r4s/R4sState.res) declare `job: option<string>`. Removing just that unused field from both compiled and left all 766 generated source JavaScript files identical. We found no affected callout. The inaccurate declarations could mislead a future author.

**Decision.** Keep the narrow contracts where the guide supplies a required ID or uses the default age. Use the engine signature where absence or freshness is a real decision. Preserve generation and party membership checks. The smallest follow-up is to remove the two unused job declarations. A separate change could give the roster query its own accurate member type if consumers need the additional fields.

Both the 53-world draft and the separate matcher draft passed `bun run test:content --maxWorkers=4` with 6,779 passed and 40 skipped per run. After restoring and rebuilding, 73 focused actor, overlay and status tests passed. The runtime probes used repository fixtures and synthetic observations. We did not test live ACT. All production and test edits were temporary.

## Can the engine own the short calls?

At `44cd9280` we held encounter expressions fixed. A temporary `WorldState.guide` record accepted required string IDs and supplied the default observation age. A typed adapter from `WorldState.queries` implemented those choices in one place. For example, the author could still pass `player.matches` directly to an array of strings.

```rescript
// Inside the experimental engine adapter
matches: id => a.matches(Some(id)),
role: () => a.role(None),
isRole: role => a.isRole(role, None),
```

The [inventory](encounter-world-contracts.csv) records the first failure in the `guide` column and successful deletions in `removed_types`. Of 72 records, 36 stopped in the declaring module, three more in consumers, and 33 built together. Only R12N among those 33 also passed the earlier unchanged-call experiment with raw engine queries. Together the two signatures covered 43 distinct records with unchanged calls. We tested the two groups separately.

- Zelenia Extreme Blooms passes an optional actor ID. R6S reads a job record's definition. R10S passes the player to a helper with its own contract. All three declaring modules compiled in isolation.
- R12S already stopped at `world.actor(Some(id))` in the state file. Its role variant also matters in the opposite experiment with raw queries. Choosing a shared signature from the first player check would miss both constraints.
- In the successful group, replacing the local record body with an alias was sufficient. A second draft removed 20 world aliases and 24 supporting declarations by naming the engine type directly where needed. We conservatively kept names with possible external references. This is a demonstrated deletion count, not a maximum.

A smaller adapter also built across the same 33 records. It exposed `player`, `actor`, `actorPosition` and `combatStart`. Its actor had `id`, `generation`, `matches`, `role`, `isRole`, `isJob` and `hasCapability`. Searching only direct calls missed two requirements. P10N destructures the player before calling `role()`. Sophia Unreal checks clone generations in a separate file to determine whether all clones have disappeared. This smaller draft received a build check only.

**Verification boundary.** Both larger drafts passed 6,779 content tests with 40 skipped each. Only WorldState changed among 766 generated source JavaScript files. The existing session still delivered the original query object. A separate JavaScript probe called the larger adapter directly and compared player and actor lookups with raw queries for missing observations, an identified player, three jobs and matching and different IDs. This confirms the sampled calls. It leaves adapter dispatch, allocation cost and live ACT untested. All source edits were restored.

**Decision.** A shared type can take over repeated signatures. It still has to reach the callback. Requiring every author to select a view or reconstruct a context introduces a new decision. Keep the API frozen. The next useful test is whether an existing callback can infer the short signature from its registration while a neighboring rule keeps explicit freshness and optional IDs. Count the author annotations and check the actual object delivered to each callback.

## When should authors learn an engine concept?

The [authoring guide](content-authoring.md#what-do-i-need-to-learn-for-this-instruction) now indexes examples by the next instruction a player must follow. This is a reading of existing code at `d76b1dc9`. We have not measured how quickly new authors learn it.

Use a pair of ordinary pulls to decide what to teach. Hold the existing instruction fixed and vary one fact. If the new instruction should differ, explain that fact at the first rule that uses it. Also teach the contract of any helper the author changes, including what it guarantees and when it stops applying. Keep the details of implementing that guarantee with the helper.

### Where the distinction matters

- **Selecting an audience.** In [P3S](../src/content/encounters/06-ew/raids/p3s/P3sEncounter.res), moving the marker to another player changes the personal warning. The marker offset still matters to the party. Moving the target check to the entrance of the whole rule can discard shared information. The author needs to understand the scope of the check before editing it. The engine's representation of a present ID as `Some(id)` adds no new gameplay choice here.
- **Reading at the right time.** An attack followed by an assignment and the same attack followed by a different assignment can require different calls. Teach the [two observation times](encounter-theory.md#when-does-a-rule-read-its-inputs) when introducing that second fact. A fixed reminder alone gives no reason to introduce mutable state or the scheduler's queue.
- **Tracking clones.** [R12S Idyllic](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res) checks which recorded clone cast. [Sophia Unreal](../src/content/encounters/06-ew/trials/sophia-un/SophiaUnrealClones.res) checks whether the last tracked clone has disappeared. Both involve clones. Only the latter check reads generation directly. The author changing that cleanup needs to know what an absent generation means.
- **Choosing a sample.** [R12S geometry](../src/content/encounters/07-dt/raids/r12s/R12sGeometry.res) derives direction with a 30-second age limit. [DSR](../src/content/encounters/06-ew/ultimates/dragonsongs-reprise/DsrState.res) uses 500 ms and a lower time bound. A sample 100 ms old can predate a step that began 50 ms ago. An author reusing a direction helper must verify its time window even when the call hides the number.

### Implications for the frozen API

The earlier [shared view experiment](#can-the-engine-own-the-short-calls) measured which signatures compiled. It cannot tell us whether choosing a view is a reasonable task. Review the first edit that forces a choice.

| First decision                         | What the author should understand                                    | What to keep with the engine or reusable example                |
| -------------------------------------- | -------------------------------------------------------------------- | --------------------------------------------------------------- |
| A call needs a player check            | Which target is relevant and whether the event always supplies an ID | Conversion of a known ID to the engine's argument type          |
| A call depends on a recent observation | Which samples count, and what to do if none qualify                  | How the session clock and observation store implement the check |
| A helper is shared across files        | Which facts callers may rely on and which module owns that promise   | Repeating equivalent nested records to satisfy type inference   |

An explicit type is useful when it records a consequential promise, such as requiring an ID or accepting an absent one. Keep a short local declaration when it communicates that promise better than the shared type. A choice between two ways to spell the same guaranteed input is a candidate for simplification. We should test this distinction before investing in automatic view selection.

For the next authoring trial, give the author a working example and one new guide sentence. Record the first question they must answer, the file where they find the answer, and the first change outside the rule. Ask them to predict both pulls before running them. Count a correct explanation and correct calls as success even when an explicit annotation remains. Record compiler-only edits separately. This makes the cost of learning visible alongside the cost of editing.

## Which concepts arrive too early or too late?

At `7495e99b` we followed edits from the [first instruction](content-authoring.md#what-do-i-need-to-learn-for-this-instruction) through the compiler and encounter drivers. We treated a compiler demand as early when it required a representation choice before the author had a gameplay choice. We treated a contract as easy to learn too late when a plausible edit compiled and changed the call on ordinary input. These are risks identified from the code and tests. We did not observe beginners.

### What can wait?

| First edit                                                                                               | What the author needs now                                                            | What can wait                                                                                                                                                                                                                                                       |
| -------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Change a raidwide in [Starcrier](../src/content/encounters/07-dt/hunts/starcrier/StarcrierEncounter.res) | Identify the boss, zone, cast and warning. The short form already supplies the rest. | Context records, state and task scheduling                                                                                                                                                                                                                          |
| Write [P10N's tower branch](../src/content/encounters/06-ew/raids/p10n/P10nEncounter.res)                | Understand what `role()` can return, including an unknown role.                      | Why six context types share a record label. Removing only `: roleContext` from the parameter failed the project build on ambiguous labels. Keep that annotation when copying the branch.                                                                            |
| Return an updated mechanic state                                                                         | Understand which state changes and whether an alert is due.                          | How ReScript resolves record labels. The [40 return sites](#why-did-all-40-mechanic-returns-need-annotations) all compiled when given an expected type. This supports copying a typed callback signature. It does not justify adding an identity helper to the API. |

### Which mistakes survive compilation?

We made two temporary edits in separate encounters and ran both suites together. The build passed. Two of 69 tests failed, one for each edit.

| Edit                                                                                                              | Input through the existing driver                                                                   | Observed consequence                                                                                                                         |
| ----------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| Remove `~condition=Fight.personal` from the [R2S puddle](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) | [Partner receives 00EA](../tests/rescript/encounters/HoneySavageCalls_test.res)                     | The local player saw `puddle`. Testing only the local marker would miss the error.                                                           |
| Return early from [P3S headMarker](../src/content/encounters/06-ew/raids/p3s/P3sEncounter.res) for other players  | [Another player receives 00CF before the local 00D1](../tests/rescript/encounters/RaidP3s_test.res) | The first event stayed silent as expected. The next alert displayed 1 instead of 3 because the first event no longer established the offset. |

A personal warning specifies an audience. It does not establish which events can be discarded. The guide already mentioned bookkeeping and described the R2S condition under alerts. We put the two examples together at the point where authors select an event helper.

### Which guarantees are already documented but easy to separate?

- **Suppression.** The [reader test](../tests/rescript/content/Observation_test.res) admits north at 20 ms, records south at 30 ms and suppresses the 40 ms preview. The sibling impact at 50 ms sees south. The [cast group test](../tests/rescript/content/ObservationBoundaries_test.res) ignores a new marker at 300 ms during the group window. Delivery at 400 ms still sees stack. Both results are intentional. Ask whether new information must enter memory before choosing the window. These are existing tests of different helpers, not interchangeable options on one call.
- **Time of resolution.** The [timing section](content-authoring.md#combining-two-observation-times) already distinguishes the scheduled end from an observed hit. Put that distinction at the first choice of trigger. The word “end” in a guide alone cannot decide which event matters.
- **Consumption.** Keep the second Twist in the [R5S exercise](content-authoring.md#first-exercise-from-a-raidwide-to-flip-and-twist). It already reveals the consequence of `Once` where the option first appears. Moving the full lifecycle reference there would make the first exercise harder to follow.

**Decision.** Preserve the short cast path and typed examples. Teach the effect of a filter or window at the edit that introduces it, with a second event that exposes the difference. The first candidate for a future API experiment is the audience of a personal warning. Test both R2S and P3S before offering any shortcut that filters receipts. All experimental edits were restored. The restored marker, tower, Twist and observation suites passed 195 tests across six files.

## Does the message determine priority?

The [severity study](encounter-severity.md) covers 201 registrations and observed outputs for 196. In 32 encounter/key pairs the same key appeared at two levels. Replaying simultaneous calls through the effect selector showed that merging Alarm into Alert lets an earlier instruction outrank a gaze warning in Futures Rewritten.

## When does spelling predict behavior?

At `49766134` we revisited every entry in the [declaration audit](encounter-api-audit.csv) and scanned all 499 encounter ReScript files and their generated modules. The [meaning index](encounter-api-meanings.csv) assigns each of 266 entries across eleven modules to one of 29 author questions. These include internal adapters and record members. The index covers the audited surface. It does not enumerate every option combination, response catalog entry or encounter-local helper.

For a proposed substitution, hold the boss, event IDs, audience and text fixed. Then add a second target, replace a fact during a wait, or repeat the attack without new evidence. Compare the time and number of calls, the players warned and the facts available to the next rule. One matching message proves little about the next event.

### Every repeated final name

Fourteen names occur on 31 entries. The receiver often explains the difference. In the table, local handlers come from [MechanicHandler](../src/content/MechanicHandler.res), timed listeners from [MechanicMachine](../src/content/MechanicMachine.res), and readers from [MechanicInput](../src/content/MechanicInput.res). See [EncounterDefinition](../src/content/EncounterDefinition.res) for boss methods and event bindings.

| Name                       | What the author can infer                                    | What the receiver changes                                                                                                                                                             |
| -------------------------- | ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `casts`                    | Little from the name alone                                   | The free function registers an encounter. `boss.casts` builds a reusable ID-to-value table.                                                                                           |
| `on`                       | Something starts here                                        | A cast table binds a reaction. `Mechanic.on` starts an observation window that still needs a reader.                                                                                  |
| `onCast`                   | The cast starts the work                                     | The free helper binds a warning. [RaidTrigger](../src/content/RaidTrigger.res) schedules a decision. A timed listener decodes a cast into a message.                                  |
| `cast`, `hit`              | Cast start or individual target row                          | The boss binds a warning. Local handlers update a mechanic. Timed `cast` can deliver a message.                                                                                       |
| `execution`                | One action execution                                         | An instanced rule partitions state by key. Local and timed handlers use their mechanic's owner.                                                                                       |
| `gain`, `system`, `make`   | The same event family or construction step                   | Local handlers produce decisions. Timed listeners feed a common reaction. Timed `make` assembles those listeners using local `make`.                                                  |
| `read`                     | Check the receiver first                                     | A window selects a fact to sample. [ActionTargets](../src/content/ActionTargets.res) parses one target row.                                                                           |
| `isTarget`, `beforeExpiry` | The same player comparison or remaining-duration calculation | The effect reminder versions accept a state-bearing context. Neither deadline calculation checks whether the effect remains active.                                                   |
| `attach`, `bind`           | Internal assembly                                            | The two attach functions add an initializer or timer commands. The two identity bindings adapt a cast/action group or a timed handler. Keep these out of the introductory vocabulary. |

### Similar calls with different consequences

| Choice                                                    | Shortest useful check                                                                                                | Evidence                                                                             |
| --------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| `boss.execute` vs `boss.hit`                              | Let one execution hit multiple targets. Count execution calls and target rows separately.                            | [Execution contract](../tests/rescript/content/TriggerExecutionContracts_test.res)   |
| `latest` vs `latestExecution`                             | Read between cast start and impact. The second observer waits for an execution with the same ability ID.             | [Observer definitions](../src/content/MechanicInput.res)                             |
| `at` capture vs read                                      | Change partners during the cast. The captured partner stays fixed while the live read follows the new link.          | [Retether test](../tests/rescript/content/ObservationBoundaries_test.res)            |
| `suppressGroupMs` vs reader `suppressMs`                  | Replace the assignment during suppression. The group can miss the replacement by design.                             | [One table, three readers](../tests/rescript/content/ObservationBoundaries_test.res) |
| `includes` or `hasHit` vs `complete` or `completePlayers` | Inspect the first target before the remaining rows arrive. A hit is provable immediately. Absence requires coverage. | [Target collection](../src/content/ActionTargets.res)                                |
| `beforeExpiry` vs a personal reminder                     | Refresh the application. Computing a delay alone provides no replacement or active-status policy.                    | [Reminder lifecycle](content-authoring.md#other-event-helpers)                       |
| A personal condition vs a personal output                 | Put another player's marker first. Decide whether it should update memory.                                           | [R2S and P3S mutations](#which-concepts-arrive-too-early-or-too-late)                |

The same-table test is especially useful for teaching. At 10 ms the assignment is L. An attack at 20 ms starts a wait. R arrives at 30 ms and another attack at 40 ms. The batch emits L then R immediately. At 120 ms the suppressed group reports LL for its captured and current values. The suppressed reader reports R. All three answers follow from where collection stops.

### Different spellings of the same instruction

| Shared instruction                                    | Forms that overlap                                                                         | Limit of the overlap                                                                                      |
| ----------------------------------------------------- | ------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------- |
| Warn on a named boss cast                             | `castFrom(source)`, `onCast`, `boss.cast`                                                  | Match the source, IDs and timing. The returned short function cannot take a condition or state update.    |
| Warn once per action or once per hit                  | `boss.execute` delegates to `onActionExecution`. `boss.hit` delegates to `onActionEffect`. | Compare within each pair. Preserve target index and any scheduling options.                               |
| Check an effect recipient or calculate remaining time | The two `isTarget` and two `beforeExpiry` forms                                            | The contexts differ. Keep the existing calculation shared and retain the typed entry points.              |
| Show a fixed message                                  | [Six output forms](#why-do-six-forms-produce-the-same-message)                             | A later state update, diagnostic or silent success distinguishes their return contracts.                  |
| Read the last Flip for a Twist                        | `onEach` with `Once` and `rule` with `latest` and `OnSuccess`                              | Same cast timing and no extra cancellation or suppression. The general reader needs an output conversion. |

We replaced only the [R5S Twist reader](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res) in a temporary build. Directly returning `Mechanic.outcome` failed because the reader expects `MechanicHandler.output`. Selecting its alerts and diagnostic reproduced the conversion inside `onEach`.

```rescript
Mechanic.rule({
  id: "twist",
  on: twist,
  at: CastStart,
  read: Mechanic.latest(flip),
  consume: OnSuccess,
  decide: input => {
    let {?alerts, ?diagnostic} = Mechanic.outcome(announceTwist(input))
    {?alerts, ?diagnostic}
  },
})
```

All 62 [R5S tests](../tests/rescript/encounters/RaidR5s_test.res) passed. Changing only `OnSuccess` to `Never` compiled but failed eight tests. A second Twist could still use a spent formation. After restoration, 316 tests across eight suites passed. This checks the substitution for R5S. It does not establish equivalence for every reader.

**Decision.** Keep `boss` methods and `onEach`. They carry the source and the output conversion for their callers. Teach event cardinality and consumption at the choice of method. The strongest naming concern is the two meanings of `casts`. First test whether showing the result of each call in context resolves the confusion. No rename or runtime change follows from this audit.

### Reading the index

The unit is a qualified declaration. `same_name_entries` counts equal final names including the row itself. `token_files` counts source files containing the final token after screening comments and strings. It includes unrelated names. For example both `make` entries have 237 candidates.

We separately parsed generated JavaScript call expressions, following imported module names, the Mechanic facade and simple top-level aliases and factory results. We counted calls to `castFrom` separately from invocations of its returned function. The latter are excluded from the declaration counts. We attributed 6,279 call expressions to 148 entries in 399 files. For example local `make` resolved in 27 files and timed `make` in five. `resolved_calls` and `resolved_files` describe this static pass. The example column points to the corresponding source file. Inlining, identity externals, callbacks passed as values, shadowing and aliases across files limit attribution. A zero is inconclusive. The family assignments are editorial groupings. Only the repeated-name comparison is exhaustive over name pairs.

## What can disappear from the first lesson?

At `8577e6b7` we screened the [266 declarations](encounter-api-meanings.csv) against the [earlier removal trials](encounter-experiments.md#removal-trials). Counting names overstates the choice a new author faces. The historical audit assigned 35 entries to implementation use, two to tests and one to a sibling experiment. Of the 30 final names absent from current encounter source tokens, 27 were implementation entries. The others were `actorOf`, `latestMarker` and `Instanced.markerDecision`. The first two have observation tests. The sibling trial used the last to separate simultaneous marker instances. None of the 30 is a demonstrated free deletion.

We tried removing two names with the same calculation in different contexts, then tried collapsing two names that register an encounter. These targeted builds test the strongest naming overlaps. They do not put an upper bound on all possible removals.

### The same calculation can require two signatures

In separate temporary builds, we removed `EffectReminder.isTarget` in favor of `isEffectTarget` and `EffectReminder.beforeExpiry` in favor of the outer `beforeExpiry`. Both failed inside [bindPersonal](../src/content/EncounterDefinition.res). The first conflicted with the active-effect guard and the second with the delay. The rule's condition, delay and guard must agree on a context carrying state. The outer helpers take a smaller record. The recipient comparison already delegates to the outer function. Both deadline functions already use `ReactionTiming.remaining`. Keep the signatures until a change to context typing pays for itself.

### Does a registration called casts contain only casts?

We captured the definitions passed to [EncounterCompiler.create](../src/content/EncounterCompiler.res) by all 201 `*Encounter.res` modules, with 201 distinct IDs. The table groups entry points by source spelling and examines the top-level triggers before compilation. A grouped trigger counts as a separate kind. The table does not count predicted timeline cues as cast starts.

| Registration                 | Only StartsUsing | StartsUsing plus other kinds | Other kinds only | No triggers | Total |
| ---------------------------- | ---------------: | ---------------------------: | ---------------: | ----------: | ----: |
| `casts`                      |               18 |                           19 |                0 |           0 |    37 |
| Direct `define`              |                4 |                          114 |                2 |           0 |   120 |
| `timeline`                   |                0 |                            0 |                0 |           4 |     4 |
| Encounter-specific factories |                6 |                           33 |                1 |           0 |    40 |

[Starcrier](../src/content/encounters/07-dt/hunts/starcrier/StarcrierEncounter.res) fits the name. [Mousse Princess](../src/content/encounters/06-ew/hunts/mousse-princess/MoussePrincessEncounter.res) already registers status gains through the same function. The body of `casts` simply supplies a zone and triggers to `define`. A new marker or status rule can stay in that list. The similarly named `boss.casts` creates a table of meanings and has no registration responsibility.

We replaced all 37 uses of the free function and four timeline registrations with `define`, then removed both helpers. The project built. We compared the 201 serialized definitions with functions represented by their source text. Of these, 192 matched exactly and nine matched after normalizing indentation following newlines. This comparison cannot inspect closed-over values. We also applied the earlier hunt, Sobat and reader changes from `b49de8b6..c944dbfa` together with this migration. The combined draft touched 48 source files and passed 6,779 content tests with 40 skipped. All edits were restored.

### What changes for the author?

Count distinct audited names visible in the smallest raidwide example, including registration. Leave out local variables, record labels, constructors and identifiers. Then inspect what that count hides.

| Task                                      | Audited names visible                   | Count |
| ----------------------------------------- | --------------------------------------- | ----: |
| Copy Starcrier with just its Aero warning | `castFrom`, `casts`, `callout`, `info`  |     4 |
| Register that same warning with `define`  | `castFrom`, `define`, `callout`, `info` |     4 |
| Add a raidwide to the existing R5S boss   | `enemy.cast`, `bigAoe`                  |     2 |

The first two forms still require the same boss, zone, cast, rule ID and message. The second exposes `Zone` and the `triggers` field. The third assumes an existing boss and registration. With a copied Aero line and unchanged wording, the only author edits inside the line are the rule and ability IDs. No new helper is required. These counts describe the examples, not a measured learning time.

**Decision.** Two audited entry points remain strong removal candidates. Move the two `onCastResult` callers to their shared hunt policy and use `boss.decideCast` for the two `RaidTrigger.onCast` decisions in R12S Sobat. Share the reader implementation behind `consumeOnCast` while retaining its name. The two registration helpers are mechanically removable, but shifting 41 registrations buys no reduction in names for the first warning. Keep them under the freeze. Explain `casts` where someone first adds a non-cast rule. Keep [the single import](encounter-experiments.md#how-much-of-the-api-must-an-author-see-first) and separate editing a warning from creating an encounter in the guide.

## Where to spend effort

- **First priority.** Teach how to retain the matched event, audience, timing and output when expanding a warning. These can change even though the guide still describes the same attack. The output mismatch above merits a separate type-safety experiment if the freeze is lifted.
- **For a known memory requirement.** Pick an example that already has the right owner. A cast table can outlive its preview. A mechanic can keep its collectors when introducing a timed reaction. A new timer or a different unit of evidence requires a gameplay decision even with perfect syntax.
- **Leave working short rules alone.** A scan of 499 ReScript files under `src/content/encounters` found 1,295 unqualified call sites across 230 files for `casts`, `castFrom` and the seven free `on…` forms in the table. We counted names followed by an opening parenthesis after stripping comments and strings, excluding member calls. This measures exposure. It does not count required migrations or resolve aliases.

## Inventory and limits

The [earlier inventory](encounter-api-audit.csv) lists 266 declarations in 11 modules. Their defining files were unchanged between `b49de8b6` and `3bda0b79`. We added the eight top-level functions in [HuntCasts](../src/content/encounters/HuntCasts.res) because the copy exercise depends on them. This covers that shared surface, including implementation helpers. It excludes fight-local wrappers and does not enumerate every possible future edit.

Each of the 274 entries appears once below, grouped by a concrete next requirement. Different rows deliberately ask different questions. The counts describe the inventory. Only the eleven-form probe holds the edit constant. The rest are source-based judgments unless a replay is identified above. The temporary implementations were restored. No novice timing or live game test was performed.

Names without a module belong to `EncounterDefinition`. `enemy` and `castSource` denote record methods. Authors access `MechanicInput` and `MechanicHandler` through `Mechanic`, and `MechanicMachine` through `Mechanic.Timed`.

### Change the declaration (23)

- `casts`. First encounter field. Move the trigger array into `define` with an initializer or use the hunt wrapper when the caster owns the attempt.
- `castFrom`, `HuntCasts.from`. First state write. Retain the source name. Use `boss.cast` for a named boss or a binding for a richer matcher. Preserve the in-combat condition of `HuntCasts.from`.
- `onCast`, `onActionEffect`, `onActionExecution`, `onGainsEffect`, `onLosesEffect`, `onTether`, `onHeadMarker`. First state write on the same rule. Carry the selector and conditions into the corresponding binding. See the probe above for the output conversion.
- `enemy.execute`, `enemy.hit`, `HuntCasts.actionFrom`. First state write on execution or effect. Preserve the event kind, target filtering and any combat gate. Use a decision or binding for that event.
- `RaidTrigger.onCast`. First encounter write. This raid callback returns guidance only. Move the cast to a stateful rule and translate its timing.
- `castPairWithReminder`. A third mutually cancelling choice exceeds the two-choice helper. Keep IDs and reminder timing together when expressing the cancellation rules.
- `observeActor`, `bindMemoryObserver`, `bindMarkerObserver`, `bindCombatantObserver`, `RaidCollector.onMemoryAdd`, `RaidCollector.onGain`. A collector must now also decide what to announce in the same handler. Use the corresponding event binding. A separate reader can leave the collector intact.
- `MechanicInput.consumeOnCast`. A cast read needs an explicit consumption policy. Use `Mechanic.rule` and carry over the source and observation. Account for the different decision result.
- `MechanicHandler.make`. Typed timer messages now drive the mechanic. Move to `Mechanic.Timed.make`. Keep compatible handlers as collectors and write the message reaction.

### Extend the declaration in place (97)

- `define`, `HuntCasts.encounter`. Add initial state. Preserve existing fixed triggers. Check who resets the attempt.
- `enemy.cast`. Add a condition or a state update while retaining the fixed call. A computed answer can instead use `decideCast`.
- `enemy.casts`, `enemy`. Add another ID or attack. The source stays in one place.
- `castSource.on`. Switch from collection to a decision or a delayed decision within the same mapped declaration.
- `enemy.decideCast`, `enemy.decideExecution`, `onCastResult`, `EffectReminder.personalDecision`, `EffectReminder.forPlayer`. Return a changed state with the decision. Retain the selector and timing.
- `EffectReminder.personal`. Add an update to the personal reminder. A computed answer can use `personalDecision`.
- Extend the event record with a condition or state transition. Preserve optional versus mandatory results, instance identity and position requests where applicable.
  - `bindEffectDecision`, `bindEffect`, `bindEffectTargets`, `bindCountedEffect`, `bindAbility`, `bindAbilityDecision`, `bindExecutionDecision`, `bindSourceCast`
  - `bindActorControl`, `bindExtraControl`, `bindExtraControlDecision`, `bindExecution`, `bindExecutionSources`, `bindAbilitySources`, `bindAbilitySourcesDecision`, `bindPositionCastDecision`
  - `bindPositionExecutionDecision`, `bindPositionCastSourcesDecision`, `bindPositionCast`, `bindPositionExecution`, `bindEffectPositionDecision`, `bindEffectPosition`, `bindCountedPosition`, `bindExtraPosition`
  - `bindYell`, `bindMotion`, `bindMemory`, `bindCastExtraDecision`, `bindCastExtra`, `bindPositionCastExtra`, `bindPositionTetherDecision`, `bindPositionTether`
  - `bindTetherDecision`, `bindTether`, `bindTetherSourcesDecision`, `bindTetherSources`, `bindMapEffect`, `bindNameToggle`, `bindMarker`, `bindPositionMarkerDecision`
  - `bindPositionMarker`, `bindMarkerDecision`, `Instanced.ability`, `Instanced.abilityDecision`, `Instanced.execution`, `Instanced.executionDecision`, `Instanced.effect`, `Instanced.effectDecision`
  - `Instanced.tetherDecision`, `bindCombatant`, `bindCombatantDecision`, `bindCombatantName`, `bindSystemLog`, `bindBattleTalk`
- `bindSetPosition`. Change the existing position decision to return state.
- `bindEventGroup`, `bindMatchedEventGroup`, `observeCastAndExecution`. Add an event to a group or specify a distinct execution ID for a paired observation.
- `bindInstancedExtraControl`. Change the instance condition while retaining the capture and execution callbacks.
- `bindTimelineCue`. Change the cue lead or condition. Use a combat event when the answer needs live evidence absent from the cue.
- `MechanicInput.at`, `MechanicInput.rule`, `MechanicInput.onEach`, `MechanicInput.onTargets`. Adjust a deadline, consumption, access or wave timing using the corresponding parameter. The four callbacks expose different evidence.
- `MechanicInput.on`, `MechanicInput.onEffectLoss`. Choose the terminal operation after the observation. The input remains intact.
- `MechanicHandler.cast`, `MechanicHandler.hit`, `MechanicHandler.castExtra`, `MechanicHandler.hitExtra`, `MechanicHandler.system`, `MechanicHandler.tether`, `MechanicHandler.marker`, `MechanicHandler.gain`, `MechanicHandler.loss`, `MechanicHandler.countedGain`, `MechanicHandler.executionSources`, `MechanicHandler.execution`. Add a local collector or decision to an existing event handler. Keep local state with its mechanic.
- `MechanicMachine.cast`, `MechanicMachine.execution`, `MechanicMachine.gain`, `MechanicMachine.system`, `MechanicMachine.onCast`, `MechanicMachine.make`. Add a message case in the reaction or another listener. Preserve the existing timer owner.
- `DungeonArena.opening`. Change the reset state at room opening.

### Keep the input and compose another operation (19)

- `bindCapturedExecution`, `MechanicHandler.resetOnExecution`, `MechanicMachine.withTimers`. Add capture, a reset handler or timer commands to an existing rule or decision.
- `MechanicInput.player`, `MechanicInput.actorOf`, `MechanicInput.pair`, `MechanicInput.optional`, `MechanicInput.personalEffect`, `MechanicInput.effectOn`, `MechanicInput.byTarget`, `MechanicInput.partnerOf`, `MechanicInput.castTargets`, `MechanicInput.latestExecution`, `MechanicInput.latestMarker`, `MechanicInput.sequence`, `MechanicInput.windowStart.read`. Combine observations or read another fact. A sequence preserves order. A target set answers membership.
- `MechanicInput.windowRule.consume`, `MechanicInput.windowRule.oncePerPhase`. Change the terminal call for a phase limit. Supply phase identity and cancellation while retaining the window.
- `DungeonArena.boundary`. Use `opening` when a room boundary also resets state. Keep the room selector.

### Supporting values and functions (99)

- Reusable selectors, responses, timing, reset and output values. Check compatibility with the receiving field when moving them.
  - `asCastMatch`, `combatReset`, `actorControlReset`, `explicitAlert`, `dynamicAlert`, `info`, `alarm`, `staticAlert`
  - `calloutFields`, `authoredAlert`, `tankCleaveCue`, `castAlert`, `callout`, `silentAlert`, `withValues`, `aoe`
  - `spread`, `tankBuster`, `tankBusterSwap`, `stack`, `tankCleave`, `getBehind`, `timeline`, `missingPosition`
  - `announce`, `responseDecision`, `asResponse`, `warningRule`, `beforeCastEnds`, `isTarget`, `classifyTarget`, `canCleanse`
  - `cleanseTarget`, `isEffectTarget`, `beforeExpiry`, `EffectReminder.isTarget`, `EffectReminder.beforeExpiry`, `EffectReminder.hasActiveEffect`, `EffectReminder.identity`, `EffectReminder.recipient`
  - `EffectReminder.isActive`, `EffectReminder.replaceOnRefresh`, `systemLogReset`, `matchAbility`, `matchCounts`, `matchLocations`, `matchFlags`, `matchMarkers`
  - `matchTethers`, `matchEffects`, `castSource.match`, `castSource.sameIdExecution`, `castSource.decode`, `enemy.name`, `goLeft`, `goRight`
  - `interrupt`, `rightThenLeft`, `leftThenRight`, `stopMoving`, `stopEverything`, `sharedTankBuster`, `knockback`, `knockbackOn`
  - `moveAway`, `lookAwayFromSource`, `interruptOrOut`, `breakLineOfSight`, `stun`, `stunOrInterrupt`, `bigAoe`, `awayFrom`
  - `MechanicInput.outcome`, `MechanicInput.show`
- Reducers, evidence, lookup tables and identity functions used by other declarations.
  - `RaidCollector.update`, `ActionTargets.start`, `ActionTargets.read`, `ActionTargets.observe`, `ActionTargets.includes`, `ActionTargets.complete`, `ActionTargets.register`, `ActionTargets.collect`
  - `ActionTargets.hasHit`, `ActionTargets.completePlayers`, `MatchTable.table.keys`, `MatchTable.table.get`, `MatchTable.table.require`, `NumberedHits.record`, `NumberedHits.claimPersonal`, `CriterionActions.pick`
  - `CriterionActions.actionTable`, `DungeonArena.openingId`, `DungeonArena.cancelOnOpening`, `DungeonArena.openingMatch`, `HuntCasts.collectTriple`, `HuntCasts.identifyCaster`, `HuntCasts.identifyYellOrCaster`, `HuntCasts.identifyActionSource`
  - `HuntCasts.identifyCastOrEffectSource`

### Internal in the earlier inventory (35)

- Internal in the reference inventory. Excluded from author choices.
  - `logCombatReset`, `controlReset`, `compilerInput`, `resolvedCue`, `sharedResponse`, `castResponse`, `withSpeech`, `assignValues`
  - `hasEvaluator`, `outputAlert`, `fixedWarningRule`, `castDelay`, `CastActionGroup.bind`, `bindExecutionWarning`, `asTargetWarning`, `addCapture`
  - `EffectReminder.delay`, `EffectReminder.bindPersonal`, `logSystemReset`, `timelineTrigger`, `scheduleDecision`, `MechanicInput.latest`, `MechanicInput.react`, `MechanicHandler.attach`
  - `MechanicHandler.attachShared`, `MechanicHandler.handler`, `MechanicHandler.shared`, `MechanicMachine.attach`, `MechanicMachine.bind`, `MechanicMachine.listen`, `MatchTable.fieldName`, `MatchTable.eventKind`
  - `MatchTable.build`, `MatchTable.buildEffects`, `DungeonArena.onOpening`

### No caller in the earlier inventory (1)

- `Instanced.markerDecision`. No local caller in the reference inventory. No migration inferred.
