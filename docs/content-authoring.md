# Content authoring

Register encounter reactions in ReScript, write predicted timelines and control flow in KDL, and keep localized content in TOML. Live input and replay use the same engine. Runtime loading of external user-authored files is not supported; content is compiled with the project.

Write the encounter in guide order. A fixed warning can stay a single `boss.cast`. When a later step needs an earlier observation, keep the observation and its consumer together and give the mechanic an initializer. The [session](../src/engine/session/CombatSession.res) prepares the ordered handlers once. Handlers on the same input see earlier committed changes. Keep silent collection before its consumer, including when the announcement itself is suppressed. Check a second pull after a wipe when adding state or delayed work.

| Reference                                                                  | Owns                                                                     |
| -------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| This guide                                                                 | Encounter structure, rule authoring, ownership and verification workflow |
| [Encounter design](encounter-design.md)                                    | Current principles for ownership, guide order and API changes            |
| [Encounter theory](encounter-theory.md)                                    | Choosing evidence, timing and state lifetimes under incomplete input     |
| [Timeline format](timeline-contract.md)                                    | KDL grammar, synchronization and execution                               |
| [Translation](translation-contract.md)                                     | Catalog tables, matching, interpolation and fallback                     |
| [Authoring API](../src/content/EncounterDefinition.res)                    | Encounter definitions, typed rule bindings and shared responses          |
| [Checked example](../tests/rescript/fixtures/TimelineAuthoringExample.res) | Real cue declarations compiled and tested with the project               |

## Writing in guide order

An author should be able to write the mechanic one sentence at a time, in the order a guide explains it. Guides sometimes give the answer first ("go opposite your partner"), then explain how to identify the partner. Others start with the tell. Preserve either order. The order of arrival of combat logs is a separate concern.

### What do I need to learn for this instruction?

Start with the sentence you want to change. Pick the row that matches the question it raises. You can write a role check without learning how to collect events, or remember a sequence without looking up a player.

| What the guide adds                              | Decide now                                                                                                    | Example to follow                                                                                  |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| Warn everyone when the boss starts casting.      | Identify the caster and cast IDs. Choose the warning and its severity.                                        | [First raidwide](#first-exercise-from-a-raidwide-to-flip-and-twist)                                |
| Warn only the marked player.                     | Check whose marker it is. Keep any bookkeeping that everyone needs outside the personal warning.              | [P3S headMarker](../src/content/encounters/06-ew/raids/p3s/P3sEncounter.res)                       |
| Tanks take the tower. Everyone else avoids it.   | Choose the instruction for each role. P10N says “watch towers” when the role is unknown.                      | [P10N announceStep](../src/content/encounters/06-ew/raids/p10n/P10nEncounter.res)                  |
| Repeat the last three directions.                | Decide which observations belong together, their order and when the next sequence begins.                     | [Remembering directions](#when-the-next-cast-needs-the-last-three-directions)                      |
| Use my assignment when the cast ends.            | Identify what stays fixed from the cast and what may change before the warning.                               | [Reading at a deadline](#reading-a-value-at-a-cast-deadline)                                       |
| React when one of the two recorded clones casts. | Match the caster against the stored identities.                                                               | [R12S matchesClone](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res)                    |
| Clear the wave once all its clones disappear.    | Decide how to establish that each clone has gone. Sophia checks for an absent generation on every tracked ID. | [Sophia Unreal](../src/content/encounters/06-ew/trials/sophia-un/SophiaUnrealClones.res)           |
| Use a position observed during this step.        | Check both how old the sample is and whether it was taken after the step began.                               | [DSR position queries](../src/content/encounters/06-ew/ultimates/dragonsongs-reprise/DsrState.res) |

When copying a rule, change one fact that should change the instruction and one that should leave it alone. For P10N, swap tank for healer, then healer for another non-tank role. For a deadline, change the assignment during the cast while keeping the attack fixed. These checks tell you which parts of the example you need to understand before reusing it.

When adapting [P10N's tower call](../src/content/encounters/06-ew/raids/p10n/P10nEncounter.res), keep the `roleContext` parameter annotation while editing the three branches. It tells the compiler which `world` record to use. Revisit that type when the new instruction needs another input.

If the encounter already exists, [add one raidwide](#first-exercise-from-a-raidwide-to-flip-and-twist) beside another cast by the same boss. Keep its registration. For a new encounter, start with the hunt below.

### Start by copying a hunt

For a boss that gives one warning per cast, copy the three source files from [Starcrier](../src/content/encounters/07-dt/hunts/starcrier/) into a new [encounter directory](#encounter-files). Compare your edits with [Cat's Eye](../src/content/encounters/07-dt/hunts/cats-eye/) if you want a finished example.

1. Rename the ReScript module and change `~id`, `~zoneId` and the name in `castFrom`. In both catalogs, change the key under `[names]` to the same English name. Keep `"$&"` in English and supply the name from the Korean log in Korean.
2. Replace the original casts. Copy the raidwide line first. Change the rule ID and ability ID. Keep `global.aoe` and `~options=info` if the same warning fits.
3. For a custom instruction, add a key under `[messages]` in both catalogs. For example, Cat's Eye needs the landing warning to last 7.5 seconds.

   ```rescript
   cast("jump-away", One("966E"), callout("faceAwayLanding", ~options={durationMs: 7500.0})),
   ```

4. Copy a [field hunt test](../tests/rescript/encounters/HuntFieldHunts_test.res). Check the expected zone from the target fight separately. The replay starts in the zone declared by the encounter, so a leftover zone can pass every cast check. Use the Korean actor name in a cast input and check the rendered instruction in both languages. This exercises name matching as well as the text players see.

You can add a marker or status rule to the same `casts(...)` list. [Mousse Princess](../src/content/encounters/06-ew/hunts/mousse-princess/MoussePrincessEncounter.res) registers both status gains and casts this way. The separate [`boss.casts(...)` method](#first-exercise-from-a-raidwide-to-flip-and-twist) gives cast IDs names for later use.

### When the next cast needs the last three directions

[Starcrier](../src/content/encounters/07-dt/hunts/starcrier/StarcrierEncounter.res) is enough for “call left or right now”. For “call them now, then repeat all three in order”, open [Rrax](../src/content/encounters/07-dt/hunts/rrax/RraxEncounter.res). Follow one direction through the file.

1. Keep the immediate call. In `collect("left", Left, ["912C", "912E"])`, `"left"` selects the message and `Left` is the value to remember. The same `boss.cast` both announces it and appends it with `~updateState`. Two left casts count twice.
2. On `9132`, `boss.decideCast` runs `finish`. It reads the ordered directions and returns the announcement with `~state=initialState()`. That last part makes the next sequence independent.
3. Give the hunt its starting state with `HuntCasts.encounter`, `~zones=Zone("4A5")` and `~initialState`. This hunt tracks the caster, so a new actor starts fresh too.

If you already copied `castFrom`, keep unrelated fixed calls. Share one source name between `castFrom(source)` and `enemy(source)`. If you already know the hunt needs memory, start with `HuntCasts.encounter` and `boss.cast` for the fixed calls. Add the initializer when you add the first remembered value.

[Replay two rounds](../tests/rescript/encounters/HuntRrax_test.res) with the same actor. Expect left, left, right on the first release and right, left, left on the second. One successful release cannot tell you whether the next one starts empty.

### First exercise: from a raidwide to Flip and Twist

Work inside the existing [R5S encounter](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res). These excerpts reconstruct part of its rules. Reuse its `boss`, translations and encounter registration. Each step below shows only the lines that change. Stop as soon as the guide has no more instructions for you.

**“Warn everyone about the raidwide.”** Put one entry in the rules array. Either cast gives the same warning.

```rescript
boss.cast("raidwide", ["A723", "A770"], bigAoe()),
```

**“Tell me which formation Flip shows.”** You already know enough to write both calls.

```rescript
boss.cast("role", ["A780"], callout("stored.roleGroup", ~options=info)),
boss.cast("party", ["A781"], callout("stored.lightParty", ~options=info)),
```

**“Use that formation for the next Twist.”** Now two instructions need the meaning of each Flip ID. Move the two meanings above the rules array.

```rescript
let flip = boss.casts([("A780", "roleGroup"), ("A781", "lightParty")])
```

Replace the two Flip calls with the first line below. Check that both previews still work. Then add the second line using the encounter's existing `twist` table and `announceTwist` calculation. Those supply the hit count, direction and wording.

```rescript
flip.on("flip", Decide((_, mechanic) => announce("stored." ++ mechanic, ~options=info))),
Mechanic.onEach("twist", twist, ~latest=flip, ~access=Once, announceTwist),
```

Why `Once`? Walk through a second Twist before another Flip. The first Twist uses the formation. The second has no formation to announce. In [R2S](#sharing-a-cast-assignment), another attack can still use the same assignment, so that reader uses `Repeat`. The number of preview calls tells you nothing about this choice.

Check the lifetime separately. Try Flip, wipe, then Twist in the next pull. Expect `twist.unknown` because the previous assignment has expired. See [session branch tests](../tests/rescript/encounters/SessionBranches_test.res) for checks that reuse a retained frame before a deadline or wipe.

**“I only want the Twist call.”** Delete the `flip.on` line. Leave the table and `onEach` alone. Try `A780 → A781 → A735 → A728` in the [R5S test driver](../tests/rescript/encounters/RaidR5s_test.res). Expect silence twice, then `twist.lightParty`, then `twist.unknown`. The reader remembers the latest Flip even when nobody announces it.

### Choose the declaration for a step

Start with a short list of player-facing instructions. Give each step one identifiable declaration or branch. Keep the steps together in the encounter. Place the ID table at the first mention of a tell. A named calculation can precede its inputs when the guide starts with the answer. Pass it the domain values it needs. For a forward reference, use a function parameter or a local binding. Moving a later gameplay step ahead of an earlier one to satisfy a registration dependency is a design failure. A list of comments above reordered handlers does not recover the order.

For example, write R2S as "remember partners or spread, dodge the first hit, recall the formation, move on impact". The same assignment table supplies the first cue and both reminders. The reminder and the impact have independent lifetimes. An author adding the reminder should insert it between the dodge and impact without revisiting the earlier collection. In P11S, describe the colors, then the partner link, then the assignment. The link starts the wait even if a guide lists color first or a log reports it last.

The unit of composition is a gameplay step. Use the first row that captures the entire step. Keep ordinary ReScript calculations local. Keep registration order out of the explanation of why a decision works.

| What the guide says                                 | Write                                                                                                     | Ownership and boundary                                                                                                                                                                                                        |
| --------------------------------------------------- | --------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Dodge this cast or hit                              | `boss.cast`, `boss.execute`, or the matching event binding                                                | One event owns the call. A delayed call retains that event. Use `KeepPending` only when later receipts must leave the first deadline in place.                                                                                |
| Several attacks mean the same thing                 | `boss.casts` and its `.on`                                                                                | One table owns matching and decoding. Share it with later readers.                                                                                                                                                            |
| Remember a cast until a follow-up                   | `onEach` with `Once` or `Repeat`                                                                          | A successful silent decision spends a one-use value. Missing evidence permits retry. An impact can be the follow-up.                                                                                                          |
| Read a fact on each cast, possibly after a wait     | `rule`                                                                                                    | Each cast gets a deadline. Read current evidence then. Clear on every attempt, on a decision without a diagnostic, or never. Use `consumeOnCast` for an immediate required input spent on every attempt.                      |
| Wait from the first observation, then combine facts | `on(start).read(value)`                                                                                   | Name the start independently of the order of paired facts. Omit `read` for the start value itself. `consume` clears even on missing input. `oncePerPhase` admits retries until success and needs explicit phase cancellation. |
| Am I among the marked players?                      | `onTargets`                                                                                               | The first row belongs to the group. Close before suppression ends. Unknown membership must remain distinguishable from absence.                                                                                               |
| Lock one fact now and inspect another later         | `at`                                                                                                      | Capture at receipt, guard and read at delivery. Use an optional observation for a deliberate fallback.                                                                                                                        |
| A later step changes the plan                       | Typed local transitions, with timer messages when separate deliveries or pending status affect the choice | Name the transitions in guide order. Keep independent resets separate. Share encounter state only across independently owned mechanics.                                                                                       |

For “at the end of the cast”, decide whether the warning should fire at the [scheduled deadline](#combining-two-observation-times) (`CastEnd`) or when the hit is observed (`OnImpact` on a reader). If two casts are close together, ask whether a new assignment between them should still count. [Reader suppression](#sharing-a-cast-assignment) keeps collecting. [Cast group suppression](#combining-two-observation-times) also blocks the group's collectors.

When two rows fit, prefer the narrower declaration. For example, one delayed cast needs no message. A delayed cast that consults a replaceable stock needs a reader. A call followed by a separate cleanup can require two messages. An all-purpose record with optional capture, timers, state, cancellation and consumption would make every simple call carry choices that belong to other steps.

## Encounter files

Place an encounter under `src/content/encounters/<expansion>/<category>/<encounter>/`. Follow existing names, such as `07-dt/raids/r1n`; use lowercase kebab-case and distinguish difficulties. Create directories when they contain content. Miscellaneous training lives under `00-misc`.

| File                 | Purpose                                                                     |
| -------------------- | --------------------------------------------------------------------------- |
| `*Encounter.res`     | Bind a ReScript encounter definition to the engine as `encounter`           |
| `en.toml`, `ko.toml` | Required sibling catalogs; empty tables are allowed where no text is needed |
| `timeline.kdl`       | Optional schedule, lifecycle signals, synchronization, phases and branches  |
| `*_test.res`         | Encounter replay cases under `tests/rescript/encounters/`                   |
| `assets/`            | Resources used by this encounter, when needed                               |

ReScript requires unique module names across this package, even in separate directories. Use a short encounter prefix for the entry point and its helpers, such as `EuphrosyneEncounter.res` and `EuphrosyneState.res`. Reserve the `Encounter.res` suffix for entry points so the registry skips helper modules. Catalogs and timelines are resolved by directory and keep their shared filenames.

Export one `encounter` per directory. The [registry](../src/content/EncounterRegistry.res) discovers compiled `*Encounter.res.js` modules and checks their metadata before binding rules. Give each encounter a stable, nonempty ID unique across the registry and each rule a unique ID within its encounter. Use `Zone("123")` for one hexadecimal territory ID or `Zones(["123", "124"])` for several. IDs must be nonzero and distinct after normalization. Several encounters may share a territory.

The [content compiler](../src/compiler/ContentCompiler.res) merges the sibling catalogs with global text, derives message parameters and compiles the optional KDL. Production builds and default tests precompile these assets. The development server reads the catalogs on first use and compiles the timeline on demand. See [LunatenderQueenEncounter](../src/content/encounters/06-ew/hunts/lunatender-queen/LunatenderQueenEncounter.res) for a complete example with cast rules and local catalogs.

In a ReScript encounter, use `onCast` for a fixed response, `bindAbility` for state updates or decisions, and `onGainsEffect` or `onLosesEffect` for status warnings. `matchAbility` supplies both the validated ability IDs and their lookup values. Keep optional state fields JSON-safe with `Null.t` when the snapshot requires an explicit empty value. See [Sphatika's state updates](../src/content/encounters/06-ew/hunts/sphatika/SphatikaEncounter.res) and [Daivadipa's status decisions](../src/content/encounters/06-ew/hunts/daivadipa/DaivadipaEncounter.res).

```rescript
open EncounterDefinition

let encounter = define({
  id: "example-cast",
  zoneId: Zone("123"),
  triggers: [
    onCast("cast-warning", {abilityId: One("A001")}, callout("move")),
  ],
})
```

Omit `initialState` when there is no shared state. Returning ReScript unit from an initializer compiles but fails at runtime with `invalidResult`.

For a cast warning, confirm the source and ID on a `StartsUsing` row. A timeline can synchronize on the impact of a different action. For example, [P8N](../src/content/encounters/06-ew/raids/p8n/P8nEncounter.res) warns on Scorching Fang and Sun’s Pinion after Sunforge. Test with a log row chosen independently of the rule.

Add `move` to both catalogs' `[messages]`. An ordinary log rule can execute without a KDL timeline or an in-combat flag. Keep mechanic-specific helpers and resources beside their encounter.

Declare a record type for shared state and type the context parameters of stateful callbacks. `updateState` returns the next snapshot and `postRun` returns a decision. Use record updates for small changes, such as `{...state, flesh: {...state.flesh, splits: state.flesh.splits + 1}}`.

Keep state as serializable data. Actor views and other query objects belong to callbacks; retain IDs and computed assignments in state rather than methods, Map/Set instances or mutable query objects. Pure domain calculations can continue returning their next data directly.

## Matching and lifecycle

Use stable event IDs when available. String alternatives within one field are ORed; distinct fields are ANDed. Event-family fields and callback values are narrowed by `eventKind`; consult the authoring type rather than copying fields from another family.

| Declaration                                        | Meaning                                                                                 |
| -------------------------------------------------- | --------------------------------------------------------------------------------------- |
| `match: {abilityId: Many(["A001", "A002"])}`       | Either ability                                                                          |
| `match.phase`                                      | Restrict to canonical progression IDs such as `fight/opening` (steps or choice options) |
| `eventKind: "gameLog"`                             | Require a channel `code` and bounded `match.text`                                       |
| `match.text: { logText: "start", mode: "suffix" }` | Read aliases from `[logText]`, allowing a character-name prefix                         |
| `match.text: { value: "start", mode: "prefix" }`   | Explicit literal with variable trailing text                                            |
| `id` with `events`                                 | One rule instance handles multiple declared event families                              |

Use `observeCastAndExecution` when a cast establishes state and the action can recover it if the cast was missed. The cast runs the update immediately. Only the first observed target row of each execution can run it again. Use caster and ability fields shared by both events. Make it safe to repeat so the action preserves assignments collected since the cast. Use separate rules when the action needs a different decision or alert.

```rescript
observeCastAndExecution({
  id: "center-embrace-evidence",
  source: rala,
  phase: "ra-la/opening",
  castAbilityId: One("655A"),
  actionAbilityId: One("6559"),
  updateState: rememberCenter,
})
```

Omit `actionAbilityId` when the ability ID is unchanged. Both IDs refer to abilities, not status effects. The optional `phase` guard applies to both events.

GameLog matching defaults to exact. Other modes must be explicit; use catalog patterns for localized text. [Translation](translation-contract.md#matching-game-input) defines name replacement and KDL `@logText` expansion. The compiled filters are shared with host subscription, so unsupported input requirements fail preparation instead of silently executing a subset.

Use `matchAbility([("A001", "left"), ("A002", "right")])` when a trigger both matches IDs and looks up a value from each ID. Use `table.keys` for the match. In a handler filtered by those keys, `table.require(id)` returns the mapped value and reports an unexpected ID as an error. Use `table.get(id)` when the lookup can legitimately miss.

For tethers, `matchTethers([("00F9", Fire), ("011F", Lightning)])` maps the tether ID to its meaning. [Fall of Faith](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFatebreaker.res) separately checks the source, target and tether ID to avoid counting a repeated observation twice.

Tables for `abilityId`, `markerId`, tether `id`, status `count` and `effectId`, and MapEffect `flags` and `location` use the same hexadecimal value comparison as event matchers. Two keys that differ only in case or leading zeroes are an authoring error.

The log schema marks fields that compare as hexadecimal values, including status `count` and `effectId`, ability IDs, head markers, and actor IDs. Write either `"02"` or `"2"` in a `match` or `cancelOn` filter. Trigger callbacks receive uppercase hexadecimal strings in a consistent form. Status `count` and ability IDs use the shortest spelling, such as `"2"`; head markers use at least four digits and actor IDs use at least eight. Use the corresponding match table to look up a value regardless of the spelling of its key. Empty values stay distinct from zero. Name and chat text comparisons use their own matching rules, and GameLog codes retain their host-filter spelling.

Use [`CriterionActions.actionTable`](../src/content/CriterionActions.res) with explicit pairs when a shared Criterion rule matches and looks up different action IDs in each difficulty. Each row contains the normal ID, the Savage ID, and the mechanic value for both. Spells observed with a common ID can use an ordinary match field.

For match-only rules, use explicit normal and Savage IDs or a verified common ID.

### Rules for one enemy

When copying a rule, keep the input type on patterns like `({state}: context)`. Even an [inline condition](encounter-api-growth.md#does-putting-the-condition-beside-the-attack-help) can need it. Unpack only the fields the check uses. A final call to `announce` can supply the return type. If you extract an inline callback and the compiler loses track of `Show`, give the new function a `: Mechanic.guidance` return type, as in [R5S](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res).

Use `enemy(name)` to bind a source once. Register triggers in declaration order. For a fixed selection, pass a nonempty array of ability IDs even for one ability. Names and IDs use the same matching rules as other encounter triggers.

```rescript
let boss = enemy("Herpekaris")
let rules = [
  boss.cast("collective-agony", ["8E79"], stack()),
  boss.cast("venomspill-right", ["924B", "8E66"], goLeft()),
  boss.cast(
    "poison-heart",
    ["9421"],
    spread(),
    ~condition=isTarget,
    ~at=AfterStart(3000.0),
    ~cancelOn=DungeonArena.cancelOnOpening,
  ),
]
```

| Method                                    | Observation and behavior                                                                             |
| ----------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| `boss.cast`                               | Warn on cast start. An optional `updateState` runs at receipt, even when the warning is delayed.     |
| `boss.execute`                            | Warn once per action. Only target-independent responses are allowed.                                 |
| `boss.hit`                                | Warn on individual target rows. Use `~targetIndex=0` for the primary target even if it arrives late. |
| `Mechanic.at`                             | Combine a value captured at cast start with a value read at that cast’s deadline.                    |
| `boss.decideCast`, `boss.decideExecution` | Return a decision from the cast or execution context at the scheduled time.                          |
| `boss.casts(entries).on`                  | Translate a cast ID to a mechanic value before updating state or deciding.                           |

Use `~at` on `boss.cast` and `boss.decideCast` with the same timing as `castFrom` (default `CastStart`). Execution methods use `~delayMs` from the observed execution. Suppression uses `~suppressMs` throughout. For computed timing, multiple sources or optional decisions, use the underlying helpers and bindings. `boss.name` is the original source name for explicit matches.

When changing a fixed warning into a decision, check the time of the original predicate. [Nechuciho](../src/content/encounters/07-dt/hunts/nechuciho/NechucihoEncounter.res) chooses a reminder at impact and clears the order immediately. Reading that order inside a delayed `decideExecution` is too late. Use a binding with `condition` at receipt and `postRun` at delivery when both steps matter. A false condition also skips `updateState`. To keep a silent observation, let the update run and decide whether to speak separately.

Use `boss.casts(entries)` to define a source of cast starts with a meaning for each ability ID. The definition alone registers no trigger. It validates the mapping immediately. A missing key is distinct from a mapped `()` or `None`. Give the definition a name if multiple rules use it.

Use `.on(id, Collect(update))` to update shared state at receipt or `.on(id, Decide(decide))` to return a decision through `postRun`. Both callbacks receive the state and mapped value. [Nechuciho](../src/content/encounters/07-dt/hunts/nechuciho/NechucihoEncounter.res) shares its stored direction with later action executions.

Use `DecideAfter(delayMs, decide)` when the mapped value controls timing. At receipt, `delayMs(value)` returns the delay in milliseconds. At delivery, `decide(state, value)` receives the latest encounter state and the original cast’s value. [Prishe](../src/content/encounters/07-dt/alliance/jeuno-first-walk/JeunoPrishe.res) uses the charge size to time both the cue and its display duration.

When a cast and its impact use the same source and ability IDs, use `cleaves.match` for the cast and `cleaves.sameIdExecution` for the execution. Both filters come from one `boss.casts` declaration. The execution filter accepts **any** ID in that set. [Spit Tail](../src/content/encounters/07-dt/hunts/yehehetoauapyo/YehehetoauapyoEncounter.res) also checks the ID of the stored follow-up before capturing it. Declare a separate execution filter if the impact uses different IDs.

### Choosing a warning at delivery

Pass the response directly when everyone needs the same instruction. When the answer depends on the recipient, put `Choose` where the response goes. In [Powder Mark Trail](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFatebreaker.res), a tank who does not match the cast target gets the swap warning.

```rescript
let fatebreaker = enemy("Fatebreaker")
let powderMark = fatebreaker.cast(
  "powder-mark-trail",
  ["9CE8"],
  Choose(({world, event}) =>
    world.player.isTank && !world.player.matches(event.targetId)
      ? callout("tankSwap", ~options=alarm)
      : tankBuster(~options={severity: Alert}, ())
  ),
)
```

The binding supplies the event type. The same `Choose` can select by role on an execution or by recipient on an individual hit. Here the first instruction applies once to the action and the second concerns only the player hit.

```rescript
let boss = enemy("Boss")
let rules = [
  boss.execute("raidwide", ["ABCD"], Choose(({world}) =>
    world.player.isHealer ? bigAoe() : aoe()
  )),
  boss.hit("personal", ["ABCD"], Choose(({world, event}) =>
    world.player.matches(event.targetId) ? callout("move") : Silent
  )),
]
```

| When the guide mentions | Use                                                         | Fields available in `Choose`                                          |
| ----------------------- | ----------------------------------------------------------- | --------------------------------------------------------------------- |
| A cast                  | `boss.cast`, `onCast`, `castFrom`                           | Ability, source, target, `castTimeMs`, optional coordinates           |
| A hit                   | `boss.hit`, `onActionEffect`                                | Ability, source, target and row data, including numeric `targetIndex` |
| The whole action        | `boss.execute`, `onActionExecution`, `bindExecution`        | Ability, source and sequence. No target.                              |
| A marker                | `onHeadMarker`, `bindMarker`                                | `markerId`, target, optional `data0`. No source.                      |
| An effect               | `onGainsEffect`, `EffectReminder.personal`, `onLosesEffect` | Effect ID, count and both actors. Only gain provides `durationMs`.    |
| A link                  | `onTether`, `bindTether`                                    | Link `id` and both actors                                             |

Record forms that cover multiple events expose their common fields. For example, `bindAbility` supports casts and hits. Choose the specific short helper to read cast duration or hit index. A marker can use `stack()` but has no source for `interrupt()`. An execution has a source but cannot call `stack()`. These constraints also apply to nested choices. See [the event contracts](encounter-api-proposal.md#event-contracts-after-the-audit).

Return a shared response, a `callout` or `Silent`. A nested choice uses the same event and world. Silence still allows valid completion work. Use a decision callback when the answer must also change state. Use a receipt condition when the rule should never start for that event.

### Combining two observation times

Use `CastEnd` for the scheduled end calculated from each cast's logged duration. A zero-duration cast resolves immediately. Use `BeforeCastEnd(ms)` to warn ahead of that deadline, clamping short casts to receipt. `CastStart` and `AfterStart(ms)` use receipt and a fixed offset from receipt respectively. Use an execution trigger when the actual hit must be observed.

[Marble Dragon](../src/content/encounters/07-dt/eureka/occult-crescent-south-horn/SouthMarbleRain.res) locks the volley number and uses the original cast position even when the next volley finishes first. The safe side can change until delivery.

```rescript
blizzards->Mechanic.at(
  CastEnd,
  "marble-rain-two-dodge",
  ~condition=(state: state) => state.marble.rain->Null.toOption == Some(2),
  ~suppressGroupMs=volleyIntervalMs,
  ~capture=volley,
  ~read=safeSide,
  rainTwoDodge,
)
```

The condition admits casts at receipt. An admitted cast with `~suppressGroupMs` blocks further events in this rule, including its own observation collectors, until the window ends. Omit it when late observations must still arrive in the same group. Marble Dragon's counter and side updates belong to separate rules.

[Geryon](../src/content/encounters/06-ew/dungeons/the-sildihn-subterrane/SildihnGeryon.res) counts each launch immediately. The route can still change before the warning.

```rescript
let launch = Mechanic.State((state: state) => {seal: state.seal, index: state.catapults - 1})
let route = Mechanic.State((state: state) => state.route)

let barrels = boss.casts([(catapult, ())])->Mechanic.at(
  AfterStart(6500.0),
  "catapult-barrels",
  ~updateState=recordLaunch,
  ~capture=launch,
  ~guard=(launch, state) => launch.seal == state.seal,
  ~read=route,
  (_, launch, route) => {alerts: barrelWarning(route, launch.index)},
)
```

Name the inputs where you define how to obtain them. `Mechanic.State(select)` reads encounter state. `Mechanic.Observed(source)` registers a collector when a rule uses that input. Either can be passed to `~capture` or `~read`.

Each admitted cast runs the optional update (here named `recordLaunch`) before capture and keeps its own scheduled task. At delivery, a false guard skips the read and decision. A missing capture bypasses the guard and reports insufficient evidence. With both inputs available, the callback receives the original cast (mapped attack and optional position), captured value and current value and returns an encounter decision. Use `boss.decideCast` when current state alone suffices.

For example, an attack locks its charge at cast start and checks the most recent matching head marker on any target at delivery.

```rescript
let charges = Mechanic.latest(boss.casts([("A001", "positive"), ("A002", "negative")]))
let markers = Mechanic.latestMarker([("003E", "stack"), ("0060", "spread")])
let charge = Mechanic.Observed(charges)
let mark = Mechanic.Observed(markers)
let attack = boss.casts([("A003", "pair")])
let rule = attack->Mechanic.at(
  AfterStart(1500.0),
  "charged-hit",
  ~capture=charge,
  ~read=mark,
  ({attack: message}, charge, marker) =>
    announce(message, ~options={values: dict{"charge": charge, "mark": marker}}),
)
```

Bind the source before wrapping it in `Mechanic.Observed` when reusing an input with different encounter state types. This lets ReScript infer the state type separately at each use. Reusing the definition across rules keeps their histories independent.

A missing marker produces an insufficient evidence diagnostic at delivery. A later charge cannot fill a missing capture. Both success and failure leave the observations available to subsequent attacks. Use the same observation for both arguments to compare its earlier and current values with one collector. Captured values must be JSON data. Use `Null.null` for an explicitly absent state value. Keep actor views and optional values containing `undefined` on the read side. Use explicit state for encounter-specific resets or invalidation, as in Geryon.

### Sharing a cast assignment

Define a cast table once with `boss.casts`. Pass it as `~latest` to each attack that needs the assignment. A preview is optional. Each reader remembers its own latest assignment, even when several readers use the same table.

In [R5S](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res), all Twist variants share a single use of Flip.

```rescript
let flip = boss.casts([("A780", "roleGroup"), ("A781", "lightParty")])
let rules = [
  flip.on("flip", Decide((_, mechanic) => announce("stored." ++ mechanic, ~options=info))),
  Mechanic.onEach("twist", twist, ~latest=flip, ~access=Once, announceTwist),
]
```

In [R2S](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res), Beeline and Twist need a reminder and a call at impact. Both may read the assignment repeatedly.

```rescript
let followup = (id, trigger, key, severity) =>
  Mechanic.onEach(id, attacks, ~latest=assignments, ~access=Repeat, ~trigger, ((attack, assignment)) => {
    let move = assignment->Option.getOr("none")
    Mechanic.show(key ++ "." ++ attack.direction ++ "." ++ move, ~options={severity: severity})
  })

let rules = [
  assignments.on("store", Decide((_, move) => announce("stored." ++ move, ~options=info))),
  followup("attack-reminder", OnCast(AfterStart(1500.0)), "reminder", Info),
  followup("attack-resolve", OnImpact, "resolve", Alert),
]
```

Each `onEach` declaration defines an independent reader. With `Once`, the preview and the impact can each spend the same assignment once.

Collection updates the reader’s memory even during suppression. Only the reaction can cancel pending work by trigger ID. Use the authored reader ID for cancellation. Diagnostic traces use the expanded event handler ID. If a cast is both the assignment and the attack, the reader sees the new assignment.

Each callback takes a pair `((attack, assignment))` and returns `Mechanic.guidance`. The attack comes from the original event. The optional assignment is read at delivery. The default trigger is `OnCast(CastStart)`. Each admitted cast gets its own deadline. `OnImpact` listens for the actual execution independently, and stays silent if it never lands. Use `~suppressMs` on an individual reaction to limit that reader and `~cancelOn` to cancel its pending calls. Both leave collection and sibling readers active. Execution matches the same caster and ability IDs even if the cast start was missed.

- `Once` spends a present assignment on `Show` or `Silent`. A `MissingEvidence` result leaves it available to the next attack. Further calls receive `None` until a new assignment. Group all variants that should spend the same use in one attack table.
- `Repeat` always reads the latest value. Other readers cannot spend it.
- Before the first assignment, every reader receives `None`. Every matching assignment resets all uses, even if its ID repeats. Encounter reset forgets the assignment and cancels pending reminders.

### Combining observations

Each mechanic reader builds a single mechanic with its own local state. The first matching handler initializes that state, even when supporting evidence arrives before the event that starts the clock. Encounter reset clears the evidence and pending calls together.

Readers keep the original IDs in local state and apply your mapping when they read them. For example, a cast mapped to `()` counts as evidence. With `Mechanic.optional`, a cast mapped to `None` yields `Some(None)` when observed and `None` when absent.

When adding a source in [MechanicInput.res](../src/content/MechanicInput.res), define the schema for its stored evidence, the update for one matching event, and the function that reads the result. The update receives `None` on first use. Two sources can store the same type independently. For example, a cast sequence keeps repetitions while a list of marked players keeps each player once.

Choose the clock in `on` and the lifetime in `consume` or `oncePerPhase`.
Each `Mechanic.on` rule owns its observations. Reusing the same source in two such rules shares the definition,
so consuming it in one leaves the other rule's pending call intact.

Start with the event that drives the call. In [Sally](../src/content/encounters/07-dt/hunts/sally/SallyEncounter.res), only the finisher triggers a decision. Each attempt consumes the model casts, even if the evidence was incomplete.

```rescript
let models = boss.casts([("9636", Out), ("9637", In), ("9638", Cardinals)])
  ->Mechanic.sequence(~limit=3)
let finishers = boss.casts([
  ("9639", Forward), ("963A", Forward), ("963B", Reverse), ("963C", Reverse),
])
let rule = finishers->Mechanic.consumeOnCast("execute-models", ~read=models, executeModels)
```

`sequence` preserves order and repeated values. An empty sequence or one longer than the positive limit counts as missing evidence. Shorter sequences reach the decision function, so match the exact length there if needed.

`consumeOnCast` passes the decoded cast and sampled evidence to the decision as a pair. It stores only the evidence between casts. Use `~read=Mechanic.optional(charge)` when the cast alone supports a useful callout.
[Urna Variabilis](../src/content/encounters/07-dt/hunts/urna-variabilis/UrnaVariabilisEncounter.res)
uses `Mechanic.personalEffect(~fromBoss=boss, entries)` to remember the latest effect from that boss
targeting the player at gain time. The cleave consumes the charge. With `None` it still
calls in or out. Only `Some` adds attraction or repulsion.
Omit `~fromBoss` when any source counts, as in [Shadow of Death](../src/content/encounters/07-dt/deepdungeons/pilgrims-traverse-71-80/Traverse7180Encounter.res).

Use `Mechanic.effectOn(boss, kind, entries)` when the boss receives the effect. In [Heshuala](../src/content/encounters/07-dt/hunts/heshuala/HeshualaEncounter.res), a gain previews the safe area. Losing Charge triggers the actual call. Use `onEffectLoss` when the loss only determines when to read an observation. The callback receives the stored shape directly.

```rescript
let rule = Mechanic.onEffectLoss(boss, "F8B", ~read=shapes).consume("release", shape =>
  Mechanic.show(shape.release)
)
```

The preview and release rules observe the same gains independently. Repeated gains replace the release rule's pending shape. A second release without a new gain reports insufficient evidence.

In [P11S Dark and Light](../src/content/encounters/06-ew/raids/p11s/P11sDarkLight.res), the first tether starts a 500 ms timer. Further tethers and effects update the observations without moving that deadline.

```rescript
type assignment = (Mechanic.partnership<range>, color)

let colors = Mechanic.byTarget([("DE1", Light), ("DE2", Dark), ("DE3", Light), ("DE4", Dark)])
let myPair = Mechanic.partnerOf(
  Mechanic.player,
  [("00EC", Far), ("00ED", Far), ("00EE", Far), ("00EF", Far), ("00F0", Near), ("00F1", Near)],
)
let assignment = Mechanic.pair(myPair, colors(Mechanic.player))
let rule = Mechanic.on(myPair, ~afterFirstMs=500.0).read(assignment).oncePerPhase(
  "dark-light-pair",
  ~phase,
  ~cancelOn=onPhaseChange,
  announceAssignment,
)
```

Use `Mechanic.on(a).read(assignment)` to let only `a` start the window, regardless of the order of values in `assignment`. Referencing the same input in both places installs a single collector. Without `.read`, the window reads its starting input. For `Mechanic.on(Mechanic.pair(a, b))`, only `a` starts the window. At delivery both inputs must be available unless wrapped in `Mechanic.optional`. With `Mechanic.at`, the cast supplies the timing, so neither input starts a window. Pass `Observed(assignment)` to capture or read the pair together. A partnership contains the partner ID, name, nullable role, link and other participants as data. Capture fixes these at cast start. A live read resolves them at delivery. Choose JSON-compatible link values for capture. Keep the two inputs separate if they must be sampled at different times.

A mechanic that also requires the partner's color can group both colors. A tether change before delivery changes whose color is read.

```rescript
let bothColors = Mechanic.pair(colors(Mechanic.player), colors(Mechanic.actorOf(myPair)))
let assignment = Mechanic.pair(myPair, bothColors)
```

Only add observations that are required for the call. P11S can announce the partner without knowing their color.

| [Mechanic inputs](../src/content/MechanicInput.resi) method | What happens                                                                                                                                                                                                                     |
| ----------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `on(a, ~afterFirstMs=100.0)`                                | The first matching event starts a 100 ms window. Later events update the facts without moving the deadline. Omit `~afterFirstMs` for immediate delivery.                                                                         |
| `pair(a, b)`                                                | Read both observations together. When used with `on`, the first input starts the window.                                                                                                                                         |
| `.consume`                                                  | Clear the observations after every attempt. [Enuo](../src/content/encounters/07-dt/trials/enuo/EnuoDeepFreeze.res) uses this to collect distinct flare targets for 100 ms.                                                       |
| `.oncePerPhase`                                             | Keep the observations for retries until a decision returns `Show` or `Silent`. Return a distinct phase key for each active phase and `None` to disable collection. Use `~cancelOn` to discard pending calls at phase boundaries. |

Return `Mechanic.show("warning", ~options=info)` for one callout or `Show(alerts)` for a list. Return `Silent` when the mechanic is resolved and no warning is needed. Return `MissingEvidence` when the observations are incomplete. A missing required input produces the same diagnostic without calling the decision function. A consuming window clears its inputs even in that case.

When the encounter owns a state transition, use `Mechanic.outcome(guidance, ~state=next)` to commit the next state with any of these results. [R2S Spread](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) closes the target window even when the player needs no instruction.

### When facts expire at different times

A single `.consume` clears every input to its rule. If the next decision needs some of those inputs again, group the facts that expire together in encounter state. Replace that group when the decision runs, including when it produces no alert.

- [Doomtrain Extreme](../src/content/encounters/07-dt/trials/doomtrain-ex/DoomtrainExtremeAdds.res) consumes the predicted direction and personal cleave marker together. The next prediction still uses the same train and speed.
- [Zeromus Extreme](../src/content/encounters/06-ew/trials/zeromus-ex/ZeromusExtremeEncounter.res) reads Dark Beckons at delivery. The stack decision clears its target and personal lightning flag. Dark Matter also clears the buster targets. Rend the Rift invalidates just the pending stack target.

### Other event helpers

Choose the helper by the observation that should trigger the warning.

| Observation                                 | Helper              |
| ------------------------------------------- | ------------------- |
| A cast starts                               | `onCast`            |
| An action resolves once, across all targets | `onActionExecution` |
| An action hits an individual target         | `onActionEffect`    |
| A status is applied                         | `onGainsEffect`     |
| A status is removed                         | `onLosesEffect`     |
| A head marker appears                       | `onHeadMarker`      |
| A tether connects two actors                | `onTether`          |
| A timeline row approaches                   | `bindTimelineCue`   |

**Who needs to hear the warning, and whose events matter?** In [R2S](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res), another player's puddle needs no work. Filter the whole rule with `~condition=Fight.personal`. In [P3S](../src/content/encounters/06-ew/raids/p3s/P3sEncounter.res), the first marker establishes the offset even if someone else gets it. Check the target only when choosing the warning. Try [another player's marker followed by yours](../tests/rescript/encounters/RaidP3s_test.res). The first should be silent and the second should say 3. Filtering both at entry makes it say 1.

```rescript
onCast("actualize", {abilityId: One("9398"), source: boss}, aoe())
onActionEffect(
  "thunder-you",
  thunder,
  callout("thunder.text"),
  ~condition=isYou,
  ~delayMs=2500.0,
  ~suppressMs=1000.0,
)
```

`onCast` and `onActionEffect` check `~condition` at receipt. In the second example, `isYou` selects hits on the player, `~delayMs` postpones the warning by 2.5 seconds and `~suppressMs` filters repeated hits for one second. Use `bindAbility` for per-target decisions. Responses such as `stack()` read the target name even without an explicit condition. Keep those on `onActionEffect`.

For a shared warning such as `onActionExecution("shockwave", {abilityId: One("B24E")}, aoe(), ~delayMs=2700.0)`, the first received target starts the delay. The optional `~condition` runs once on that observation, even if the condition fails. Later targets cannot repeat or postpone the warning. Use this helper for conditions on combat state, the caster or the player’s role. Keep conditions on the affected target on `onActionEffect`. Use `~suppressMs` to group distinct executions and `bindExecution` for state updates or decisions.

Use `castPairWithReminder` for two mutually exclusive casts with a shared reminder delay. Each cast gives immediate advice. Repeating the same cast keeps the first pending deadline. Observing the other cast cancels that reminder and schedules its own. Omit `reminder` to repeat the initial alert, as in [Black Cat](../src/content/encounters/07-dt/raids/r1s/R1sEncounter.res). [Sugar Riot](../src/content/encounters/07-dt/raids/r6s/R6sEncounter.res) uses a different message at delivery. Keep independent mechanics in separate rules.

For a cast warning, choose the time relative to the start or the expected end. The same cast times apply to `castFrom`, `Mechanic.at` and `OnCast` in an assignment reader. These examples assume an eight-second cast.

| Timing on a `castFrom` warning    | Warning time                |
| --------------------------------- | --------------------------- |
| Omit `~at` or use `~at=CastStart` | At receipt                  |
| `~at=AfterStart(3000.0)`          | Three seconds after receipt |
| `~at=BeforeCastEnd(3000.0)`       | Five seconds after receipt  |
| `~at=CastEnd`                     | Eight seconds after receipt |

```rescript
let cast = castFrom("Barbariccia")
cast("touchdown", One("746D"), knockback(), ~at=BeforeCastEnd(5000.0))
```

If the cast lasts five seconds or less, this warning fires immediately. On the lower-level `onCast` binding use `~delayMs=beforeCastEnds(5000.0)` or `Computed(callback)` for custom timing. When a condition and delay both read encounter state, give their callbacks the same context type.

For a status warning, choose the observation first. Losing a status early and reaching its expected expiry are different events.

```rescript
EffectReminder.personal(
  "laser-soon",
  {effectId: One("953")},
  callout("faceLaserOut"),
  ~at=BeforeExpiry(3000.0),
)
onLosesEffect("veil-down", {effectId: One("307"), target: "Ice Veil"}, callout("targetVeil"))
```

`EffectReminder.personal` warns the affected player only while the status is active. A refresh from the same source moves the deadline. Different sources have independent deadlines. A positive duration shorter than the lead time warns immediately.

Pass `~updateState` to `EffectReminder.personal` to record an assignment immediately. [Zeromus Extreme](../src/content/encounters/06-ew/trials/zeromus-ex/ZeromusExtremeEncounter.res) excludes the lightning player from a stack before the spread reminder fires. Cancelling the reminder leaves the recorded assignment intact.

[R4S Condenser](../src/content/encounters/07-dt/raids/r4s/R4sElectrope.res) uses the same effect match for two independent reminders. `AfterGain(500.0)` gives party assignments time to arrive. `BeforeExpiry(7000.0)` uses the reported duration. A refresh reschedules both pending reminders. Early removal prevents both from firing.

```rescript
let condenser = EffectReminder.forPlayer(condenserEffect)
let condenserInitial = condenser("condenser-initial", AfterGain(500.0), warnInitial)
let condenserExpiry = condenser("condenser-expiry", BeforeExpiry(7000.0), warnExpiry)
```

Register each returned trigger where it should run in a tie. In R4S the Witchgleam reminder goes between these two triggers so it runs before a simultaneous spread. Pass `~cancelOn` to an individual reaction to cancel only its pending task.

Use `EffectReminder.personalDecision` if the advice depends on information that arrives during the delay. The callback receives the original gain and the current state. It runs only while the effect is active.

```rescript
EffectReminder.personalDecision(
  "forward-march",
  {effectId: One("E83")},
  ~at=BeforeExpiry(8000.0),
  guideForwardMarch,
)
```

For warnings that should survive early removal, use `onGainsEffect`. `isEffectTarget` checks whether the player received the status. On gain, use `~delayMs=Fixed(3000.0)` for three seconds after receipt or `~delayMs=beforeExpiry(3000.0)` for three seconds before the reported duration ends. A shorter duration warns immediately. Early removal does not cancel a scheduled warning automatically. Use `bindEffect` for explicit cancellation or state updates. On loss, a delay such as `~delayMs=750.0` starts at removal.

Pass `~cancelOn=arenaSeal` to `EffectReminder.personal` when an arena reset should also cancel the warning. For a party member’s status, use `task: EffectReminder.replaceOnRefresh()` with `guard: EffectReminder.isActive`. This keeps separate deadlines for each target, effect and source. See [Lapis Manalis](../src/content/encounters/06-ew/dungeons/lapis-manalis/LapisManalisEncounter.res) for both tide warnings.

For a shared warning, store `EffectReminder.recipient(event)` for each participant and recheck the group at delivery. The recipient keeps the status identity, target name and reported duration. Use `EffectReminder.hasActiveEffect(world, member.effect)` before naming a participant. Guarding only the first gain can silence advice for everyone else. [Queen Eternal](../src/content/encounters/07-dt/trials/queen-eternal/QueenEternalEncounter.res) filters the collected targets with `EffectReminder.hasActiveEffect` and clears the list even when no one remains.

For phase checks or mutually exclusive statuses, use `bindEffect` with the [EffectReminder helpers](../src/content/EncounterDefinition.res). Check the recipient at receipt and recheck the status at delivery. Use `ReplacePending` when a refresh should replace the previous deadline.

```rescript
bindEffect({
  id: "pyretic",
  eventKind: GainsEffect,
  match: {effectId: One("B52")},
  condition: EffectReminder.isTarget,
  delayMs: EffectReminder.beforeExpiry(1000.0),
  task: {policy: ReplacePending},
  guard: EffectReminder.isActive,
  alert: authoredAlert("pyretic.text"),
})
```

The guard checks the same source, target and effect ID. Combine it with the encounter's phase condition if the warning expires at a phase boundary, as in [Dragonsong's Reprise](../src/content/encounters/06-ew/ultimates/dragonsongs-reprise/DsrDragons.res).

For head markers and tethers, pass the ID or group of IDs directly. Decide who needs the warning separately from which actors match the log line.

```rescript
onHeadMarker("spread-markers", Many(["00C5", "0178"]), spread(), ~condition=isTarget)
onTether("ferocity", One("0039"), callout("awayFromBoss"), ~source=boss, ~condition=isTarget)
onTether("shattering-heat-tether", One("0054"), callout("tankTethers"), ~suppressMs=15000.0)
```

The first two warnings require the local player to be the target. The last warning applies to any target and shares a 15-second cooldown across targets. Use `~target` to match the target's name and `~source` to match a tether's source name. If the player is the source of the tether, check the source ID in a custom condition. Both helpers accept a fixed `~delayMs` in milliseconds. Use `bindMarker` or `bindTether` for state updates and decisions.

For a delayed `StartsUsing` warning, [RaidTrigger.onCast](../src/content/RaidTrigger.res) accepts a literal source and ability ID. Use `After(100.0)` for a 100 ms delay or `CastEnd` for the observed cast duration. The decision receives the original cast and the world at execution time. Return `Show(alert)` for a call, `Silent` for a completed decision without a call, or `MissingEvidence` for a diagnostic.

For state-only triggers, [RaidCollector](../src/content/RaidCollector.res) takes a field with `read` and `write` functions that isolate one part of the encounter state. Return a new value when evidence changes and leave earlier snapshots untouched. Use `onMemoryAdd` to read a single combatant addition. For `onGain`, pair each effect ID with its handler. The collector builds the event filter and handler lookup from those pairs. Both helpers return triggers you can register directly. See [R12S meteors](../src/content/encounters/07-dt/raids/r12s/R12sMeteorRules.res).

See [R12S Sadistic Sobat](../src/content/encounters/07-dt/raids/r12s/R12sSobat.res) for a ReScript declaration and its registration.

For simple warnings with existing `One` or `Many` selectors, `let cast = castFrom(source)` also binds a source. Each `cast(id, abilityId, output)` produces a trigger in declaration order.

Use `ActionEffect` for each affected target and `ActionExecution` for one observation per action. An execution carries the caster and ability fields from the first received 21 or 22 row, including when the first target row is missing. Target fields belong to `ActionEffect`. The same source, ability and packet sequence identify a single action until the next territory entry or source reset. Choosing which executions belong to a mechanic round still belongs to the encounter.

Define a shared caster and ability filter as `executionMatch`. Pass it directly to `bindExecution` and use `asCastMatch(filter)` on the corresponding cast or per-target rule. Keep target filters on that second rule. See [Fleeting Impulse](../src/content/encounters/06-ew/raids/p4s/P4sActs.res) for a shared filter.

For delayed decisions, start the timer on the execution. If the warning names the primary target, collect that name from index zero of the same execution while the timer runs. [Far-flung Fire](../src/content/encounters/06-ew/alliance/aglaia/AglaiaEncounter.res) keeps the original deadline and uses a generic stack warning when the primary target is missing.

A recovery checkpoint for a one-way counter establishes a minimum. Preserve a higher count already observed in the current fight. Reset it at the mechanic's actual reset boundary. See [Bounds of Sin](../src/content/encounters/07-dt/deepdungeons/the-final-verse-quantum/QuantumVersePositions.res).

For a personal number such as [Fleeting Impulse](../src/content/encounters/06-ew/raids/p4s/P4sActs.res), keep a `NumberedHits.t` in encounter state and clear it to `[]` when the sequence resets.

1. Declare the `ActionExecution` rule first. Save the result of `NumberedHits.record(hits, key)` using the execution key.
2. In the matching `ActionEffect` rule, filter for the player and call `NumberedHits.claimPersonal(hits, key)`. For `Some((updated, number))`, save `updated` and announce `number`. For `None`, leave state unchanged.

If the player's first hit arrives after the second attack, it still gets number 1. Repeated targets and targets from a cleared sequence stay silent. A time-based suppression window can also hide a valid hit from another attack.

For a fixed number of marked players, use `EncounterActors.addDistinctPlayer`. It returns the updated list only for a new player ID. Clear incomplete lists when the mechanic resolves.

For a short burst of markers or casts, declare one recipient window. [Dark Sphere](../src/content/encounters/06-ew/raids/p6s/P6sEncounter.res) reads the player ID at delivery so it can use an identity established after the first cast.

```rescript
Mechanic.onTargets(
  "dark-sphere",
  Casts({abilityId: One("7880"), source}),
  ~afterFirstMs=500.0,
  ~suppressMs=1000.0,
  warnSpheres,
)
```

Use `Markers({markerId: One("01D7")})` for head markers. The first row starts both clocks and counts toward the distinct player IDs. Collection must finish before suppression ends. Late rows cannot open the next window. Use `~onStart` for encounter state changes on admission and `~cancelOn` to cancel a pending call. The callback receives the current state and `option<bool>`. An unknown player or empty list yields `None`. Only infer a miss when the mechanic allows a decision from the observed recipients at the deadline.

When a call depends on who **missed** an attack, collect the full target list as in [Glaukopis](../src/content/encounters/06-ew/raids/p12s/P12sTankCleaves.res). Start an `ActionTargets` collection on `ActionExecution` before processing the first target. Feed each `ActionEffect` through `ActionTargets.read` and save the result of `ActionTargets.observe`. A direct hit can be checked with `ActionTargets.includes` immediately. Require `ActionTargets.complete` before inferring a miss. The encounter owns the collection deadline and reset.

Several executions can contribute to one decision. In [P8S Flare](../src/content/encounters/06-ew/raids/p8s/P8sDoor.res), `ActionTargets.register` opens a list per execution and `ActionTargets.collect` routes each effect to the matching list. `KeepPending` preserves the first deadline while later executions still register. `completePlayers` checks every registered list. The encounter still has to check any required number of attacks, distinct players or party members, as in [R4S Mustard](../src/content/encounters/07-dt/raids/r4s/R4sWallBoss.res).

For calls naming the primary target, wait for `targetIndex: 0` from the current execution. A secondary target can establish that the attack happened, but cannot identify the primary target.

| Scope                                      | State and pending-work lifetime                                                                      |
| ------------------------------------------ | ---------------------------------------------------------------------------------------------------- |
| `encounter` (default for log rules/groups) | Starts lazily on matching input; closes on encounter reset                                           |
| `phase`                                    | Requires an active phase and closes with it                                                          |
| `territory`                                | Survives encounter resets, receives no shared encounter state, closes with territory/source lifetime |
| Timeline cue                               | Inherits its KDL occurrence's ownership                                                              |

An encounter can declare `resetOn` using log matchers or an observed game-combat transition. Use `{ combatTransition: "entered" }`, `"left"`, or `"changed"` to reset on one or both edges. Numbered combat logs and Overlay callbacks share the same rule. Initial, repeated and restored snapshots establish no transition.

A new territory log (01) ends territory work even when the zone ID repeats. This clears suppression windows and cancels outstanding queries before the engine processes their deadlines. An unchanged zone snapshot preserves them. Encounters with a `rootActor` also discard their actor state and pending mechanics on entry. Other encounters leave same-zone timeline progression to KDL.

On a combat-entry reset, the same observation can start a fresh KDL timeline after encounter state and pending work are cleared. A matching explicit log reset takes precedence if both reset rules match the input.

Declare `rootActor(event)` only when a single persistent primary actor defines the encounter lifetime; omit it for multi-boss or intentional replacement actors. It receives the same normalized event fields as trigger callbacks. Defeating the root cancels its pending work. Late matching rows from that actor cannot restart it or cancel a replacement actor’s alarms and position queries. The engine tracks each defeated root independently until the next territory entry or source reset. An `AddedCombatant` or `CombatantMemory` Add for the same ID allows it to bind again. A memory Change alone does not. Source loss clears pending work. Replays must exercise resets and actor replacement, not just the successful mechanic.

## State and delayed rules

### State owned by one mechanic

Use [Mechanic.make](../src/content/Mechanic.res) when several inputs advance one mechanic and only its own handlers need the history. Give the group a stable ID and one pure factory. The factory sets the local type for every handler. The first matching input can be a follow-up or a cleanup when a recording begins mid-fight.

[Touchdown](../src/content/encounters/07-dt/deepdungeons/pilgrims-traverse-11-20/Traverse1120Encounter.res) remembers the order of distinct foot telegraphs. Landing starts a fresh sequence even if some telegraphs were missing.

```rescript
type state = {footOrder: array<string>}
let empty = () => {footOrder: []}

let rule = Mechanic.make(
  ~id="touchdown",
  ~initial=empty,
  [
    Mechanic.gain({match: {effectId: One("808"), target: source}, postRun: touchdown}),
    Mechanic.resetOnExecution({abilityId: One("A9BF"), source}),
  ],
)
```

The handler receives `Mechanic.context<state, gain>` and returns `Mechanic.decision<state>`. Omit `localState` to keep the current snapshot. Return `{localState: empty()}` to start over. A reset through `Mechanic.resetOnExecution` replaces the data and leaves pending tasks alone. An encounter reset discards both the instance and its pending work.

- Use `collect` alone to record evidence without scheduling a reaction. It can run during suppression.
- Use `preRun` to commit data at receipt when the same handler also schedules a reaction. [Zoraal Ja](../src/content/encounters/07-dt/trials/zoraal-ja/ZoraalJaEncounter.res) starts a new target list at the first Bitter Reaping cast.
- Use `postRun` to decide at execution time. [Orthos](../src/content/encounters/06-ew/deepdungeons/eureka-orthos-51-60/Orthos5160Encounter.res) can retract an earlier prediction when another bearing contradicts it.

Local and encounter snapshots must be JSON objects. They can contain nested records, arrays, booleans, finite numbers, strings and nulls. Use a tagged record for mutually exclusive stages, as in [Ashen Eye](../src/content/encounters/06-ew/raids/p3n/P3nEncounter.res). The engine validates and deeply freezes snapshots. Alert substitution values still accept only strings and finite numbers.

### Reading a value at a cast deadline

Use `Mechanic.rule` for a separate check on each cast. [Ihnuxokiy](../src/content/encounters/07-dt/hunts/ihnuxokiy/IhnuxokiyEncounter.res) reads the latest executed stock attack two seconds after each Smog starts. A replacement during the wait counts. A cast that never executes cannot replace the stock.

```rescript
let smog = Mechanic.rule({
  id: "smog-with-stock",
  on: boss.casts([("9B94", ())]),
  at: AfterStart(2000.0),
  read: Mechanic.latestExecution(stocks),
  consume: OnAttempt,
  decide: ((_, attack)) => announceSmog(attack),
})
```

The callback receives the original mapped cast and the optional value at delivery. It can return a fallback alert and a diagnostic together. `OnAttempt` clears evidence after every decision, `OnSuccess` clears it only when the decision has no diagnostic, and `Never` retains it. Clearing one reader leaves pending deadlines and sibling readers intact.

With `OnSuccess`, a silent `{}` spends the assignment. An alert accompanied by `diagnostic: InsufficientEvidence` leaves the assignment available. [Replay a fallback and then a second read](../tests/rescript/content/Observation_test.res) to check both the message and what the reader remembers.

### Typed messages at receipt and delivery

Use `Mechanic.react` when a decision over observed values must schedule or cancel messages itself. Each delivery samples the input again. Return `consume: true` to clear that reader's evidence.

For custom transitions, [Mechanic.Timed](../src/content/MechanicMachine.res) lets several inputs deliver a single message type to a reducer. Use it when the rule depends on what was known at two different times. A simple `boss.cast` needs no message type.

An input returns `Ignore` to skip admission or `Now(message)` to call the reducer. Suppression applies to the input. At each delivery, `react(state, message, {world, clock})` reads current memory and world queries. Its `Mechanic.Timed.decision` can return new memory, alerts and several timers together.

```rescript
| WaveStarted => {timers: [After(20000.0, Explosion(Short)), After(40000.0, Explosion(Long))]}
| Assigned(group) =>
  let delay = group == Long ? 26000.0 : 46000.0
  {localState: {group: Null.make(group)}, timers: [Replace(delay, Towers)]}
```

This excerpt omits the duplicate assignment guard. Commands run in array order. A match requires the same mechanic instance and the same complete JSON message, including payload. Two inputs in one instance can manage the same deadline.

| Command                | Effect on matching timers                             |
| ---------------------- | ----------------------------------------------------- |
| `After(ms, message)`   | Add an independent delivery even when one is pending. |
| `Keep(ms, message)`    | Schedule only if none are pending.                    |
| `Replace(ms, message)` | Remove all matches and schedule one delivery.         |
| `Cancel(message)`      | Remove all matches without scheduling a delivery.     |

The engine validates and freezes message data. Keep functions and world queries out of the payload. Delays are positive whole milliseconds relative to the logical delivery time. A timer can schedule another timer, including during sparse replay. Invalid commands or queue overflow reject the entire decision. Encounter teardown discards pending timers. Clearing memory alone leaves them intact. [Herpekaris](../src/content/encounters/07-dt/dungeons/origenics/OrigenicsHerpekaris.res) clears directions on Shriek and explicitly cancels the follow-up on arena opening.

The reducer can read timers belonging to its own instance before its commands take effect. `clock.pending(message)` includes a delivery due on this tick that has yet to run. `clock.remaining(message)` returns `None` when absent or the milliseconds to the earliest matching delivery, including `Some(0.0)` at the deadline. The current delivery has left the queue. During sparse replay, remaining time is measured from the logical delivery time.

For one delayed decision, use `delayMs` directly. [R12S Flesh](../src/content/encounters/07-dt/raids/r12s/R12sFlesh.res) records each player's order in `updateState` and reads the collected orders in `postRun`. With `task: {policy: KeepPending}`, the first gain sets the 500 ms deadline. Later gains update the orders without moving that deadline. The trace records the decision at delivery.

[R12S second replication](../src/content/encounters/07-dt/raids/r12s/R12sReplication.res) collects every tether at receipt. While `clock.pending(ResolveLocks)` is true, late abilities contribute evidence without triggering an immediate call. Use `Keep` alone when the only decision is whether to schedule a duplicate.

For decisions using encounter state, [R12S Slaughtershed](../src/content/encounters/07-dt/raids/r12s/R12sSlaughtershed.res) retains the original marker event and schedules a call at 100 ms and cleanup at 200 ms. The timer message distinguishes these deliveries. Keep position requests, delivery guards and legacy task policies on their existing execution path.

[R12S first replication](../src/content/encounters/07-dt/raids/r12s/R12sFirstReplication.res) remembers the first fire clone's identity when the slam arrives. One second later it checks that the actor still has that identity and reads its current position. A missing position keeps the plan eligible for a later attempt.

### Independent reactions within one mechanic

`Mechanic.make(~id, ...)` names the owner of the evidence. A handler's optional `id` names the reaction that owns its cooldown and pending work. Handlers without an ID use the mechanic name. Reuse a name inside the same mechanic only when those handlers should suppress or replace one another. A reaction name must identify a single state owner within an encounter.

[R2S Poison](../src/content/encounters/07-dt/raids/r2s/R2sVenom.res) shows why the distinction matters. The same effect gain can schedule three calls that all read one player assignment.

| Reaction           | Timing                                 | Effect of a corrected assignment              |
| ------------------ | -------------------------------------- | --------------------------------------------- |
| `Explosion(Short)` | 20 seconds after the first gain        | Keep the deadline and read the new assignment |
| `Explosion(Long)`  | 40 seconds after the first gain        | Keep the deadline and read the new assignment |
| `Towers`           | 26 or 46 seconds after a personal gain | Replace the pending tower call                |

Use a passive `collect` for observations that should always enter the history. To cancel pending work on a specific reaction, reference the handler name in `cancelOn.triggerId`. Only an admitted reaction opens that boundary. A collector does not. In [Hydaelyn](../src/content/encounters/06-ew/trials/hydaelyn/HydaelynEncounter.res), `holy-marker` cancels the pending `dawn-mantle` call and manages its own replacement independently.

### Receipt and execution

Callbacks are synchronous and receive read-only observations. Return replacement data; do not mutate snapshots, perform I/O or introduce ambient timers/randomness.

| Stage / field                 | Responsibility                                                                    |
| ----------------------------- | --------------------------------------------------------------------------------- |
| `condition`                   | Admit or reject an observation                                                    |
| `initialState`, `updateState` | Initialize/replace encounter-wide JSON state                                      |
| `initialLocalState`, `preRun` | Initialize/replace private rule-instance state                                    |
| `capture`                     | Retain plain values from receipt for later use                                    |
| `delayMs`                     | Schedule work on the engine clock                                                 |
| `guard`                       | Recheck before execution, replies and timeouts; false drops the continuation      |
| `resolve`                     | Supply values for a static log alert                                              |
| `postRun`                     | Return a validated decision: output, next state, retractions or task cancellation |

Set the encounter-wide state type through `initialState`. Later rules see committed replacements in declaration order.

Phase tasks, including position query timeouts and watch retries, must be due strictly before the phase closes. A scheduled KDL step change cancels work due at or after the change even if the next input arrives late. Encounter and territory tasks keep their own lifetimes.

Delayed work sees the original event/capture with state and world at its logical deadline. Receipt hooks run before pending-task policy is applied. `instance(event)` separates private state. A task policy applies to one pending invocation per reaction, owner and instance. Use `task.key` when several pending invocations within that scope need separate identities.

For a low-level rule whose initial state is empty, return `{ localState: {}, cancelTasks: true }` from `postRun` to clear that instance's shared facts and cancel the current reaction's pending work, including unnamed tasks and queries. Other named reactions keep their pending work and see the cleared facts. Use `cancelTasks: ["key"]` to select named tasks instead. For example, R1N's Mouser group joins teleport, cast and actor-lifetime handlers by actor ID: removal cancels the old actor's casts before a replacement actor can provide new tile evidence.

Keep separate trigger IDs when observations must continue during another trigger's suppression window. [Herpekaris](../src/content/encounters/07-dt/dungeons/origenics/OrigenicsHerpekaris.res) collects directions while the first hit and its follow-up each suppress repeated executions for ten seconds. [The sweep module](../src/content/encounters/07-dt/dungeons/origenics/OrigenicsSweeps.res) owns the sequence rules. Strident Shriek clears the recorded directions but leaves the pending follow-up active. A new arena opening clears the directions and cancels the follow-up.

For an encounter-scoped group with repeating rounds, declare `round: { startOn: "round-opener", endOn: "round-resolution" }`. The names refer to other accepted encounter triggers or groups. `endOn` is optional when the next opener already supplies the boundary. A boundary discards that group's local state and pending tasks or queries. Only a start makes its handlers active. Declare boundary rules before dependent handlers if both can accept the same observation. Each `events` entry can be one handler or an ordered list of handlers of the same event kind. Use named task keys for distinct deadlines in one group. Encounter-wide state and output retractions are controlled separately.

`capture` returns a record of JSON values: strings, finite numbers, booleans, `null`, arrays, and nested records. The engine validates, copies, and deeply freezes it before scheduling; later changes to the returned data cannot change the captured snapshot. Use `null` for absent values rather than sentinel numbers. Functions, actor views, `undefined`, and non-JSON objects are not capture data. Private `localState` and resolved message parameters remain flat string/number records.

Use a typed context with a `capture` field for callbacks that run after receipt. The capture producer returns the declared data. A scheduling callback can read the captured values and an execution callback also sees current state. Use `Fixed(milliseconds)` for constant delays and `Computed(callback)` for relative delays.

See [Apocalypse](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruApocalypse.res) for a position request with actor identity captured at receipt. [The Omega Protocol's wave cannon](../src/content/encounters/06-ew/ultimates/the-omega-protocol/TopAlphaOmega.res) shows multiple handlers sharing a round and local state. Keep the event and result types on the individual handler so the compiler checks the fields that each callback actually reads.

| Task policy                | Repeated receipt in the same scope and with the same key, if supplied                                                              |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `replacePending` (default) | Replace the pending invocation and deadline                                                                                        |
| `keepPending`              | Keep the existing pending invocation; later receipt hooks still run. After completion/cancellation, another task can be scheduled. |

For dungeons that signal a fresh pull with `7DC`, use `DungeonArena.opening(Many(["132A", "132B", "132C"]), initialState)` with the room IDs from the timeline. Use `DungeonArena.boundary(rooms)` if the encounter has no shared state. Attach `task: {cancelOn: DungeonArena.cancelOnOpening}` to delayed rules and position requests that belong to that pull. The `onCast` and `onActionExecution` helpers accept the same value via `~task`. A later `7DD` confirms the seal and must preserve mechanics already in progress.

Use `task: { cancelOn: { triggerId: "phase" } }` to cancel older pending invocations when the named trigger or event group accepts an observation and commits its receipt work. An array of trigger IDs accepts several boundaries. Suppressed, condition-rejected or invalid receipt hooks do not cancel anything. Cancellation occurs at receipt, without waiting for a delayed callback; work admitted by the same input belongs to the new invocation and remains pending. With `KeepPending`, a boundary accepted on the same input releases the previous deadline even if the reminder rule appears first. A zero-delay reminder runs on that input. A rejected boundary preserves the previous deadline. References use the authored trigger/group ID and must exist in the encounter.

An immediate replacement must finish preparing all its alerts before it displaces a pending task. If validation or alert construction fails, the earlier task keeps its original deadline and the failed receipt leaves state unchanged.

With neither a policy nor a key, receipts queue independently, including alongside policy-managed invocations in the same event group. A key without a policy defaults to replacement. Selective cancellation by key applies to explicitly keyed tasks.

In a round group, `task: { key: () => "reminder", oncePerRound: true }` admits one successful schedule per reaction, instance and key until the group starts a new round. Later accepted observations can still update state and collect facts. Finishing or canceling that task does not reopen its key. Use a pending policy for decisions that should accept another schedule after the previous invocation completes.

For raw observations that do not need another trigger's admission rules, use `cancelOn: { on, matches }`. Its matcher uses the same name translations as trigger matchers. Both forms cancel pending queries and watches, but do not erase shared facts, reset suppression/local state, or retract already displayed advice. Positive delays at the exact timestamp remain open to ordered input until a tick closes that instant. Earlier deadlines use the previous observation snapshot; equal deadlines use rule declaration order, then invocation order.

## Actor and query evidence

Use `world.player` for local-player evidence and `world.actor(Some(event.targetId))` for a particular recipient. Their `job(maxAgeMs?)` result distinguishes available, stale and unobserved data. `isJob("BLU")`, `isRole`, `isCategory` and `hasCapability` return true only for available, known metadata. Static capability membership does not establish level, cooldown or target susceptibility.

Use `world.player.matches(event.targetId)` for self checks and `world.actor(Some(event.sourceId)).matches(otherId)` for identity comparisons. Pass a string directly to `matches`. For a saved `option<string>`, use `matchesOptional`, which returns false for a missing ID. The view handles case and padding; `.id` returns the canonical actor ID or `undefined`. Missing identities and sentinel IDs never match each other. A valid ID does not require a job or position observation. These methods compare identity, not actor generation.

`world.partyRoster()` and `world.partyMembership()` use canonical actor IDs so content can use them as keys alongside log event IDs. Position and status snapshot lookups accept equivalent ID spellings.

Use `classifyTarget({ event, world })` when a callout needs both target identity and wording. Its `relation` is `self`, `other`, or `unknown` based on actor IDs. Its optional display name is independent of that relation and excludes empty names and casts targeting their own source.

`world.combatStart()` returns the receipt `{ elapsedMs, sequence }` of an observed out-of-combat to in-combat transition, or `undefined`. Numbered logs and host callbacks use the same transition rule as timeline startup. First/restored in-combat snapshots do not establish a start; repeated snapshots preserve the original receipt. Leaving combat, unavailable combat data, source loss or an encounter invalidation makes that start unavailable to the encounter. This is historical evidence, not a game-measured pull timestamp or proof that every subsequent mechanic was received.

`world.latestStatusApplication(targetId, effectIds)` finds the latest observed application among the supplied status IDs on one actor. The result carries the gain or its observed removal. The query follows observed applications across encounter resets in the same territory. Use it for status-derived facts such as the current Phantom Job, where the application remains useful independently of an estimated duration.

Use `world.currentPlayerEffect(effectIds)` for mutually exclusive effects such as [Sephirot’s Force colors](../src/content/encounters/06-ew/trials/sephirot-un/SephirotUnrealEncounter.res). It returns the latest application's identity only while active and only if observed since the current player and encounter were established. If the newest effect expired or was removed, an older one cannot take its place. Keep encounter state when a mechanic consumes a fact before its effect ends.

Actor views belong to one callback snapshot. After a delay, read a new view. If the original actor must still be present, capture its `generation` and compare it in `guard`; a reused ID must not inherit the previous actor's warning. Identify actors by their IDs rather than translated names.

| Query feature                                        | Contract                                                                                                |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `request` with `actorIds`, `maxAgeMs`, `timeoutMs`   | Request a batch of actor position evidence after delay/guard                                            |
| `request` with `targetName` instead                  | Request distance to the nearest exact-name combatant from the local player                              |
| `request` with `bnpcId` instead                      | Discover all actors of a numeric game BNpcID in the current snapshot; returned samples include `bnpcId` |
| `watch: { intervalMs, timeoutMs, until, onExpire? }` | Repeat requests within a total budget; success runs normal output hooks, expiry runs only `onExpire`    |
| Query outcome                                        | Distinguish fresh, stale, unavailable and timed-out evidence; do not manufacture coordinates or HP      |

Position samples can include `heading`, `health` and `z`. The `z` field is the actor's height from ACT's `PosZ`. Heading uses ACT radians (south zero, east π/2). Both use the sample's `sampledAtMs`, preserve zero, and are omitted when unavailable or nonfinite. Actor position queries reuse a fresh, complete host snapshot or request a shared memory scan. If it is still stale or missing requested coordinates, acquisition waits for subsequent periodic samples within the original `timeoutMs` budget (clamped by `watch`). The engine reports timeout at that deadline; it rechecks freshness when a reply arrives. A stale actor/NPC reply is traced but keeps the same request pending for subsequent periodic samples. The host stops after the engine accepts a reply and sends cancellation, or when the original deadline or owner ends. Repeated observations of the same host snapshot are not resent; no additional scan frequency is introduced. Consequently, missing evidence can delay a fallback until timeout instead of failing immediately. Keep a generic early warning separate when it must not wait for positional evidence. Use optional `notBeforeMs` to require a sample at or after a mechanic boundary, and `required: ["heading"]`, `["health"]`, or both for actor/NPC queries. Omitted requirements preserve position-only behavior. `missingPositionRequest` forwards its heading and lower-time requirements automatically. These conditions are checked by both host acquisition and engine reply validation. This does not guarantee a sample within a tight age budget. Named-target distance queries retain their separate measurement path and do not wait for periodic actor samples. A delayed actor-dependent calculation must also check actor generation and that its mechanic still owns the result.

Query support depends on the active region/build; a distance result does not establish native heading or HP support. A watch must issue a request on each attempt. Its next interval begins after a reply or attempt timeout, and only successful `until` evaluation runs output/completion hooks. Scope closure, task replacement and source loss cancel it. See the [Summerford implementation](../src/content/encounters/00-misc/summerford-test/SummerfordEncounter.res) for concrete distance and HP queries; [query schemas](../src/engine/input/PositionQuery.res) own batch and timing limits.

NPC discovery uses a positive integer `bnpcId` (for example, `17327`), not an actor ID or BNpcNameID. An empty `positions` result means a valid snapshot contained no matches; an unavailable snapshot or a matching actor with unreadable coordinates yields `unavailable`. Empty results require a batch `sampledAtMs` so their freshness can be checked too. The host supplies this timestamp for every batch; nonempty replay results may instead carry only the individual sample timestamps. The engine checks every supplied timestamp and rejects duplicate actors, mismatched or missing NPC kinds, and stale/future samples. Content must validate the count and layout its mechanic needs; an empty discovery does not prove mechanic completion.

The total watch budget starts at its scheduled first request time, after `delayMs`. If the next interval would reach or cross the deadline, the task waits for the deadline without issuing another request. Optional `watch.onExpire` runs once with `nowMs` set to that deadline and `lastQuery` set to the latest validated outcome (including `stale`, `unavailable` or `timeout`), or `undefined` if no request ran. It receives the original event/capture and current owned state, but no `query`, and returns the same validated decision shape as `postRun`. Expiry does not execute the success `alert`, `response`, `resolve` or `postRun`; omitting `onExpire` keeps expiry silent. A false guard or owner/task cancellation cancels expiry too. A successful reply exactly at the deadline wins if processed before a tick closes that instant; failed replies at that instant expire. Late ticks retain the logical expiry time rather than moving it to receipt time.

An `ActionEffect` rule shares suppression, local state and task ownership across lines 21 and 22. Its callbacks retain the original `event.kind` (`Ability` or `NetworkAOEAbility`). Match those kinds directly when a rule needs only one family. Treat optional cast coordinates and heading as unavailable when the producer omits them.

When a mechanic handles one action across multiple target rows, use `actionExecutionKey(event)` to compare packet identities. It normalizes hexadecimal case and leading zeroes in the source ID, ability ID and action sequence. Keep the lifetime of the mechanic's evidence local to its trigger.

## Alerts and shared responses

Start with the rule you are writing. These examples give the same instruction.

| Where you are writing                                                      | What to return or pass                |
| -------------------------------------------------------------------------- | ------------------------------------- |
| A fixed cast warning                                                       | `callout("assignment")`               |
| A cast decision that can also update state                                 | `announce("assignment", ~state=next)` |
| A mechanic reader that distinguishes success, silence and missing evidence | `Mechanic.show("assignment")`         |

Use `authoredAlert("assignment")` when you need one item in a list. When every guidance branch should commit the same state, use `Mechanic.outcome(guidance, ~state=next)` once after the switch. For a cast whose answer depends on the event or player, start with `boss.decideCast` or `onCastResult`. The [six-path comparison](encounter-api-growth.md#why-do-six-forms-produce-the-same-message) explains which results can carry state.

Use a static `alert` for a fixed message, `postRun` for encounter-specific decisions, or a reusable `response`. Compilation derives the allowed display/speech keys and required substitution values from the merged encounter and global catalogs. Dynamic decisions are validated before any state or output is committed; callbacks are never evaluated during compilation.

When expanding a short warning into a binding, preserve the audience as well as the message. For example, the R2S puddle uses `onHeadMarker("puddle", One("00EA"), callout("puddle"), ~condition=Fight.personal)`. The equivalent record is

```rescript
bindMarker({
  id: "puddle",
  eventKind: HeadMarker,
  match: {markerId: One("00EA")},
  condition: Fight.personal,
  alert: authoredAlert("puddle"),
})
```

Keep the short version until the rule needs another field. For a fixed message in a record, prefer `alert: authoredAlert("puddle")`. Use `response: callout("puddle", ~options={id: "preview"})` for a warning you intend to replace or retract. In the short forms, a direct `callout` carrying an ID, absolute expiry or substitution values already follows the delivery path. Adding `Choose` just to make those fields work is unnecessary. Explicit static `alert` records cannot carry them. Replay both your marker and a partner's marker. See [how to extend other warning forms](encounter-api-growth.md#one-edit-across-eleven-warning-forms).

| Alert field                               | Meaning                                                                                             |
| ----------------------------------------- | --------------------------------------------------------------------------------------------------- |
| `messageKey`, `speechKey`                 | Exact catalog IDs for visible text and optional speech                                              |
| `severity`, `durationMs`, `sound`, `icon` | Presentation settings validated by the shared schemas                                               |
| `display: false`                          | Audio-only output; requires speech or sound                                                         |
| `outputId` or decision alert `id`         | Update an owned alert silently; retract it explicitly or when its owner closes                      |
| `instruction`                             | Diagram paired with a translated text alternative                                                   |
| `countdownMs`                             | Optional positive integer duration for a visual countdown, starting at the alert's logical due time |

Replay diagnostics distinguish the first issuance of an owned alert, updates, withdrawals and restoration after withdrawal. Updating or restoring the same output ID is silent while its owner is still active. If an alert changes before its first presentation, the queued announcement uses the latest text. A correction can shorten the audio window but cannot extend it past the original expiry. The visible alert follows the latest update’s own timing.

Choose [severity](encounter-severity.md) by asking which call should take precedence if two arrive together. Keep the shared response's default unless the fight gives a reason to change it. Use Info for a call that can yield to another instruction, Alert for the usual focus and Alarm when the player should prioritize this over an ordinary warning. A spread can still require movement at Info. A later reminder can outrank the original assignment. Ordinary `callout` messages start at Alert.

With sound effects enabled, newly displayed alerts are eligible for the cue for their severity. An unspecified severity uses `info`. An authored `sound` overrides the cue and can also play on an audio-only alert. When multiple cues are eligible in one batch, the first alert at the highest severity supplies the effect.

The engine handles receipt, waiting and completion separately: receipt hooks collect state and capture a snapshot; delayed/query tasks retain that capture; completion evaluates against the logical deadline's state and world. Static alerts, responses and direct decisions become one output batch internally. All alerts are constructed before applying retractions, cancellation or completion state. A failure does not roll back receipt hooks already committed. Return a nonempty diagnostic identifier such as `"insufficientEvidence"` or `"position.beforeWindow"` when evidence is missing; it records a reason without retrying or emitting an alert. Keep names and captured values out of diagnostic identifiers.

`EncounterDefinition` provides common responses such as `aoe()`, `spread()` and `knockback()`. The declaration still owns matching and timing.

```rescript
onCast("raidwide", {abilityId: One("A002")}, aoe())
onCast("buster", {abilityId: One("A003")}, tankBuster())
onCast("minor-buster", {abilityId: One("A004")}, tankBuster(~options=info, ()))
```

Browse the [response exports](../src/content/Responses.res) and [response tests](../tests/rescript/content/GlobalCombatResponses_test.res) for available factories and their target/default behavior. Omitted options preserve defaults. Use `silentAlert` to suppress speech explicitly. Choose either a `response` or the static alert fields `alert`, `resolve` and `outputId`. With a response, select the warning in `Choose`. The accompanying `postRun` can update state, cancel tasks, retract existing alerts and return a diagnostic. A diagnostic from the response takes precedence.

Use `~options=info` or `~options=alarm` when only the severity changes. For a decision with one alert, use `announce("warning", ~state=next, ~options=info)`. Omit `~state` to keep the current state. A fallback can report missing observations alongside the alert with `~diagnostic=InsufficientEvidence`.

Keep `announce` and `Mechanic.outcome` for decision callbacks. When replacing a shared response, check severity and speech as well as the visible text. For example, `spread()` supplies info severity.

For individual alerts in a list, `authoredAlert("warning", ~options={severity: Info, durationMs: 10000.0})` creates an alert with the same display and speech key. The default severity is `alert` and the default duration is 3000 ms. Use `explicitAlert({messageKey: "warning", severity: Info})` to send only the specified fields, leaving speech and duration unset. For an explicit alert, wrap substitutions in `Text(name)` or `Numeric(count)`.

When multiple occurrences of a mechanic overlap, use `Instanced.ability` or `Instanced.effect` and provide an `instance` function that identifies the occurrence. Use the corresponding `abilityDecision` or `effectDecision` when `postRun` can return `None`. See [R12S Slaughtershed](../src/content/encounters/07-dt/raids/r12s/R12sSlaughtershed.res).

Reuse keys from the [English](../src/content/global/en.toml) and [Korean](../src/content/global/ko.toml) global catalogs when their meaning and wording match. Local message families can reference them with `$t(global.getOut)`. Keep mechanic-specific wording and timing in the encounter.

Use `world.player.isTank`, `isHealer`, `isDps` or `isSupport` (tank or healer) for a positive role check. All four are false for an unknown role. Use `role()` to distinguish missing evidence. Use `canInterrupt` (silence), `canStun`, `canCleanse` and `canFeint` for job capabilities. Use `isRole` or `hasCapability` with a maximum age when the observation must be recent.

The cast and effect clocks work alongside `~condition=isTarget`. A combined record such as `bindEffect` checks the actual event kind during encounter compilation. A loss cannot use the original effect duration. Use `Computed` for a delay that depends on encounter-specific information and check the event fields in its callback.

For receipt-relative warnings, `delayMs: beforeExpiry(5000.0)` warns five seconds before the received effect duration ends, and `delayMs: beforeCastEnds(2000.0)` warns two seconds before the received cast time ends. Both clamp shorter durations to zero. They do not query remaining time, change cancellation, or move the trigger's receipt clock.

Geometry exports `cardinals` (N/E/S/W), `intercardinals` (NE/SE/SW/NW), and `isCardinal`. Both lists start at their northernmost clockwise entry; keep mechanic-specific orderings local.

Decision alerts from `postRun`, a selected response or `watch.onExpire` can use `expiresAtMs` instead of `durationMs` to preserve an absolute end time across delayed queries or sparse input. For example, `authoredAlert("warning", ~options={expiresAtMs: originalDueMs +. 8000.0})` uses the absolute expiry. The fields are mutually exclusive. The engine preserves the alert's logical `dueMs` and derives its duration so that `dueMs + durationMs` equals `expiresAtMs`. If the expiry is at or before the current input time, the alert produces neither display nor audio; a keyed replacement retracts its previous output. Valid state updates and task completion still commit. Invalid alert fields still reject the entire decision, including when the alert has expired. Static alerts and timeline cues continue to use relative durations.

Use `authoredAlert("warning", ~options={durationMs: 8000.0, countdownMs: 5100.0})` to display a numeric countdown. Its deadline is the alert's logical due time plus `countdownMs`. The alert's visibility still follows its own duration and lifetime. Set that duration explicitly if the countdown needs to remain visible until zero.

## Coordinates and memory evidence

Content and world share the memory-field readers in `engine/log/MemoryFields.res`: missing and duplicate fields stay unavailable, and finite ACT numbers include exponent notation. Content's `memoryPosition` requires X/Y; a world position observation still requires X/Y/Z/heading from one record. Shared field parsing does not merge partial coordinate updates or relax each consumer's evidence requirements.

| Helper                                                                | Contract                                                                                                                       |
| --------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| [`bearingRadians(origin, point)`](../src/content/CompassGeometry.res) | Finite game coordinates: +x east, +y south; north is zero and angles increase clockwise. Coincident points return `undefined`. |
| `headingBearingRadians(heading)`                                      | Converts log heading (south zero, east π/2) into the bearing convention.                                                       |
| `direction8`, `direction16`                                           | Nearest compass direction; exact half-sector ties turn clockwise.                                                              |
| `rotate8`, `rotate16`                                                 | Integer steps, positive clockwise; `rotate8("N", 2)` is `"E"`.                                                                 |
| `distance2d`, `directionMessageKey`                                   | Planar distance and the corresponding global localized compass key.                                                            |
| [`readMemoryField(event, key)`](../src/engine/log/MemoryFields.res)   | Distinguishes `missing`, `duplicate`, and `value`, including an empty value.                                                   |
| `memoryPosition`, `memoryNpcId`                                       | Narrow decoders; invalid or duplicate fields return `undefined`. Positions require both coordinates in the same record.        |

Keep arena centers, exclusion radii and mechanic slot projections local. Use `world.actorPosition(id, {maxAgeMs})` for current actor evidence rather than assembling partial memory deltas. The default `scope: "encounter"` rejects observations from before the latest encounter invalidation with `{ kind: "invalidated", reason: "encounter" }`. It retains pre-pull observations received after that boundary, even when the timeline has not started yet. Sequence numbers distinguish observations received at the same timestamp. Wipes, encounter completion/root replacement, explicit resets and player replacement advance the boundary independently for each session.

Spawn and memory observations retain a complete `x`/`y`/`z` group even when heading is unavailable. `world.actorPosition` therefore returns `heading: option<float>`; check it before calculating facing. A newer coordinate-only observation replaces the previous pose without borrowing its heading. Partial coordinate deltas do not establish a fresh position.

Use `positionEvidence(world, actor, { maxAgeMs, notBeforeMs?, required? }, query)` from the content API to select between encounter-scoped observations and the current callback's validated query result. Use a captured actor reference for delayed work so the lookup rejects reused actor IDs. An actor ID is enough when the current identity is sufficient. The helper returns one complete sample with `sampledAtMs` or `undefined`. Observations win timestamp ties. `required: "heading"` requires a complete heading sample, and `notBeforeMs` is an inclusive lower bound for both sources. `maxAgeMs` applies to world observations. The session validates query freshness against the request's separate budget. Keep task guards, request timing and batch selection explicit in the trigger.

`inspectPositionEvidence` uses the same selection rules but returns `{ kind: "available", sample }` or `{ kind: "missing", reason }`. Reasons distinguish invalid actor IDs, changed generations, unobserved, invalidated or stale positions, samples before the requested window and missing headings. A usable sample always wins over a rejected alternative; rejection reasons describe the evidence, while query timeout/unavailability is recorded separately by the session.

Capture `world.actor(id).reference` when a delayed mechanic depends on that actor's lifetime. It is a JSON-compatible `{ id, generation }` snapshot, or `null` for an invalid/missing ID or an actor observed removed. Recheck with `world.actor(id).matchesReference(capture.actor)` in a guard. An actor ID with no observed lifetime uses `generation: null`; a later add/remove invalidates that reference. Removal retains a lifecycle marker until reobservation or world reset, so an earlier unobserved reference cannot become valid again. Invalid job data and party-roster withdrawal remove job knowledge without erasing the actor's identity.

In a request hook, `missingPositionRequest(world, references, evidenceOptions, queryTiming)` selects only actors without usable observed evidence and deduplicates normalized IDs. It returns no request when all evidence is available or any reference is invalid/replaced. Use a guard to drop replaced actors. The observation age/window and host reply age/timeout remain separate explicit budgets; this helper describes a request and never performs I/O.

Use `PositionEvidence.positionLookup({maxAgeMs: 1000.0})` to share observation criteria across callbacks. Its `sample(world, actor)` accepts an actor ID for current observations. Add `.withQuery({maxAgeMs: 500.0, timeoutMs: 500.0})` to request evidence for one actor. Pass the captured actor reference to `request(world, capture.actor)` and `sample(world, capture.actor, query)` so both methods check the actor's lifetime against their callback's world snapshot.

Use `world.actorPosition(id, { maxAgeMs, scope: "territory" })` explicitly when field content needs observations across encounter lifetimes. Trigger scope does not select position scope automatically. Territory/source loss still clears the shared evidence; actor removal/reuse and freshness checks apply to both scopes. Neither scope assembles partial memory deltas into a new observation.

## Timeline cues

An optional `name` on a KDL phase, as in `phase cycle name="Cycle"`, supplies the overlay's phase label. Translate it in the encounter's `[timeline]` section like a mechanic name. Steps and selected paths inside that phase inherit the label.

An optional `name` on a branch or choice option, such as `option left name="Left route"`, labels both the candidate lane and its confirmation. Use a short name and translate it in `[timeline]`. Unnamed options use their original position in the declaration even if another option is hidden.

Use `displayGroup="name"` on adjacent events in one scope to share a countdown when they have the same deadline and timing label. Each mechanic keeps its own row and cue. Set `importance="high"` or `importance="low"` to adjust emphasis while keeping time order. Use `timing="cast"` or `timing="impact"` when the event deadline represents cast start or resolution, respectively. A separate event can mark a different deadline within the same mechanic.

Use `audience="tank"`, `audience="healer"`, or `audience="dps"` to add a role label and emphasize the row when the local player matches that role. Use `audience="personal"` for a mechanic each player handles individually. Audience labels preserve the order and visibility of the mechanics.

KDL defines timing and control flow. Trigger declarations bind warnings to stable event IDs. `beforeMs` schedules lead time, while `alert.delayMs` defers delivery after the cue. KDL uses seconds and reaction declarations use milliseconds.

```rescript
bindTimelineCue({
  id: "opening-warning",
  eventId: One("opening/main/opening-roar"),
  beforeMs: 3000.0,
  alert: authoredAlert("raidwideSoon"),
})
```

Use [the checked bindings](../tests/rescript/fixtures/TimelineAuthoringExample.res) with their [KDL and TOML fixtures](../tests/fixtures/timeline-authoring) for a complete example. Bind canonical v2 event references and schedule cue leads at or after scope activation. Each loop and reaction occurrence is separate. Shared cues can fire after the choice window closes. A hidden row can still synchronize and fire cues.

Cue `alert.resolve(world, state)` resolves its declared message and values at the cue deadline, using the same world and committed state as the cue condition. Delay and measured wait defer delivery. Type the resolver's state as `option<state>` and return the declared message with its values. A measured wait requires both `waitMs` and `elapsedValueKey`. Replay must supply input at wait start and completion.

An optional cue `condition: ({ state }) => boolean` reads committed encounter state at the cue deadline. Use it for variant-specific advice, such as a warning that depends on the observed Quantum offering total. A false condition skips the alert and leaves the row, sync and cooldown available. Cues crossed by a sparse input see rule work from earlier deadlines and observations available before that input. At the input's own timestamp, a cue sees initial state and receipt-time log rule updates. Scheduled tasks at the exact cue deadline run after the cue.

Use `suppressMs` to share a cooldown across the event IDs of one cue rule. A value of zero disables the cooldown. It compares logical cue times and starts only after a cue passes ownership and output validation. Timeline reset clears the cooldown.

## Diagrams

Use `Diagrams.screen(elements)` for screen-relative guidance or `Diagrams.arena(Right, elements)` to mark the right edge as north. Both create an instruction with a `reference` and an ordered array of `elements`. Coordinates run from 0 to 1 across the displayed square. Set the position of each element as it should appear on screen.

Use `Diagrams.grid3x3({row: 2, column: 2, north: Right})` for the 3×3 preset. Rows run from top to bottom and columns from left to right, both starting at zero. This example highlights the bottom-right cell and places north at the right edge.

Scenes support rectangles, circles, lines, polygons, sectors, embedded images, semantic markers and paths. Sector angles start at the top of the screen and increase clockwise, independently of the arena's north marker. A sector from 315° to 45° spans the top of the screen. Use a circle for a full disk because equal angles are invalid. Markers and paths use safe, danger or neutral roles. Every instruction needs an equivalent localized text message. [Instruction schemas](../src/engine/Instruction.res) own accepted elements, resource bounds and image formats. Network image URLs are rejected. See the [synthetic scene](../tests/rescript/fixtures/SceneFixture.res) for executable data.

## Content options

Declare optional `settings` alongside an encounter's triggers. The shared **Encounter → Combat strategies** panel reads registrations; adding another encounter does not require a panel or controller branch. Labels and descriptions belong to the sibling TOML `[settings]` table and follow interface language.

| Declaration            | Contract                                                                                                      |
| ---------------------- | ------------------------------------------------------------------------------------------------------------- |
| `titleKey`             | Required encounter section heading                                                                            |
| `groups`               | Optional unique `id`/`labelKey` groups, with optional `descriptionKey`                                        |
| `options`              | Unique `id`, `labelKey`, optional `descriptionKey`/`groupId`; at most 64 options                              |
| `kind: "select"`       | Nonempty unique choices with `value`/`labelKey`; explicit `defaultValue` must match a choice                  |
| `kind: "boolean"`      | Boolean `defaultValue`; persisted values use `"true"` or `"false"`                                            |
| `unavailableReasonKey` | Optional on an option or choice; disables that control/choice and explains why                                |
| Storage key            | `encounterId.optionId`, using the existing 64-character key limit; local IDs use letters, digits, `_` and `-` |

Pass an `EncounterSettings.definition` with `Select` and `Toggle` options to `EncounterDefinition.define`. Define labels and choice labels in both catalogs. A callback uses its options through `context.options`; give that record the fields declared by the encounter. Boolean options are booleans at runtime.

See the [R12S settings](../src/content/encounters/07-dt/raids/r12s/R12sSettings.res) and [Curtain Call triggers](../src/content/encounters/07-dt/raids/r12s/R12sDoorboss.res) for an example.

Compilation validates metadata and translations; sessions add declared defaults for missing values and reject malformed supplied values. Routed encounters resolve their defaults independently. Unrelated stored keys remain intact. UI changes save the candidate first, then commit and propagate it; a failed write preserves the previous selection. Choose strategies before combat; there is no combat-specific pending state or lock.

R12S exposes Curtain Call (`none`/`ns`), optional Slaughtershed immunity timing, Replication 2 (`none`/`dn`/`banana`/`nukemaru`), Replication 4 (`none`/`dn`/`em`/`caro`/`nukemaru`) and Portent (`none`/`dn`/`zenith`/`nukemaru`). Basic guidance keeps normal mechanic alerts enabled. The encounter includes a reviewed phase-based prediction timeline. These paths have synthetic-input coverage; all 64 Slaughtershed combinations have synthetic coverage. Actual ACT combat remains unverified.

R11S includes both source strategy settings, the source reaction calculations and a timeline with axe/scythe and comet-order branch previews. Ultimate Trophy Weapons includes numeric visual countdowns; additional source locales remain outside the current contract.

R10S includes all source reaction declarations, English/Korean text and the fixed fight timeline. Its source has no strategy settings or virtual preview branches.

R9S includes all 25 source reaction declarations and English/Korean text. Its two independent Ultrasonic order choices replace virtual timeline jumps and repeated preview rows with branch previews. Both flails use their own distance; an empty coffin candidate set displays unknown instead of a false inside instruction. Actual ACT combat remains unverified.

## Verify and contribute

1. Add both catalogs, source attribution and a replay fixture for the mechanic.
2. Run `bun run check:content` using the [development commands](development.md#commands).
3. Test a complete pull first. Include both cast and resolution. Assert the assigned role, alert count, deadlines and next forecast against the mechanic. A resolution used for recovery must preserve an assignment already established by the cast.
4. Then omit the cast or join mid-pull. Assert what remains knowable and when specific guidance can resume. Cover stale evidence, wrong sources, repeat occurrences, reset/source loss and delayed boundaries.
5. Check translated text, concurrent output, diagrams and narrow layouts in the browser when presentation changes.
6. Verify changed host dependencies with real ACT input before describing them as supported.

Verification operates on compiled registrations and their composed catalogs. [`VerifyContent.inspect`](../tests/rescript/helpers/VerifyContent.res) reports missing alert/speech keys; `VerifyContent.inspectTimeline` reports unmatched visible event labels; translation checks include all authored alternatives and inactive paths. [Translation diagnostics](translation-contract.md#validation) describes coverage and its limits. Replay establishes fixture behavior, not complete encounter or regional support.

The encounter test driver exposes `records`, using the same `executionRecord(frame)` projection as live diagnostic logs: receipt sequence/time, logical rule times, request IDs and issue sequence, alert keys/deadlines, retractions and failures. It omits raw logs, actor names, captured values and world snapshots. Live diagnostics retain the latest 100 normal execution entries and, independently, the latest 100 error/connection/other diagnostic entries and include these records when copied. Tests retain their full frame history. Use `run.request(Some(run.tick(...)))` or a saved originating frame to select a query; `run.request(None)` requires exactly one request across the scenario and rejects ambiguity. A reply uses the returned request object rather than reconstructing its ID.

Record adapted sources and licenses in the [third-party attributions](licenses/third-party-attributions.md). Test intentional behavior differences and the limits of recovery, including later guidance and its original timing. Label evidence as synthetic, derived from recorded logs, or observed in live ACT. The [registry tests](../tests/rescript/content/BundledEncounterRegistry_test.res) demonstrate ordered replay. Pass an explicit log-language context when testing language-dependent rules. See the [Windows guide](windows-act-plugin.md#summerford-test) for live training commands.
