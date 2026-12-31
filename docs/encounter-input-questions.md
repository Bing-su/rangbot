# What do encounter authors ask about actors?

**Decision at `7f142a9e`.** Keep the event, the local player and the world available. Try a shorter way to ask “am I the target?” in a typed selector. There is little evidence for constructing a full player, source and target view for every event. The strongest simplification found in four existing rules requires no new API.

The [player view trial](#player-view-trial) keeps `world.player` and simplifies the questions authors ask it.

The [earlier input study](encounter-api-growth.md#can-the-same-personal-check-always-use-istarget) asked which types could be shared. This study starts from the questions in the bodies of the rules. A short condition, a stored assignment and a delayed identity check can all mention the same actor.

## The current target is one of several kinds of identity

Across 499 ReScript encounter files, 218 contain an explicit access through `world`. The [source inventory](encounter-input-questions.csv) records 827 such occurrences. Of these, 531 start with `world.player`, 226 with `world.actor` and 70 use other world queries. The largest group under the local player is `matches`, with 277 occurrences in 136 files.

| Input to `world.player.matches` | Sites | Files | What the author might be asking                     |
| ------------------------------- | ----: | ----: | --------------------------------------------------- |
| Current `event.targetId`        |   116 |    88 | Did I receive the marker, hit or effect?            |
| Current `event.sourceId`        |    21 |    17 | Did this tether start at me?                        |
| Current `event.data0`           |     4 |     4 | Does this event-specific field identify me?         |
| Another expression              |   111 |    61 | Is this stored target, party member or endpoint me? |
| Predicate passed as a value     |    25 |    16 | Am I anywhere in this collection?                   |

File counts overlap. Only 116 of 277 spell the current target directly. Of those, 83 pass the ID directly and 33 wrap it in `Some`. **This is not a measurement of how often the game targets the player.** A local variable can contain the current target. A short condition can already hide the comparison. The inventory separately finds 194 spellings of `isTarget` (bare or qualified by `EncounterDefinition`), 16 of `EffectReminder.isTarget` and 12 of `isEffectTarget`. Do not add helper references to their implementations as independent decisions.

### Where the question belongs

- [R2S puddle](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) can reject a partner's marker with `Fight.personal`. [P3S](../src/content/encounters/06-ew/raids/p3s/P3sEncounter.res) learns the offset from the first marker even if it belongs to someone else. A personal condition at admission would discard evidence.
- [R11N Massive Meteor](../src/content/encounters/07-dt/raids/r11n/R11nEncounter.res) uses the comparison to lower the priority for a tank watching someone else's stack. Everyone still gets an answer. [FRU Powder Mark Trail](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFatebreaker.res) uses a similar test to change the instruction itself.
- [FRU Darklit](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruDarklit.res) asks which endpoint, tower or group contains the local player. A Boolean attached to the newest event cannot answer that question. Retain `matches` as a first-class predicate.
- In the 24 R12S modules there are 19 direct reads of `world.player.id`, six direct current-target comparisons and 17 references to `Fight.isYou`. [Flesh](../src/content/encounters/07-dt/raids/r12s/R12sFlesh.res) uses the ID to look up personal order and chains. [First Replication](../src/content/encounters/07-dt/raids/r12s/R12sFirstReplication.res) checks a saved reference before using an actor again. Preserve the plan and ask about the player when reading it.

## Names, IDs and references answer different questions

| Argument to `world.actor`            | Lookups | Immediate use                                                                        |
| ------------------------------------ | ------: | ------------------------------------------------------------------------------------ |
| Event target ID                      |      62 | 48 IDs, 7 references, 5 views, 2 roles                                               |
| Event source ID                      |      66 | 22 IDs, 22 references, 7 matches, 6 views, 5 generations, 4 reference comparisons    |
| Event ID                             |      34 | 14 IDs, 8 references, 6 reference comparisons, 3 views, 2 generations, 1 match       |
| Another expression including `data0` |      64 | 25 reference or generation operations, 13 role checks, 12 matches, 9 views and 5 IDs |

A view means no immediate member access. In the five target cases, the subsequent code uses IDs, membership, comparisons or generation. Those five do not hide extra target role requests. The source inventory also contains 121 reads of `event.target` and 20 of `event.source`. These are event text fields. A name alone does not establish identity.

[ActorView](../src/engine/world/ActorView.res) compares normalized IDs. Its reference matcher also checks removal and generation. [R4S Electron Stream](../src/content/encounters/07-dt/raids/r4s/R4sElectronStream.res) treats a blank name or the boss targeting itself as grounds for a generic buster. [Responses.classifyTarget](../src/content/Responses.res) keeps the usable name separate from `Self`, `Other` and `Unknown`. Preserve both facts. In particular, `!isMe` includes unknown identity, while `Other` requires two known IDs.

## A role question can often lose a branch

Of 68 direct `world.player.isRole` checks, 50 ask about a tank, 13 about a healer and five about a damage dealer. Another 37 sites read the optional role itself. Fifteen check a capability (eight silence, six cleanse, one stun). A role predicate, a known non-tank and the ability to interrupt have different consequences. [ActorView.isKnownNonTank](../src/engine/world/ActorView.res) already handles the second case.

Four places chose a local or remote role lookup for the same ID. In [P4S Pinax](../src/content/encounters/06-ew/raids/p4s/P4sPinax.res), [Rubicante](../src/content/encounters/06-ew/trials/rubicante-ex/RubicanteExtremeEncounter.res), [FRU Darklit](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruDarklit.res) and [FRU Relativity](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruRelativity.res) we tried this reduction.

```rescript
// Before
world.player.matches(id) ? world.player.role() : world.actor(Some(id)).role()

// Trial
world.actor(Some(id)).role()
```

[WorldState.queries](../src/engine/world/WorldState.res) gives both views the same job records and time. If the comparison succeeds, the normalized ID identifies the local record. [ActorView.observationFor](../src/engine/world/ActorView.res) uses the unbound observation only when the ID is absent. If the comparison fails, the old code already asked the actor view. Rubicante still needs `onYou` for the stack and flare assignment.

**Limit.** Do not generalize this to replacing `world.player.role()` with `world.actor(world.player.id).role()`. When the job arrives before identity, the former can report tank while the latter has no observation. The four reductions apply to the matched-ID branch only. The trial also constructs an actor view on a self match. It demonstrates a simpler decision, without a performance claim.

**Verification.** A temporary build changed the four sites together. Both builds passed 5,089 encounter tests. Instrumenting ordinary deliveries and keyed emissions yielded 7,733 nonempty batches with 8,136 alerts in each build. The multisets of serialized batches agreed, preserving order inside each batch. This does not establish branch coverage. A separate probe used six jobs, five identity/job observation sequences and six ID inputs (self in two cases, another player, boss, sentinel, empty). Of 180 comparisons, 36 took the self branch and none differed. The job-before-ID counterexample above was checked separately. Source and generated instrumentation were restored.

## What to expose to the author

The [typed response trial](encounter-api-proposal.md#one-representation-for-shared-and-authored-answers) already allows local names at the point of use. On `6f5f768f` we tried this excerpt in FRU, the equivalent in R11N and a source-name binding in Orthos.

```rescript
Choose(({world: {player: me}, event: {targetId}}) =>
  me.isRole("tank", None) && !me.matches(Some(targetId))
    ? callout("tankSwap", ~options=alarm)
    : tankBuster(~options={severity: Alert}, ())
)
```

All nine focused suites passed (326 tests). The 1,014 response probes across 28 inputs each retained the same JSON answers. The alias shortens the body but moves work into the parameter list. It leaves `Some` and the default age argument visible. The trial was reverted.

For a future experiment, give a target-bearing selector access to an existing player view and a direct self check. Test whether that actually removes more author decisions than destructuring. Require the same source-only rejection on markers, the same unknown identity behavior and no change to collection or deadlines. Keep ordinary `isTarget` conditions short. Avoid allocating actor views just to read event names. Keep delayed reference checks explicit.

## How to read the inventory

The snapshot scans all `src/content/encounters/**/*.res` files at `7f142a9e`. Each row names the relative file and one-based line. The scanner masks comments and double-quoted literals, recognizes explicit `world` chains and balances parentheses for their arguments. It unwraps a single `Some` for classification. Actor rows record the first member following the lookup. Other rows index selected event identity fields and helper spellings for navigation. The helper column is lexical and can include local Boolean variables such as P11S `isYou`. Aliases, destructured fields, forwarded callbacks and implicit questions inside common responses are not expanded.

The 2,066 rows comprise 827 world accesses, 863 event-field reads and 376 helper mentions across 318 files. A single expression can contribute several rows. A generated JavaScript syntax-tree cross-check found the same 277 direct player comparisons and 90 player ID reads. Generated code can duplicate expressions, so the source counts are authoritative. The study measures authoring sites. It does not measure execution frequency or live ACT behavior.

## Player view trial

The trial on `codex/player-view-trial` starts from response snapshot `6f5f768f`. Commit `91b03cf0` changes the full actor view and its callers. Commit `32acb286` carries the same vocabulary through narrower input records. The local actor remains `world.player`. No second name, callback argument or world object is needed. A rule can still use `let me = world.player` locally.

```rescript
Choose(({world, event}) =>
  world.player.isTank && !world.player.matches(event.targetId)
    ? callout("tankSwap", ~options=alarm)
    : tankBuster(~options={severity: Alert}, ())
)
```

| Author's question                         | Expression in the trial                                      | Preserved distinction                                                                                                                                         |
| ----------------------------------------- | ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Am I the recipient?                       | `world.player.matches(event.targetId)`                       | IDs still normalize. A missing local ID cannot match.                                                                                                         |
| Did the previous carrier happen to be me? | `world.player.matchesOptional(old)`                          | No previous carrier yields false. A negative match does not prove another player exists.                                                                      |
| Does my role call for this?               | `isTank`, `isHealer`, `isDps`, `isSupport`                   | Support means tank or healer. Unknown role satisfies none. Keep `role` for decisions that distinguish missing evidence.                                       |
| Does my job have the capability?          | `canInterrupt`, `canStun`, `canCleanse`, `canFeint`          | The job catalog supplies these facts. Interrupt uses the silence capability. Equipment, current cooldown and target susceptibility are outside this contract. |
| Does the evidence have a deadline?        | Existing `isRole`, `hasCapability`, `job` with a maximum age | Boolean fields use the callback snapshot without a maximum age. Captured actor references still check generation.                                             |

The trial changes 99 encounter files. The same player view serves R11N's marker choice, FRU's buster and cleanse, R12S's delayed meteor guidance and shared buster responses. Across content, 79 explicit `matches(Some(...))` expressions lost their wrapper. Eleven actual optional inputs use `matchesOptional`, including marker data words, saved drone IDs and R2S's beta recipient. This is a source migration for callers that previously passed an option. Narrow records import the role or capability fields they expose as a group. The base branch keeps its old signatures.

Keep the local player's job available even before its ID arrives. Reconstructing the player with `world.actor(world.player.id)` loses that distinction.

**Cost.** Computing capabilities on every view made even a known paladin ID lookup take 473 ns versus 189 ns in an initial Bun microbenchmark. Commit `aaf076e1` classifies each catalog job once. Across three runs, constructing a known paladin view and reading its ID took 193–210 ns versus 181–191 ns originally. Constructing the view and checking tank status took 210–234 ns versus 255–304 ns. Each run alternated implementations in 14 pairs of 30,000 iterations and used the median of the last 11 pairs. These timings measure isolated operations. Live ACT latency remains unmeasured.

**Verification.** All 28,392 synthetic response comparisons (1,014 selectors × 28 inputs) matched. Encounter tests emitted 8,136 alerts in 7,733 nonempty batches on both versions. Comparing batches as a multiset preserved order within each batch and did not test global ordering. No differences were found. The full suite passed 7,734 tests with 40 skipped. Type checks and production build passed.

## Writing in guide order with the API frozen

**Decision.** Keep the player view and existing cast vocabulary for the next trial. Separate the order in which authors explain a mechanic from the order in which the engine breaks ties. Preserve existing registration order until a test demonstrates the intended order of simultaneous instructions. This experiment does not justify a new priority field on every trigger.

**Scope.** The branch `codex/guide-rewrite-trial` froze the engine, API and tests at `aaf076e1`. Commits `68ac9e9e` and `748265c0` change eight content files across seven fights (1,056 lines to 1,049). The source material was the local cactbot checkout at `a40d2ff5c` (Dawntrail hunt sources and raid and ultimate timelines), existing rules and replay fixtures. This was an informed rewrite of selected paths. It reused solvers, state models and other phases. It does not measure how a new author would write a whole fight unaided.

| Fight      | What an author can write in order                                                                                                    | What still needs explanation                                                                                                                                  |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Starcrier  | Four casts, four instructions.                                                                                                       | The old `castFrom` form was equally short. There is no reason to churn every hunt.                                                                            |
| Forecaster | Hear three safe spots, revise them, consume the sequence.                                                                            | A snapshot must cross runtime validation.                                                                                                                     |
| R11N       | Use the same cast form for an immediate call, a call five seconds before the cast ends and suppression of repeated casts.            | The separate comet caster matters. Massive Meteor still depends on both role and recipient.                                                                   |
| R2S        | Remember partners or spread, dodge, remind, resolve.                                                                                 | The reminder and hit both read the formation with `Repeat`.                                                                                                   |
| R5S        | Remember Flip, read the direction and hit count, consume the formation with `Once`.                                                  | The answer still crosses from a recorded value to a formatted alert.                                                                                          |
| FRU        | Write Fatebreaker's opening, Utopian Sky, strikes and Fall of Faith in groups.                                                       | A new tether gets a personal or party call. The fourth unique tether gives the complete order. Actor identity and deduplication remain encounter decisions.   |
| R12S       | Keep Curtain Call evidence with the reach decision. Put Stone III, Doom and the missing-Doom fallback together in the meteor module. | Job capability is read on arrival. The fallback checks the accumulated evidence again after 500 ms. Requesting position and preserving expiry remain visible. |

### Two attempts that compiled

**A three-step forecast.** An optional tuple looked natural. With `safe: None`, all 16 Forecaster tests failed. A direct probe of `RuleCallbacks.readState` rejected a property containing JavaScript `undefined`. It accepted both `null` and an empty array. Switching to a nullable tuple recovered the calls but left five tests expecting the consumed state `{safe: []}`. The final version constrains each forecast to three spots in the lookup table and retains the array in shared state. Teach this boundary alongside the first persistent state example.

**Guide order.** Moving the stored formation ahead of the dodge and interleaving phase modules with their casts moved 22 of 26 expanded rows in R2S and 80 of 94 in R12S. The same rows remained when sorted by identity. In the recorded batches, removing only `authorOrder.order` eliminated all differences for those two fights. No visible inversion was observed. The value still matters because `CombatSession.orderAlerts` compares due time, event sequence and then rule order. The final version defines the steps in reading order and preserves the original registration order. A useful next test is to deliberately tie two alerts on one event, reverse their declarations and inspect both the sorted frame and the downstream presentation before changing this policy.

### Combined verification

The final registration probe matched the baseline JSON for 201 definitions, including matchers, order and 28,392 synthetic results from 1,014 response slots. The encounter suite passed 5,089 tests. All 7,733 nonempty batches (8,136 alerts) matched as a multiset including ordering metadata and order within each batch. The seven encounters contributed 1,400 batches, including unchanged mechanics. These probes do not compare inter-worker ordering, every intermediate state or live ACT behavior.

The full suite passed 7,734 tests with 40 skipped. Project checks and production build passed with a bundle size warning. No comparative runtime benchmark was performed.
