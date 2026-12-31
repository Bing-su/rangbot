# Proposed encounter API and engine boundaries

**Proposal against `562140ff`.** Keep the author-facing vocabulary small at each step. Put the larger change in the compiler, where an encounter declaration becomes executable work. The [authoring guide](content-authoring.md) documents the supported API. The trial verdicts below describe their original snapshots.

**Adopted on the integration branch.** Commits `caa5735b` and `802d7199` integrate [typed warning choices](content-authoring.md#choosing-a-warning-at-delivery), the shared response interpreter and the player view. Commit `96d35215` checks accepted and rejected bindings against built interfaces. Keep `world.player` as the local actor. Pass a string to `matches` and an optional ID to `matchesOptional`. The earlier guide-order rewrites remain examples on their trial branch. Registration order still breaks ties. The proposed admission redesign remains separate.

The [post-integration audit](#audit-after-integration) records the baseline. See [the implemented contracts](#event-contracts-after-the-audit) for current behavior and remaining limits.

## The author writes the next instruction

Start with the player's instruction. Keep the declaration in guide order even when the answer comes before its explanation. Ordinary ReScript functions can name calculations. A reader can refer to a named observation without requiring the author to register a separate collector first.

### One cast, one instruction

Keep the [R5S](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res) spelling. These are excerpts from a rule list, with the boss bound once by the encounter.

```rescript
boss.cast("raidwide", ["A723", "A770"], bigAoe())
```

Use `boss.execute` once per execution and `boss.hit` once per target row. Choose `~at=CastEnd` for the expected clock time. Observe impact for a call that requires an actual hit. Suppression cannot turn a row into proof of a complete set of targets.

### Flip tells you the formation. Twist uses it once.

```rescript
let flip = boss.casts([("A780", "roleGroup"), ("A781", "lightParty")])

let steps = [
  flip.on("flip", Decide((_, formation) => announce("stored." ++ formation, ~options=info))),
  Mechanic.onEach("twist", twist, ~latest=flip, ~access=Once, announceTwist),
]
```

Here `twist` and `announceTwist` are the fight's existing table and calculation. Deleting the preview must leave Twist working. A second Twist without another Flip must use the unknown-formation answer. [R2S](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res) uses `Repeat` and independent readers for its reminder and impact. Keep that policy at the reader. The underlying table owns matching and decoding.

### A fact can change while we wait

Use the existing `Mechanic.at` contract. This schematic excerpt assumes a boss attack table, two observations and a fight-specific decision function.

```rescript
attack->Mechanic.at(
  CastEnd,
  "resolve",
  ~capture=Observed(partner),
  ~read=Observed(assignment),
  ({attack}, originalPartner, currentAssignment) =>
    decide(attack, originalPartner, currentAssignment),
)
```

Retether during the cast. The original partner must stay fixed. Replace the assignment and the decision must see the new one. If the first link starts the clock independently of the assignment, use `Mechanic.on(link, ~afterFirstMs=500.0).read(assignment)` and select the window's consumption policy. [The boundary tests](../tests/rescript/content/ObservationBoundaries_test.res) distinguish these cases.

### A complex fight can still contain an ordinary cast

Replace the separate [R12S Sobat adapter](../src/content/encounters/07-dt/raids/r12s/R12sSobat.res) with this form from trial `90e8393d`. Bind `let boss = enemy("Lindwurm")` once beside the existing context and alert calculation. Keep the long suppression exactly as authored.

```rescript
let snakingKick = boss.decideCast(
  "snaking-kick",
  ["B527"],
  ~at=AfterStart(100.0),
  ~suppressMs=9_999_000.0,
  ({event, world}: context) => {alerts: [actorBehind(world, Some(event.sourceId))]},
)
```

Esoteric Finisher instead uses `CastEnd`, distinguishes tanks, healers and damage dealers, and reports insufficient evidence for an unknown role. Keep the eight [Idyllic assignments](encounter-experiments.md#which-parts-of-a-solved-plan-must-survive) as fight data. Neither a 100 ms delay nor a large fight by itself calls for a timer state machine.

## Public contracts

The [actor input study](encounter-input-questions.md) compares personal checks, stored assignments, names and actor references across all 499 encounter files. Keep `world.player` as the single name for the local player. The [player view trial](encounter-input-questions.md#player-view-trial) simplifies identity and role checks without adding a `world.me` alias.

The [combined authoring trial](encounter-input-questions.md#writing-in-guide-order-with-the-api-frozen) found that registration order participates in alert tie-breaking. Preserve that order when grouping instructions by mechanic.

| Responsibility     | Proposed author API                                                                                                                        | Boundary                                                                                                                                                                      |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Registration       | Keep `define`, `casts`, `timeline`, existing encounter factories and one import                                                            | The free `casts` takes a trigger list. Only `boss.casts` decodes a table. No new registration builder.                                                                        |
| Event and audience | Keep boss methods and event helpers. Use `condition` for admission and choose the output in the decision when collection must continue.    | [R2S can skip a partner's puddle. P3S needs the partner's first marker.](encounter-api-growth.md#which-mistakes-survive-compilation)                                          |
| Observation        | Keep opaque `Mechanic.t<'value>` and the existing constructors, including `latest`, `latestExecution`, `pair`, `optional` and `partnerOf`. | Observation describes a fact. A reader chooses when to sample and spend it. Do not add a second compulsory Observation import.                                                |
| Ordinary decisions | Keep `onEach`, `consumeOnCast`, `rule`, `at`, `on` and `onTargets`                                                                         | Preserve whether missing evidence allows retry. Share the internal attack reader where contracts coincide.                                                                    |
| Local memory       | Keep `Mechanic.make(~id, ~initial, handlers)` and typed handler records                                                                    | One initializer per mechanic. Keep separate state only for independent lifetimes or consumers.                                                                                |
| Pending work       | Use ordinary delay first. Use `Mechanic.Timed.make` and typed messages when a decision starts, replaces or cancels later work.             | The engine owns pending tasks. The author decides what supersedes an earlier instruction. Keep the existing clock visible to rules that inspect it.                           |
| World queries      | Keep narrow input records and explicit engine queries where necessary                                                                      | Preserve optional identities, generations and age limits. Remove the two [incorrect unused roster fields](encounter-api-growth.md#a-roster-mismatch-worth-fixing-separately). |
| Output             | Keep fixed `callout`, decision `announce` and reader `Mechanic.show`. Preserve shared `info` and `alarm`.                                  | A silent success, insufficient evidence and a rejected event have different consequences even when the display stays quiet.                                                   |

Retire `onCastResult` after moving both callers' combat and recipient policy into HuntMarkerTarget. Retire only `RaidTrigger.onCast` and types proven exclusive to it after moving both Sobat calls. Keep the role and guidance types still used by other modules. These are the only proposed public removals. [Removal evidence](encounter-api-growth.md#what-can-disappear-from-the-first-lesson).

## Proposed engine change

Today [EncounterCompiler.bindRule](../src/content/EncounterCompiler.res) translates matches and binds responses. [RuleCallbacks.admit](../src/engine/session/RuleCallbacks.res) still distinguishes collection, routing and ordinary preparation from optional fields. [SessionRules.accept](../src/engine/session/SessionRules.res) already distinguishes collected state from admitted tasks. Keep those outcomes. Move the structural choice to a single preparation step after validation and event expansion.

The following internal type is a design sketch. It describes one expanded handler, not an entire mechanic. The payloads stand for the existing callbacks and their typed contexts.

```rescript
type admission<'collect, 'prepare, 'route> =
  | Collect('collect)
  | Prepare('prepare)
  | Route('route)
```

| Prepared path | At receipt                                                                                                     | What survives                                                                                                     |
| ------------- | -------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Collect       | Evaluate the applicable conditions and update local evidence. Preserve existing group gates.                   | Updated evidence, existing suppression windows and pending work. Collection alone opens no cancellation boundary. |
| Prepare       | Check suppression and conditions, apply the local and encounter updates in their existing order, then capture. | The original event, validated snapshot, task identity and deadline. Immediate delivery follows the same rules.    |
| Route         | Check reaction eligibility and ask the listener for a message. A declined route schedules nothing.             | An accepted message becomes the task capture. Keep message scheduling distinct from ordinary state preparation.   |

Build this once per validated binding. Keep executable callbacks on the compiled rule, never in serialized state or replay data. Derive the prepared form again when loading a definition. First run it beside the current classification without invoking callbacks twice. Compare path selection and preserve the old path on ambiguity during the experiment. Inspect all existing field combinations before rejecting any. If this adds duplicate dispatch or no enforceable invariant, keep the current interpreter.

**Identity stays explicit inside the engine.** Preserve [RuleTask](../src/engine/session/RuleTask.res) state ownership by group or rule, owner and instance. Preserve the policy ID fallback for reaction suppression. Use the existing task slot for replacement and cancellation. Two reactions can share state and keep separate deadlines. A grouped suppression can block collectors. Do not reorder handlers globally or batch all collectors ahead of reactions.

**Delivery reads the intended world.** Keep receipt capture, scheduled world reads and query completion distinct. Preserve the current clock and sequence floor, task ordering at equal timestamps, phase and round cancellation, and replay behavior. An earlier observation stored as data must survive a later world change. A live reference or callback must never enter the saved state.

### Reject an invalid static warning earlier

A static alert with an ID can pass the authoring type and fail session creation. A decision may legitimately return an identified preview for later retraction. [Sophia Quasar](../src/content/encounters/06-ew/trials/sophia-un/SophiaUnrealQuasar.res) needs that distinction.

First reuse the static alert validation from [SessionCodecs](../src/engine/session/SessionCodecs.res) at encounter binding for the final static log alert. Report the encounter, rule, offending field and the supported decision form. Keep validation at the session boundary for other input paths. Validate responses after their existing conversion. Keep timeline cues and decision outputs on their own schemas. Never silently drop an ID or convert a static rule to a scheduled decision.

An isolated ReScript probe with a separate fixed options record accepted a plain warning and a fixed `info` warning and rejected `id` and `expiresAtMs`. A decision with an ID still compiled. Reusing that same `info` value in `announce` failed because the two record types were distinct. That tradeoff favors an earlier binding error while preserving the shared options API. The probe tested type checking only.

### Keep three presentation priorities

The [severity study](encounter-severity.md) found that audience and timing can change the priority of the same instruction. Preserve Info, Alert and Alarm, including existing response defaults. Leave the override with the rule that knows the recipient and deadline. Avoid deriving priority from the message key or introducing separate constructors for notices and actions.

### Can a decision return an ordinary response?

**Trial against `a596d99b`.** Three encounters became easier to read when a branch could return the same output as a plain cast. Keep that goal. The temporary `choose` adapter failed a type check we want the compiler to enforce, so it is absent from the supported API.

```rescript
let powderMarkTrail = choose(({world} as context: Responses.context<Responses.target>) =>
  world.player.isRole("tank", None) && !Responses.isYou(context)
    ? callout("tankSwap", ~options=alarm)
    : tankBuster(~options={severity: Alert}, ())
)
fatebreaker.cast("powder-mark-trail", ["9CE8"], powderMarkTrail)
```

The last line belongs in the rule list. The fight still owns the swap condition and local message. The ordinary buster handles player names. No author calls `evaluate` or converts its result. The prototype used the existing response slot. At delivery it ran the selector once, evaluated a selected helper in the same context or wrapped a fixed alert, then let [ResponseCompiler](../src/content/ResponseCompiler.res) validate the selection and completion.

| Fight                                                                                                    | What the author had to decide                             | Result                                                                                                                                               |
| -------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| [FRU](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFatebreaker.res)                    | Swap or buster?                                           | The example preserved the four recipient checks.                                                                                                     |
| [R11N](../src/content/encounters/07-dt/raids/r11n/R11nEncounter.res)                                     | Is this a tank watching someone else's stack?             | Choose `stack(~options=info, ())` only in that branch. [Four cases](../tests/rescript/encounters/RaidR11n_test.res) exercise self and other targets. |
| [Orthos 71–80](../src/content/encounters/06-ew/deepdungeons/eureka-orthos-71-80/Orthos7180Encounter.res) | Can I stun Orthos Kargas?                                 | Choose the named local instruction or `breakLineOfSight()`. Both localized paths passed.                                                             |
| [Zurvan](../src/content/encounters/06-ew/trials/zurvan-un/ZurvanUnrealEncounter.res)                     | Should the dive clear Cool Flame silently?                | A temporary `respond(context, stack())` still required rebuilding the local decision. Retain the explicit state transition.                          |
| [R4S](../src/content/encounters/07-dt/raids/r4s/R4sWallBoss.res)                                         | Does the player need tank LB at 3 s or a raidwide at 1 s? | Keep the two rules. The merged version asked for the role at admission, scheduling and delivery.                                                     |

**Timing probe.** A synthetic job update separated the sampling times. Start as job 19, cast `95F2` at 100 ms, report job 24 at 500 ms and advance to 1,100 and 3,100 ms. The original locked in tank LB (Alarm). The merged rule kept the tank deadline but emitted the party raidwide (Info). This is a diagnostic for the execution contract. A job change during a normal pull is outside the design assumptions. Even on stable input the merged form repeated the role decision three times. A single selector is useful when the branches share a deadline.

**Type probe.** A head marker selector annotated with `type impossible = {missing: string}` compiled when it returned `callout(ctx.missing)`. The opaque warning erased the input requirement before the event could constrain it. The probe was compile-only. A future selector should get its context from the event binding and reject that example. Recheck the targetless action restriction too. Keep `announce` and `Mechanic.show` until an experiment preserves state changes, missing evidence and observation consumption independently of the selected response.

**Verification.** The first version changed five fights. Nine suites passed 322 of 323 tests, with only the synthetic timing probe failing. Restoring R4S and Zurvan and removing the separate `respond` helper gave 323 passes, then 327 with the four R11N checks. The prototype, synthetic job update and invalid selector were removed. The R11N tests remain.

### Retaining the selector input through registration

Two working snapshots on `codex/typed-response-trial` start from `7d888ef3`. The supported API remains frozen. Inspect either snapshot with `git diff 7d888ef3 <commit> -- src/content`.

1. `a5c5bad5` ties a selector's context to its result and checks that result at `boss.cast`, `onCast` or `onHeadMarker`. A plain message can be used anywhere. A stack needs a target. A line-of-sight instruction needs a source. A marker supplies the target and a cast supplies both. Targetless execution still accepts ordinary raidwides. The generic `choose` worked, but removing the callback annotations in all three fights produced ambiguous ReScript record fields.
2. `7406a029` specializes that same function at two entry points. None of the three authors needs to name a context type. The boss methods, scheduling, session data and response compiler are unchanged.

```rescript
let powderMarkTrail = chooseCast(({world, event}) =>
  world.player.isRole("tank", None) && !world.player.matches(Some(event.targetId))
    ? callout("tankSwap", ~options=alarm)
    : tankBuster(~options={severity: Alert}, ())
)
```

In R11N the actual marker rule reads as follows.

```rescript
onHeadMarker(
  "massive-meteor",
  One("013E"),
  chooseMarker(({event, world}) =>
    !world.player.matches(Some(event.targetId)) && world.player.isRole("tank", None)
      ? stack(~options=info, ())
      : stack()
  ),
)
```

**Compile probes.** For each snapshot, append one declaration at a time to `R11nEncounter.res`, run `bunx rescript build`, then remove the declaration. Both versions rejected all eight inputs below. The same targetless execution with `bigAoe()` compiled. The probes were temporary.

| Binding              | Rejected input                              |
| -------------------- | ------------------------------------------- |
| Head marker          | Callback requiring `{missing: string}`      |
| Head marker          | Cast selector reading `event.source`        |
| Marker selector      | Branch returning `breakLineOfSight()`       |
| Targetless execution | Cast selector returning `stack()`           |
| Cast                 | Marker selector returning `stack()`         |
| Head marker          | Direct `interrupt()`                        |
| Targetless execution | Direct `stack()`                            |
| Cast selector        | Branch returning a full `announce` decision |

**Verification.** Both snapshots passed 6,789 content tests with 40 skipped. The second also passed the project check and production build, with a chunk size warning. Live ACT behavior was outside the trial.

**Assessment.** Keep the typed boundary as experimental evidence. The second version removes three annotations but repeats the event family in both the binding and the selector. It also rejects a marker selector on a cast even when the body uses only a target. This is stricter than the underlying data requires. The prototype relies on trusted ReScript identity conversions and a dynamic evaluator check. Its guarantees apply at the tested author entry points. Low-level bindings, input projections for other event families and third-party callers were outside the trial. Avoid adding a chooser per event family. If revisiting this, try supplying the selector context directly from the enclosing binding and retain the simple fixed response path.

### Can the binding supply the selector context?

**Yes, with one constructor.** Snapshot `0f2d46c8` on `codex/typed-response-trial` keeps simple responses unchanged. Compare it with `7406a029` to isolate the change. Passing a bare callback to the previous cast or marker slot failed because the compiler expected a warning value. A recursive function type alias also failed as cyclic. These trials establish a working spelling, without ruling out every possible representation.

```rescript
fatebreaker.cast(
  "powder-mark-trail",
  ["9CE8"],
  Choose(({world, event}) =>
    world.player.isRole("tank", None) && !world.player.matches(Some(event.targetId))
      ? callout("tankSwap", ~options=alarm)
      : tankBuster(~options={severity: Alert}, ())
  ),
)
```

Use the same `Choose` in R11N's `onHeadMarker` and Orthos's `onCast`. All three callbacks sit inside their registrations, so the expected type reaches the constructor before field resolution. This matters for authors copying a rule. Moving the callback to a standalone binding can lose that context. A plain `boss.cast("raidwide", ["A723"], bigAoe())` still needs no wrapper.

**Mechanism and cost.** An unboxed generalized algebraic data type (GADT) ties the callback's input to the warning accepted by the binding. Generated JavaScript distinguishes an existing object from a function. Registration passes objects through and wraps functions in the existing evaluator contract. Delivery resolves the selected branch against the same context. No new scheduler or session format is involved. The adapter relies on identity conversions and an opaque evaluator field to describe the existing object shapes. A fixed message actually lacks that field. The representation is a trusted boundary and should stay internal. Compared with `7d888ef3`, the definition module grew by 63 lines and the three encounter files shrank by four lines in total.

**Verification.** The eight previous invalid cases failed with `Choose`. Three more failed too. They covered reading `event.source` directly in a marker callback, hiding `interrupt()` in a nested marker choice, and constructing `Ready({})`. The empty object initially compiled with optional fields, which prompted the opaque field change. Three positive controls compiled (cast source, marker target and targetless raidwide). These were temporary compiler probes. The project check, 6,789 content tests and production build passed, with 40 skipped tests and the existing chunk size warning. Live ACT was not tested.

**Verdict.** Prefer this author-facing spelling among the three trials. Keep the freeze. The experiment addresses input inference for inline callbacks. Reuse of a target-only decision across event families, the trusted representation and permanent compiler regression tests remain open before adoption.

### One representation for shared and authored answers

Snapshot `6f5f768f` on `codex/typed-response-trial` starts from `0f2d46c8`. The author still writes `boss.cast(..., bigAoe())` or an inline `Choose`. A shared helper can now use the same three cases as the fight.

| Case             | Meaning at delivery                                                 |
| ---------------- | ------------------------------------------------------------------- |
| `Message(alert)` | Emit one alert with the supplied fields.                            |
| `Choose(select)` | Evaluate the selected response in the same event and world context. |
| `Silent`         | Emit no alert. A valid completion can still update state.           |

The library's only evaluator follows nested choices until it reaches a message or silence. The generated JavaScript uses a loop. The previous `Ready` object, opaque evaluator field, reflection in the author module and separate choice interpreter are gone. The compiler accepts the native representation and retains the validated low-level callback path used for arbitrary batches and diagnostics. Both use the existing completion, validation and delivery rules. DSR and Zurvan were the two encounters that called the old evaluator directly. They now call `Responses.evaluate`.

**A constant answer can still need delivery-time processing.** The first version lowered 670 constant shared responses to static log alerts. All existing encounter tests and observed alerts agreed. A new cast with `aoe(~options={id: "raidwide", expiresAtMs: 5000.0}, ())` failed session validation. The static schema excludes both fields. Keep shared helpers on the decision path, including a constant choice for an ordinary raidwide. A cast at 100 ms now produces an owned upsert with 4,900 ms left. Direct static callouts retain their original schema. Another regression test checks that a nested silent choice runs at delivery and allows completion exactly once.

**Comparison.** The baseline contains the previous 1,012 slots plus FRU Powder Mark Trail and R11N Massive Meteor. Capture registration order, rule, event family and match from 201 definitions. Compare each of 1,014 answers for seven world snapshots (unidentified, identified without job, jobs 19, 24, 23, 20 and 25) and four target inputs (self, named other, unnamed boss and empty). All 28,392 JSON results agreed, including silent answers. The probe uses synthetic input projections. It does not show reachability of every combination.

Separately instrument ordinary session deliveries and keyed emissions in both snapshots. Compare the multiset of nonempty batches by encounter, operation and serialized alerts, retaining order inside each batch and ignoring worker interleaving. The 5,089 encounter tests produced 7,733 batches containing 8,136 alerts on each side. All batches agreed. JSON omits undefined fields. Neither comparison establishes live ACT behavior. The temporary probes and instrumentation were removed.

**Checks.** The final model passed the project check, 6,791 content tests (40 skipped) and the production build with its existing chunk size warning. Eleven invalid declarations failed and three positive controls compiled. The malformed ready-object probe now uses an empty message payload.

**Verdict.** Keep `Message / Choose / Silent` as the candidate model. The production diff across the trial removes three lines overall. The useful change is that a single interpreter owns selection. Compatibility with arbitrary callback decisions still costs a second input format at the compiler boundary. The experiment does not establish that removing that boundary would pay for itself. The public API remains frozen.

## Implementation order and acceptance

1. **Characterize existing behavior.** Pair the invalid static alert with a valid retractable decision. Check both compilation and session creation. Record outputs, diagnostics, state, pending tasks, due times and cancellations for the examples above.
2. **Make independent repairs.** Remove the inaccurate roster fields, improve the static alert diagnostic and consolidate `consumeOnCast` separately. Keep each change independently reviewable. The diagnostic intentionally changes when the invalid configuration fails.
3. **Migrate the two caller families.** Run the hunt and Sobat cases through normal registration. Verify no other users remain before removing bindings. Preserve the first hit, suppressed repeat, missing-role case and severity. Keep the R4S late-identity behavior change out of these commits.
4. **Prototype prepared admission behind the existing entry points.** Compare all registered handlers and run the same traces through both implementations. Use R5S consumption, R2S sibling readers, Moonlight slot capture, the Marble Dragon group gate, R12S pending work and a fresh encounter. Reject any unexplained trace difference or new per-event allocation required solely to dispatch a path.
5. **Decide on adoption.** Require a demonstrated invalid combination prevented or a duplicated policy removed. Run the content suite, project checks and production build. Keep the current engine if the proposed representation merely moves the same checks. Record live ACT verification separately.

The [integration review](encounter-experiments.md#integration-review) tracks what already exists on each branch. All five ReScript excerpts type-checked in isolated compiler probes using the R5S and R12S modules, function parameters for the schematic observations and a standalone type declaration for the internal sketch. Those checks do not exercise engine behavior. The prepared representation and earlier static validation are proposed work.

## Audit after integration

At `2725053e`, the strongest reason to revisit the API is that a small edit can lose a guarantee. The same execution accepts different responses depending on the binding. Conversely, two valid questions about one event can be impossible to combine. Keep the current vocabulary while addressing these cases. There is no evidence here for universal `Choose`, a new scheduling model or changing declaration order.

### What a warning can ask

The following matrix comes from compiling nine independent expressions per row entry against the built ReScript interfaces. The six inline choices read `world.player.isTank`, `event.targetId`, `event.source`, `event.abilityId`, `event.markerId` and `event.effectId`. Each probe returned an ordinary warning or silence. The other three expressions were `aoe()`, `stack()` and `interrupt()`. All 16 bindings accepted `aoe()`. These are compile results. Acceptance alone does not establish a valid runtime input.

| Binding                                                                 | Stack       | Interrupt | Choose by world | Event fields readable among those tested |
| ----------------------------------------------------------------------- | ----------- | --------- | --------------- | ---------------------------------------- |
| `boss.cast`, `onCast`, `castFrom`                                       | yes         | yes       | yes             | targetId, source                         |
| `onHeadMarker`                                                          | yes         | no        | yes             | targetId                                 |
| `boss.hit`, `onActionEffect`                                            | yes         | no        | yes             | none                                     |
| `onGainsEffect`, `onLosesEffect`, `EffectReminder.personal`, `onTether` | yes         | no        | yes             | none                                     |
| `boss.execute`, `onActionExecution`                                     | no          | no        | no              | none                                     |
| `bindAbility`, `bindMarker` with `response`                             | yes         | no        | yes             | none                                     |
| `bindExecution`, `bindYell` with `response`                             | yes, unsafe | no        | yes             | none                                     |

The [log projection](../src/engine/log/LogObservations.res) supplies more evidence than these choices expose. Even the cast selector cannot read `castTimeMs` or `abilityId`. It inherits an optional `sourceId` from the target shape. The marker selector cannot read `markerId`. A hit supplies a source and a target, but the short form cannot use either field in an inline choice. The [warning aliases](../src/content/EncounterDefinition.res) describe the needs of existing responses more closely than the events. All three authored choices currently fit those aliases. This is weak evidence for the next encounter.

### Failures on ordinary inputs

1. **A record loses the execution constraint.** Compare the declarations below. The first fails type checking as intended. The second compiles. A normal action row through `EncounterCompiler.compileEncounter` and `EncounterDriver.runEncounter` produced a log rule exception and no alert with each of `stack()`, `tankBuster()` and `tankBusterSwap()`. The `aoe()` control emitted normally. A shared execution has no recipient. The generic `logRule.response` accepts target-dependent helpers through `warningOutput`. The yell case was checked at compile time only. Audit the record forms alongside their short forms before adding more selectors.

```rescript
boss.execute("hit", ["ABCD"], stack())
bindExecution({
  id: "hit",
  eventKind: ActionExecution,
  match: {abilityId: One("ABCD")},
  response: stack(),
})
```

2. **A clock can be attached to the wrong event.** Both `onCast(..., ~delayMs=beforeExpiry(500.0))` and `onGainsEffect(..., ~delayMs=beforeCastEnds(500.0))` compiled independently. Both yielded `invalidResult` and no alert. With input at 100 ms, the correct clocks produced due times of 1,100 ms for a 1.5 s cast and 9,600 ms for a 10 s effect. The callback context is inferred from the supplied function. A cast condition explicitly annotated with `targetedEffectContext` also compiled and silently filtered the cast when it tested an absent effect ID. A cast matcher with `targetIndex: 0` compiled in ReScript but failed encounter compilation. Target indices belong to action rows.
3. **Simplifying a constant response can invalidate a session.** In `boss.cast`, passing `callout("warning", ~options={expiresAtMs: 5000.0})` directly compiled but failed session validation. Wrapping it in `Choose` or using `aoe` with the same option succeeded. The same difference occurred with an owned `id`. Ordinary `durationMs` and `countdownMs` passed all three ways. [Static lowering](../src/content/EncounterDefinition.res) treats a direct message as a static alert. [Constant shared responses](../src/content/Responses.res) stay on the decision path. Preserve the distinction between static and delivery-time fields, and diagnose invalid combinations before session construction. A dummy choice should not be an authoring convention.
4. **Valid helpers conflict.** In `onCast`, `~condition=isTarget` works with a fixed delay. Combining it with `~delayMs=beforeCastEnds(500.0)` requires two incompatible record types. The same instruction compiles as `boss.cast(..., ~condition=isTarget, ~at=BeforeCastEnd(500.0))`. With `onGainsEffect` and `beforeExpiry`, changing `isTarget` to `isEffectTarget` makes it compile. Both check the same identity. The author currently needs to know which record another argument chose.

An acceptance test for a repair should cross these boundaries in both directions. Add a field to a short rule, expand it to a record and move a constant answer out of a selector. Preserve the valid inputs and delivery behavior. Reject the invalid ones before combat. Keep the distinct receipt, guard and delivery times.

### Which special cases earn their place

- **Keep the distinction between execution and hit.** A target row and a deduplicated action answer different questions. A role-only selection is possible in principle. First find a real delivery-time role decision on an execution. A receipt filter is not interchangeable with silence at delivery.
- **Try the existing vocabulary first.** R11N Foregone Fatality's role-dependent severity compiled with `onTether`, a world-only choice and its original suppression. Heshuala's release compiled as `Mechanic.on(Mechanic.effectOn(boss, LosesEffect, [("F8B", ())])).read(shapes)`. The existing `onEffectLoss` avoids a dummy value and an unused stored fact. These were type probes, not replay-equivalent replacements.
- **Keep the useful shortcuts.** In [MechanicInput](../src/content/MechanicInput.res), `onEach` has eight direct sites in seven files. It covers both R2S's repeated reads and P9S's consumption on impact. `consumeOnCast` has three sites. The single `rule` site in Ihnuxokiy needs a delayed read, a fallback message with a diagnostic and consumption on attempt. `Once` maps to success, so replacing it blindly changes behavior. See the [removal trials](encounter-experiments.md#removal-trials).
- **Keep narrower claims for partnership and position.** Only P11S uses `partnerOf` in encounter code. It models one buddy per actor and returns names and link values for everyone else. That fits [Dark and Light](../src/content/encounters/06-ew/raids/p11s/P11sDarkLight.res). It does not establish a general model for simultaneous links. Of the two direct `Mechanic.at` sites, South Marble Rain uses the cast position. Keep the observed need without requiring every mechanic to understand geometry.
- **Do not promote every tested operation to the first lesson.** No direct encounter references to `Mechanic.actorOf`, `Mechanic.latestMarker`, `Mechanic.latest` or `Mechanic.react` were found. All have test coverage. The latter two also serve internal implementations. Lack of direct use alone is insufficient grounds for deletion.

### Evidence and limits

The source survey counted qualified references in 499 encounter ReScript files, excluding line comments. A separate registration probe captured 201 definitions and expanded event groups to 4,641 rows. It classified shared factories by identity and inspected inline choices separately. Of 1,014 response slots, 281 used target-dependent shared helpers on casts, markers, hits or gains, 26 used source-dependent helpers on casts, and three were authored choices. None of the 23 execution response slots used a target-dependent helper. The 1,540 direct alert rows contained neither owned IDs nor absolute expiries. All 15 direct target-index matches were action rows.

Among 192 function-valued delays, 77 directly mentioned `castTimeMs` and all belonged to casts. The 71 directly mentioning `durationMs` belonged to gains. This textual check cannot see through every delegated function. The failures above are reproduced authoring hazards. No existing encounter regression was established. The probes used synthetic normal log fixtures, not live ACT or a measurement of beginner performance.

## Event contracts after the audit

Start from the [observed log fields](../src/engine/log/LogObservations.res) and [deduplicated actions](../src/engine/log/ActionExecutions.res). A warning may read the world at delivery. Only an event carrying a recipient may select a response that requires one. Match criteria restrict which events arrive. They never manufacture missing data.

| Event            | Fields relevant to a warning            | Timing and action                            |
| ---------------- | --------------------------------------- | -------------------------------------------- |
| Cast start       | Ability, source, target, cast duration  | Schedule relative to start or cast end.      |
| Individual hit   | Ability, source, target, target index   | Match one row or each row. No cast deadline. |
| Action execution | Ability, source, action sequence        | Once per action. No recipient.               |
| Head marker      | Marker ID and target                    | No caster.                                   |
| Gain             | Effect, count, source, target, duration | Can warn before expiry.                      |
| Loss             | Effect, count, source, target           | No remaining duration.                       |
| Tether           | Link ID and both endpoints              | Match the intended endpoint.                 |
| NPC yell         | NPC and yell identity                   | No individual recipient.                     |

When a record can represent multiple events, its selector may rely only on their common fields. Keep receipt conditions separate from delivery choices. The former can prevent a task from starting. The latter can return silence after the task starts. Static messages use relative durations. Owned IDs and absolute deadlines require a delivered decision.

### Implementation and limits

- `635f97e0` shares the [log event records](../src/engine/log/LogEventTypes.res) with warning selectors. Two independent facts determine which shared responses fit an input, the presence of a source and the presence of a target. The delivery interpreter is shared. Short helpers narrow cast vs hit and gain vs loss. A combined binding exposes the intersection. Unknown inputs default to world-only choices and actor-independent responses.
- Named clocks carry their event family separately from the callback context. The type checker rejects crossing the cast and effect families. [Encounter compilation](../src/content/EncounterCompiler.res) checks the expanded kind before binding a delay function. This catches a hit with a cast deadline or a loss with an expiry. Custom delays can still consult state or other observations. Restricting every delay callback to a duration-only record broke legitimate decisions such as Byakko's target-dependent delay.
- `6b48de6e` delivers direct messages containing IDs, absolute expiries or substitution values through the response path. Ordinary fixed messages retain the static path. Explicit static log alerts are checked with the session schema during encounter compilation. The timeline and decision schemas remain separate.
- `a23005a5` gives `consumeOnCast`, `onEach` and `rule` one cast reader. `consumeOnCast` spends even a partial sequence on attempt. `onEach` with `Once` spends on a successful decision, including silence. `Repeat` retains the assignment. The [observation tests](../tests/rescript/content/Observation_test.res) check these differences. The general timer machine remains available for actual sequences of messages and timers.

**Specialization review.** Heshuala also passed all nine hunt tests when its release was written as `Mechanic.on(Mechanic.effectOn(boss, LosesEffect, [("F8B", ())])).read(shapes)`. Keep `onEffectLoss` because the loss itself carries no fact to store. P11S needs one partner and a view of other links. Its `partnerOf` contract still assumes a single partner per actor. No new graph abstraction or geometry requirement was added. Keep `at` for capture and deadline reads, and `onTargets` for the distinct first-row and suppressed-row rules. The less common operations exercised only in observation tests remain available.

**Recheck.** Recompiled the 16 × 9 matrix. Hits, gains, losses and tethers expose their event fields. Execution helpers and the execution record allow world and source questions and reject a target-dependent response. The [compiler tests](../tests/rescript/content/WarningInputs_test.res) and [normal session tests](../tests/rescript/content/TriggerResponseContracts_test.res) cover accepted and rejected cases. The safety claim concerns typed warnings and named deadlines. A manually annotated generic `condition` can still claim fields the event lacks. For example, a gain-only context on a cast condition or `isTarget` on a raw execution record can silently filter a valid event. A cast match with `targetIndex` is rejected when compiling the encounter, not when compiling ReScript. Untyped external bindings still require runtime checks.

**Verification boundary.** Across 201 definitions, the registration probe found the same event families, matchers and order. All 28,392 synthetic response results agreed. The 5,089 encounter tests produced the same 7,733 nonempty batches containing 8,136 alerts including ordering metadata. The comparison retains order within a batch and ignores worker interleaving. It does not establish identity of all internal traces. The full suite passed 7,740 tests with 40 skipped. The production build passed with a bundle-size warning. Live ACT behavior was not measured.

### How much typing should conditions share?

Use the existing log records when a condition reads event-specific facts. This works today on a cast with no other callback constraining the context.

```rescript
~condition=({event}: castContext) => event.castTimeMs > 0.0,
```

For a gain, the corresponding annotation is `Responses.context<gainInput>`. A local record can pair `event: castInput` with the encounter's own state. These annotations check field access. The generic registration site still trusts the author's choice of event.

At `39c3706a`, 201 expanded definitions contained 1,333 condition registrations including cues, excluding group conditions and guards. Of 780 distinct function references, 46 appeared under multiple event kinds, accounting for 430 registrations. In particular, `isTarget` served 75 markers, 50 casts, 16 gains, eight tethers and six hits. It only needs a target ID and the player's identity.

In a scratch build, fixing six short log helpers and both enemy cast and hit helpers to an event-specific record with world, state and time produced diagnostics in 46 files on the first pass. The condition also constrained custom delays and state updates through the common callback type. Restricting the experiment to the two enemy helpers left three failing files. Isolating the cast condition with an unchecked conversion removed the two update failures. FruFrost's shared `inMechanic(Mirror)` still failed even though it only reads state.

| Cast condition compiled in isolation          | Current | Fixed receipt |
| --------------------------------------------- | ------- | ------------- |
| Inferred `event.castTimeMs`                   | No      | Yes           |
| Explicit `castContext` reading the same field | Yes     | No            |
| Incorrect gain context reading `effectId`     | Yes     | No            |
| Shared `isTarget`                             | Yes     | No            |

ReScript distinguishes named records even when the fields a predicate reads are available on both. Keep the current registration signature and reuse event types in readers. Revisit stronger enforcement if it can preserve shared predicates and independent callback inputs without unchecked conversions. Receipt-time conditions must still run before scheduling. Moving them into a delivery-time selector changes which events start work.

### What do authors declare themselves?

The [type inventory](encounter-author-types.csv) covers all 499 encounter ReScript files at `39ec69ed`. 370 modules declare 2,298 types, including an inline `@unboxed` declaration. A search for `type NAME = {…event: …` found 291 non-generic declarations. Including generic parameters and multiline records gives 329 direct event fields. Neither count includes fields inherited solely through record spread.

| Primary role                  | Declarations | What to review                                                  |
| ----------------------------- | -----------: | --------------------------------------------------------------- |
| Domain and other local values |          813 | Preserve encounter vocabulary, including values stored in state |
| State roots and aliases       |          228 | 118 records and 110 aliases                                     |
| Named memory and captures     |           59 | Preserve the mechanic's unit of recall                          |
| Configuration                 |           23 | Keep choices visible                                            |
| Event views                   |          343 | Check what the reader actually needs                            |
| World and actor views         |          168 | Preserve narrower dependencies where useful                     |
| Callback contexts             |          594 | Check combinations of event, state, clock and world             |
| Rules, matches and results    |           70 | Check what an author must repeat to register a mechanic         |

The inventory keys declarations by module and name. Roles are a source-level triage using the [input study](encounter-input-views.csv), field names, referenced types and naming conventions. The domain bucket includes remaining local types. The memory bucket only identifies explicit state and capture names. A stored clone can also be a domain value. A reader's type alone cannot tell us whether it repeats engine knowledge or deliberately limits dependencies.

Of 959 event, world and context records, 572 share their whitespace-normalized spelling with another record in the same role. Local names can refer to different types. For example, 61 contexts say `{state: state}`. Sharing their spelling would still leave the author responsible for the encounter's state.

#### Two isolated changes with the existing API

1. **Import the fight module.** FRU and TOP already open their state modules in eight and seven files respectively. Replacing adjacent state and context aliases with `open! Fight` in 67 files removed 134 aliases at the cost of 67 broad imports. This included nine R12S files. With plain `open`, rebuilding and restoring failing modules in rounds left only SildihnSilkie and SildihnShadowcaster. Shadowing warnings matter when a future addition to the fight module can change which name a rule resolves. Keep explicit aliases by default. In the same build Ruminator also compiled using `context<castInput>` and `context<ActionExecutions.fields>` directly.
2. **Share a one-field input.** All 52 local `{abilityId: string}` declarations could use the existing `EncounterDefinition.castId`. This preserves the small interface but loses meaning at Rubicante's `ordeal-impact`, which reads an action execution. Keep the distinction visible. If sharing this shape, first try a neutral name such as `abilityId` in the existing definition and retain meaningful context names like `impactContext`.

The CSV trial column marks each tested declaration. Each experiment passed all 5,089 encounter tests across 226 test files. Both builds emitted byte-identical JavaScript for all 499 encounter modules compared with the unchanged checkout. Neither experiment establishes that wider imports or renamed types will read well for the next author.

R12S has 20 rule declarations compared with three each in FRU and TOP (module prefixes). In [R12sMana](../src/content/encounters/07-dt/raids/r12s/R12sMana.res), the author describes spawn, placement and removal in four record types before writing the handlers. Compare that group with direct bindings next. Check whether a change in the guide can stay in one place, whether the three steps remain together in order, and whether the same events still update and clear the spheres.

### Which rule declarations earn their place?

The [rule comparison](encounter-rule-types.csv) accounts for all 70 entries marked `rule` in the inventory, across 28 modules. Each row records a primary recommendation based on the consumer. A single mechanic can have several recommendations. For example, Frost needs a shared lifetime even though the two match records can use ordinary types. The inventory is a starting sample. Companion types such as TOP's `flareGroup` and R1N's `members` fall outside those 70 entries.

| Comparison        | Types | Evidence                                                                                  |
| ----------------- | ----: | ----------------------------------------------------------------------------------------- |
| Direct bindings   |    12 | Rewrote four R12S groups in isolation                                                     |
| Reuse or infer    |     8 | Tried six modules without changing the engine                                             |
| Shared group      |    23 | Traced state, cancellation and round boundaries. Tested selected state dependencies below |
| Specific contract |    19 | Compared required fields and callback results with available bindings                     |
| Result or alias   |     8 | Traced consumers of partial state updates and specialized decisions                       |

#### Can a reader follow the guide in order?

In [Mana](../src/content/encounters/07-dt/raids/r12s/R12sMana.res), the guide says to track each sphere as it appears, record its placement and forget it on removal. The three callbacks share `state.mana.spheres` across the fight. They can stay adjacent in the rule list.

```rescript
bindCombatantName({
  id: "mana-spheres-added",
  eventKind: AddedCombatant,
  match: {name: "Mana Sphere"},
  updateState: spawn,
}),
bindCastExtra({
  id: "mana-spheres-placed",
  eventKind: AbilityExtra,
  match: {id: One("B4FD")},
  postRun: place,
}),
observeActor({
  id: "mana-spheres-removed",
  eventKind: RemovedCombatant,
  condition: known,
  updateState: remove,
}),
```

This removes four declarations but asks for three names in place of one. A fourth observation can be added at its point in the sequence without editing a second list of event kinds. The same trial covered Replication's cast, hit and understudy spawn, the entrance assignment and pattern, and the two Slaughtershed signals. The last pair used separate IDs in place of constant instance keys. Replication kept its ability-dependent key.

All 5,089 encounter tests passed. A probe of [logRules](../src/content/EncounterCompiler.res) compared expanded registrations in array order, replacing callbacks with a presence marker. Both versions produced 99 entries with the same event kinds and matchers in sequence. Twelve changed ID and ownership metadata, three lost a constant instance function, and 82 changed numeric order. [RuleEffects](../src/engine/session/RuleEffects.res) writes that number into alert ordering metadata. This is an authoring comparison, not a trace-preserving migration.

#### What breaks when the handlers stop sharing memory?

In a separate negative control, [SessionRules](../src/engine/session/SessionRules.res) used the expanded rule ID in place of the group owner only when constructing the local state key for five groups. Actor and instance, trigger identity, scheduling declarations and event order stayed in place. The encounter suite reported 19 failures.

| Mechanic                  | Failures | What the group connects                                                               |
| ------------------------- | -------: | ------------------------------------------------------------------------------------- |
| R1N Mouser                |        9 | Teleport tile, delayed cast and actor reset                                           |
| P7S Harvest               |        4 | Tether collection and the first qualifying deadline                                   |
| Excitatron Frost          |        3 | Cast warning and an earlier or duplicate gain                                         |
| TOP Unlimited Wave Cannon |        3 | Flare collection and the later position query                                         |
| R12S Mortal Slayer        |        0 | The spawn handler owns the notification timestamp. The hit clears orbs in fight state |

Mortal Slayer still needs a spawn matcher combining name and base ID. A passing control does not establish that the ordinary spawn binding can express it. Conversely, Stigma's two exits share a cancellation ID even without shared local memory. Check references to the group before splitting it.

#### What can change independently of grouping?

- Inferred both ReplicaPosition function signatures and used `positionRule` directly in Summerford.
- Tried `castMatch` and `effectMatch` inside Frost. They accept more filters. Kept P7S and R12S result names as aliases for `Mechanic.decision` and `Mechanic.sharedDecision`. P7S also gains an optional retraction field.
- Replacing Seiryu's Kanabo resolver with `dynamicAlert` dropped the default speech key in three tests. Using `resolvedCue(Responses.withResolver(Callouts.build(key, None), {resolve}))` preserved the default. DSR's Mortal Vow also needs fight state, so the same substitution does not fit.

The corrected reuse trial passed all 5,089 encounter tests. All experiments ran in a scratch checkout. No live ACT or game session was exercised.

**Authoring decision.** Ask which observation must share a lifetime with which later action. Use adjacent ordinary bindings when fight state carries the answer and the extra IDs are meaningful. Keep one group where a reset, collection window, suppression or cancellation belongs to the sequence. Preserve a specialized contract when the ordinary binding would discard a required fact. Start with the guide's first observation in either form.

### Can authors group ordinary triggers without restating the handlers?

**Keep the current API for now.** At `975fb197`, all six owners of the [23 group declarations](encounter-rule-types.csv) needed at least one operation missing from the obvious standalone binding. Giving ordinary triggers a common ID would still leave those operations unexpressed. The useful commonality in TOP and P7S is a round with an ordered list of handlers for one event kind.

| Owner                | Types | Compile probe against an ordinary binding  | What the author must preserve                                                           |
| -------------------- | ----: | ------------------------------------------ | --------------------------------------------------------------------------------------- |
| Stigma Dreamscape    |     4 | `observeActor` rejects a name match        | Both defeat and removal cancel through one exit ID                                      |
| Excitatron Frost     |     6 | `Instanced.ability` rejects capture        | Snapshot cast expiry and let a gain for the same caster cancel the pending warning      |
| P7S Harvest          |     4 | `bindTether` rejects a once-per-round task | Collect before evaluating three independently keyed deadlines                           |
| TOP Wave Cannon      |     2 | `bindAbility` rejects preRun               | Read the flare casters for this round before the delayed position query                 |
| R1N Mouser           |     5 | `observeActor` rejects instance            | Match the movement actor to the cast source and clear pending work on actor replacement |
| PersonalTargetWindow |     2 | `bindMarker` rejects collect               | Record personal evidence even when the next delivery is suppressed                      |

These probes test specific signatures. [MechanicHandler](../src/content/MechanicHandler.res) already supports collection and local initialization, but its ordinary handler list lacks the round boundary, per-actor key and position request used here. Its shared handler has a different callback contract. Blindly converting single members to one-element arrays also changes IDs because [groupRules](../src/content/EncounterCompiler.res) appends an index for array members.

#### Three scratch trials

1. **Nest one-use records.** Inlining fields inside the event record compiled for TOP and Stigma. Overlapping record labels triggered warning 30 (an error here) in Frost, P7S and Mouser. A callback's return position did not accept an inline record in PersonalTargetWindow. This still required writing the fields in advance.
2. **Share generic handler records across all six.** The prototype used ordered arrays for repeated kinds, typed helper calls under literal event keys for mixed groups, and a shared step record for PersonalTargetWindow. It retained the local result types for Frost, Mouser and the personal window. Encounter files lost 104 lines against 64 new helper lines. But `"StartsUsing"` could contain a gain handler, and a cast decision could return `42`. The generic window needed five type parameters and an explicit player context projection. Reject this version.
3. **Restrict the helper to rounds.** Keep the other four owners unchanged. Expose only cast and tether arrays, each fixing its matcher. Use the same local type for `preRun` and `Mechanic.decision`, and let the engine supply the event key. The following is the TOP prototype, not a public API.

```rescript
let unlimitedWaveCannonDodges = GroupTrial.casts(
  "unlimited-wave-cannon-dodges",
  ~startOn=One("unlimited-wave-cannon"),
  [
    {
      match: flareCast,
      preRun: ({event, localState}) => collectFlare(localState, event.sourceId),
    },
    {
      match: waveCannonCast,
      preRun: collectEarlierFlares,
      delayMs: 1500.0,
      request: flarePositions,
      postRun: flareDodge,
    },
  ],
)
```

P7S supplied two start IDs and a group condition. Its four steps stayed in guide order. The narrower version rejected an effect matcher on a cast, an integer decision and a string local result following an integer update. A match-only step still compiled. The generic context does not prove which event fields the callback reads. TOP also had to reconstruct its diagnostics and alerts to return a local decision instead of its existing fight decision. The two files lost 39 lines against 29 implementation and 13 interface lines in the scratch helper. Those are the only two explicit round declarations in the encounter corpus. Neither served as an independent validation case.

**Verification.** Trials 2 and 3 each passed 5,089 encounter tests in 226 files. A registration probe compared 201 definitions and 4,653 expanded log entries against the baseline. IDs, group membership, declaration order, round boundaries, matchers, constant settings and callback presence agreed. The probe used the actual expansion functions with a recording binder and replaced functions with a marker. It cannot establish identical callback behavior, traces or live ACT delivery.

**Decision for the next author.** Write the observations in guide order first. When a round opens, keep the opening event next to the collection and delivery steps. For mixed events, keep the typed event map until a replacement can pair a kind with its handler once and preserve the existing result types. Revisit the round helper on an independently authored mechanic that can use it without adding fields or rewriting an existing decision.

### Which implicit rounds belong to the engine?

**Decision at `931cddce`.** Keep the explicit round contract used by TOP and P7S. In a guide, “start the next set” can mean three different things. The author may need to forget an assignment, cancel a pending warning, or ignore input until an opening signal. Ask about each effect independently. [MechanicRounds](../src/engine/session/MechanicRounds.res) closes admission until a named trigger is accepted, tracks task reservations and replaces the ledger on reopening. [SessionRoundWork](../src/engine/session/SessionRoundWork.res) also deletes that group's local entries and cancels pending work. It cannot infer which fields of fight state need to survive.

#### Screen across the corpus

The [round screen](encounter-round-screen.csv) lists all 201 definitions across the 499 encounter modules. Only TOP and P7S explicitly declared a round. In an isolated build, the 5,089 encounter tests passed while a probe compared JSON snapshots of shared and local state at collection, admission commit and active delivery in [SessionRules](../src/engine/session/SessionRules.res). It recorded 26,384 writes with a serialized difference, including first local writes, in 196 definitions. A write can include both owners. The five other definitions had no observed changes at these hooks. These numbers describe test activity, not game frequency.

The second pass compared nonempty prior values at the leaves of the registered initial state. Where no nonempty initial record was available it checked the previous top-level fields. It found signals at **447 distinct encounter and trigger pairs in 134 definitions**. Entries are `trigger@path`, with a local owner prefix where it differs from the trigger. Repeated observations are collapsed and actor keys normalized. Columns are checked in this order per change.

| Signal  | Definitions | Interpretation to check in source                                       |
| ------- | ----------: | ----------------------------------------------------------------------- |
| clear   |         124 | A populated value became absent, null, an empty list or an empty object |
| shrink  |          21 | A list or dictionary lost entries while remaining nonempty              |
| restore |          56 | A scalar returned to its registered default                             |
| one     |           4 | A number fell to one without matching the preceding cases               |

The columns overlap by definition. An actor disappearing can shrink a dictionary. A repeated ordinal can advance without clearing anything. An already empty collection can reset invisibly. This screen does not see unchanged writes, all owner disposal paths or every late-created nested field. The source review therefore also followed cancellation IDs, phase transitions and references to previous assignments. The 447 pairs are leads, not distinct mechanics.

#### Test whether a start is required

Ten candidate families were selected for their explicit reset or collection signal, including delayed work, repeated casts and pre-start evidence. The scratch probe associated selected downstream trigger IDs with a separate round only in encounters declaring the proposed opener. It preserved the original IDs, matchers, owners and fight-state writes. An initial unscoped trial incorrectly picked up R8S through a shared Moonlight ID and was discarded. The scoped comparison covered 11 definitions with matching rows.

| Proposed opener                    | Downstream observations                                  | Before opening / matched | Tests failing with admission alone |
| ---------------------------------- | -------------------------------------------------------- | -----------------------: | ---------------------------------: |
| P10S `bonds-start`                 | Plan, first reminder and followup                        |                   0 / 56 |                                  0 |
| R8N `moonlight-reset`              | Quadrants, dash count and movement                       |                   7 / 25 |                                  1 |
| P6S `cachexia-start`               | Predation side, bait order and first/next hits           |                   9 / 18 |                                  2 |
| Zodiark EX `eclipse-start`         | Stars and explosions                                     |                   0 / 12 |                                  0 |
| R9N/S `blast-beat-start`           | Bat tracker and three ring warnings                      |                  4 / 248 |                                  0 |
| Rokkon `sparks-round`              | Status, Scurrying Sparks and followup                    |                    0 / 7 |                                  0 |
| Rokkon `wailing-round`             | First impact, status and first Wailing                   |                  14 / 46 |                                  2 |
| Mount Rokkon `kasumi-round`        | Kasumi-giri                                              |                    0 / 5 |                                  0 |
| R12S `slaughtershed-dodge-collect` | Sequence and followup                                    |                   0 / 25 |                                  0 |
| P12S `engrave-round`               | Crystal tether, tower target, beam, soak and first tower |                  11 / 25 |                                  1 |

Counts are from the strict trial, before per-rule conditions. A failed assertion can truncate later inputs. Of 467 matches, 45 occurred while closed. They include rows that an existing condition could already reject. A zero does not prove the opener is guaranteed in game.

| Trial on the same ten families                                    | Failed / 5,089 | What changed                                                                |
| ----------------------------------------------------------------- | -------------: | --------------------------------------------------------------------------- |
| Block admission before opening, leave task ownership alone        |              6 | Lost behavior in R8N, P6S, both Wailing difficulties and P12S               |
| Also discard tagged local memory and pending work at the boundary |              9 | Three additional R8N assertions reported `roundClosed` instead of `trigger` |
| Allow pre-start observations and discard tagged work on reset     |              3 | Only the three R8N cancellation reason assertions failed                    |

The last trial also bypassed the original cancellation checks for six tagged tasks that already named their opener (Bonds first, both Moonlight tasks, both Predation reminders and Engravement's first tower). It retained the encounter's explicit state changes. This tests a possible lifetime policy. It does not show that the domain resets could be deleted. A cancellation trace is observable even when the alert disappears at the intended time.

**Independent check.** P12N Wings looked like an especially clean start and end pair. Gating the marker and two followups between `clear-wings` and `complete-wings` failed one of 18 [P12N tests](../tests/rescript/encounters/RaidP12n_test.res). The final hit clears all three slots. The next marker can populate the first slot without a fresh cast. Clearing and immediately listening again is part of that contract.

#### Read the fight before choosing a lifetime

- **Early evidence.** [P12S Engravement](../src/content/encounters/06-ew/raids/p12s/P12sEngravement.res) explicitly carries crystals from round zero into round one. The [tower test](../tests/rescript/encounters/RaidP12s_test.res) sends four tethers before the first impact. R8N also accepts Moonlight evidence after an observed pull. Wailing lets an impact establish the first round without erasing statuses.
- **Partial refresh.** R4S Sunrise clears cannons and the tower axis while preserving debuffs. A delayed position result checks both phase and round. In DSR, [Dive](../src/content/encounters/06-ew/ultimates/dragonsongs-reprise/DsrDive.res) copies previous assignments and looks them up on later waves. The phase transition also preserves marker offset, knights and dragon. Each reset has a different owner.
- **Ordered progress.** [FRU Frost](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFrost.res) advances Diamond → Mirror → Rampant → Finished. Cast and impact can identify the same step. Reopening on both would clear evidence twice. R10S Snaking counts only advances that change the later swap order. P10S Bonds uses the ordinal for lead time even after it replaces the current plan.
- **Concurrent readers.** [R12S Slaughtershed](../src/content/encounters/07-dt/raids/r12s/R12sSlaughtershed.res) records a dodge, reads it for the sequence and clears it on a followup. A marker timer also consults it. The opener can itself schedule a knockback warning. The trial covered only the sequence and followup. R12S Mana removes individual spheres, and Replication advances fight phases. Neither implies that all work should end together.
- **The first row also supplies data.** R9N/S Blast Beat uses the same signal for the reset, bat tracking and ring warnings. Suppression separates cycles. Moving the opener below the tracker could discard the first bat. Keep these neighbors in guide order.

The best next comparison is **P10S Bonds**. Its three consumers all matched after the opener in this suite, and a keyed reminder already cancels on the next start. It spans gains and executions, so the single-kind round prototype cannot express it unchanged. Compare one ordinary cancellation declaration with the cost of a shared lifetime, preserving the round-dependent lead time and the followup's use of the completed plan. No new API is justified by the screen alone.

All interventions used synthetic encounter tests in a scratch build. They describe behavior the repository exercises, including partial histories. They do not establish that each history occurs with normal live logs.

### Does P10S Bonds need resetOn?

**Keep the four ordinary bindings.** The guide gives the cast two responsibilities. Advance the sequence number and forget the old plan. Only the first reminder needs cancellation. In [P10sBonds](../src/content/encounters/06-ew/raids/p10s/P10sBonds.res) the plan is shared by two gain handlers and the execution followup. No other mechanic reads it. Local ownership is viable, but the extra grouping changes trace identity and alert ordering metadata.

At `f6dd4d61` the author could express the source of truth once using existing helpers. This is a scratch example.

```rescript
let effectMoves = matchEffects([("DDE", Spread), ("DDF", Partners), ("E70", RoleStack)])
let bondEffects = {effectId: Many(effectMoves.keys)}
let startId = "bonds-start"
```

Both gain rules use `bondEffects`. Collection switches on `effectMoves.require(event.effectId)` after the match. The reminder checks `effectMoves.get(event.effectId)` against the planned first move. The opening cast uses `startId`, and the reminder keeps `cancelOn: {triggerId: One(startId)}`. The plan still runs first, so the reminder sees the updated assignment. The two handlers have different jobs even when the same row feeds them.

| Scratch variant                         | What the author decides                                                                                                        |
| --------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| Ordinary bindings with shared constants | Give the start and both gain matches a single definition. Retain the explicit cancellation on the only pending rule.           |
| Ordinary bindings with a match table    | Also derive eligibility and move identity from one table. Preserve the declaration order and IDs.                              |
| Existing `Mechanic.make`                | Move Bonds out of fight state. Install the cast with `preRun`, two gains and the execution, and keep explicit cancellation.    |
| Prototype `Mechanic.make(~resetOn=…)`   | Move the named cast to a reset parameter. Install it first and add its trigger ID to cancellation lists of the other handlers. |

The prototype registered a named cast before the gain and execution handlers. The author still had to define the transition.

```rescript
let startBonds = ({localState}: input) => newBonds(localState.round + 1)
let rules = [
  Mechanic.make(
    ~id="bonds",
    ~initial=() => newBonds(0),
    ~resetOn=Mechanic.cast({
      id: "bonds-start",
      match: {abilityId: One("82A1"), source: boss},
      preRun: startBonds,
    }),
    [plan, firstReminder, followup],
  ),
]
```

Here the three names stand for the two inline gain handlers and the execution handler in the experiment.

The initial state is round zero. The four lead times are 13, 5, 7 and 9 seconds. The existing `resetOnExecution` listens for an execution and restores the initial value. Here the start is a cast, and the next plan inherits the ordinal. The reset parameter saved one cancellation reference. It did not determine the effect key, `KeepPending`, the lead time, or when to stop accepting gains after the impact.

The trial changed the handler installation signature and adapted the timer machine's installer. It required a named reset handler at registration, did not reset suppression windows and did not extend timer machines with reset behavior. Applying the cancellation to every sibling would also make a future reminder that should survive the cast harder to express. These are prototype limits. The existing engine already honors trigger cancellation and protects work admitted on the same input.

#### What the comparisons caught

Three scratch scenarios supplemented the 12 [P10S tests](../tests/rescript/encounters/RaidP10s_test.res). They checked four successive lead times with a duplicate gain, a restart exactly when the previous warning was due followed by reuse of both effect keys, and gains before the first cast. The last two are contract probes, not claims about normal fight timing. Removing cancellation while keeping the local reset left two old tasks pending at the restart and failed the new test. Resetting the value alone did not cancel scheduled work.

The focused driver recorded 111 log and tick results, including 41 alerts, 103 trace entries, pending policy IDs, keys and deadlines, and content failures. Both ordinary variants matched the original recording byte for byte. The two grouped versions matched each other byte for byte. Relative to the original, grouping changed `authorOrder` on 38 alerts and `ruleId` on 96 trace entries. All other recorded fields agreed, including both trigger cancellation reasons. The comparison excludes internal state layout. It cannot prove that changing order is safe with simultaneous unrelated alerts.

A second negative control kept cancellation but restored `newBonds(0)` on every cast. Seven of the 15 focused tests failed. The round-zero fallback gives five seconds of warning instead of the first round's thirteen. For a 20-second spread received at 1,000 ms, the first warning moves from 8,000 ms to 16,000 ms.

The table, local state and reset parameter trials each passed 5,092 encounter tests in 226 files, including the three extra scenarios. The scratch changes were restored. These checks used synthetic scenarios only. For a future edit, use the table to remove duplicate eligibility decisions. Reconsider automatic cancellation only when several independent pending handlers must end together.

The [encounter-wide knowledge survey](encounter-knowledge.md) follows the Bonds question through all 201 entries, including separate collection, cancellation and guide-order decisions.
