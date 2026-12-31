# Can the next callback leave the previous one alone?

Following the [author choice audit](encounter-api-choices.md), we tried three approaches in scratch builds of `d2d897e3`. **Keep the input contract of the rule stable. Let each gameplay function ask for individual values.** This lets an author add collection and delivery without revisiting a correct condition. Giving every callback an unconstrained record also permitted several mistakes that the compiler had previously caught.

## What an author would write

Consider a personal gain. Check the recipient, remember the duration and consult the stored value at delivery. This is a compiler probe with a one-field example state. The gain helper below exists only in the prototype.

```rescript
type state = {remaining: float}
let collect = durationMs => {remaining: durationMs}
let decide = (state: state) => state.remaining > 0.0 ? announce("move") : {}

let rule = EffectReminder.gain({
  id: "one",
  match: {effectId: One("E22")},
  condition: EffectReminder.isTarget,
  updateState: ({event}) => collect(event.durationMs),
  postRun: ({state}) => decide(state),
})
```

We compiled the condition alone, then added either callback, then both. Each version compiled without editing the preceding lines. The engine still passes a context to the inline functions. Only the duration crosses into collect. Only state crosses into decide. A function can be tested without constructing an event or world. This is independence of the gameplay functions, not field-level access control for the inline callbacks.

A working version with the current API uses `bindEffect` with `eventKind: GainsEffect` and the same three callback lines. To tie the state read by the context to the state returned by a callback, annotate the record once as `effectRule<EffectReminder.context<state>, state>`. That annotation still allows LosesEffect. The prototype fixes the event kind as well.

## Why the original signatures interfere

[EncounterDefinition.binding](../src/content/EncounterDefinition.res) uses one context parameter for condition, timing, task key, updateState, guard, resolve and postRun. Different named records do not unify merely because both contain a target ID. In the original compiler probe, a minimal isTarget condition compiled alone. Adding a named gain collector or a state-only decision failed even though the engine supplies both fields.

The [session callbacks](../src/engine/session/RuleCallbacks.res) already separate the moments. Admission checks the condition against receipt evidence. An accepted update produces state before capture and scheduling. At delivery the task carries the original event, while the engine supplies current state and world to guard and postRun. The user-visible question is which fact to read at each moment. No new scheduling stage or extra state copy was needed.

## What the experiments established

### A. Independent type parameters

We split condition, updateState and postRun at the ability, execution, marker, tether and effect binding families, including the enemy cast condition and update. A second pass also separated guard, delay, suppression and task key. We left other binding families and Mechanic handlers outside this trial.

The first split needed an explicit postRun context in Nymeia. The wider split also needed an event annotation in Arch Aethereater's suppression and a concrete delay type for R2S's shared merge warning. These callbacks had relied on inference from a neighbor. With those repairs all 22 direct effect predicates could use isTarget. Six predicates composed with other checks were left alone.

The split accepted an action execution condition reading a nonexistent recipient, a gain decision reading castTimeMs and a decision expecting stacks after a collector returned remaining. It still rejected conflicting state **outputs**. A type parameter for the record a function requests says nothing about whether the runtime supplies that record. Even the successful test suite did not expose these invalid declarations. Reject the unrestricted split.

### B. Existing status context plus small functions

Using EffectReminder.isTarget for all 22 direct predicates worked with the current engine after adjusting six consumers. Four inline handlers could drop explicit targetedEffectContext annotations. In P2S Channeling Flow and R5S Wavelength Beta, the decision helper only needed durationMs. Passing that value instead of an entire record removed the dependency. Nymeia already calls useSpinner(state, world) this way.

This is the lowest-cost approach for existing rules. There is still a hole. The generic context's state parameter can differ from the state returned by updateState. Both can be internally consistent in isolation. An explicit rule annotation closed that hole in the probe.

### C. A gain-specific binding

The prototype added a 39-line typed record and forwarding function inside EffectReminder. It fixes GainsEffect, uses the existing reminder context and ties its state to the update and decision results. It neither installs a default guard nor changes replacement behavior. It handled 19 direct bindEffect records in 13 modules. The remaining three predicate sites were two Yilan short calls and Arch Aethereater's spread of an existing warning rule. They use the existing declarations.

| Compiler probe                                               | Unrestricted split | Existing reminder predicate | Explicit rule annotation | Gain prototype |
| ------------------------------------------------------------ | ------------------ | --------------------------- | ------------------------ | -------------- |
| Add collection and decision without revisiting the predicate | Accept             | Accept                      | Accept                   | Accept         |
| Read castTimeMs on a gain                                    | Accept             | Reject                      | Reject                   | Reject         |
| Read stacks when the collector returns remaining             | Accept             | Accept                      | Reject                   | Reject         |
| Return incompatible state types from the two callbacks       | Reject             | Reject                      | Reject                   | Reject         |
| Change the gain to loss while reading duration               | Not tested         | Accept                      | Accept                   | Reject         |

The split used independently annotated callback records. The other variants used the inline projections shown above. The loss probe changed the event kind on the generic record or tried to supply one to the gain-only helper. These are declaration checks. The prototype does not prove the encounter's initial state has the same type across unrelated rules.

The gain prototype covers a subset of the existing fields and status data. Its reminder context lacks count, and the forwarding record does not include response or resolve. It adds another entry point next to existing personal reminders. Keep it experimental until a second event family demonstrates that the same safety can be obtained without duplicating the entire field list.

## Verification

All three final variants matched the baseline's 4,653 expanded log registrations and round metadata across 201 definitions. The snapshot replaces functions with placeholders. The unrestricted split passed 6,377 encounter and content tests with 40 upstream checks skipped. The existing API variant passed all 5,093 encounter tests. The gain prototype passed all 6,417 tests in 268 files, including the 40 upstream comparisons against the attributed cactbot revision `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`. These are synthetic and upstream source comparisons. Live game input and the Windows host were not exercised.

See [where the engine repeats event knowledge](encounter-event-knowledge.md) for the producer and registration audit behind the next experiment.

## Follow-up at 3ba40150 — direct reads versus typed projections

The [external comparison](encounter-external-systems.md) suggested comparing two ways to consume a known event. The letters below refer to that follow-up. Both variants build on the earlier gain-specific trial. Neither uses the unrestricted context split.

**Prefer direct reads for ordinary rules.** Keep a named reader when it expresses a repeated game question. Both variants let us add collection and delivery without touching the original condition. Explicit projections did not reject any additional invalid declaration in these probes.

### What changed for the author

In the [executable comparison](experiments/CallbackComparison_test.res), six registration functions fix the event input and share a single adapter to the existing bindings. Five are used during replay. Loss is used as a compiler control. The adapter forwards a subset of rule options once. It does not implement the full public API.

A uses ordinary callbacks. The inline callback can see the supplied context. Each gameplay function only gets the arguments passed to it.

```rescript
gain("personal", "E22", {
  condition: ({world, event}) => world.player.matches(event.targetId),
  updateState: ({state, event}) => remember(state, event.durationMs),
  postRun: ({state}) => personal(state),
})
```

B composes typed readers independently for each callback. The engine still invokes a single callback with the same context at the same stage. The readers are ordinary functions, without reflection or a new scheduler.

```rescript
gain("personal", "E22", {
  condition: mine,
  updateState: two(state, duration, remember),
  postRun: one(state, personal),
})
```

B added nine named readers and three functions to apply one, two or three inputs. Adding current tank status to a delayed decision turned `two(state, duration, refreshed)` into `three(state, duration, tank, refreshed)`. In A the author adds world to destructuring and passes `world.player.isTank`. Both edits stay in the decision. B saves repetition for a reader like mine, but A can also pass mine directly. The arity cost belongs to this implementation of B. It is not a general property of typed extraction.

### Replay evidence

Both variants went through EncounterCompiler, EncounterDriver and the same synthetic log sequence. We compared ordered rule traces and alert keys with deadlines, checked queue contents at intermediate frames and required zero content failures. All 18 trace entries agreed. Ten alerts per variant matched independent expectations.

| Probe                          | Observable result                                                                                                                                                                                                                                                                                                                                               |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Cast                           | A 1,500 ms cast produced the immediate cast call at 2 ms. Keep existing boss shorthand for a static warning.                                                                                                                                                                                                                                                    |
| Personal status                | The other player's gain at 3 ms produced no call. The personal gain at 4 ms read the collected 3,000 ms duration.                                                                                                                                                                                                                                               |
| Area hit and execution         | Two targets on each of two adjacent action sequences yielded four hits and two executions. The first hit preceded its execution in each pair.                                                                                                                                                                                                                   |
| Refresh and delayed world read | A second gain replaced the 2,010 ms deadline with 4,500 ms. Tank evidence arrived at 900 ms. The decision read the refreshed duration and current role. A later player replacement closed the owner and cancelled a separate task due at 10,000 ms.                                                                                                             |
| R12S Replication Two           | Eight combatant positions and eight 0175 tethers passed through R12sGeometry.actorDirection, R12sReplicationModel.collectClone and playerClone. The decision required all eight entries and the local player's north clone. It fired at 5,008 ms. This is a focused first-pass collector with a test-only completion condition, not a port of the entire fight. |

### Compiler controls

Using the same bsc interfaces as WarningInputs_test, each variant compiled at three steps with the same personal condition (no-op decision, added update, then real decision). Each accepted gain duration and rejected all four of these edits:

- Read targetId from an execution.
- Read durationMs from a loss.
- Read castTimeMs from a gain.
- Read stacks from a state when the same rule's collector returns the remaining/collection record.

Both accepted the unrelated stacks record when the collector was removed. The generic rule ties callback state types together locally. Returning an unparameterized trigger loses the connection to the encounter initializer. Neither result proves registration helpers are implemented correctly internally. The next useful test would bind state at the mechanic owner and try a read-only rule from another owner. Keep this separate from the choice of callback syntax.

### Reproduction

The fixture is archived outside the build to avoid shipping two experimental APIs or maintaining them as engine features. From the repository root, with the destination absent, run the following in a subshell. The fixture checks runtime behavior. The compiler mutations above were separate scratch probes.

```sh
(
  set -eu
  file=tests/rescript/unit/CallbackComparison_test.res
  test ! -e "$file"
  cp docs/experiments/CallbackComparison_test.res "$file"
  trap 'rm -f "$file"; node_modules/.bin/rescript build' EXIT
  node_modules/.bin/rescript build
  node_modules/.bin/vp test run CallbackComparison
)
```

With the fixture installed, the full suite passed 7,785 tests in 351 files using the attributed cactbot checkout. No live game or Windows host run.

## Can the initializer determine every rule's local state?

**Yes. The existing Mechanic.make already checks agreement. A scoped method also lets the initializer guide inference inside the callback.** These are different benefits. The previous read-only counterexample used a free-standing trigger and the encounter's shared state. Moving a fact to a mechanic is appropriate only when the mechanic owns its lifetime.

At `b861990d`, [MechanicHandler](../src/content/MechanicHandler.res) keeps the local type on each handler up to make. An initializer returning a duration record already rejects a handler expecting a stacks record, even if the handler only reads. In a compiler probe the error appeared on the array item. When two nominal records both named a field remaining, the compiler picked the later record's integer while checking a comparison against a float. Wrapping the array in a curried function still failed.

### Give the rule an expected type before checking its body

In both trials the definition function receives an object whose local type is fixed by the initializer. Event kinds and match shapes can still differ between adjacent rules. The function runs at definition time. It neither calls the initializer nor captures mutable state. Existing make installs the finished handlers.

```rescript
withState(~id="duration", ~initial=start, m => [
  m.on(Mechanic.cast, {
    match: {abilityId: One("1234")},
    condition: ({localState}) => localState.remaining == 0.0,
    delayMs: Fixed(100.0),
    postRun: ({localState}) =>
      localState.remaining == 3000.0 ? {alerts: [authoredAlert("remembered")]} : {},
  }),
  m.on(Mechanic.gain, {
    match: {effectId: One("E22")},
    collect: ({event}: MechanicHandler.context<_, gainInput>) => {remaining: event.durationMs},
  }),
])
```

The read appears before the writer, in guide order. There is no local state annotation on either callback. The gain event annotation concerns a separate type. With a nonexistent field the compiler now points to that field.

| Trial in an isolated checkout                       | Author cost                                    | Engine cost                                                               | Result                                                                     |
| --------------------------------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| Scoped methods such as m.gain(rule)                 | One definition callback, short calls           | Restates the twelve registration signatures and reset helper on an object | All 34 groups built. 7,784 tests passed.                                   |
| One polymorphic method m.on(Mechanic.gain, rule)    | Extra on at each inline rule                   | One signature referring to the existing rule and handler types            | All 34 groups built. 7,785 tests passed including the new replay.          |
| Scoped methods with concrete event payloads as well | Existing small named event records must change | Also extracted three payload aliases for the extra and system lines       | First build reported errors in 22 modules. No replay claim for this trial. |

Both state-only migrations covered all 34 direct Mechanic.make groups in 27 encounter modules. The compact trial adapted 74 inline registrations. Three reset helpers and an externally defined checkpoint constructor remained ordinary handlers checked at the array boundary. Earlier definitions of named functions cannot gain contextual inference retroactively. Simple boss calls were untouched. The 4,653 expanded registrations and round metadata across 201 definitions matched the baseline in each successful trial. Function bodies were replaced by placeholders for that comparison. The full suites used the attributed cactbot checkout.

### What the checks establish

- Both state-only trials passed the same 42 local type probes. For each of twelve handlers a valid read compiled, a wrong read without a writer failed, and a read with a competing same-name field resolved to the initializer's type. Six additional gain probes rejected invalid preRun, collect, decision output, decision read, delay and task key callbacks.
- The replay gives two owners a field named remaining, one float and one integer. A cast reads initial state before a gain arrives. The delayed decision sees the collected duration. An execution resets only the duration owner. Alerts at 101, 110, 130 and 230 ms confirm both the reset and the other owner's retained count.
- Separate probes on the existing API rejected the wrong local type in a timed listener, a timed reducer and a shared handler's guard. The same shared guard could still request an unrelated encounter state through state. MechanicInput's history also remains its own representation. This experiment does not statically type each dynamic fact.
- An open event parameter still accepted a gain callback annotated as a cast. The concrete payload trial rejected it. For example, PairedTargetCleave reads just a target and its named targetEvent does not unify with markerInput. A migration needs to account for such consumers separately.
- The two state types need only agree. No nominal identity is generated per owner. The engine continues to isolate runtime state by ownership. A standalone trigger returned by bindEffect still has no type link to the encounter initializer.

**Decision.** Keep make for existing groups. The compact method is a useful control for new inline rules with ambiguous fields. It does not justify another public registration syntax across all encounters. If choosing named methods for authoring, first find a way to keep one signature per event. Preserve the split between encounter state and mechanic state when evaluating that change.

### Reproduce the compact trial

The [replay and scoped adapter](experiments/MechanicOwner_test.res) and [compiler checks](experiments/check-mechanic-owner.mjs) run against the unchanged engine. This reproduces the focused tests, not the temporary bulk migrations. Run from the repository root with the destination absent.

```sh
(
  set -eu
  file=tests/rescript/unit/MechanicOwner_test.res
  test ! -e "$file"
  cp docs/experiments/MechanicOwner_test.res "$file"
  trap 'rm -f "$file"; node_modules/.bin/rescript build' EXIT
  node_modules/.bin/rescript build
  node docs/experiments/check-mechanic-owner.mjs
  node_modules/.bin/vp test run MechanicOwner
)
```

## Can encounter state reach a mechanic in another file?

**Yes, if registration retains both state types until the owning array has been checked.** At `9c6900ba` the previous local experiment still accepted a shared guard reading an unrelated encounter state. This follow-up supplies that missing constraint and binds event and match together. It is an archived API experiment.

### Authoring across files

The [entry point](experiments/EncounterScope_test.res) passes a single initializer and a function that builds rules. The [replication file](experiments/ScopedReplication.res) names the encounter state once at the module boundary. Locally defined callbacks need no context annotations.

```rescript
let rules = (fight: S.scope<Fight.state>) => {
  let boss = fight.boss("Lindwurm")
  [
    boss.cast("phase", ["B4DC"], callout("phase"), ~updateState=({state}) =>
      Fight.advancePhase(state, Replication1)
    ),
    fight.mechanic(~id="replication", ~initial=Model.emptyReplication, m => [
      m.on(S.added, {
        match: {name: "Understudy"},
        condition: ({state}) => state.phase == Replication1,
        updateState: ({state}) => {...state, phase: Replication2},
      }),
      // The full fixture follows with tethers and execution.
    ]),
  ]
}
```

A simple call such as `boss.cast("cast", ["1234"], aoe())` remains valid. The declaration of boss changes. A function defined in another file needs its parameter type because ReScript checks that file independently. Passing the scope into a file is an author-visible cost.

### Where the constraint lives

| Public type in the [interface](experiments/EncounterScope.resi) | What it carries until registration                 | Representation in the [implementation](experiments/EncounterScope.res) |
| --------------------------------------------------------------- | -------------------------------------------------- | ---------------------------------------------------------------------- |
| item&lt;s&gt;                                                   | Encounter state for one member of the trigger list | Existing trigger                                                       |
| part&lt;s,l&gt;                                                 | Both encounter and local state for one handler     | Existing local handler                                                 |
| observation&lt;event,match&gt;                                  | Payload and legal selector for one observation     | Event kind string                                                      |

The interface hides all three representations. A typed item or part returned from another module must still agree with its destination. Merely checking callbacks at construction and returning an ordinary trigger would lose this constraint. No additional runtime state, identity token or event dispatch step was needed. The five boss methods reuse the original functions by reference. The scoped signatures still repeat their argument lists. The single mechanic method reuses MechanicHandler.shared and seven observation declarations. AddedCombatant exposes only an unknown payload because this probe needs its name filter alone.

### Evidence and limits

- The synthetic R12S slice used R12sState.initialState, phase advancement, R12sReplication.observeReplication, real position queries and the clone and lock collectors. The boss changed shared phase, Understudy advanced it, and eight 0175 tethers filled local memory. An execution updated the shared counter. A further 0175 arrived before delivery and became a lock. The decision required eight clones, the player's clone and one lock. A subsequent boss decision read the updated counter. The driver observed alerts at 2, 5,200 and 5,300 ms with no content failures. Alert text and timing are test controls. This does not replace the full fight, its other tether cases or its strategy solver.
- The [38 compiler probes](experiments/check-encounter-scope.mjs) cover direct and read-only callbacks, wrong writes, mismatched event fields, invalid selectors, mixed scopes and capture. All expectations held, including two deliberately permissive cases below. The previous 42 local probes also passed. With both fixtures installed the full suite passed 7,786 tests in 352 files using the attributed cactbot checkout. Live ACT and Windows were not exercised.
- Matching state types allow reuse between owners. The check rejects incompatible types and does not establish unique encounter identity. Existing unscoped triggers cannot enter the typed list directly. An unrestricted escape hatch would undo that protection. The result is still an ordinary definition after the builder returns.
- A supplied capture constrained the guard. With capture omitted, the inherited sharedRule signature still admitted a guard expecting a nonexistent snapshot field. The engine supplies empty capture in that case. Do not infer snapshot safety from the state checks.
- Only the scoped entry points were exercised. The signature omits settings, reset metadata, the casts table helper and other registration families. The previous 22-module failure with narrow event records remains a migration concern.

**Recommendation.** Keep the state constraints and the existing boss call syntax. Before adopting a second boss interface, try specializing the existing enemy type at its definition. Compare a named predicate reused by multiple events with a direct inline predicate. A migration that forces each reader to depend on the entire payload would lose one of the benefits of the earlier callback work.

### Reproduction

From the repository root, use a fresh source subdirectory so the experiment cannot overwrite existing test modules.

```sh
(
  set -eu
  dir=$(mktemp -d tests/rescript/unit/scope-XXXXXXXX)
  trap 'rm -r "$dir"; node_modules/.bin/rescript build' EXIT
  for file in EncounterScope.res EncounterScope.resi ScopedReplication.res EncounterScope_test.res MechanicOwner_test.res; do
    cp "docs/experiments/$file" "$dir/"
  done
  node_modules/.bin/rescript build
  node docs/experiments/check-encounter-scope.mjs
  node docs/experiments/check-mechanic-owner.mjs
  node_modules/.bin/vp test run EncounterScope MechanicOwner
)
```

## Can the existing enemy carry encounter state?

**Yes. Keep the five direct methods on one enemy type and let the encounter bind shared cast tables.** This is a design recommendation from two isolated builds of `aa1faf75`. The production API remains unchanged. The [replayable patch](experiments/typed-enemy.patch) contains the second build's changes, including caller migrations, compiler checks and the Zoraal Ja replay.

### What the author writes

```rescript
let boss = fight.boss("Zoraal Ja")
[
  fight.on(ZoraalJaCircuit.sides, "side", Collect((state, side) =>
    {...state, halfCircuitSide: Null.make(side)}
  )),
  boss.decideCast("read", ["93A0"], ({state}) =>
    state.halfCircuitSide->Null.toOption == Some(Right) ? announce("right") : {}
  ),
]
```

A direct `boss.cast("cast", ["1234"], aoe())` is unchanged. The new `enemy<'s, 'output>` replaces the extra boss interface in both EncounterScope files. The existing enemy constructor implementation supplies cast, hit, execute, decideCast and decideExecution directly. A scoped caller gets `enemy<'s, item<'s>>`. The interface still hides the representation of item. The output parameter lets the old compiler receive a trigger while the builder can reject a rule of the wrong state type. No extra wrapper calls were added to the five methods.

A generic constructor alone failed on a module-level boss used only for tables. ReScript could not generalize its unused state variable. The trial defaulted standalone enemy to unit and used enemyFor(initialState, name) for nine stateful boss declarations outside the builder. This argument is only a type witness. It never initializes or resets the fight. Only the scoped builder connects the resulting list to the actual initializer. A legacy trigger can still be moved to the wrong encounter.

### Where does a mapped cast belong?

| Decision                           | A. Bind at table creation                                  | B. Bind at registration                                                  |
| ---------------------------------- | ---------------------------------------------------------- | ------------------------------------------------------------------------ |
| Type of the table                  | Carries decoded value, state and result types              | Original castSource with decoded value alone                             |
| Author writes                      | table.on(id, action)                                       | fight.on(table, id, action) inside the builder                           |
| Zoraal Ja normal and extreme       | Needed a table factory specialized for each state          | Both keep the existing table                                             |
| Cost outside encounter definitions | Extra parameters propagated into readers and timed helpers | The new method lives on the scope. Ordinary table readers were unchanged |
| Affected encounter modules         | 12                                                         | 10                                                                       |
| Full suite with fixtures           | 7,785 tests in 351 files                                   | 7,786 tests in 351 files, including one more replay                      |

In B, calling table.on directly still produces a legacy trigger. The scoped list rejects it. The new replay passed the same 936B and 936C lines through the very same ZoraalJaCircuit.sides table twice. One owner counted left casts. A second owner used the extreme initializer and remembered the last side. The following 93A0 decision saw one left in the first run and right in the second. These are synthetic checks, not proposed new warnings. Both builds also ran the earlier cross-module R12S replication fixture. Expanded registration metadata matched the baseline for all 4,653 rows across 201 definitions in each build. This comparison erases functions.

### Price of a precise callback context

- An existing state-only named function such as Lala's resolveBlight needed a cast context alias. Inline destructuring can infer the same fields. The receiving parameter of an independently compiled function cannot benefit from that inference.
- FruFrost used one condition in both scoped-style casts and older registrations. Extracting the check on state and mechanic preserved one gameplay decision. Each registration passed its own state. The original small function can still serve legacy callers.
- Direct `~condition=isTarget` failed for both cast and hit. The named targetContext is a distinct ReScript record. Both compiled with `~condition=({world, event}) => isTarget({world, event: {targetId: event.targetId}})`. This visibly worsens authoring. The isolated build adapted the existing positive warning fixture too, so passing tests do not establish source compatibility.
- In R12S, two execution callbacks had used Fight.world. For the doorboss the actual WorldState.queries contract required role(None) and a tank check, preserving the unknown-role branch. The mana callback only needed state. Requiring the wider world type there offered no gameplay benefit.

A passed the previous 38 compiler controls. B passed 45 including the seven mapped-table and target-condition probes. These retain the earlier permissive capture case. The scoped path covers the trial API, not every legacy trigger factory. No live ACT or Windows run.

**Next design test.** Keep B's table boundary. Before exposing this interface, compare a named target predicate with field-level adapters at cast, hit and gain sites. Count edits to working predicates and their callers. Do not reintroduce unconstrained callback types to make the adapters disappear.

### Reproduce B in isolation

Run from the repository root with installed dependencies. The scratch directory is retained for inspection. The full suite uses the previously attributed cactbot checkout when available. The patch expects the prior scoped experiment copied into the test tree.

```sh
(
  set -eu
  root=$PWD
  mkdir -p .cache
  trial=$(mktemp -d "$root/.cache/typed-enemy-XXXXXXXX")
  echo "$trial"
  git archive aa1faf75 | tar -x -C "$trial"
  ln -s "$root/node_modules" "$trial/node_modules"
  cd "$trial"
  for file in EncounterScope.res EncounterScope.resi ScopedReplication.res EncounterScope_test.res; do
    cp "docs/experiments/$file" tests/rescript/unit/
  done
  patch -s -p1 < "$root/docs/experiments/typed-enemy.patch"
  node_modules/.bin/rescript build
  node docs/experiments/check-encounter-scope.mjs
  node_modules/.bin/vp test run EncounterScope
)
```

## Can sides.on stay local without making readers know the state?

**Keep sides.on. Give registration the type of the owning boss, and leave the registration field polymorphic for readers.** The previous recommendation for fight.on prioritized sharing a bound table between difficulties. The normal and extreme fights can each own a table. Sharing a few input values, when useful, does not require sharing a registration method.

### One declaration, two uses

The [follow-up patch](experiments/cast-source-readers.patch) removes fight.on from the scoped experiment. The author keeps the existing forms. For example, R5S can register flip.on and pass the very same flip into Mechanic.onEach as its latest assignment. The reader has no reason to call flip.on.

```rescript
type castSource<'value, 'on> = {
  match: castMatch,
  sameIdExecution: executionMatch,
  decode: string => 'value,
  on: 'on,
}
```

At construction, boss.casts fixes the second parameter to a function taking an ID and a mapped action for the boss's state, returning the boss's output type. A reader such as latest accepts any second parameter and returns only the observed value type. Two tables supplied to onEach can even have different registration types. There is still one extra type parameter on castSource and castRule. The state and output types do not appear separately in the reader contracts. The actual table still carries the closure.

This is stronger than a naming convention. In the observation replay, the registration used directions.on while the read inputs received the same match and decoder with **unit** in place of the function. The immediate, delayed and impact reads retained their expected single-use and repeated behavior.

### Cost of making the boundary visible

| Trial                                      | Reader signature                                  | Effect on authors                                                            |
| ------------------------------------------ | ------------------------------------------------- | ---------------------------------------------------------------------------- |
| Bind the entire table to state and output  | Both parameters propagated in the earlier A trial | Familiar calls, extra coupling in helper types                               |
| Abstract over the on field                 | One unexamined parameter                          | Existing reader calls unchanged                                              |
| Separate read-only record under table.read | Original one-parameter castSource                 | 30 added .read selections in 19 encounter files, plus 55 in three test files |

Both new implementations built and passed 7,786 tests in 351 files with the attributed cactbot checkout. Both retained the baseline's 4,653 expanded log registrations and round metadata across 201 definitions. The explicit view keeps the registration function out of readers entirely. The extra author edits bought no observed behavior change. The 30 and 55 counts describe that concrete migration, not a lower bound for every possible API.

### Normal and extreme Zoraal Ja

The archived version puts 936B → Left and 936C → Right next to each fight's half-circuit rules. Normal samples the side, while extreme stores it in encounter state. The only encounter modules changed relative to the previous B build are the two difficulties and their former shared declaration. Existing types and message selection remain shared.

A second trial moved just the two pairs into a constant in ZoraalJaCircuit. Both fights still called casts independently. It produced identical registration metadata and passed the 77 focused tests in four files. The scoped replay also builds two tables from one list, counts left casts in one state and remembers the last side in the other. Both strategies work. Prefer local entries when each file should explain its own fight. Share a constant when a correction should deliberately affect both.

### Verification and limits

The archived variant passed 48 compiler controls including wrong shared state in Collect, Decide and DecideAfter. The state check on registration depends on the boss's type. The previous limits on legacy triggers, named target predicates and unbound snapshots still apply. This trial did not migrate the production engine or exercise live ACT.

To reproduce, follow the previous isolated build instructions. After applying typed-enemy.patch and before compiling, apply the incremental patch from the current checkout:

```sh
patch -s -p1 < "$root/docs/experiments/cast-source-readers.patch"
```

Run the compiler controls as above. For the focused replays run `node_modules/.bin/vp test run Observation_test ZoraalJa EncounterScope`. The patch was reapplied to a fresh copy and all 14 affected files matched the tested sources byte for byte.

## Can one named condition keep the full event type?

**Yes for the scoped API. Keep the implementation experimental.** A writer can use one predicate for a personal cast, an individual hit, a gain, a loss and a tether. The writer can also combine it with a fight-specific check without reconstructing the event.

```res
let isTarget = Condition.isTarget

boss.hit("personal", ["1235"], aoe(), ~condition=isTarget)
```

Inside a gain rule the same name works alongside all three inferred inputs.

```res
condition: c =>
  isTarget(c) && c.state.active && c.localState.seen == 0 && c.event.durationMs == 3000.0,
```

The alias matters. The old EncounterDefinition.isTarget accepts a nominal targetContext with a narrow event. ReScript does not implicitly project a full cast into that record. A named function with the old signature still needs an explicit projection. Keep ordinary functions that take a player ID or a duration as they are and pass the relevant field from an inline condition.

### What the engine pays

Both trials give the condition its own input type. The observation fixes the event and match types and indicates whether a target ID is available. The predicate requires a string in that last slot. ActionExecution and AddedCombatant supply unit, so neither accepts the predicate. An individual hit and a whole action execution answer different questions even if an action happens to hit only one player.

- The first trial supplied a typed reader such as `e => e.targetId` at each targeted observation. The compiler checked the field, but each condition evaluation built another record.
- The [archived trial](experiments/target-conditions.patch) copies the ID into the existing callback context at admission and delivery. It avoids the extra record but duplicates a field already on the event and trusts the observation declarations to agree with the wire format. Boss callbacks also acquire an opaque local state field. No throughput comparison was made.

I would keep the direct author syntax as a design test. A single reusable predicate gives little reason to duplicate more event fields throughout the engine. In particular, keep the target check separate from choosing the hit index. An omitted index must let the predicate inspect every hit. The production fix in `871edc31` covers a player hit second and is included in the patch for the older base.

### Verification

Use the isolated build procedure above with `git archive 5feedc2b`. After copying the scope files, apply typed-enemy.patch, cast-source-readers.patch and target-conditions.patch in order from the current checkout. All nine files changed by the last patch matched the tested sources byte for byte after reapplication.

The compiler accepted 29 controls and rejected 31, including the old narrow function passed directly, a target check on boss.execute and the two untargeted observations. This covers scoped entry points. Legacy generic registration still has its earlier limits.

The replay sends all five events to someone else first and then to the player. Only the second sequence emits alerts. The gain requires a zero count before collection, so the replay also catches an earlier rejected gain incrementing local state. Registration metadata matched the previous trial for 4,653 log rules in 201 definitions, with callback bodies excluded.

The isolated suite passed 7,787 tests in 351 files. Production passed 7,785 tests in 350 files after the index fix. These runs did not exercise live ACT.

## Can isTarget read the original event directly?

**Yes. Of the three implementations, prefer the direct read for the scoped experiment.** The [incremental patch](experiments/direct-target.patch) restores LogInput, RuleTask and RuleCallbacks to the versions before the recipient trial. The same writer examples and replay run unchanged, including the local alias for Condition.isTarget. The emitted predicate is as small as the old one:

```js
function isTarget$2(c) {
  return c.world.player.matches(c.event.targetId);
}
```

No recipient value travels through admission or delivery. No adapter constructs a condition record. This is a statement about generated code, not a timing result.

### Where the type guarantee ends

For an individual rule, ReScript already checks `(c.event :> targetEvent)` against its concrete event type. This is the simplest option for a one-off check. A named predicate shared by several nominal record types needs a common view. ReScript did not infer that coercion when passing the narrow predicate directly.

The trial uses a phantom marker on the condition input. Only targeted descriptors expose the marker through the scoped interface. One ReScript `@get` binding reads the existing event as targetEvent. The compiler trusts that binding. A writer gets a type error on an unsupported observation, but the compiler cannot prove the descriptor author told the truth. In particular, a free-standing record or an unrestricted legacy callback does not carry the same guarantee.

We tested that distinction by deliberately marking ActionExecution as targeted in both scope files. The build succeeded and the negative registration probe caught the mistake because the invalid rule now compiled. After reverting the mutation, nine additional probes checked the concrete event views independently of the marker. Seven admit the projection (two boss methods and five observations), while execution and added combatant reject it. These checks cover the current set, not future descriptors automatically.

Keep this boundary small. A second field needed only by a particular fight can stay on its concrete event. Generalizing the marker to every available field would make the descriptors a second event schema.

### Reproduction

Follow the previous trial from `5feedc2b`, applying `direct-target.patch` immediately after `target-conditions.patch` and before the build. Run the same compiler controls and replay. The seven touched files matched the tested sources byte for byte after a clean reapplication.

All 69 compiler controls passed (36 accepted, 33 rejected). Registration metadata matched across 201 definitions and 4,653 rules, excluding callback bodies. The isolated suite passed 7,787 tests in 351 files. Live ACT was not exercised.

## Is the direct read overfitted to isTarget?

**Keep the recipient question. Reuse the existing withTarget and withoutTarget types. Stop there.** The previous experiment introduced Condition.targeted even though EncounterDefinition already describes the target requirement of warnings. The [follow-up patch](experiments/condition-scope.patch) removes that extra type. Descriptors still declare target availability separately from warnings. Reusing the vocabulary does not prove that those declarations agree.

### What is actually shared?

On production revision `9c4b788b`, the [inventory](experiments/check-shared-conditions.mjs) followed the registry glob and inspected all 201 definitions before log expansion. It found 1,334 function-valued condition slots in 167 definitions, representing 781 function objects. Of these, 51 objects were installed in at least two definitions, accounting for 437 slots. The table partitions those 51 by ownership and input.

| Owner or question                                                      | Functions | Slots | Appropriate input             |
| ---------------------------------------------------------------------- | --------: | ----: | ----------------------------- |
| Same dungeon across difficulties                                       |        41 |   102 | Keep the fight's own contexts |
| isTarget, isEffectTarget, EffectReminder.isTarget, CombatContext.isYou |         4 |   229 | Recipient and player          |
| ObservedCombat and HuntMarkerTarget inCombat                           |         2 |    85 | World combat observation      |
| canCleanse, hasSilence, shouldWarnForPhysicalTankBuster                |         3 |    11 | Player capabilities and job   |
| BlastBeat.isBat                                                        |         1 |    10 | ActorControlExtra actor ID    |

The first row includes Aloalo (12 functions, 26 slots), Rokkon (12, 34) and Sil'dihn (17, 42). It includes local versions of otherwise familiar questions. Sharing a fight across difficulties is not evidence that an engine abstraction would help. Conversely, function identity misses separately written equivalents, aliases wrapped in lambdas and calls inside compound predicates. Counts include cue and group conditions, exclude guards and other hooks, and say nothing about live frequency.

### Counterexamples and extension tests

- **Recipient across event types.** The four named predicates span gains (80), head markers (77), casts (52), tethers (8), hits (8) and losses (4). The previous trial missed the second largest group. Adding a marker descriptor required no new getter. A marker can read markerId and use isTarget, but cannot read sourceId. The replay sends all six kinds first to someone else and then to the player. It expects only the latter six alerts. This tests the scoped marker descriptor, not a migration of onHeadMarker or reminder timing.
- **World-only conditions.** Four probes for combat, interrupt, cleanse and physical mitigation compile on cast, gain and execution, including the event without a recipient. They use ordinary functions. The existing physical policy's CombatContext.player expects a one-argument isJob. ActorView.t requires a freshness argument. The trial moved that policy to an ActorView.t function with explicit None and retained the old function name as a wrapper. No extra event marker was needed.
- **One event shape.** A separate search of compiled bodies found ten simple positive checks matching the player against sourceId, all tethers. The two corresponding negations were Jeuno casts. This is a lower bound for direct expressions, not a count of all ways to ask about sources. A tetherInput predicate composes with isTarget and fails on a head marker. Keep the direction visible at the fight. BlastBeat's actor check likewise only needs one event shape.

A new shared view would need a repeated game question spanning different concrete event types, and a reason ordinary world or event functions cannot express it clearly. The trusted getter still has the limitation documented above. Avoid copying it for each field that happens to recur.

### Reproduction and limits

After building production, run `bun docs/experiments/check-shared-conditions.mjs > /tmp/conditions.json`. Each entry lists a function body and registration paths. Filter on `encounters > 1` to review the shared set. The probe hooks the generated compiler in memory and depends on its current registration code.

For the isolated build apply condition-scope.patch after direct-target.patch. All six patched sources matched a clean reapplication. The 88 compiler controls passed (53 accepted, 35 rejected). Registration metadata matched across 201 definitions and 4,653 expanded log rules with bodies excluded. The suite passed 7,787 tests in 351 files. The extra world and tether probes are compile checks, not replays. No live ACT run was performed.

## Can conditions and warnings agree on actors by construction?

**Yes, at the scoped registration boundary.** The [shared actor trial](experiments/shared-actors.patch) uses the existing warning type as the one declaration of the event and its available actors. An observation pairs that type with its match type. Its condition and response must both fit the same warning. A condition receives no warning value at runtime.

```res
type markerWarning = warning<markerInput, actors<withTarget, withoutSource>>
let marker: observation<markerWarning, markerMatch>
```

A writer can now use the ordinary response slot inside a scoped mechanic. In the replay the gain collects local state before delivery, and the marker selects its message from the concrete event:

```res
m.on(S.marker, {
  match: {markerId: One("00A9")},
  condition: isTarget,
  response: Choose(({event}) => event.markerId == "00A9" ? callout("marker") : Silent),
})
```

The repeated ID in this test exercises the selector's event input. A fixed callout is sufficient for this rule in a fight. The example uses the same local alias for Condition.isTarget as the previous trial.

| Scoped observation            | Recipient requirement | Source requirement |
| ----------------------------- | --------------------- | ------------------ |
| Cast, hit, gain, loss, tether | Accept                | Accept             |
| Head marker                   | Accept                | Reject             |
| Action execution              | Reject                | Accept             |
| Added combatant               | Reject                | Reject             |

For each row the controls check a recipient predicate, a source predicate, stack, lookAwayFromSource, direct source ID access and a combination of isTarget with a source-dependent Choose branch. The source predicate exists only in the probe. Added combatant still uses warningOutput with an unknown event. The table describes supported reads, not all fields in the underlying log.

The boss methods use the same castWarning, hitWarning and executionWarning aliases for their checks and outputs. Five existing cast annotations became enemyCast<state>. The legacy shared handler cannot select an arbitrary output type through the new response slot. Its noResponse parameter leaves that slot uninhabited. Existing unrestricted registration APIs are outside this guarantee.

### What the experiment establishes

Changing only markerWarning from withoutSource to withSource made both the source predicate and lookAwayFromSource compile. Reading event.sourceId still failed. Restoring the alias rejected all three again. The two consumers agree even when the declaration is wrong. Keep independent event-field checks and the earlier caveat about the trusted recipient getter. No additional source getter was needed.

The tradeoff is internal. The scoped rule threads the output type through the condition context, and the legacy execution context now shares a generic view of the world. The latter preserves its world parameter. The public examples require no actor annotations. I would retain the shared declaration and avoid a second event table. The extra generic parameters and the use of an output type to describe inputs are costs to review before a production migration.

### Reproduction

Apply shared-actors.patch after condition-scope.patch in the previous isolated build. All eleven touched files matched a clean reapplication. The 142 compiler controls passed (93 accepted, 49 rejected). The 54 additional checks cover eight observations and three boss methods. The replay replaces four trivial postRun callbacks with responses, including a marker Choose branch. Registration metadata for 201 definitions and 4,653 expanded rules was identical to the baseline with callback bodies excluded.

The isolated suite passed 7,787 tests in 351 files. This trial did not exercise live ACT or change production registration.

## Can the event own the inputs to both collection and warnings?

**Yes. Prefer a single declaration of the payload and participants for each supported event.** The [isolated implementation](experiments/event-owned-inputs.patch) removes the dependency from condition inputs to warning types. The writer still supplies a condition, collection and response in the same rule. No event module or actor arguments appear in encounter declarations.

```res
module Marker = Describe({
  type payload = markerInput
  type participants = actors<withTarget, withoutSource>
})
```

Describe is a ReScript functor. It derives the observation's event shape, warning type and boss check from those two types. The scoped handler extracts the payload and participants from the shape. Its condition, preRun, updateState and capture see the same Event.input. Choose retains the concrete payload and the response enforces the participant requirements. A condition can still read just the world, and a collector can take an individual value. Guard and postRun retain their delivery context with the captured snapshot.

### What got simpler?

| Design                       | Where the payload and actor requirements meet                              | Cost                                                                         |
| ---------------------------- | -------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| Previous shared-actors trial | Warning alias                                                              | A condition carries an output type and collection uses a different record    |
| Flat aliases, also compiled  | Actor alias per event, paired with the payload separately in each consumer | Shorter, but a scoped descriptor can drift from the boss and warning aliases |
| Event module, archived       | One Describe application per shape                                         | More declaration code and generated module objects                           |

Both new variants passed 169 compiler controls and three focused replays. The flat variant is adequate when only the participant flags need to be shared. The module earns its place here because a gain and a loss have the same participants but different payloads. Changing a descriptor from gainInput to effectInput in only one consumer would lose durationMs. The module also gives the engine a natural place to check a new event. The match type and wire name are still paired with the shape separately.

The archived version reduces admission from five type parameters to four and checkedRule from seven to six. It removes observedRule and noResponse. Legacy shared handlers keep their prior fields through a separate typed Object.assign binding. Across EncounterDefinition, MechanicHandler and the two scope files the net change is **21 more lines**. The emitted JavaScript contains nine empty descriptor objects plus the enclosing module and functor at module initialization. There is no descriptor lookup per event. No performance benchmark was run.

### Check the boundary

Temporarily changing only Marker.participants to include a source made a source check compile in condition, preRun, capture and response. A direct read of event.sourceId still failed. After restoration all five rejected the invalid read or requirement. This proves agreement between consumers, while independent checks on actual records remain necessary. The trusted recipient getter remains. Added combatants use the unspecified input also used for generic warning-only bindings.

The 27 new controls cover three collection hooks on eight observations and three gain-specific checks. The replay admits a personal gain, reads its recipient in preRun, selects a warning from durationMs and requires the collected count on loss. That last assertion makes collection observable in the alert sequence.

Apply event-owned-inputs.patch after shared-actors.patch using the previous isolated procedure. All six patched files matched a clean reapplication. The archived build passed 112 positive and 57 negative compiler controls. The 201 definitions and 4,653 expanded log rules matched the registration baseline with callback bodies excluded.

The isolated suite passed 7,787 tests in 351 files. Production files were unchanged. Live ACT was not exercised.

## Can the event own its log name and match type too?

**Yes, if an event can offer more than one selector.** The [routing trial](experiments/event-routes.patch) moves the choice of log kind and default selector into each of eight event modules. The scoped author still writes `m.on(S.gain, ...)`. The handler receives the existing string at runtime. The unboxed route carries the payload, participant requirements and selector type at compile time.

```res
module Gain = {
  include Describe({
    type payload = gainInput
    type participants = both
    type selector = effectMatch
  })
  let kind: effectEvent = GainsEffect
  let route: t = Log((kind :> string))
  type counted = matching<countedEffectMatch>
  let counted: counted = Log((kind :> string))
}
```

The typed variant supplies both the kind for direct rules and the string for grouped handlers. This matters for HeadMarker, whose registered name is `headMarker`. The scope exports the route through an abstract observation type. Its implementation no longer pairs a raw string with an independently chosen match type. The ordinary mechanic handlers use the same route for their match and response types. The boss entry points use the typed kind and selector aliases directly.

| Event     | Registered name | Default selector   | Additional scoped selector |
| --------- | --------------- | ------------------ | -------------------------- |
| Cast      | StartsUsing     | castMatch          |                            |
| Hit       | ActionEffect    | castMatch          |                            |
| Gain      | GainsEffect     | effectMatch        | countedEffectMatch         |
| Loss      | LosesEffect     | effectMatch        |                            |
| Tether    | Tether          | tetherMatch        |                            |
| Marker    | headMarker      | markerMatch        |                            |
| Execution | ActionExecution | executionMatch     | abilitySourceMatch         |
| Added     | AddedCombatant  | combatantNameMatch |                            |

A single selector per event would force a choice between weakening the default and dropping existing operations. The trial exposes `S.countedGain` and `S.executionSources` alongside the defaults. The first requires count and the second requires sources. Both inherit the event's payload, actors and registered name. The implementation also separates the common ability warning and generic warning from actual log events. Neither has a log name of its own.

### What the types miss

Changing only the cast kind to ActionEffect compiled. Both kinds belong to abilityEvent and accept castMatch. All four focused replays failed, including the R12S replication example. After restoration they passed. The new replay uses ability 1234 for a cast and two hits from different sources. Both hits produce individual hit and execution alerts. Only the matching source produces the additional filtered alert. Two gains and a loss share effect E22. The counted rule fires only for count 02. Checking message keys and times distinguishes a misrouted rule from a valid rule with the same selector.

Keep that replay alongside compiler checks. An event declaration can still choose the wrong variant, and the scoped type boundary does not cover arbitrary low-level bindings. The experiment leaves log decoding, expansion of ActionEffect into observed kinds, extra log lines, and other specialized legacy selectors in their existing owners. In particular, adding a name-based combatant observation does not migrate NPC ID matching.

### Cost and reproduction

The four implementation and scope files grew by 81 lines relative to the event-owned input trial, excluding the probe and replay. The module now owns real registration values. There is no new per-event wrapper object, but each module still repeats the conversion from kind to route. I would keep the typed association and the two explicit selector variants. The amount of declaration code warrants a comparison with a simpler representation before migrating more event families.

Apply event-routes.patch after event-owned-inputs.patch using the previous isolated procedure. All six files matched a clean reapplication. The additional 19 compiler checks exercise alternate selectors, payload differences, invalid fields and raw names. The tests cover scoped authoring and the existing registration path, without a live ACT session.

The archived build passed 188 compiler controls (116 accepted, 72 rejected) and 7,788 tests in 351 files. Registration metadata for 201 definitions and 4,653 expanded rules matched the previous baseline, excluding callback bodies.

## How much notation does an event deserve?

**Use a typed value for an event with one ordinary selector. Give it a module when multiple consumers need to name its parts independently.** This is a recommendation for engine declarations. Both versions present the same `m.on` to an encounter author. The [archived trial](experiments/event-forms.patch) also tests how far that interface stretches across today's encounters.

### What informed the comparison

The [comparison of external systems](encounter-external-systems.md) and [research on authoring](encounter-theory.md) suggest different tests for the two people editing this code.

- For a writer following a guide, cactbot's gates and BigWigs' adjacent event and spell IDs suggest keeping the observation, selection and action together. Reading the next instruction should not require finding a registration elsewhere. No experiment here measured learning time with people.
- For an engine maintainer, Parnas' information hiding suggests changing a log field in one place. We extracted 17 existing inline records from LogEventTypes into named input types and spread them back into the original variants. The selector and the decoder can refer to the same type. A second copy of the schema would defeat the purpose.
- Bevy's typed event and separate world access, and the distinction between matching and output in MATCH_RECOGNIZE, suggest testing the payload independently of the filter. A line can supply a coordinate that cannot select a rule. A filter can also use encounter phase, which the line does not supply.
- WeakAuras' clone identities and the timing work in the earlier comparison put a limit on this change. The event does not decide which clone matters or when the mechanic forgets it. The R12S replication replay still checks a delayed decision across files.

### Two declarations, one writer interface

The previous eight event families each had a module. We added the other sixteen in two separate builds. Here is the same map event in each.

```res
module MapEffect = {
  include Describe({
    type payload = LogEventTypes.mapEffectInput
    type participants = actors<withoutTarget, withoutSource>
    type selector = mapMatch
  })
  let kind: mapEffect = MapEffect
  let route: t = Log((kind :> string))
}
```

```res
type mapEffect = plain<LogEventTypes.mapEffectInput, mapMatch>
let mapEffect: mapEffect = Log((MapEffect :> string))
```

The second uses the same unboxed route. The plain alias offers neither a full source nor a full recipient to shared warnings. WasDefeated uses the explicit actor pair instead. In both builds the reader sees the same instruction.

```res
m.on(S.mapEffect, {
  match: {flags: One("00020001"), location: One("09")},
  response: callout("mapEffect"),
})
```

| Before the selector coverage pass          | Modules for all 24 | Modules for 8, values for 16 |
| ------------------------------------------ | -----------------: | ---------------------------: |
| EncounterDefinition.res lines              |              1,650 |                        1,539 |
| Generated EncounterDefinition.res.js lines |                992 |                          912 |
| Compiler controls passed                   |                287 |                          287 |
| Focused replays passed                     |                  5 |                            5 |

The 111-line difference is in one formatted file. It says nothing about execution speed. The compact version also removed the need for sixteen new public module paths inside the engine. Keep the module for cases such as Cast where boss methods consume a typed kind, warning and check independently. Multiple selectors alone need not trigger a module. The final map event shares one name between its flags and location-only routes.

### A stronger test than counting event kinds

The registry expands one logical hit into Ability and NetworkAOEAbility. We therefore have 24 authoring families for 25 expanded kinds. Both first attempts handled all 24 families. Neither expressed every selector used by the 201 definitions.

We combined common and specific match fields, omitted undefined properties as in the registration snapshot, and grouped by family, field names and value shapes. For each group we compiled an equivalent selector with representative values. The first pass missed **18 of 119 combinations**, representing **76 of 4,653 registrations**.

| Missing selection                                | Registrations | Trial change                                            |
| ------------------------------------------------ | ------------: | ------------------------------------------------------- |
| Several cast or hit sources                      |            39 | Keep ability ID required on castSources and hitSources  |
| No filter on memory, removal, gain or loss       |            18 | Explicit all, preserving payload and actor requirements |
| Source alone on cast or tether                   |             7 | castFrom and tetherFrom                                 |
| Count and target on gain or loss                 |             6 | Optional target on the counted selector                 |
| Map location alone or name toggle without a name |             2 | mapLocation and an optional name                        |
| Extra hit data flag or a list of marker phases   |             2 | Type these fields only on the relevant selector         |
| Combatant name with base IDs or several names    |             2 | Extend the named match and add addedNames               |

For [R12S Mortal Slayer](../src/content/encounters/07-dt/raids/r12s/R12sDoorboss.res), the guide-level identity fits in a single match:

```res
match: {name: "Lindwurm", npcBaseId: Many(["19200", "19201"])}
```

The color inferred from the base ID, the orb's position and the notification window stay with the fight. The same principle keeps Sil'dihn's Infern Brand target and count together without making every gain require count. In South Horn the positioned hit flag belongs on AbilityExtra alone. The extra cast also has an ID but cannot use that filter.

**The remaining cost is choice at the call site.** The final trial has 36 named observations for 24 families plus an all helper. The pair `S.all(S.gain)` and `match: ()` asks twice for the absence of a filter. The names castSources and castFrom also force a writer to know which one requires an ability. Preserve the ordinary cases. Treat those spellings as unresolved before adopting the expanded interface. The inventory establishes demand for the combinations, not for a new method per combination.

A second limit is partial actor data. AbilityExtra exposes sourceId without source. NameToggle exposes targetId and targetName instead of target. The compiler probes permit direct ID reads and reject the predicates requiring the existing actor markers. Use the concrete field for these isolated cases. The experiment did not create another capability hierarchy.

### Verification and reproduction

The archived version passed 298 compiler controls (147 accepted and 151 rejected), plus all 119 representative selector compilations. Six scoped replays include the sixteen additional protocol fixture kinds and matching and nonmatching examples of alternate selectors. The full suite passed 7,790 tests in 351 files. Expanded registration metadata matched across 201 definitions and 4,653 rules, excluding callback bodies. The shape check does not replay all registrations or prove equivalent timing, localization or predicate behavior. Live ACT and a production migration remain untested.

From the current checkout with dependencies installed, assemble the [trial](experiments/event-forms.patch) in an empty directory. The inventory probe uses Bun to capture the generated compiler's registrations in memory.

```sh
(
  set -eu
  root=$(git rev-parse --show-toplevel)
  mkdir -p "$root/.cache"
  trial=$(mktemp -d "$root/.cache/event-forms-XXXXXXXX")
  git archive 5feedc2b | tar -x -C "$trial"
  cd "$trial"
  ln -s "$root/node_modules" node_modules
  for file in EncounterScope.res EncounterScope.resi ScopedReplication.res EncounterScope_test.res
  do
    cp "docs/experiments/$file" tests/rescript/unit/
  done
  for step in typed-enemy cast-source-readers target-conditions direct-target condition-scope shared-actors event-owned-inputs event-routes event-forms
  do
    patch -s -p1 < "$root/docs/experiments/$step.patch"
  done
  node_modules/.bin/rescript build
  node docs/experiments/check-encounter-scope.mjs
  bun docs/experiments/check-selector-shapes.mjs
  node_modules/.bin/vp test run EncounterScope
)
```

All nine files touched by the final patch matched the tested sources after a fresh application.

## One scoped selector per event

Consider a guide correction. A clone can also cast the same attack. What must the writer edit?

```res
m.on(S.cast, {match: {source: One("Boss"), abilityId: One("1234")}, response: aoe()})
m.on(S.cast, {match: {source: Many(["Boss", "Clone"]), abilityId: One("1234")}, response: aoe()})
```

These are alternatives. Only the value changes. The previous trial also required choosing another observation and renaming the field. This brings the scoped spelling closer to cactbot's event and filter records. In Parnas's terms the choice of how to represent a list of actors can change independently of which event carries the mechanic. The event still determines the callback payload. A hit accepts targetIndex, a cast rejects it, and execution rejects target.

The [unified trial](experiments/unified-selectors.patch) reduces 36 names to 24 and drops the all helper. For R12S Mortal Slayer the price is visible even with one actor, as in `match: {name: One("Lindwurm"), npcBaseId: Many(["19200", "19201"])}`. Existing boss methods keep their shorthand. Supporting both paths leaves parallel filter records in EncounterDefinition. Resolve that duplication before a production migration.

### Where omission matters

Making match optional let all 24 observations compile without it, even hits that require an ability ID. Keeping it required rejected all 24 omissions. A writer can explicitly request every gain with `match: {}` and still restrict the recipient in condition. This removes the second declaration of an unrestricted observation.

Empty records compile for 11 families. Eight have unrestricted examples in the inventory (gain, loss, memory, removed, marker, position, added and move). Cast, tether and mapEffect also accept an empty record because each field is independently optional. Deleting the last filter there could silently broaden a rule. Conversely the previous all helper could bypass required fields even for hit and execution. This trial loses that unused capability. A count alone on gain and a target alone on tether also compile. The interface checks field compatibility and does not enumerate known fight combinations.

**Keep one name per event and require match in the next trial.** The open question is whether writers notice an accidentally empty filter when editing an existing rule. Test that edit alongside the clone correction before introducing a separate unrestricted form again.

### Evidence and reproduction

Append `unified-selectors` after `event-forms` in the loop above. All seven patched files matched the tested sources on fresh application. The 354 compiler controls passed (171 accepted and 183 rejected). The updated inventory probe generates scoped calls from actual registration values in batches of 200. A recording receiver compared emitted event names and filters for all 4,653 registrations across 119 shapes, including scalar and array values. All agreed.

Separately, serialized registration metadata for 201 definitions stayed identical, excluding callback bodies. Six scoped replays and the full suite of 7,790 tests in 351 files passed. The generated calls exercise filter encoding. They do not replay every mechanic or establish live ACT behavior. Production encounters and the engine remain unchanged.

## Editing a rule after copying it

A guide correction adds a clone to an attack. In a scoped replay the original rule admitted the boss's 1234 once. Changing One to Many admitted the clone's 1234 too. Losing abilityId during that edit also admitted the clone's 1235. All three filters were well typed.

To estimate how often the type system can distinguish these edits, remove each top-level match field in turn from the expanded inventory, including inherited common fields. Group by event, removed key and remaining keys with value categories. Compile one representative of each of the 140 groups and weight by registration count.

| Result after deleting one field | Edits |
| ------------------------------- | ----: |
| Rejected by the compiler        |   895 |
| Accepted with an empty record   |   911 |
| Accepted with remaining fields  | 6,321 |
| Total                           | 8,127 |

Of the nonempty accepted edits, 6,148 retained a set of field names already used for that event somewhere in the inventory, ignoring values and cardinality. Even a strict list of observed field sets would accept those edits. Requiring an explicit unrestricted form could catch the 911 empty records, including 106 casts, 83 tethers and 7 map effects. These counts measure possible edits to expanded registrations. They do not measure independent author decisions, actual mistakes or false alerts.

### The same tether in the same phase

In [R12S Idyllic](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res), both clone assignment and lock use 0175 under the same phase condition. Understudy and Lindschrat distinguish the two. The scoped replay sends Understudy 0175, Lindschrat 0175 and a different 0170. The clone filter admits only the first, deleting source admits the first two, and deleting id as well admits all three. This isolates admission before collection and suppression.

I also removed source from each original Idyllic rule separately and ran `node_modules/.bin/vp test run RaidR12sIdyllic` after each build. Both edits failed the unknown-source test. Only removing Lindschrat also failed the observed-role replay. Locked stack appeared at 140 ms instead of 160 ms, ahead of the clone advice at 150 ms. Restoring both filters passed all 39 tests. An extra admitted input can move an existing warning without increasing the warning count. The Understudy edit exposed no additional failure in that run.

Keep the unified selector and required match. For a guide correction, replay the newly included actor and the nearest actor or action that must stay excluded. Check the ordered message keys and due times. A separate unrestricted selector would miss the observed timing regression. These are scripted edits and synthetic replays, with no human usability study or live ACT run.

Append `selector-edits` after `unified-selectors` in the reproduction loop and run `node docs/experiments/check-selector-edits.mjs` after building. The [patch](experiments/selector-edits.patch) includes the scoped replay and inventory probe. The two intentional Idyllic mutations are manual and excluded from the patch. Fresh application reproduced all four files. All 354 compiler controls, 4,653 registration comparisons and 7,791 tests in 351 files passed with the original encounter rules.
