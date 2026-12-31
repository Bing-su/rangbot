# Which choices should an encounter author have to make?

Audit at `b998cc64`. We screened 499 encounter modules and compared 201 compiled definitions. The [interpretation trial](encounter-interpretations.md#trial--where-does-naming-the-fact-pay-off) suggested a test. If the guide changes one fact, can the author edit the sentence that expresses it? If the author must also reconsider the receiver, record type or representation of time, what gameplay decision justifies that work?

**Recommend one starting example for new named enemies, keep existing callers, and leave the engine alone.** The strongest source of avoidable choice is deciding which cast syntax to start with. The most consequential remaining friction is a target check that stops compiling when another callback needs more context. Repeated event tags are plentiful but largely mechanical.

## 1. A boss casts an ability

All three forms below express the same fixed warning for one named source.

```rescript
let source = "Example Boss"
let cast = castFrom(source)
let boss = enemy(source)

let shortForm = cast("raidwide", One("A723"), bigAoe())
let methodForm = boss.cast("raidwide", ["A723"], bigAoe())
let recordForm = onCast("raidwide", {source, abilityId: One("A723")}, bigAoe())
```

The second is the best first example for a new named enemy. It preserves the sentence when a role condition, state update, cancellation or suppression is added. Use the third when the selector itself matters, such as matching without a source or sharing a match record. A choice of message can already use `Choose` in all three. Keep an existing short `castFrom` block when its instructions are complete. Moving every working caller saves no gameplay decisions there.

**Substitution trial.** In a clean scratch tree we replaced all 214 named `castFrom` bindings and two immediately invoked ones across 113 modules. There were 816 calls. Of the named calls, 749 passed One, 62 passed Many and three passed a shared name. The last three explain why a repository-wide convention has a cost. R8N's reign and Traverse 61–70's glower and eye also feed record-based rules. We stored arrays and moved Many to the other consumers.

- Extracting `let cast = enemy(source).cast` to preserve bare call sites produced 107 reported generalization errors. The optional callback types left weak variables. Two modules also reported selector type mismatches. This count describes diagnostics from one build, not an estimate of affected users.
- Keeping the enemy as the receiver and calling its method directly compiled. All 4,653 expanded log registrations and round metadata matched. All 5,093 encounter tests in 226 files passed. The trial tested substitution, not a polished rename of every local receiver.
- A direct method still has limits. `boss.decideCast` takes timing, suppression and cancellation but no condition. Both direct `onCastResult` sites, Minerva and Petalodus, supply an in-combat condition. Moving that test inside a delayed decision would change when it is sampled. Keep the receipt check visible.

## 2. “Only if it targets me”

[EncounterDefinition](../src/content/EncounterDefinition.res) exposes `isTarget`, `isEffectTarget` and `EffectReminder.isTarget`. Each asks whether the player matches the target ID. The surrounding record changes from a minimal target to a status with duration and identity, then a status with encounter state. ReScript shares a callback context across multiple fields of a binding. A change to postRun, guard or suppression can therefore affect which predicate compiles.

| Scratch substitution in encounter code                                 | Compiler result                                                        |
| ---------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Replace 12 isEffectTarget references with EncounterDefinition.isTarget | Errors in 9 of 11 modules                                              |
| Replace 16 EffectReminder.isTarget references the same way             | Errors in 11 of 11 modules                                             |
| Inline the player check at all 28 sites without new annotations        | Errors in 15 of 20 distinct modules, including ambiguous record labels |

In Daivadipa the action needs duration. In Arch Aethereater the same rule has a guard and computed suppression. These are ordinary author edits. Deleting two names or asking authors to repeat the expression moves the problem to type inference. For now copy the predicate with its context. When a typed callback already has event and world, `world.player.matches(event.targetId)` is direct. Revisit the binding's context if a later design can preserve all three uses without new annotations or unchecked casts. This audit found no such replacement.

## 3. What looks like a choice but is fixed?

The [binder inventory](encounter-api-event-kinds.csv) records 1,722 direct record calls with an explicit eventKind. Of these, 711 have a public binder whose kind type has one possible value, 1,000 have a public binder supporting multiple kinds and 11 use local bindings. For example, `bindExecution` fixes ActionExecution in 253 places across 148 modules. By contrast, `bindAbility` takes both StartsUsing and ActionEffect. Removing the tag from the latter would hide a real choice.

We tried letting `bindExecution` supply the tag at all 253 sites and adjusted two compile-test snippets. ReScript rejected spreading a narrower record into a different nominal record. A typed Object.assign bridge worked in the scratch version but replaced an identity binding with a runtime copy and an external type assertion. The original binder costs one predictable field and lets an author see the event beside the rule. Keep it. Do not make eventKind optional throughout the shared binding.

This second trial retained the successful cast substitution. It matched the baseline registration snapshot and passed 5,128 tests in 228 files, including the encounter suite, WarningInputs and Observation. These totals overlap the first trial.

## 4. Time, ownership and delivery

| Guide question                            | Existing contract                                                                                                                                                                                                                | Judgment                                                                                                                                                                                               |
| ----------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| When does the warning fire?               | `boss.cast` and `castFrom` take `~at`. `onCast` and `onGainsEffect` take a delay such as `Fixed(3000.0)`. `onLosesEffect`, `onHeadMarker`, `onTether`, `onActionEffect` and `onActionExecution` take a number for a fixed delay. | The difference between 3000.0 and Fixed(3000.0) is a copying hazard. Cast end and effect expiry are real clocks. Keep relative timing explicit. No evidence here warrants widening every event helper. |
| Can a second attack reuse the assignment? | `onEach` with Repeat preserves it. Once clears on success. `consumeOnCast` clears on attempt. A silent completed decision counts as success. A diagnostic can preserve evidence even alongside an alert.                         | Keep the difference. R5S Flip and Twist spends a formation. R2S can reuse it. Ask what the second attack should see before choosing an operation.                                                      |
| Can two scheduled warnings coexist?       | With no policy or task key, receipts queue independently. Adding a key alone makes matching work replaceable. KeepPending keeps the existing matching task.                                                                      | A key changes behavior even if the author only intended to name a task. Explain this at the first keyed example. Avoid inferring replacement from the presence of a delay.                             |
| Who remembers this fact?                  | A rule can use event data directly. A mechanic can own local state. Independent mechanics can share encounter state.                                                                                                             | Follow the last consumer. R12S shares the hit-side lookup, keeps the safe side for Act 1 and checks rot at delivery. None of that requires a new state abstraction.                                    |
| Who chooses severity?                     | A shared response or a local decision selects the instruction for this audience and moment.                                                                                                                                      | Keep the choice at delivery when the same fact supports different actions. An ID-to-severity table would lose the R8S pack reminder distinction.                                                       |

See [MechanicInput](../src/content/MechanicInput.res) for consumption, [RuleTransition](../src/engine/session/RuleTransition.res) for queue competition and [the authoring guide](content-authoring.md) for the supported examples.

## Scope and stopping point

The inventory counts direct `bind…({ … })` calls, including multiline records, with a literal eventKind. It classifies the binder's declared kind and aliases, not just the constructors seen in callers. The example column gives module and line at the snapshot. Factories, prebuilt records and event groups make this a different unit from compiled registrations. Snapshot comparison included order and non-function metadata, with callbacks replaced by placeholders. Tests exercised synthetic scenarios. No live ACT, overlay or human authoring study was run.

The recommendations concern the path through the existing API. No production declaration was changed. If another experiment is useful, start with one existing status warning, add a stateful guard and a duration-dependent callback, and measure whether its target predicate and the neighboring declarations can remain untouched.

The [callback input experiments](encounter-callback-inputs.md) test the target predicate recommendation, including invalid event and state reads that a permissive split accepted.
