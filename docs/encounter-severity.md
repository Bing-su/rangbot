# What do the three alert levels mean?

**Recommendation at `294b780b`.** Keep `Info`, `Alert` and `Alarm` and their serialized values. Treat them as presentation priorities. Ask which instruction should take precedence when a second one arrives. Keep the response's default until a particular audience or point in the fight warrants a different priority.

A proposed rename to Notice, Action and Urgent would imply that the first level never asks the player to act. [Shared responses](../src/content/Responses.res) put spread and move away at Info, go left and knockback at Alert, and stop moving at Alarm. All can demand action. Neither the wording nor the likely damage determines priority on its own.

## What actually changes

[Overlay visibility](../src/lib/overlay/OverlayVisibility.res) ranks Alarm above Alert above Info before merging duplicate actions. [Drawing](../src/lib/overlay/DrawAlerts.res) uses different colors and can compact later non-Info entries when space runs out. [Sound selection](../src/Sound.res) takes the first eligible item at the highest priority. An explicit sound can replace the cue. [Live output](../src/lib/live/LiveOutput.res) handles speech separately for each eligible announcement. The winning effect does not choose the only spoken instruction.

There are two defaults. [Callouts.buildWith](../src/content/Callouts.res) starts an ordinary authored message at Alert. The display and effect selector fall back to Info if a delivered alert has no severity field. The encounter tests produced 15 such outputs. Changing either default can affect existing content.

## What authors already distinguish

| Same instruction or family                                                       | What changes                                                                                   | What priority expresses                |
| -------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | -------------------------------------- |
| [R12S Finisher](../src/content/encounters/07-dt/raids/r12s/R12sSobat.res)        | Tanks get Alert and healers get Info for `finisherTankCleaves`.                                | Who must respond to this attack        |
| [R12S Idyllic](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res)       | The same pair call changes from Info to Alert for the assigned player.                         | Whether this is my assignment          |
| [R8S pack](../src/content/encounters/07-dt/raids/r8s/R8sWolves.res)              | `packElement` starts at Info. The later second-pop reader uses Alarm on the qualifying surges. | Which occurrence needs extra attention |
| [Thaleia](../src/content/encounters/06-ew/alliance/thaleia/ThaleiaEncounter.res) | A cleave on a tank or blue mage gets Alert. The same key gets Alarm for other players.         | An unexpected recipient                |
| [P3S](../src/content/encounters/06-ew/raids/p3s/P3sEncounter.res)                | `66BE` and `66C6` both say `global.getOut`, with Alert and Alarm respectively.                 | Which attack caused the call           |

A key does not own its priority. Across the tests, 32 encounter/key pairs in 19 encounters appeared at two levels. Of these, 29 combined Info and Alert, two combined Alert and Alarm, and one combined Info and Alarm. Conversely, seeing only one level in a test does not establish a fixed policy.

## Which differences came from the port?

We compared `80275615` with the cactbot revision used by the [existing parity study](encounter-experiments.md#reassessment-for-normal-play), [e79ea7f16](https://github.com/OverlayPlugin/cactbot/tree/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b). Preserve explicit choices in the source encounter, even when two encounters use the same translation. These results compare declared priorities without user overrides. They do not establish that a difference was intentional.

### Tank swap is a branch of a response

The upstream [tankBusterSwap implementation](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/resources/responses.ts#L218-L255) accepts **buster priority first and swap priority second**. The defaults are Alert and Alarm. The single Alert argument in P4S leaves the swap at Alarm. DSR explicitly sets both to Alert. [Heavenly Heel](../src/content/encounters/06-ew/ultimates/dragonsongs-reprise/DsrThordan.res) preserves that override locally.

The [swap inventory](encounter-tank-swap.csv) covers all 22 references to `Responses.tankBusterSwap` and `Outputs.tankSwap` in the pinned Endwalker and Dawntrail raidboss data. We traced the priority when the swap instruction is actually emitted. All 22 matched the port. The 12 helper uses gave 11 Alarm and one Alert. The ten custom references gave two Alarm and eight Alert, including a compound instruction in Dancing Mad. This search does not include every independently translated sentence containing “swap”.

[P5S](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/06-ew/raid/p5s.ts#L129-L151) explicitly raises the swap to Alarm. [Both P12S cleaves](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/06-ew/raid/p12s.ts#L2022-L2067) use Alert. P9S itself uses Alert for Duality of Death and Alarm for Ascendant Fist. A blanket change to the shared key would break those choices.

The other branch exposed a real difference. [Powder Mark Trail](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFatebreaker.res) handles the off-tank explicitly, then delegates to an ordinary tank buster. Before the local override, that helper used Info for another named recipient. [The upstream trigger](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/ultimate/futures_rewritten.ts#L605-L609) uses the swap helper, whose buster branch stays at Alert.

### Five confirmed differences

| Fight and instruction                                                                                                                                                                                 | Input                                             | Port → upstream | Narrow change tested                                                         |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------- | --------------- | ---------------------------------------------------------------------------- |
| Futures Rewritten, Powder Mark Trail                                                                                                                                                                  | `9CE8`, healer or DPS observes another named tank | Info → Alert    | Set the local `powderBuster` priority. Keep self at Alert and swap at Alarm. |
| Futures Rewritten, [Apocalypse Spirit Taker](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/ultimate/futures_rewritten.ts#L2160-L2168) | Effect `99D`                                      | Info → Alert    | Override spread locally. Keep the 9.8 s delay and 2 s display.               |
| Futures Rewritten, [Darklit Spirit Taker](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/ultimate/futures_rewritten.ts#L2679-L2686)    | Cast `9D60`                                       | Info → Alert    | Override spread locally. Keep the 0.5 s delay and 2 s display.               |
| Dancing Mad, [Forsaken](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/ultimate/dancing_mad.ts#L2594-L2600)                            | Cast `BABC`                                       | Info → Alert    | Override bigAoe locally. Keep the 6.7 s display.                             |
| Dancing Mad, [Light of Judgment](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/ultimate/dancing_mad.ts#L4398-L4402)                   | Cast `BABD`                                       | Info → Alert    | Override bigAoe locally.                                                     |

**Verification.** Temporary driver assertions for the two spreads and two raidwides failed four times on the baseline. With the four local overrides, all 191 tests in the selected four suites passed. Separate Powder Mark Trail checks failed for healer and DPS on the baseline. Both tank controls passed. A local Alert override passed all 25 tests in that suite. After restoring source and tests, the original suites passed 189 and 21 tests respectively. Commit `d23efc3b` applied all five changes. The five focused suites passed 216 tests together. Repeating the response probes changed only the four spread and raidwide slots. Powder Mark Trail runs through a callback. No live ACT verification was performed.

### Scope of the broader comparison

The [response screen](encounter-response-parity.csv) starts from all 1,012 registered response slots. We extracted direct response calls from upstream TypeScript object literals and looked for a unique match by expansion, event family, literal ID set, source set and corresponding helper. ActionEffect and ActionExecution both map to Ability for this screen. We compared the set of levels from the [local role and target probes](#scope-and-reproduction) with upstream defaults and literal overrides. There were 846 equal sets, four differences verified above and 162 unresolved entries. The screen does not prove equivalent filters, target handling or timing. The same set can assign different levels to different recipients. Custom `postRun` decisions such as Powder Mark Trail require a separate branch comparison.

### Follow-up after the five fixes

The [follow-up inventory](encounter-severity-followup.csv) revisits the 162 unresolved slots and six false matches in the original 846. The six reused marker IDs from Jeuno in Windurst (two), R6N, R9N, R9S and R11N. The original CSV preserves the first screen for comparison. Discard those six links even though the levels happened to agree.

For the 168 rows, constrain the search to the encounter file where known, resolve marker table entries including TypeScript `as const`, and allow several upstream triggers to cover one local ID set. The one expansion-wide response match is Orthos 21–30 Diamondback in the corresponding floor file. Eight manual matches cover four bracket patterns, the R4S Sword Quiver map, P10S normalized marker `01D3`, Tsukuyomi battle text `4C41` and the death of Ice Veil. Lines refer to trigger IDs at the same pinned revision. For callbacks, literal text fields give candidate levels. Nested helper calls can add branches.

All 168 level sets agreed, giving 840 retained matches, four corrected slots and 168 follow-up matches across 1,012 response slots. This is a screen for priority differences only. For example, R4S Cross Tail Switch returns Alarm for tank LB at three seconds and delegates to Info bigAoE at one second otherwise. [The port](../src/content/encounters/07-dt/raids/r4s/R4sWallBoss.res) splits these by role. Comparing just the literal Alarm field with the party response would suggest an incorrect change.

### Direct decisions

For all 1,338 `postRun` registrations, join encounter and rule ID to alert inputs at `RuleEffects.prepareAlerts` during 5,085 passing encounter tests. Samples are before delivery filtering and exclude separate keyed operations. A state update can legitimately have no alert. Mark repeated rule IDs as shared before comparing, since the trace cannot distinguish their event branches. A match in expansion scope is only a lead.

| Screen result                        | Registrations |
| ------------------------------------ | ------------: |
| Equal sampled and candidate sets     |           349 |
| Partial overlap                      |            20 |
| Multiple candidates                  |           398 |
| Candidate with no sampled output     |           247 |
| No literal ID in the selected fields |           120 |
| Shared rule                          |           114 |
| No candidate                         |            64 |
| Unknown source priority              |            26 |

No comparable pair had disjoint sets. The 20 overlaps deserve branch inspection. Three in [Futures Rewritten](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruFrost.res) illustrate why a missing sample is weak evidence. Quadruple Slap uses Info for observers other than healers and the target. Light Rampant uses Info to avoid the tower and Alert to soak it. Its missing-count check is a separate local fallback. [Apocalypse](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruApocalypse.res) uses Info for ordinary stacks and Alert after a swap. All three tests sampled only Alert. In P12N, the wings rule combines the upstream Wing Collect Info with First Wing Alert. The single candidate in the CSV covers only part of that rule. The other overlaps and unresolved registrations have no branch-level verdict.

**Recommendation.** Keep the shared defaults. For future ports, check the buster recipient, the swapping tank and a third-party observer independently. Treat target identification as a separate contract. The source normalizes missing names and boss self-targets while the port also uses IDs and a `swapWithoutTarget` option. This investigation does not justify changing those conditions.

## What would two levels lose?

We passed each ordinary test frame containing a single due time through the existing effect selector in its original order. Then we reran it twice, changing only the indicated severity. The comparison keeps the same display and sound fields and excludes keyed updates and frames spanning several deadlines. Of the eligible batches, 87 contained several levels. Ties favor the earlier item.

| Mapping             | Batches with a selected cue | Different cue | Different alert supplying the cue |
| ------------------- | --------------------------: | ------------: | --------------------------------: |
| Alarm becomes Alert |                       7,516 |           113 |                                 1 |
| Info becomes Alert  |                       7,516 |         4,219 |                                28 |

At 11,500 ms in a [Futures Rewritten](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruRelativity.res) test frame, `relativityActionOnly` preceded `lookAway`. The gaze won at Alarm. Folding it into Alert gave the first action the cue. Folding Info into Alert instead changed other pairs, including R4S `condenserSpread` losing to `condenserReminder`. A two-level policy could restore these preferences with explicit tie breakers, adding a choice for authors or the engine.

Most cue changes are the automatic consequence of changing the default sound. Only the last column tests competing priorities. This is a selector experiment on test batches. Live frame timing, expiry filtering, routing across encounters, actual speech, player preference and improved survival were not measured.

## Scope and reproduction

1. Build the ReScript project. Capture the input to [EncounterCompiler.create](../src/content/EncounterCompiler.res) for every `*Encounter.res` entry. Expand each event group into individual handlers and retain timeline cues. The [registration inventory](encounter-severity.csv) contains 201 distinct encounters and 4,641 handlers, including collectors and updates without warnings.
2. Count authored alert slots separately from response evaluators and `postRun`. The 1,540 alert slots contained 662 Info, 837 Alert, 36 Alarm and five unspecified values before resolution. Ten had resolvers. There were 1,338 `postRun` handlers. One also had an alert. These are overlapping capabilities.
3. Invoke all 1,012 registered response evaluators in isolation against actual world queries. Use an unobserved player, an identified player without a job and jobs 19, 24, 23, 20 and 25. For each, try self, another named player, the source with no target name and an empty ID and name. Ignore silent results when comparing levels. The probe saw only Info for 488 evaluators, only Alert for 350, only Alarm for nine and multiple levels for 165. The varying responses were 131 tank busters, 25 shared tank busters and nine swap responses. These probes include synthetic inputs and do not assert that a particular encounter emits every combination.
4. In a temporary instrumented build, run the encounter test directory with four workers. Record ordinary [session deliveries](../src/engine/session/CombatSession.res) and [keyed upserts](../src/engine/session/RuleOutputs.res) separately. The 5,079 passing tests in 226 files yielded 8,020 ordinary outputs, 104 keyed emissions and two keyed updates. Repeated test cases count repeatedly. Updates can be silent.
5. Group by encounter, message key and effective severity. The [observed keys](encounter-severity-keys.csv) contain 2,438 encounter/key pairs and 2,470 distinct triples. Info appears in 1,187 triples, Alert in 1,219 and Alarm in 64 across 41 encounters. The last three columns count occurrences, not distinct triggers. In the registration inventory, observed level columns count distinct keys at that level, and `mixed_keys` counts keys seen at more than one level.

The tests produced outputs for 196 encounters. Four timeline-only registrations (R7N, Arkveld, Arkveld Extreme and Zelenia) and Occult Crescent North Horn yielded none in this sample. The inventory covers their declarations. Arbitrary callback branches, untested alerts and live gameplay frequencies cannot be inferred from this trace. All instrumentation was removed.
