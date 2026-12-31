# Where encounter authors repeat game knowledge

At `c0625b7d`, the most useful question was **what would have to change together if the guide changed one fact?** A rule that records everyone and a warning for me can both depend on the same set of effects. Editing that set twice is avoidable. Choosing the audience and timing twice can be essential.

[Coverage by encounter](encounter-knowledge-coverage.csv) includes all 201 entries, 499 reachable ReScript modules and 134 local timelines. [Evidence by encounter](encounter-knowledge.csv) records 3,907 observations across 143 entries. The other 58 had no hit on these screens. Four entries had no registered inputs at all. An observation is a lead for review. The same fact can appear on several rows.

## Start with membership

The clearest cases have a table explaining every accepted value and a separate list admitting those values. Filter the evidence on `membership`. The table below covers all eleven hits. Locations use unique module names under [encounters](../src/content/encounters) and source lines at the snapshot.

| Owner                                | Fact the guide teaches                    | What to keep local                                                                        |
| ------------------------------------ | ----------------------------------------- | ----------------------------------------------------------------------------------------- |
| MadAccretion 6, 134, 148             | BBC/BBD/BBE encode line numbers           | Both rules can read `lines.keys`. Keep collection and preview separate.                   |
| NecronExtremeReaping 20, 152         | Four markers encode the reaping direction | Use `reapingDirection.keys`. The order of observed directions still matters.              |
| QueenEternalExtremeEncounter 23, 245 | Three locations identify elemental slots  | Use `slots.keys`. Keep the map flags on the rule.                                         |
| P10sBonds 41, 188, 195               | Three effects assign moves                | The constants already centralize spelling. A single effect table can also own membership. |
| P4sPinax 15, 288                     | Acting effects assign roles               | Derive eligibility from the role entries. Preserve the fallback.                          |
| P7sFruit 26, 309                     | Three casts identify harvests             | Keep the source filter and harvest state transition.                                      |
| P12sGaiaochos 23, 156                | Cast determines geocentrism               | Preserve the Pallas filter.                                                               |
| P12sClassical 22, 201                | NPC base ID determines concept color      | Use local entries. MatchTable has no NPC base ID field.                                   |
| P12sSuperchain 16–23                 | NPC base ID determines orb effect         | Derive orbIds locally. Keep the NPC name ID constraint.                                   |
| RokkonVariantEncounter 21, 81        | Kasumi count encodes direction            | Keep the B9A effect constraint.                                                           |
| RokkonVariantYozakura 16, 96, 109    | Four locations are possible tatami spots  | Derive accepted locations in table order. The solver searches for a missing spot.         |

The first three already expose keys through [MatchTable](../src/content/MatchTable.res). They are the lowest-cost trial. Compare registered values, order and output before broadening the API. The [Bonds experiment](encounter-api-proposal.md#does-p10s-bonds-need-reseton) previously tested the fourth case. No migration was run for this survey.

## When a switch owns the meaning

Seven `branch` rows match a list to the visible arms of a switch. Check the whole selector and the state changes before extracting a table.

- **DsrDive 116, 249, 255** repeats AC3/AC4/AC5 three times. Share the eligible effects first. Circle sets direction alone. Up and Down also compute an arrow group from duration. Collection sees the party immediately. The personal warning waits 500 ms and checks Nidhogg.
- **R12sIdyllic 257–271, 383** assigns B50F/B510/B511 to different actor slots. B510 alone also uses position. **ZoraalJaExtremeTrack 104** updates the layout for four locations admitted by **ZoraalJaExtremeEncounter 285**. These branches describe updates. A list of callbacks would add a second way to read the updates.
- **P8sSnakes 39, 46, 195, 204** has two families sharing D17. Each reads it in its own snake mechanic. Keep both domains visible. **TopHelloWorld 142, 282** interprets DC9/DCA using the patch count. An ID alone cannot answer whether to break.
- **P12sPangenesis 74, 146** appends `tilts.keys` to E22/E09. The two literal arms cover only part of eligibility. Replacing the selector with those two keys would lose events.

There is also a complementary pair. **R12sDoorboss 25** decodes DE6 counts 40C–40F as cleaves. **R12sEncounter 53** excludes those exact counts from tower assignment. If another cleave count appears, a stale exclusion would route it into assignment. Ask the same decoder whether the count is a cleave. Preserve the existing handling of every other count, including the player check.

## Repeated inputs and different answers

Of 260 groups with identical event kind and nonempty matcher, 123 share a match object and another 30 share at least one array. The remaining 107 have distinct objects. Object identity only describes the registered values. A factory or a single named constant can produce several objects.

**R12sMeteorRules 203, 213** admits 129E/129F twice. **R12sMeteor 154** interprets 129E as Wind and the other accepted effect as Dark. One table can explain the pair to both rules. Personal guidance and bait guidance can still change independently.

**R12sDoorboss 148, 263** and **R12sEncounter 95, 159** each list B49A/B49B and test B49A. The first calls west safe. The second calls east to get hit with rot and west safe without rot. If sharing the interpretation, name the side being hit explicitly. Sharing a final direction would invert one instruction. The timeline also lists both IDs twice, at sync lines 32 and 161. Those are two occurrences to synchronize.

**GolbezEncounter 14** and **GolbezExtremeGale 20** independently give 844F/8450/8451/8452 the same N/E/W/S mapping. This was the one identical tuple table found across separate source sites by the narrow comparison below. A shared clone lookup is plausible if both difficulties continue to teach the same tell. Their routes can evolve separately.

## Lifetimes and guide order

447 cancellation references resolve by name to 77 distinct encounter/target pairs. Only 15 targets have three or more quoted sites. P12S has nine sites for `pallas-phase` and seven for `athena-phase`, including their declarations. A shared name would simplify a rename. Each pending action still owns the decision to stop at that transition. Ten round-start references reduce to three pairs because one round can contain several inputs. No explicit round-end references appeared in the captured fields.

**P5sTopaz 20–21, 69, 123–124, 163** is a stronger order dependency. The position of a spell in `raySpells` selects a wave. The same index in `expectedSafe` specifies how many safe spots to expect. A guide-order list of (spell, safe count) pairs would keep those facts together. The four-step route output is a separate constraint.

**FruRelativity 52–62, 101–123, 226** uses six deadlines to index role-dependent instructions. A timing adjustment should leave the role plans alone. Inserting a step requires reviewing the plans and step-specific exceptions together. This case needed manual inspection because the plan comes from a switch. The [counter and timeline comparison](encounter-counter-timelines.csv) separately records 129 earlier counter checks. Matching sync IDs alone cannot establish step order, resets or warning deadlines.

## Reading and reproducing the screen

1. Load each compiled Encounter module and capture its definition at the compiler factory. Enumerate top-level inputs and each member of grouped events before engine expansion. This gives 4,544 log inputs and 97 cues. In the coverage file, follow generated imports and source module references transitively. Shared modules count for every reachable entry, even when only some functions run.
2. For `matcher`, overlay member fields on the parent match and compare sorted keys and array values within an encounter and event kind. Detail gives the match and zero-based parent order with policy or trigger name. Conditions, scopes, scheduling and guards are outside this comparison. Compare object and array identity before serialization.
3. For `literal` and `actor`, find repeated quoted values after removing comments in the reachable modules. Seed literals from registered ability, effect, marker, generic ID, NPC, tether, yell, instance text, flags, location, count, parameter, category, command, data and code fields. Actor seeds use source, target and name. The 905 field/value rows and 109 actor rows can include unrelated strings, including the same value in other fields. Actor detail counts registrations. For `cancel` and `start`, group task cancellation and round start targets by encounter and name. A generated name may have no quoted site.
4. For `keys`, compare sorted tokens from simple arrays, tuple first elements and simple switch arms within each reachable set. Detail preserves source order. The 122 hits include 103 general domain matches such as coordinates, variable names and repeated lists. For `mapping`, compare whole tuple arrays with whitespace removed across modules. For `order`, find simple named arrays referenced by get, getUnsafe, mapWithIndex, findIndex or indexOf pipelines in the same module. The 34 rows are index uses, including ordinary geometry.
5. For `timeline`, intersect registered ability IDs with explicit Ability and StartsUsing sync IDs in each adjacent timeline.kdl, including field id blocks. Sites point to sync lines. The 2,395 encounter/ID matches ignore source, phase and event equivalence. They measure shared vocabulary.

These are bounded lexical and registration checks plus source review of the cases above. They cannot prove semantic equivalence, resolve every alias or computed list, or find every repeated formula, translation or timing assumption. The coverage is exhaustive over encounter entries. The count of independently maintained facts remains open.

## Trial after the survey — deriving all eleven memberships

The CSV files above remain the pre-change snapshot. The follow-up removed 13 separately maintained membership lists from the eleven cases. Accretion and Bonds each supplied two. No rule moved, and the engine and public API stayed unchanged.

- Three existing match tables now supply their keys directly. Five plain maps became match tables for effects, abilities or counts. In Bonds the collector now asks the same table for the move as the delayed decision. The collector receives only matched events, so it can require the entry. The previous status-specific duration and target logic remains visible.
- Classical and Superchain take NPC base IDs from map keys. Converting an iterator to an array is more syntax than reading a table's keys. It still lets the author add a color or orb effect in one place. Two local uses give little reason to expand the public API.
- Tatami keeps the ordered list of spots and projects its locations for collection. This is the one case where the matcher became visibly longer. Sorting the spot table to preserve the old matcher order would change the first safe choice when two spots remain. For example, if 39 and 3A shake, the solver prefers 38 over 37.

Across 201 definitions, the comparison of 4,653 expanded log registrations and round metadata found only the Tatami location order change from 37, 38, 39, 3A to 38, 39, 37, 3A. Function bodies were excluded. A temporary driver test exercised all 16 subsets of the four locations with an extra unrelated 3B event on both versions. Both produced the expected message keys. The encounter suite passed 5,089 tests in 226 files. These synthetic checks do not verify live game logs.

Keep all eleven changes. The main benefit is visible when adding a new accepted value. An author can now edit the fact where its meaning is explained. A deliberately narrower rule still deserves its own selector.

## Trial after the survey — seven switches and one exclusion

Starting from `766a0fed`, we tried separating what a log value means from what happens next. Six switch sites now use existing match tables. Pangenesis uses two named constants. The DE6 exclusion consults the existing decoder. The eight source files grew by eight lines in total.

| Site               | What is now stated once                                               | What still belongs to the rule                                                                                |
| ------------------ | --------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| DSR Dive           | AC3/AC4/AC5 mean circle, up and down                                  | Only arrows derive a group from duration. Circle preserves any existing group.                                |
| TOP Hello World    | DC9 is local regression and DCA is remote                             | Read broken patches at reminder time. Local checks parity and remote checks for seven.                        |
| R12S Idyllic Dream | Each cast identifies a gusher axis or Snaking Kick                    | Only the north/south gusher reads Y and announces the origin.                                                 |
| Zoraal Ja Extreme  | A location supplies either a cross or a fire/wind layout change       | Update the corresponding field beside the decoder. The track solver still consumes the layout.                |
| P8S first snakes   | Order numbers, gaze and poison belong to the first set                | Record order and first effect separately.                                                                     |
| P8S second snakes  | The same gaze entry joins shriek and stack                            | Gaze now answers the timing question. Compare duration with 24 seconds.                                       |
| P12S Pangenesis    | Stable System and Unstable Factor have names alongside the tilt table | Count, prior role and duration determine the assignment. Stable System separately starts the initial warning. |
| R12S entrance      | The doorboss decoder identifies all cleave counts                     | Check the player and exclude cleaves. Unknown counts still reach the tower decoder.                           |

P8S was the most expensive trade. Two nominal variants made the author disambiguate Gaze twice. A single shared pair and inferred tags avoid that cost. The collector still has to form a distinct union of the two tables in registration order. Its input is wider than either phase, so each phase uses optional lookup. Requiring every collected effect to exist in the current phase would change behavior. Elsewhere a required lookup follows a selector built from that exact table. Calling those handlers directly with unrelated IDs is outside their contract.

Pangenesis still lists the two special effects alongside the tilt keys. Reading the named conditions is useful because each effect has a different job. A second table that only rediscovered their names would leave the same decisions in place. This is a reason to keep ordinary conditions available.

The pre-change and final snapshots agreed on 4,653 expanded log registrations across 201 definitions, including order and round metadata with functions replaced by placeholders. A temporary differential check compared 240 inputs to the compiled handlers and conditions. These covered 36 snake cases, 24 dives, 72 Pangenesis assignments, 18 patch counts and regression combinations, 36 track updates, 36 Idyllic updates with follow-up calls and 18 DE6 routing cases. All agreed. The final encounter suite passed 5,089 tests in 226 files. These checks used synthetic inputs.

The [interpretation survey](encounter-interpretations.md) checks what happens when a single observation supports different instructions, including differences inside one rule.
