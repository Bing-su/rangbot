# Encounter experiments

Use [design](encounter-design.md) for current guidance, [authoring](content-authoring.md#writing-in-guide-order) for syntax and [theory](encounter-theory.md) for the research behind the questions. This register records decisions. The detailed reports below preserve the assumptions and recommendations at the time of each trial.

## Integration review

This closes the research cycle at `3ccb58a2` on `codex/r12s-plan-lifetime`. Read the [design conclusion](encounter-design.md#research-conclusion) first. This section gives the current recommendations. The dated evidence below retains its original reference, `d6373da5` on `codex/encounter-authoring`. Neither reference establishes what has shipped on `main`.

### What the inventories measured

| Unit                                                                              | Result at its own revision                                                                                                                        | Consequence                                                                                          |
| --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| [Original decisions](#scope-of-the-first-internal-freeze)                         | 374 points in 295 of 497 source files screened. 3 direct, 125 combined and 246 independent.                                                       | The split describes responsibility. It gives no migration percentage.                                |
| [Authored state](#how-closely-does-state-follow-the-guide)                        | 1,121 paths across 136 of 201 registrations. The [317 collection paths](#follow-collection-state-to-the-decision) came from an earlier inventory. | Trace a value to its last reader before changing its lifetime.                                       |
| [Shared inputs](#from-a-common-input-to-a-dependency)                             | Of 356 handler pairs tested against an earlier state, 58 changed admission in a sample.                                                           | Reorder or perturb the relevant pair before calling it a defect. Some order is part of the mechanic. |
| [Declaration names](encounter-api-growth.md#when-does-spelling-predict-behavior)  | 266 entries including internal adapters. Fourteen final names recur.                                                                              | Compare the second event, audience, timing and retained evidence before consolidating.               |
| [First warning](encounter-api-growth.md#what-can-disappear-from-the-first-lesson) | Replacing 41 registrations left the first Starcrier example at four audited names.                                                                | Keep one import and teach the edit in place. Actual beginner learning time remains unmeasured.       |

### Keep and integrate selectively

The integration reference already contains the boss methods, typed local state, independent reader policies and scheduler ownership of pending work. The working branch differs in eight encounter source files from that reference. The engine and shared API have no source changes in that comparison.

| Status                                                      | Change                                                                                                                                                                                   | Review boundary                                                                                                                                                                                                             |
| ----------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| On this branch. Recommend integration.                      | [Lala](#three-projection-trials) `da677635`, [Moonlight](#moonlight-exposes-a-hidden-ordering-rule) `a941e4b6`, [Assault and Bubble Net](#three-guide-steps-under-the-freeze) `0da3c7cf` | Review each with its regression tests. Preserve the sixth distinct pair, the slot and actor captured on the same receipt and the event authorizing each delay.                                                              |
| On this branch. Review behavior separately.                 | [R4S Spark](#three-projection-trials) `aadaa902`                                                                                                                                         | A player identified after gain can now receive a call. Check refreshes, the 30-second boundary and the active-effect requirement for the reminder separately.                                                               |
| Restored on this branch. Keep intact.                       | [R12S Idyllic](#which-parts-of-a-solved-plan-must-survive) `758d8198` followed by `aacf270d`                                                                                             | The net source diff contains no Idyllic reduction. Retain all eight assignments. The opening group and first announcement remain separate trials.                                                                           |
| Recommended first maintenance change. Unapplied.            | [Two roster declarations](encounter-api-growth.md#a-roster-mismatch-worth-fixing-separately) in CombatContext and R4S                                                                    | Remove only the unused string job fields. Confirm numeric jobs still reach the world and generated encounter code remains identical.                                                                                        |
| Recommended internal consolidation. Unapplied.              | [Share the attack reader](#removal-trials) behind `consumeOnCast`                                                                                                                        | Preserve the required-input rule, immediate read and consumption even on a failed attempt. Keep the author-facing helper.                                                                                                   |
| Candidates for a narrow exception to the freeze. Unapplied. | [Hunt targeting and R12S Sobat](encounter-api-growth.md#what-can-disappear-from-the-first-lesson)                                                                                        | Review separately. Move the combat gate to the hunt policy and replace the two Sobat decisions with `boss.decideCast`. Check remaining callers, warning severity, deadlines and silence before retiring either entry point. |

### Reject or defer

| Disposition               | Proposal                                                                                                                                                       | Reason or condition for revisiting                                                                                                                                                            |
| ------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Reject as a general rule  | Minimize fields, replace occurrence history with a universal counter or infer a past claim from current evidence                                               | [State counterexamples](#shortcuts-that-lose-a-distinction) distinguish histories with different next instructions.                                                                           |
| Reject for this cycle     | Require a smaller import, collapse all registrations or replace every short reader with a general rule                                                         | The [import trial](#how-much-of-the-api-must-an-author-see-first) introduced qualifications. The R5S rewrite made authors convert outputs without changing the instruction.                   |
| Reject blanket migration  | Use [raw engine queries](encounter-api-growth.md#what-did-widening-cost) everywhere                                                                            | Widening 53 of 72 records required 140 caller edits. Other contracts blocked the remaining 19.                                                                                                |
| Defer                     | Automatic [short world views](encounter-api-growth.md#can-the-engine-own-the-short-calls) and a [public follow-up binding](#editing-trial-on-darklit-and-r12s) | Show actual callback delivery and unchanged adjacent precision checks for the former. Find a second independent lifetime match and reject missing handlers for the latter.                    |
| Defer behavior changes    | [Marble Dragon volley order](#a-documented-pattern-with-an-unresolved-packet-order) and synthetic overlapping groups                                           | Obtain normal packet order or an encounter requiring concurrent groups. Keep synthetic cases as probes.                                                                                       |
| Investigate independently | Static alert IDs accepted by the authoring type and rejected during session creation                                                                           | Reproduce the [validation mismatch](#decisions-under-the-freeze) on the intended integration revision. A contract defect can justify a focused correction without a new mechanic abstraction. |

At the research close, the unchanged working implementation passed 6,779 content tests with 40 skipped. The remaining sibling-branch proposals retain the case-specific recommendations under [state and delivery](#state-and-delivery). Do not merge divergent trial branches as a unit. For each candidate, check out the intended integration baseline, bring the change and its tests together, and verify the next ordinary event as well as the first call. A clean suite on this research branch cannot certify that future combination. Live ACT and normal packet order remain outside these tests.

## How to read the results

The integration reference for the historical trials is `codex/encounter-authoring` at `d6373da5`. **Adopted** means present there. **Validated** means the named trial passed its stated checks outside that baseline. **Rejected** means the proposed shortcut failed a requirement or lost to a simpler alternative. **Deferred** means the evidence does not justify adoption yet. **Superseded** points to a corrected interpretation or a later trial. Status applies to the claim in the row, not every edit on a branch. It says nothing about release on `main`.

Branch names below omit `codex/`. Commit IDs identify snapshots even if branches move. The state experiments diverge. `answer-completion` includes `derived-state`. `state-projections` starts from the integration reference and does not contain those changes. `r12s-plan-lifetime` extends `state-projections`. Do not add their test counts together.

### Guide order and timing

| Proposal                                                            | Disposition and reason                                                                                                                             | Evidence                                                                                                                                                                             |
| ------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Keep the boss methods and typed mechanic declarations               | **Adopted.** The first internal freeze classified 374 decisions. Classification measures ownership, not readiness.                                 | [Scope](#scope-of-the-first-internal-freeze), [API audit](encounter-api-audit.csv)                                                                                                   |
| Use the adversarial score alone to decide whether to reopen the API | **Superseded.** The adversarial trial failed its own criteria. The normal-play review separates real authoring problems from constructed inputs.   | [Original results](#adversarial-results), [reassessment](#reassessment-for-normal-play)                                                                                              |
| Change Marble Dragon volley handling                                | **Deferred.** Cross first and circle first give different outcomes in the driver. Obtain the normal packet order before choosing a fix.            | [South Horn comparison](#a-documented-pattern-with-an-unresolved-packet-order)                                                                                                       |
| Remove registration-order dependencies locally                      | **Adopted.** Glaukopis collects its first victim. Darklit schedules a check on the fourth distinct link, even after silence.                       | [Local changes](#local-follow-up-under-the-freeze) · `5d2201af`, `da05a0dc`                                                                                                          |
| Expose a new public follow-up binding                               | **Deferred.** A missing handler can compile in the first design. The narrower trial needs another independent caller with matching lifetime rules. | [guide-step-trial](#editing-trial-on-darklit-and-r12s), [decision-trial](#starting-with-an-ordinary-decision), [time-ownership-audit](#which-decisions-actually-start-another-clock) |
| Remove bindings or require smaller imports                          | **Deferred.** Some removals reintroduce caller decisions. Compiling fewer names does not measure ease of learning.                                 | [authoring-surface-audit](#removal-trials), [author-entry-trial](#how-much-of-the-api-must-an-author-see-first)                                                                      |
| Verify event IDs independently and grow one cast in place           | **Validated.** A fixture copied from the same guess missed the P8N impact distinction. P5N expanded only the reflected ray.                        | [guide-first-probe and ray-growth](#can-the-author-write-the-next-line-from-the-guide)                                                                                               |
| Fix the P5N answer at impact or move all stones to timers           | **Rejected** for the existing fight. Read at the ray and keep the delayed reset. Local ownership remains possible for isolated rules.              | [ray-from-zero](#what-changes-when-the-encounter-starts-without-state), [ray-owned](#can-the-stones-own-their-history-with-the-existing-api)                                         |

### State and delivery

This review uses the [mechanic model criterion](encounter-design.md#decide-what-to-remember) introduced at `236ef329`. The integration reference has not moved. The statuses describe the recorded implementation or trial. The recommendations below are design judgments based on those results and the source diffs. No new gameplay traces were collected for this review.

**Review each change separately.** Name the fact a guide would describe, the event that changes it and the last reader that needs it. Then try one plausible edit. Does the author still have to keep two representations synchronized? Would changing just one instruction require rewriting the collector? A passing output comparison answers neither question.

#### Changes that remove an agreement between writers

| Case                                         | Evidence                                                                                                                                             | Recommendation and reason                                                                                                                                                                                                                                         |
| -------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Typed local state and reaction scheduling    | **Adopted** · `f0fc9eee`, `7c3a4d6a`, `1393c109`                                                                                                     | Keep one initializer for a mechanic. Its readers can share facts without sharing suppression or pending calls. Moving a reaction must not accidentally reset a sibling.                                                                                           |
| Pending work in R12S Flesh and Replication   | **Adopted** · `7a101e5d`                                                                                                                             | Use the scheduler for whether a specific window is pending. A second timestamp for that window would need to track cancellation and delivery. Keep the actual order and tether evidence.                                                                          |
| R11S Maelstrom, Byakko stakes and Summerford | **Validated** · [immediate counts](#which-counter-decisions-can-the-author-stop-making), `41c9f4f5`                                                  | Prefer one calculation for the updated ordinal and the immediate call. The count itself remains useful. Keep Byakko's separate cleanup and delayed Roar read.                                                                                                     |
| Lala Planar Tactics and DSR flames           | **Validated** · [Lala](#three-projection-trials), `da677635` and [flames](#when-does-the-answer-first-become-known), `78b12865`                      | Recommend both. One predicate closes collection and issues the immediate call. Keep the six target/effect pairs or the two target lists. Neither needs a second writable completion flag.                                                                         |
| R12S Temporal Curtain                        | Platform alone **Superseded** · joint transition **Validated** in [derived-state](#which-stored-facts-can-be-recovered-from-other-state), `d711e73b` | Keep side and platform. Announce when their joint answer first becomes available. Both survive to the later read. Reconsider a delivery flag if the early call becomes independently cancellable.                                                                 |
| R12S Idyllic first announcement              | **Validated** · [answer-completion](#when-does-the-answer-first-become-known), `939353e4`                                                            | Recommend issuing the first call on the first successful insertion. This removes a separate local announcement record even if the entire spawn list stays.                                                                                                        |
| R4S Electrope                                | **Validated** with a behavior change · [state-projections](#three-projection-trials), `aadaa902`                                                     | The roster retains durations and refreshes. Reading it removes a second personal classification updated on gain. Review late identity recovery explicitly before integration. A requirement to remember who was recognized at gain would justify a separate fact. |

#### Choices about the model itself

| Case                            | Evidence                                                                                                                                                             | Recommendation and edit test                                                                                                                                                                                                                                                                   |
| ------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R12S Idyllic first group        | **Validated** · [answer-completion](#when-does-the-answer-first-become-known), `b171d789`                                                                            | Prefer the named opening group for this rule. It ends collection at the first positioned clone, removes later ID deduplication and gives the opening, ordering and fallback one cardinal/intercardinal classification. A mechanic asking for the actual arrival order would need the sequence. |
| R12S Idyllic eight assignments  | **Rejected** reduction · [plan trial](#which-parts-of-a-solved-plan-must-survive), `758d8198`, restored at `aacf270d`                                                | Keep direction, owner and ability together. All three are resolved in one operation. Asking who owns a stack changes only the reader. A direction-only result would also change the solver's output.                                                                                           |
| Barbariccia EX Breeze           | **Validated** · [counter-decisions](#which-counter-decisions-can-the-author-stop-making), `41c9f4f5`                                                                 | Treat `seenBreeze` as an optional naming improvement. The existing count already has one owner and one reset. Do not migrate solely to save a number.                                                                                                                                          |
| R11 Domination                  | Both versions **Validated** · [counter-history](#can-a-mechanic-ask-what-happened-instead-of-counting), `ee718296` and `84817ee8`                                    | Share the axis interpretation and the exactly-once question. Counts naturally express multiplicity. The list expresses sequence. Keep the counts for this question and the different normal and savage endings. Do not introduce a general history store.                                      |
| P5N stones and timed follow-ups | **Deferred** migration · [ray-owned](#can-the-stones-own-their-history-with-the-existing-api), [time-ownership-audit](#which-decisions-actually-start-another-clock) | Local state is useful when its readers move together. P5N still reads phase and stones at the ray. Keep expiry separate. In first replication, splitting a timed handler repeated the clone check. In Darklit the fourth link still owns both consequences.                                    |

#### Shortcuts that lose a distinction

| Case                                          | Evidence                                                                                                                                                                                                    | What must remain visible                                                                                                                                                                                                                                                     |
| --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Generic previous occurrence                   | **Rejected** · [previous-occurrence](#does-seen-mean-a-previous-occurrence-completed), `9eeb9e2c`                                                                                                           | Vanguard resets at arena opening. P5N progresses on impact. Zeromus counts executions independently of target rows. R4S Witch Hunt changes mode at the decision. Zodiark can progress on add cleanup. A mode name may help locally without changing any of these boundaries. |
| Universal queue or timeline substitute        | **Rejected** · [count-or-order](#does-a-counter-really-mean-what-comes-next), [counter-timeline](#can-the-timeline-answer-which-occurrence-in-time), [counter-events](#can-a-named-event-replace-the-count) | Preserve silence, repetition, exhaustion and reset where the guide distinguishes them. The corrected R12S timing supersedes the first probe. A scheduled cue still cannot replace the hit count other readers use.                                                           |
| Deriving past decisions from current evidence | Tablet **Rejected**, Ooze **Deferred** · [derivation screen](#which-stored-facts-can-be-recovered-from-other-state)                                                                                         | Initial position affects Tablet's later call. Damage closes Ooze's opening window independently of the round update. Verify playable ordering before collapsing those facts.                                                                                                 |
| Equating readiness with delivery              | **Rejected** as a general rule · [completion review](#when-does-the-answer-first-become-known), [dependencies](#updating-together-and-recovering-a-value)                                                   | Tetrapagos consumes its route after preview. Grand Cross can be cancelled. Coronation can close with a fallback. Preserve completion or delivery where the evidence can change independently.                                                                                |
| P8S Tyrant and R12S Mana or Idyllic           | **Rejected** for parity · [tower claims](#three-projection-trials), `8193e73b` and [plan lifetime](#which-parts-of-a-solved-plan-must-survive), `30bd8eb4`                                                  | Keep the last claimed tower and the first complete plans. The multiple-hit and conflicting-tether probes distinguish implementations. Their occurrence in normal play remains unverified.                                                                                    |

**Integration boundary.** The first-group trial changes spawn evidence. The restored eight-clone plan describes resolved assignments. These are separate choices on divergent branches. Before combining them, exercise both opening groups, missing positions, repeated clones, all eight owners and both stack calls in the same build. The branch results alone do not establish this combination.

### Reading the inventories

The [memory inventory](encounter-memory.csv) supplies the keys for the [derivation screen](encounter-state-derivation.csv), [collection consumers](encounter-collection-consumers.csv) and [dependency comparisons](encounter-state-dependencies.csv). Their units differ. The 317 collection registrations are a subset of the 1,124 authored paths. The 25,220 comparisons count directed pairs within encounters. None of those totals measures removable state.

See the [counter inventory](encounter-counters.csv), [timeline comparisons](encounter-counter-timelines.csv), [completion screen](encounter-completion-screen.csv) and [reviewed cases](encounter-completion-review.csv) for the intermediate classifications. Keep these snapshots tied to their recorded revisions. When integrating a trial, update its disposition with the integration commit and preserve the original evidence.

## How closely does state follow the guide?

A good test is to read the event, say what changed in the fight, then predict what the next call will use. A complete assignment can pass that test even when the call reads only two entries. A single integer can fail it when the author has to know which sibling trigger ran first.

### Scope and interpretation

The [gameplay concept inventory](encounter-state-models.csv) screens all authored paths at `fc69b8d1`. Rebuilding encounter and local initial state for 201 registrations gave 1,094 initialized paths. Including 27 conditional paths gives 1,121 across 136 registrations. Of these, 600 are top-level, 430 nested and 91 local. Relative to the earlier 1,124, R4S no longer stores `condenser` and both Aloalo criterion difficulties dropped `lala.planarResolved`. Shared implementations count once per registration. The earlier inventories remain historical.

The other 65 registrations comprise 61 without inventoried memory and four using only built-in readers. Across all registrations, 19 use 24 such readers (20 histories and four target batches). Those readers have a recognizable job at the call site. Their private buffers, engine queues, delayed captures and individual elements inside collections are outside the path count.

Read `encounter`, `owner`, `path` and `concept` together. A concept may name the surrounding mechanic for several fields. The primary role describes what a field remembers, even if it serves several calls. Source candidates are lexical navigation hints in ReScript modules at this revision. A shared name can match unrelated code. The screen combines inventory keys, source inspection and earlier consumer traces. Only selected cases received behavioral probes or external guide checks.

| Primary role | Paths | Question the author asks                                    |
| ------------ | ----: | ----------------------------------------------------------- |
| fact         |   722 | Who is marked, where is the cleave, which effect is active? |
| progress     |   251 | Which hit, wave or phase are we on?                         |
| solution     |    33 | What assignment or route have we worked out?                |
| evidence     |    46 | Can we interpret this marker or trust this opening?         |
| time         |    36 | Is the window still open?                                   |
| delivery     |    33 | Which warning have we already given?                        |

The first three roles account for 1,006 paths. That measures subject matter. It cannot tell us how easy the code is to write. The separate `reading` column records the strongest review signal for each path.

| Reading | Paths | Interpretation                                                                                              |
| ------- | ----: | ----------------------------------------------------------------------------------------------------------- |
| mapped  |   942 | A gameplay concept was identifiable without a specific concern recorded here.                               |
| support |    93 | The path helps interpret logs, keep time or deliver a call.                                                 |
| trace   |    73 | Follow multiple transitions or consumers before judging the representation.                                 |
| decode  |     8 | The name or value needs a local translation to explain the rule.                                            |
| order   |     5 | A focused test failed when adjacent triggers exchanged places. Several paths participate in one dependency. |

These are review priorities. An unflagged row carries no guarantee of readability. The counts do not measure author effort, independent decisions or bugs.

### What fits, and where the author has to translate

- **One object per thing in the fight.** The [eight-clone plan](#which-parts-of-a-solved-plan-must-survive) keeps owner, direction and ability together. Projecting just the stack directions into storage makes the author solve part of the call during collection. Keep the complete plan.
- **One stage per different question.** Mica's draw can remember the first direction in `AwaitingSecond(first)` or go straight to `Following` when the route is known. `Finished` carries no directions. P2S Coherence tracks who has the flare, then remembers how long the decision stands. Each stage explains why its payload exists. A generic field name can work when the alternatives already say what is happening.
- **Two moments can need the same kind of value.** [Witch Hunt in the fight guide](https://ffxiv.consolegameswiki.com/wiki/AAC_Light-heavyweight_M4_%28Savage%29) distinguishes the basic cast from the alternating sequence. In [R4S](../src/content/encounters/07-dt/raids/r4s/R4sWitchHunt.res), `bait` is collected evidence and `sequenceBait` preserves the sequence choice. The basic warning changes collection at its delayed step even on a silent branch. A shared type alone cannot justify merging them.
- **Translate where meaning changes.** Alexandria's `marker00DA` helps locate the packet. The consumer needs to know whether it means a tankbuster or spread. R8S `uv` controls a beam delay. Shinryu and Thordan Unreal use phase numbers whose meanings live in separate transitions. Name the question at the read site if it saves the author reconstructing those transitions.
- **Delivery has its own vocabulary.** R12S Idyllic and light towers use `announced` as a latch. Dancing Mad's black holes remember which round was announced. A boolean would erase the second distinction. Aglaia's Beacon stores the next message key directly. For a local two-message sequence that can be clearer than introducing a second vocabulary for the same choice.

### Moonlight exposes a hidden ordering rule

The [normal fight guide](https://ffxiv.consolegameswiki.com/wiki/AAC_Cruiserweight_M4) describes four half-room cleaves in clone order. At `fc69b8d1`, in [R8N](../src/content/encounters/07-dt/raids/r8n/R8nEncounter.res) and [R8S](../src/content/encounters/07-dt/raids/r8s/R8sWolves.res), the author also had to know when a sibling trigger advanced the slot. The delayed position query needs the slot at event receipt. Its eventual reply must still belong to that clone.

With the ordinary encounter suites, swap just one pair of adjacent declarations in a compiled copy, run the corresponding suite, then restore the original before the next swap. No input timestamps or test expectations change.

| Change                                                                                               | R8N failures out of 15 | R8S failures out of 50 |
| ---------------------------------------------------------------------------------------------------- | ---------------------: | ---------------------: |
| Original                                                                                             |                      0 |                      0 |
| Move the count after the quadrant capture                                                            |                      6 |                      4 |
| Move the dash increment after the movement check (second dash in Savage, fourth check left in place) |                      2 |                      0 |
| Restored                                                                                             |                      0 |                      0 |

The failures demonstrate an authoring dependency in working code. The Savage dash swap survived, so the original screen recorded `trace`. The result leaves open whether the suite observes a difference on the second dash. The normal and Savage counters also encode an unknown opening differently.

**Follow-up — Savage dash dependency confirmed.** The original test supplied only the first pair of shadows, so it could observe the fourth-dash warning without ever producing a valid second quadrant. At `5f5cd014` the [Savage scenario](../tests/rescript/encounters/RaidR8s_test.res) supplies all four and expects NW at 2,010 ms, with no call at 2,009 ms. Repeating the swaps independently against that revision gave 0, 5, 1 and 0 failures respectively out of 51. Only the new test failed the dash swap. Read the original CSV's Savage `dash` entry as confirmed by this later evidence.

**Integrated locally at `a941e4b6` — one shadow, one receipt.** Both difficulties now match the shadow execution once in `moonlight-quadrants`. The rule checks the incoming count, advances it and captures that slot and actor before waiting 100 ms. Neither author has to register `moonlight-count` first. The cleave map, opening checks, cancellation and shared API stay in place. The count now denotes admitted slots and stops at four. Additional matching packets previously advanced the internal count without starting more queries. The removed rule also disappears from diagnostic traces.

The [normal scenario](../tests/rescript/encounters/RaidR8n_test.res) returns slot two before one. The final Savage scenario returns four before three, checks the individual slot directions and then checks the second dash. Swapping two directions inside one pair could leave the safe quadrant unchanged, so the slot check matters. Existing cases also exercise an unknown opening and cancellation on restart or phase change.

**Kept separate — dash progress and movement.** Both difficulties still depend on counting before checking the dash. Unlike a shadow, each dash advances progress but only some schedule work. Filtering the combined rule at admission would skip silent increments. Deferring every dash would require preserving its number and scheduling unnecessary work. The existing separate checks retain their own deadlines and cancellation. This comparison is a design judgment. Only the declaration swaps and shadow consolidation were executed. The [transition criterion](encounter-theory.md#does-one-gameplay-event-read-as-one-step) explains the distinction.

## Which rules cooperate on one input?

At `beb44b57` we asked whether the [Moonlight dash dependency](#moonlight-exposes-a-hidden-ordering-rule) recurs elsewhere. **Yes, but a counter explains only part of it.** The [pair inventory](encounter-same-event.csv) covers all 201 encounter registrations. Start with `evidence = changed` for the 58 pairs in 24 registrations where an earlier state change affected a later admission result. Filter `trial = swap` for the follow-up experiment.

### From a common input to a dependency

One input means one call to [SessionRules.receive](../src/engine/session/SessionRules.res). A combat log row can also supply a derived ActionExecution. Two handlers may see different views of that row. Thirteen of the 58 findings cross that boundary. A cast and its later hit, two rows at the same timestamp and a reply to an earlier position request are separate inputs here. Global rules, timeline prediction and cooperation across multiple rows are outside this comparison.

| Screen                                          | Log rule pairs | What the evidence establishes                                                                                   |
| ----------------------------------------------- | -------------: | --------------------------------------------------------------------------------------------------------------- |
| Compatible authored filters                     |            899 | A common input is conceivable under the filter screen.                                                          |
| Reached both handlers                           |            736 | Both passed matching, ownership, phase and round checks on a row in the suites.                                 |
| Both returned an admission or collection result |            434 | At least one such row reached both successfully, regardless of later delivery.                                  |
| Earlier shared-state change tested              |            356 | The later handler could be evaluated again against an earlier value. Includes cases where it normally declines. |
| Admission result changed                        |             58 | The later handler distinguished those states in at least one sample.                                            |

The last two rows branch from the 736, since a state change can prevent admission. In the CSV, `candidate only` (163), `both matched` (194), `both admitted` (186), `stable sample` (298) and `changed` (58) are exclusive, with probe results taking precedence. Use the numeric columns to recover overlapping sets. Repeated tests count repeatedly in row totals. They do not estimate encounter frequencies.

### What the author needs to know

Each changed pair has one primary interpretation. Counts include different difficulties and distinct compiled bindings. They measure review work, not independent abstractions.

| Family               | Pairs | Example of the decision                                                                                                                                                                              |
| -------------------- | ----: | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Phase                |    13 | A Dancing Mad transition makes the same attack eligible for a phase-specific response. Keep the shared transition visible.                                                                           |
| Collection readiness |    12 | [R8S Circuit](../src/content/encounters/07-dt/raids/r8s/R8sPlatforms.res) remembers five distinct actors. The fifth opens a position query that still needs the full list.                           |
| Joint write          |    11 | R4S conduction and P12S Pangenesis update the same top-level record. Check which nested fields survive before inferring a semantic dependency.                                                       |
| Ordinal or remaining |     8 | [R11S](../src/content/encounters/07-dt/raids/r11s/R11sEncounter.res) counts eligible assaults and schedules the opposite comet at the end of the third. R8S platform notices depend on what remains. |
| Linked evidence      |     5 | Silkie pairs an execution with the corresponding target row. Matching the ability alone loses the execution identity.                                                                                |
| Completion timing    |     4 | [Bubble Net](../src/content/encounters/06-ew/dungeons/another-aloalo-island/AloaloCriterionKetuduke.res) waits 500 ms while incomplete and can act immediately on the fourth status.                 |
| Calibration          |     3 | P10S, P12S and TOP can interpret a marker on the row that establishes its offset.                                                                                                                    |
| Other timing         |     2 | [Well Pinax](../src/content/encounters/06-ew/raids/p4s/P4sPinax.res) captures whether a shift follows. That choice also changes the warning lead from 5,000 to 2,400 ms.                             |

Across these families, 40 pairs changed **whether** a handler ran, six changed its deadline, four changed captured data and eleven changed the resulting shared record. These measures overlap. `enabled` and `blocked` describe the effect of the real update relative to the earlier value. The same pair can do both on different occurrences.

**Counterexample to automatic consolidation.** In [R12S Replication](../src/content/encounters/07-dt/raids/r12s/R12sReplication.res), the tether collector and personal lock matched together 1,719 times. Restoring the earlier `replication2` value in 1,392 probes never changed admission. Phase, round and player identity decide whether to schedule. The personal call consults the collected tether and clone 100 ms later. This is real cooperation that the admission probe deliberately leaves unresolved. In [Curtain](../src/content/encounters/07-dt/raids/r12s/R12sDoorboss.res), one loss can start an immediate call and a guarded position query. A common event alone gives no reason to force those outputs to share a deadline.

### How to repeat and interpret the screen

1. Build ReScript and read the definitions before factory creation. Expand the 4,421 log declarations with `EncounterCompiler.logRules`, preserving group and binding IDs, common and specific filters, order and callbacks. This produces 4,656 bindings. Pair distinct bindings in registration order within an encounter, including siblings within a group. Allow equal kinds and execution paired with Ability or NetworkAOEAbility. Intersect alternatives on common fields, treating omissions as unrestricted. Compare authored names literally and normalize hexadecimal alternatives on ID and numeric log fields. Leave chat text unconstrained. This approximation can overcount broad filters and miss translated aliases. All encounter pairs seen in the instrumented suites were in the screen.
2. Separately intersect the event ID sets of the 97 timeline cues. The 46 overlapping pairs across seven registrations have alerts and optional conditions, without a state update hook. The CSV labels them `cue overlap` and leaves runtime counts blank.
3. Run `bunx vp test run tests/rescript/encounters tests/rescript/content --maxWorkers=4` with temporary instrumentation in compiled SessionRules. Record matching compiled IDs before `accept`, then the admission outcome and changed top-level shared keys after each handler. Exclude synthetic test registrations. On a second run, immediately after the real [RuleCallbacks.admit](../src/engine/session/RuleCallbacks.res), repeat that call for each prior writer using a shallow state copy. Restore only keys for which it is still the latest writer on this input, retaining other changes and the actual prior local state. Discard the alternate result. The 6,625 probes compare admission tags, captured values, scheduling, local results and writes by value. Ignore unchanged fields simply carried through from the input. A changed nested record can still include unrelated inherited values.
4. For the 12 marked adjacent pairs, exchange their visits in the receive loop, one pair per registration in a single run. Retain original task order and invocation indices. **39 tests failed** including an absent third-assault call in R11S, a missing Circuit query in R8S and a changed Well Pinax schedule. Some tests check rendered messages across encounters. This is a batch result, not 39 bugs or twelve isolated proofs. Both instrumentation runs and the restored suite passed 6,342 tests with 40 skipped.

These were temporary compiled-copy experiments. The CSV is a revision snapshot. The probe does not replay local-state history, suppression, cancellation, world changes or downstream task execution under alternate ordering. A stable sample cannot establish independence. No assertion here requires arbitrary packet loss or a physically impossible game sequence.

### Three guide steps under the freeze

The [pair inventory](encounter-same-event.csv) describes the pre-trial rules. At `fa56f77f`, four new cases passed against the originals, bringing the three focused suites to 135 tests. At `0da3c7cf` two changes were integrated locally. The API, engine and state shapes stayed fixed.

| Guide step                                                                                                      | Earlier inputs                                                                                  | Decisive input                                                                | Result                                                |
| --------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- | ----------------------------------------------------- |
| [Aloalo Bubble Net](../src/content/encounters/06-ew/dungeons/another-aloalo-island/AloaloCriterionKetuduke.res) | Remember each distinct target and effect. Incomplete observations schedule checks after 500 ms. | The fourth distinct status makes the check immediate.                         | One effect rule in both difficulties.                 |
| [R11S Assault](../src/content/encounters/07-dt/raids/r11s/R11sEncounter.res)                                    | Ignore casts before a comet. Count the first two silently.                                      | Wait for the third cast to end and call the opposite comet.                   | One cast rule with bounded progress.                  |
| [R8S Circuit](../src/content/encounters/07-dt/raids/r8s/R8sPlatforms.res)                                       | Keep the distinct fang IDs during Champion.                                                     | Request positions on the fifth and suppress repeated requests for one second. | Keep two rules. The collector still has to run first. |

**Bubble Net.** `updateState` adds the status before the computed delay reads the collection. [Both difficulties](../tests/rescript/encounters/DungeonAnotherAloaloIsland_test.res) check immediate delivery at 1,030 ms and silence when the earlier checks run. With a repeated status and only three distinct observations, the first check at 1,500 ms uses the partner learned since 1,000 ms. Later checks see an empty net. The implementation preserves the earlier deadlines. Restarting one 500 ms timer on every status would move the call.

**Assault.** The same predicate, `thirdAssault`, closes collection, selects the cast duration and guards delivery. The first two casts resolve immediately without leaving pending tasks. Once the third has been counted, later casts cannot reopen the decision or invalidate its guard. The prior one-second suppression is redundant for this one-shot transition. The count now stops at three even if another assault arrives. The removed collector IDs disappear from traces and silent assaults take the guard path. [Tests](../tests/rescript/encounters/RaidR11s_test.res) cover both opening comets, a cast before either, the deadline, a fourth cast and a wipe with one task pending. This solution relies on progress staying complete through delivery. A repeating cycle that resets before delivery needs a separate analysis.

**Circuit.** In the first trial, a single position rule collected each distinct actor and checked readiness in its guard. Keeping fixed suppression started the window on the first fang. The following four observations never reached the update. Five of 135 tests failed, including the [fifth-actor check and cancellation fixtures](../tests/rescript/encounters/RaidR8s_test.res). The second trial enabled suppression when the incoming list had four actors. All 135 passed, at the cost of expressing the same boundary as four before the update and five after it. This also applied the request cooldown to collection.

A temporary comparison supplied a different fang at 2,300 ms after the fifth cast at 2,004 ms and the reply at 2,200 ms. The original retained that ID. The second trial ignored it. This distinguishes the policies in the driver. We have no evidence that such a rapid next wave occurs in play. The reason to retain the original is already visible on the normal path. The combined version makes the author coordinate two counts and understand when suppression starts. The extra comparison was removed. The distinct-actor test remains.

**Decision.** Ask whether collecting an input and acting on it can share the same eligibility rule. Bubble Net always schedules a check. Assault can stop collecting altogether when complete. Circuit still needs distinct policies for evidence and requests. These trials give no reason to add a common counting API. They do not establish that the new code is faster for a new author to learn.

### Do collection, evaluation and delivery have the same conditions?

The [condition inventory](encounter-rule-conditions.csv) follows all 58 pairs marked `changed` in the [original screen](encounter-same-event.csv) at `beb44b57` to their implementations at `a6ae8087`. It keeps both sets of rule IDs. The two Bubble Net difficulties and R11S Assault now each point to one rule. The other 55 entries still have two. The unit is a historical binding pair, including separate difficulties and packet variants. It is possible for one rule to appear in several pairs.

Read each row as three questions in guide order.

1. **Collect.** Which inputs are accepted for recording? A repeated target may leave the stored value unchanged.
2. **Evaluate.** Which inputs start the consumer's work, including a scheduled check that may stay silent? For a merged rule, count admission once for both steps. The first two Assault casts reach the rule and immediately stop at its guard. Only the third leaves a pending task.
3. **Deliver.** If the work reaches resolution, is another gameplay decision needed before issuing any alert? Changing the wording, target or deadline alone does not count. External cancellation and presentation settings are separate.

| Relationship between collection and evaluation                                    | Direct alert | Further check | State only |  Pairs |
| --------------------------------------------------------------------------------- | -----------: | ------------: | ---------: | -----: |
| `same` — one admission rule or identical eligibility                              |            0 |             4 |          0 |      4 |
| `select` — the consumer selects a narrower set of the collector's inputs          |            5 |            13 |          2 |     20 |
| `separate` — distinct policies, including a consumer that can use an earlier fact |            2 |            10 |         14 |     26 |
| `view` — execution identity and individual target rows have different jobs        |            3 |             0 |          5 |      8 |
| **Total**                                                                         |       **10** |        **27** |     **21** | **58** |

The table is a source review of matches, suppression, conditions, guards and decisions. `view` takes priority when the pair joins an execution to its target rows. A phase transition and a phase-specific action can use different packet kinds but belong under `separate` when the phase persists across actions. `select` describes the normal path. It does not assert that a state mutation occurs on every accepted input.

**No row has identical eligibility all the way to an unconditional alert.** This is a selected set of dependencies. Ordinary independent warnings were never candidates. Among the 37 alert-producing consumers, 27 have a further check. The other 21 consumers prepare state. For example, [Necron EX](../src/content/encounters/07-dt/trials/necron-ex/NecronExtremeReaping.res) uses four distinct references and a position query to save an order. `state` applies to the second rule only. In Aglaia's Far-Flung Fire, the first rule owns the alert and the second supplies primary-target evidence.

**A comparison within one fight.** [Statice](../src/content/encounters/06-ew/dungeons/another-aloalo-island/AloaloCriterionStatice.res) illustrates why superficially similar waits have different answers.

- Missile collection and evaluation accept the same tethers. The second distinct target makes the check immediate. Only a linked player receives the message. Of three decisions in the suite, one produced an alert and two were silent.
- Bull's-eye collection and evaluation ran together on all six sampled inputs. The code still collects darts during Pinwheeling, when the ordinary warning must not start. Moving that condition onto a combined rule would lose the targets that the later dartboard color decision passes to `dartPair`. Three darts can establish that the player was _not_ marked. An incomplete list cannot.
- The nearby claw handler shares the missile helper functions. Neither difficulty's claw pair reached the original screen's changed set. It is a useful comparison outside the denominator, with no equivalent runtime evidence here.

**How much did the tests distinguish?** On 48 pairs at least one row admitted only one side. Ten pairs always ran together in the sample. Six of those ten still have different source conditions. They are Bull's-eye, P4S Well Pinax, P8S Arcane Channel, Zeromus EX Dark Beckons, P10S Soul Grasp and TOP Wave Cannon Kyrios. For example, Well and Levinstrike both advance the Pinax count. Only Well schedules knockback. The four remaining pairs are the three merged entries and normal Statice missiles.

The 27 consumers classified as `check` include 13 with both alerting and silent decisions in the suites. Two had no observed alert. [Caloric](../src/content/encounters/06-ew/raids/p12s/P12sCaloric.res) had three silent decisions and needs two beacons. [Sigma](../src/content/encounters/06-ew/ultimates/the-omega-protocol/TopDynamis.res) had a cancellation and no completed decision. The available traces do not establish the positive path for either rule.

**Measurement.** Expand current bindings as in the original screen. In a temporary compiled copy, record successful admission or collection by compiled rule ID in each `SessionRules.receive`. Count rows where only the collector ran, both ran or only the consumer ran. Include rows matching just one side, unlike the original overlap screen. In `RuleEffects.applyDecision` count decisions with a nonempty alert list and those without. Record guard stops and cancellations separately from the trace. These are totals per consumer across its inputs, including delayed work. They are not a one-to-one join to the original input or a count of messages heard. A task may still be pending when a scenario ends. Never sum repeated rule totals as distinct occurrences. Instrumented and restored runs of the encounter and content suites each passed 6,346 tests with 40 skipped.

**Disposition.** Keep the API frozen. Among the 55 pairs still split, only Statice missiles share the same admission policy. Test missiles and claws together in both difficulties before considering a local merge. Keep Bull's-eye as a control. Separately, positive Caloric and Sigma scenarios would test two judgments currently supported by source inspection alone.

## How the research informs these trials

For a change in ownership, apply [information hiding](encounter-theory.md#start-with-a-change-the-author-might-need-to-make) and count the decisions that return to the caller. For a timer change, compare [trigger and sampling times](encounter-theory.md#when-does-a-rule-read-its-inputs). For a state reduction, start with a [candidate dependency](encounter-theory.md#can-one-field-replace-another) and try to [distinguish the histories](encounter-theory.md#how-much-history-must-a-mechanic-remember) with a later event.

The reports follow in four groups. Start with [normal play](#reassessment-for-normal-play) and [incremental authoring](#can-an-author-follow-the-guide), [memory and counters](#what-do-encounters-remember), [state consumers and dependencies](#follow-collection-state-to-the-decision), or [the original freeze criteria](#when-is-the-authoring-api-complete) and [trial records](#guide-order-trial-records). The [backlog](#experiments-worth-running) lists untested proposals.

## Reassessment for normal play

Keep the API frozen. Judge each finding against the fight a player can actually enter and the events a working client normally emits. The original adversarial trial failed its own criteria. That result remains useful for finding hidden assumptions. It does not by itself justify expanding the production API.

1. **Normal play comes first.** Start with a guide step and an encounter trace. Check the call, its timing, the next step and the amount of engine knowledge required to write them in guide order. A real declaration that depends on undocumented ordering is an authoring cost even when today's registration order works.
2. **Keep evidenced recovery local.** Preserve existing handling of late, repeated or missing packets and supported entry points. Require a capture, a reproducible host behavior or a documented lifecycle requirement to make a new exception part of the ordinary authoring contract.
3. **Separate hypothetical inputs.** An impossible combination has no design weight. An unverified one stays a probe until evidence changes its status. A timeline documents attacks and approximate spacing. It cannot establish the order of individual packets. A reference trigger establishes intended handling. It cannot establish that each accepted input occurs.

The [R12S recording](../tests/fixtures/fflogs/r12s-p2-observations.json) projects selected NPC casts from the first 100 seconds of phase two. It provides no evidence about contradictory personal marks or Marble Dragon packet order. The original 374-point inventory measures ownership in code. Its counts say nothing about the frequency of failures in play.

### Decisions under the freeze

| Earlier finding                                               | Weight for normal play                                                                                                                                                                                                                                                                                     | Decision                                                                                                                                                                   |
| ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| E1S, E7S and E11S guide slices, answer-first and retry probes | The slices exercise ordinary calls, phase gates and sharing a collection. The synthetic probes demonstrate expressibility.                                                                                                                                                                                 | Keep direct boss methods, ordinary functions and typed local state. Require steps to be writable in guide order. No evidence here requires a universal declaration format. |
| Static alert accepts an ID that session validation rejects    | Reproducible authoring contract mismatch before any combat log arrives. [Reload](../src/content/encounters/06-ew/dungeons/another-aloalo-island/AloaloCriterionReload.res) and [Quasar](../src/content/encounters/06-ew/trials/sophia-un/SophiaUnrealQuasar.res) already express revisions with decisions. | Retain the mismatch for a focused type or validation review. A newly revisable warning can require a local edit. Do not require every simple warning to carry an owner.    |
| Overlapping same-name clone target groups                     | Constructed example. No matching requirement established for the current sphere, heart or drum declarations.                                                                                                                                                                                               | Keep the single-group contract. Defer keyed collection until an encounter actually requires it.                                                                            |
| Marble Dragon count and dodge                                 | The existing two readers depend on declaration order. A mixed volley is in the authored fight. The synthetic 999 ms gap across rains is unsupported by the timeline.                                                                                                                                       | Prioritize the mixed volley below. Keep the counter-order issue as an authoring finding. Drop the 999 ms gap as a release criterion.                                       |
| Heshuala replacement                                          | Defeat of the current root is covered. A release that rebinds a previous undefeated actor was constructed.                                                                                                                                                                                                 | Preserve defeat and respawn semantics. Require a field trace before changing owner admission.                                                                              |
| P6S no-target rows and P12S contradictory indices             | The normal tasks differ. Find the player's sphere among observed casts, or prove the first tank missed a hit with a known row count.                                                                                                                                                                       | Preserve direct positive matches and the indexed completeness check. A no-target sentinel alone cannot establish packet loss. No universal missing-data policy.            |
| R2S Beat readers                                              | The [timeline](../src/content/encounters/07-dt/raids/r2s/timeline.kdl) attributes all three Beats to Honey B. Lovely. The unrelated caster is hypothetical. The same Beat IDs occur in both the warning and progression tables.                                                                            | Keep warning and advancement conditions independent. If editing this encounter, consider sharing the ID table without binding advancement to the warning's source filter.  |
| R12S conflicting marks                                        | A direct personal observation and a group assignment answer different questions. No normal contradictory assignment was established.                                                                                                                                                                       | Retain the complete-party check for an unmarked player and local conflict handling. No engine-wide contradiction tracking.                                                 |
| Geryon and P11S deadline ties                                 | The driver distinguishes inputs before and after a tick. The observed behavior is consistent with the two mechanics' different retry rules.                                                                                                                                                                | Keep these as scheduling regression tests. Authors should specify when to read and what to spend without manually sorting packets.                                         |

### A documented pattern with an unresolved packet order

The [South Horn timeline](../src/content/encounters/07-dt/eureka/occult-crescent-south-horn/timeline.kdl) and [reference timeline](../tests/fixtures/cactbot/occult_crescent_south_horn.txt) describe a circles-first route with circles and a cross in the second volley. The second rain occurs around 72.1 seconds and its first Blizzard starts around 89.5 seconds. The preceding rain's last Blizzard resolves around 54 seconds. This sequence gives no reason to treat cross-rain suppression at 999 ms as a normal failure.

The [source comparison](../tests/rescript/content/CactbotUpstreamParity_test.res) runs cactbot at the suite's pinned revision `e79ea7f16` and Rangbot with the same synthetic attack rows. It omits positions of earlier cross spawns so both can use the East/West fallback. The first circle resolves at 90.5 seconds. At 93.2 seconds send both shapes in the same millisecond and inspect the second call at 94.2 seconds.

| Order of the two cast starts | cactbot   | Frozen Rangbot |
| ---------------------------- | --------- | -------------- |
| Cross, circle                | East/West | East/West      |
| Circle, cross                | East/West | No second call |

[The current declaration](../src/content/encounters/07-dt/eureka/occult-crescent-south-horn/SouthMarbleRain.res) admits the first shape and suppresses the other for one second. The reference counts both shapes but listens specifically for a cross for the second dodge. A separate driver probe with earlier position evidence reproduced the difference with an east call. The earlier suggested single-receipt increment still selects one shape and cannot establish equivalence for a mixed volley.

The guide-level distinction is simple. Count the volley once. For the second dodge, look for a cross anywhere in that volley. Verify the ordering of `7602` and `7614` cast starts in a circles-first capture before assigning live severity. The comparison deliberately records the divergence. A passing comparison does not imply equal output. No production change or API expansion follows from this review.

## Can an author follow the guide?

**Keep the public surface frozen.** In the original sample, two of seven mechanics required a particular callback order for an ordinary call. Both now work in guide order with encounter-local changes. The tables below describe the original declarations at `7707ff20`.

### What the author has to learn

Read a player guide first. Write down the ordered player decisions, then locate the declarations that answer them. Separate three kinds of knowledge.

- **Fight and strategy.** Which player has the link, which tower they take and which side is safe. Keep these decisions visible even when the calculation is long.
- **Observation and advice.** Which log row carries the tell, when enough rows have arrived, when to speak and when to retire a plan. A player guide can omit these decisions. An author needs them. Count a distinct timing or ownership decision once even if multiple handlers use it.
- **Engine execution.** Which callback sees an earlier state, which event opens storage for the first row, or which task must already be pending. Require a concrete dependency before treating this as a design problem. A callback name or a type annotation alone is not evidence.

The middle column below is a short authoring exercise, not a transcription of any one strategy. Follow the links for the guide and the actual ReScript. The last column identifies the additional concepts needed for the selected call. This is a walkthrough of code and traces, not a usability study or a score for the entire encounter.

| Guide and implementation                                                                                                                                                                                              | Write in this order                                                                                                                     | Additional decisions for the author                                                                                                                                                                                                                                        |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [M2S stored venom](https://kitten-erp-guides.moe/savage/m2s/beat_1) · [R2S](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res)                                                                               | Store spread or partners. Dodge Beeline or Twist. Recall the formation. Resolve it on hit.                                              | The cast reminder and impact independently read a reusable assignment. Both share the movement calculation. The rules currently list the initial dodge before the storage warning, but the author can put storage first.                                                   |
| [P12S Trinity of Souls](https://cavendishquests.wordpress.com/instances/raids/pandaemonium-savage/pandaemonium-anabaseios-savage-2/) · [Wings](../src/content/encounters/06-ew/raids/p12s/P12sWings.res)              | Identify the opening side and wing order. Preview the sequence. Call stay or swap after each hit.                                       | Calibrate the markers, distinguish cast from execution and advance once per hit. The same movement calculation serves preview and execution. Reversing the declarations does not reverse the combat events.                                                                |
| [P12S Glaukopis](https://faxxter.com/xiv/anabaseios/p12s-1.html) · [Tank cleaves](../src/content/encounters/06-ew/raids/p12s/P12sTankCleaves.res)                                                                     | Remember the first tank. Inspect the second hit. Call the swap back if the first tank was missed.                                       | The execution opens an indexed batch and schedules a 100 ms check. Each effect contributes a victim. **Order dependency.** The first packet performs both jobs. The batch must exist before its first victim can be recorded.                                              |
| [P12S Pangenesis](https://cavendishquests.wordpress.com/instances/raids/pandaemonium-savage/pandaemonium-anabaseios-savage-2/) · [Towers](../src/content/encounters/06-ew/raids/p12s/P12sPangenesis.res)              | Identify the opening role. Choose a tower. Track the current tilt and last tower. Decide the next tower and final slime responsibility. | Separate the initial assignment from changing tilt. Keep the first decision deadline. Distinguish a personal hit from one tower round. An opening call test covers only part of this sequence.                                                                             |
| [FRU Darklit Dragonsong](https://materiaraiding.com/ultimate/fru) · [Darklit](../src/content/encounters/07-dt/ultimates/futures-rewritten/FruDarklit.res)                                                             | Determine towers and bait partners from the links. Then split the two water stacks, swapping if necessary.                              | **Order dependency.** Schedule the later swap while only three links are stored and the current link is new. Then store the fourth link and give the first call. The two-second wait and the phase cancellation are separate policies.                                     |
| [M12S Replication 1](https://www.icy-veins.com/ffxiv/news/players-are-running-out-of-time-to-clear-m12s-before-patch-7-5/) · [First replication](../src/content/encounters/07-dt/raids/r12s/R12sFirstReplication.res) | Identify vulnerability or no mark. Locate the fire clone. Use the layout to bait the appropriate attack.                                | A personal mark can be announced immediately. Absence needs a complete party and mark distribution. Retain the clone identity at slam and read its position later. Mark collection and starting the 1300 ms check tolerate either registration order in the tested traces. |
| [M12S Replication 2](https://www.icy-veins.com/ffxiv/news/players-are-running-out-of-time-to-clear-m12s-before-patch-7-5/) · [Second replication](../src/content/encounters/07-dt/raids/r12s/R12sReplication.res)     | Identify the clone, take a tether, confirm the placement, and reuse the plan during replay.                                             | A personal lock can resolve at 100 ms. Establishing no tether waits for the group at 200 ms. The author must know that collection continues while the pending check prevents immediate advice. Keep this timing visible beside the decision.                               |

### Testing a change of declaration order

At `7707ff20`, the six test files selected by `UltimateFuturesRewrittenDuo RaidP12s HoneySavageCalls RaidR12sReplication` passed 152 tests. In an isolated copy of the compiled modules, swap just the named pair before encounter registration, run the affected suite, and restore the pair before the next trial. For first replication swap the two gain listeners before constructing the machine. All log rows, deadlines, assertions and calculations stay fixed. The same procedure can be applied to the source declarations in a scratch checkout.

| Registration pair                                                | Outcome in the affected suite |
| ---------------------------------------------------------------- | ----------------------------- |
| R2S `attack` / `store`                                           | 58 passed                     |
| P12S `wing-first` / `wing-preview`                               | 35 passed                     |
| P12S `glaukopis-swap` / `glaukopis-second`                       | 9 failed, 26 passed           |
| P12S `pangenesis-assignments` / `pangenesis-initial`             | 35 passed                     |
| FRU `darklit-stack-swaps` / `darklit-chains`                     | 1 failed, 11 passed           |
| R12S `replication-one-debuffs` / `replication-one-unmarked`      | 47 passed                     |
| R12S `replication-two-tethers` / `replication-two-personal-lock` | 47 passed                     |

The suites overlap. Do not add the counts or treat nine failures as nine independent problems. Passing a swap only establishes what the selected assertions observed. The two failures below have ordinary inputs and do not depend on packet loss.

- **Glaukopis.** The [single-target case](../tests/rescript/encounters/RaidP12s_test.res) sends one valid second-hit row for the other tank. With victims processed first, that row is discarded before the execution opens the batch. No swap is announced. Here the guide order is expressible, but the author has to understand dispatch of two views of the same packet. The proposed fix was to give the first row and the opening of its collection one owner. Keep execution identity and the complete-list check.
- **Darklit.** The [bait-partner case](../tests/rescript/encounters/UltimateFuturesRewrittenDuo_test.res) receives the fourth link at 230 ms. Putting the immediate call first preserves that call but loses the stack swap at 2230 ms. The later rule now sees four links. Here the guide order itself conflicts with registration. The proposed fix was to let acceptance of the fourth distinct link produce both the initial advice and the request for a later check. The later decision must still read current stack evidence and respect phase cancellation.

### Local follow-up under the freeze

**Glaukopis** (`5d2201af`). Remember the tank, collect the victims, then check for a swap. The first effect creates its own indexed batch and contributes its victim in the same update. A fresh execution schedules the 100 ms check. The pending event selects the batch by execution key, so a replayed row can neither start the clock nor displace the selected victims. The next cast replaces the batches and cancels the old check. All 35 P12S tests passed with the effect declared first and again with the two registrations reversed in an isolated build.

**Darklit** (`da05a0dc`). The fourth distinct link produces the immediate advice when available and schedules one stack check even if the first call is silent. There is no second tether listener to order. The check reads current water assignments after two seconds. The engine excludes `task.cancelOn` from timer decisions, so the check stays queued and returns silently if the Oracle phase has advanced. This relies on monotonic phase progression. All 14 duo tests passed, including late water, repeated links and phase exit. These are driver scenarios, not live captures.

Both edits remove a sequencing decision. They still cost the author something. Glaukopis retains batches until resolution, and Darklit needs a typed timer callback and an explicit phase check. Keep these costs visible when evaluating future examples.

**Stop condition.** Keep a working declaration when its extra work corresponds to a real observation or an independently chosen callout. Revisit an implementation when explaining the correct advice requires tracing an invisible callback order. Before proposing shared machinery, show that the same operation would remove that dependency in multiple encounters without introducing choices for simple casts. Glaukopis needs atomic first-row collection. Darklit needs two consequences of one accepted link. The current evidence does not require a common new abstraction.

### Can the author add the next sentence?

Reading the finished rule in guide order tests only half the requirement. Stop after the first useful call. Give the author the next sentence of the guide. Which earlier choices must they undo? This is a source walkthrough at `2986057d`, not a timed user study. The extensions below are editing exercises, not claims about additional fight patterns.

[Blackwell and Green](https://www.lri.fr/~mbl/ENS/FONDIHM/2021/papers/BlackwellGreen-CDsChapter.pdf) distinguish premature commitment (having to choose too early), viscosity (effort to change a decision) and hidden dependencies. Removing the order dependency solved only the third problem. [Stylos, chapter 6](https://www.cs.cmu.edu/~natprog/papers/CMU-CS-09-130-Stylos-Dissertation.pdf) found that placing a way to discover the next operation on the object programmers start with helped participants in multi-object API tasks. This motivates testing whether authors can keep their original observation as a starting point. It does not establish that chaining methods helps in ReScript.

| Starting point                                                                                                  | Next sentence                                           | What has to change today                                                                                                                                                                                                         |
| --------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [Herpekaris](../src/content/encounters/07-dt/dungeons/origenics/OrigenicsHerpekaris.res) calls the first sweep  | Call the next direction 7.1 seconds later               | Within the existing machine, add a message, schedule it beside the first call and handle it. Arena opening cancels it. The input stays put. Starting from a plain cast would cost more.                                          |
| [P11S](../src/content/encounters/06-ew/raids/p11s/P11sDarkLight.res) knows the partner                          | Wait 500 ms after the first link and include color      | The existing observation can anchor the deadline and read the pair. Only one answer is due.                                                                                                                                      |
| Darklit calls the bait partner                                                                                  | Two seconds later check the water assignments           | An ordinary tether decision cannot return a timer. The current solution also introduces a capture type, a context, a binding record and a conversion to a timed decision. The author must know which task options invalidate it. |
| R12S second replication collects links                                                                          | Give late links 200 ms to arrive while holding the call | The receipt update must keep collecting. The handler consults the pending clock and dispatches on an optional captured message.                                                                                                  |
| [R12S Slaughtershed](../src/content/encounters/07-dt/raids/r12s/R12sSlaughtershed.res) calls a marker at 100 ms | For one marker only, clear the corner at 200 ms         | Two named deadlines start at receipt. The clear must survive a silent first call. A sequence tied to successful alerts would change behavior.                                                                                    |
| Glaukopis remembers the tank                                                                                    | Check who missed the second hit                         | The extra work is joining rows to a fresh execution and proving completeness. A more convenient timer cannot remove it.                                                                                                          |

#### A candidate to test after the freeze

Keep ordinary casts and single delayed decisions as they are. For a custom decision, try keeping the observation and match intact as the author adds a named follow-up. The following is a design sketch, not callable syntax.

```text
on a new Darklit link
  record it
  on completion
    give initial advice if available
    schedule CheckStacks in 2 seconds

on CheckStacks
  if still in Darklit, use current water assignments
```

The trigger for scheduling is completion, even when advice is unavailable. Represent completion once, for example as the result of adding a link (ignored, added, completed). Today both admission and the later branch in Darklit mention the four-link limit. Keep this distinction local to the encounter. Four tower players in the strategy calculation are a different fact.

The reusable part is smaller. A decision can produce state, optional advice and named deadlines together. The engine already delivers messages. [MechanicMachine](../src/content/MechanicMachine.res) shows the shape for local state. Its typed listeners do not currently supply Darklit's tether, strategy options and shared phase context together. [R12sRules](../src/content/encounters/07-dt/raids/r12s/R12sRules.res) supplies shared context through encounter-specific bindings. Test whether the binding can own message capture and dispatch while the author writes only the receipt and named answers. Keep the original event available for Slaughtershed, and read the current world and state on delivery. Avoid closures over the receipt state.

Compare three approaches on the same edits. First give authors a worked example using the current API. Then try a shared typed binding for the existing timed decisions. Finally try adding follow-ups directly to the original decision. The binding reduces repeated setup but may still force a switch of entry point. The last approach succeeds only if it can exclude invalid combinations before play. [RuleCallbacks](../src/engine/session/RuleCallbacks.res) currently rejects even an empty timer list combined with a task. Adding an optional field to every decision would expose that trap.

Record each changed registration, repeated game fact, author-written adapter and lookup outside the encounter. Ask the author to predict which evidence is read at the deadline before running the trace. Check the initial call alone, then add the follow-up, then remove it. Require unchanged ordinary calls, no new private bindings in encounters, no raw capture inspection, and no loss of the tested timing or phase behavior. A solution that only moves setup out of sight while still requiring the initial execution choice has not passed the edit trial.

### Editing trial on Darklit and R12S

The local branch `codex/guide-step-trial` starts at `55cf89e4`. The frozen branch keeps its runtime and public API. This experiment used a common typed receiver for shared-state tethers and markers. It did **not** extend the ordinary decision type. The prototype assumes the engine delivers a capture and clock and projects them through an unchecked identity binding. The encounter no longer performs that projection.

Run `bun run test run --maxWorkers=4 UltimateFuturesRewrittenDuo RaidR12sReplication RaidR12sSlaughtershed` at each revision. The same five files exercise both steps. The first commit deliberately omits behavior to check that the tests can tell the steps apart.

| Revision   | Edit                                                                                                                                   | Result                                                                            |
| ---------- | -------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| `0cd6768f` | Give immediate Darklit advice, resolve replication tethers immediately, and call the marker at 100 ms without clearing its spot.       | 73 passed. Two Darklit, six replication replay and one Slaughtershed test failed. |
| `190be958` | Schedule the water read at 2 s, hold lock advice for 200 ms while still collecting, and clear the stack corner at 200 ms from receipt. | 82 passed. The full suite also passed 7,740 tests.                                |
| `6eedb1e9` | Separate the Darklit link handler from its named follow-up through a typed pair of functions.                                          | 82 passed. Full suite 7,740 passed.                                               |

The second commit changed only three encounter files (+33/−6). No match, event kind, registration function, instance key, admission or receipt update changed. An earlier attempt wrapped the entire Darklit calculation in a switch (+51/−16 across the three files). Extracting the receipt calculation before adding the deadline kept its body in place. These are formatted diff counts. They measure editing churn, not elapsed author time. The first two commits together cost three net lines including the adapter (+103/−100).

**A failure that ordinary green tests missed.** In the second commit, keep the timer in the answer but replace the Darklit reaction with its original `(input, _, _) => darklitChains(input)`. This compiles. Delivery runs the receipt logic again and both water tests fail. By contrast, adding `task.cancelOn` to the prototype rule already fails compilation because that field is absent.

The third commit tries a narrower contract. Start with `GuideStep.receive(darklitChains)`. The immediate answer can carry no constructible timer message. Adding `After(2000.0, CheckStacks)` then fails compilation until the author supplies `GuideStep.follow(darklitChains, handleStacks)`. The original calculation still owns the deadline. The handler gets current state and checks the phase. Both forms were compiled and the incompatible intermediate edit was rejected.

**Verdict.** Retain the distinction between an observation and its later answers. Do not adopt this binding as a new entry point yet. The trial preselected a receiver, so it did not prove an author can start from an ordinary tether rule without knowing the future. The raw callback can still ignore delivery, and replication still needs the pending clock. The next comparison should start from the existing ordinary decision and require an omitted follow-up to fail at compile time without adding a choice to simple calls. No user timing study or live client run was performed.

### Starting with an ordinary decision

The local branch `codex/decision-trial` starts at `3a5ef172`. At `9dd9ef8b` all three examples used ordinary optional decisions, with no future message type or clock argument. The same five files as above produced the same nine failures and 73 passes. This is a deliberate negative control. The exercise reconstructs an edit from known requirements. It does not measure first-time discovery.

**Ask what starts the deadline.** The three guide sentences sound similar but point to different events.

| Guide step         | What starts the deadline?               | Smallest working edit in this trial                                                                                                                                                                                 |
| ------------------ | --------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R12S Replication   | The first lock in the second collection | Keep the receipt update and original answer. Compute a 200 ms delay for that lock and zero otherwise. `KeepPending` preserves the first deadline while further receipts update the evidence. No pending-clock read. |
| R12S Slaughtershed | The stack marker itself                 | Leave the 100 ms call alone. Register a separate 200 ms clear on the stack marker. Both deadlines start at receipt. The clear must run even for a player who receives no call.                                      |
| FRU Darklit        | Accepting the fourth distinct link      | Only the completion branch sets `afterMs: 2000.0`. A required follow-up reads current water evidence and checks the phase. An empty initial alert list still schedules the check.                                   |

At `41ce1ab5` the two R12S edits alone restored seven tests. No shared code changed. The replay exercises a lock followed by more evidence through the deadline. The separate marker rule shares the marker constants but has its own admission. If the fight later gates which stack markers count, review both readers. The split is justified while cleanup depends only on seeing the stack marker.

At `029e042c` all 82 passed. Darklit kept the original match, condition and collection function. It changed the answer annotation from `Rules.decision` to `FollowUp.decision<state>`, changed the binder from `bindTetherDecision` to `FollowUp.tether`, and added a callback. The caller has no raw delivery branch to forget. Three independent compile probes failed as intended. The ordinary answer rejects `afterMs`, the extended rule requires `followUp`, and the extended rule rejects `task`. The type cannot guarantee useful handler behavior. The implementation still relies on a private engine capture field and an identity binding.

At `4268d6a1`, two additional driver cases brought the selection to 84 passes. All 7,742 tests in 349 files passed on this revision. The first delivers a complete roster between the fourth link and water check. The second sends the stack to another role group and checks the corner immediately before and at the clear deadline. The late roster is a diagnostic probe, not a claim about normal packet order.

**Cost and recommendation.** From the first step to the completed three examples, encounter edits were +29/−7, plus 50 lines for a single-use binding and its interface. The previous +33/−6 comparison already had its adapter at the starting line. Do not infer an author speedup from these counts. Prefer the ordinary R12S patterns for the next implementation review. Keep the Darklit binding experimental until another mechanic needs a conditional second decision and the same restrictions. Preserve direct boss methods. No change to the frozen branch's runtime follows from this trial.

### Which decisions actually start another clock?

At `0d321acd`, count a scheduling site once per explicit timer constructor in encounter source. Count the two poison explosions separately and count the shared Slaughtershed call once. This measures the authored choices, not their frequency in play. Reproduce the inventory with `rg -n '\b(After|Keep|Replace|Cancel)\(' src/content/encounters -g '*.res'`. Cross-check the callers of `Mechanic.Timed`, `withTimers`, `timers` and the R12S wrappers. Exclude Sobat's `RaidTrigger.After` (ordinary input delay) and record the arena cancellation separately. This leaves **14 schedules in eight files** (12 After, one Keep, one Replace). No timer delivery among these sites starts a further timer.

The first three rows informed the earlier design. The next four files cover other fights. First Replication was examined last as a transfer check within a familiar fight. All these sources were available during design. This is not a blind sample. All explicit sites are in Dawntrail. Earlier content and future fights may have different needs.

| Source                      | Sites | What starts the deadline and what must survive                                                                                                           | Assessment                                                                                                                                                                  |
| --------------------------- | ----: | -------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| FRU Darklit                 |     1 | Accepting the fourth distinct link produces a possible immediate answer and a water check at +2 s.                                                       | Keep both consequences together. This is the only observed fit for the narrow conditional follow-up binding from the previous trial.                                        |
| R12S second replication     |     1 | The first qualifying lock starts 200 ms of continued collection.                                                                                         | Ordinary delay and KeepPending passed the previous trial.                                                                                                                   |
| R12S Slaughtershed          |     2 | The marker starts the 100 ms answer. A stack also starts a 200 ms clear, even after a silent answer.                                                     | Independent reads worked. Share the marker identity.                                                                                                                        |
| Zoraal Ja, Vollok and Track |     2 | Sword receipts start 200 ms and 2 s reads. Each has a 1 s suppression window. Two Track reads can be outstanding together.                               | Prefer ordinary independent delays. KeepPending would lose the second window.                                                                                               |
| Ihnuxokiy march             |     2 | Longitudinal gain starts a 200 ms read. Lateral gain sets the side and starts a duration-based reminder.                                                 | Ordinary delays work. Preserve the original side for the reminder and read the latest side for the sequence. Decoding the side at receipt and delivery is a remaining cost. |
| Origenics Herpekaris        |     1 | An impact gives the first call and a 7.1 s follow-up. Shriek clears directions. Arena opening cancels delivery.                                          | Keep the original paired output. Splitting it needs two suppression histories for one impact and a separate cancellation link. No result-dependent admission here.          |
| R2S poison                  |     3 | One admitted wave starts both 20 s and 40 s explosions. A changed personal group replaces only the tower deadline.                                       | Keep the original machine. The split duplicates wave admission in two cooldowns. Personal changes use a different replacement policy.                                       |
| R12S first replication      |     2 | First mark starts a 1.3 s absence check. The first eligible slam starts a 1 s layout check. Later slams may retry the same clone after missing evidence. | Both delays work. The alternate form checks the stored clone in both admission and update. Keep the existing implementation until a clearer ownership improvement appears.  |

**Test the boundary against ordinary decisions.** A calculated delay alone does not imply a second answer. P2S Mark of the Tides updates its collection and replaces the 500 ms wait with immediate resolution on the second mark. P4S Pinax chooses its lead from a captured shift. P9S Limit Cut delays a captured tower instruction. P10S Bonds chooses a lead by round. These are counterchecks outside the timer inventory. The search `rg 'delayMs: Computed|~delayMs=Computed|DecideAfter\(' src/content/encounters -g '*.res'` returns 97 matching lines in 67 files. These line counts do not establish an exhaustive semantic classification of ordinary delays.

**Transfer experiment.** The local branch `codex/time-ownership-audit` starts at the frozen revision above. At `dbaae0c1` the four other fights use ordinary handlers. At `65537536` first replication does too. These are separate from the previous trial. No new helper in the engine, fight ID exception, test edit or adjustment to a deadline was needed. The 10 additional scheduling sites are expressible without explicit timer messages. The changes total +227/−218 lines. The result provides no general code-size argument for migration.

Run `bun run test run --maxWorkers=4 TrialZoraalJa HuntFieldHunts DungeonOrigenics HoneySavageCalls RaidR12sReplicationOne`. The selection includes the Zoraal Ja extreme suite. All 180 tests passed at baseline, both trial commits and with the six affected handler arrays reversed in the final trial. After restoring the trial, checks and the build passed and all 7,740 tests in 349 files passed. The totals overlap. To check whether the assertions could distinguish timing errors, make one temporary edit per fight in each row, run the same selection and restore before continuing.

| Probe | Zoraal Ja                         | Ihnuxokiy           | Herpekaris                | R2S                                     | First replication               | Failures |
| ----- | --------------------------------- | ------------------- | ------------------------- | --------------------------------------- | ------------------------------- | -------: |
| A     | Keep only the first pending Track | Sequence +1 ms      | Remove arena cancellation | Keep the old tower instead of replacing | Replace the first slam deadline |        7 |
| B     | Chasm +1 ms                       | Side reminder +1 ms | Follow-up +1 ms           | Short explosion +1 ms                   | Unmarked check +1 ms            |       25 |

Each affected suite failed in both probes. This verifies sensitivity to the selected edits. It cannot prove identical queue metadata, equivalence under every ordering, or ease of authoring. The driver inputs do not establish live packet frequencies.

**Decision under the freeze.** Ask whether the original input already fixes delivery, whether a second answer is conditional on the decision, and whether splitting two outputs would duplicate admission or cancellation. Prefer ordinary delays for a single future read. Preserve a single owner for genuinely coupled deadlines. Keep the existing timer facility and defer a new public FollowUp binding. A second example should require the same admission and lifetime behavior, not merely another immediate call followed by a delayed one.

### What decision would return to the author if we removed this API?

The [reference inventory](encounter-api-audit.csv) records the source snapshot at `b49de8b6`. It covers 266 declarations in 11 modules, including adapters visible without an interface. These are not 266 choices that an encounter author must make. Count each file once per declaration. A shared encounter helper can serve many fights, and a single fight can span many files.

| Direct reference evidence                                           | Declarations | Interpretation                                                                                    |
| ------------------------------------------------------------------- | -----------: | ------------------------------------------------------------------------------------------------- |
| Multiple encounter files                                            |          184 | Check whether the callers actually share a decision.                                              |
| One encounter file                                                  |           44 | Compare the work this declaration replaces in that file.                                          |
| No encounter reference, used elsewhere in implementation or scripts |           35 | Distinguish an implementation dependency from a public authoring choice.                          |
| Only tests                                                          |            2 | `actorOf` and `latestMarker` also have guide examples. Preserve their contracts under the freeze. |
| None                                                                |            1 | `Instanced.markerDecision` has a real use in a sibling trial.                                     |

**Method.** After a ReScript build, enumerate value declarations via `rescript-tools doc` for EncounterDefinition, MechanicInput (its interface), MechanicHandler, MechanicMachine, RaidTrigger, RaidCollector, ActionTargets, MatchTable, NumberedHits, CriterionActions and DungeonArena. Include nested modules and the fields of enemy, castSource, windowRule, windowStart and table. Query the installed ReScript editor's references at each declaration. The editor misses uses through the `Mechanic` includes. Check qualified calls, the `Machine = Mechanic.Timed` alias and chained window methods in source. Count direct ReScript references under `src/content/encounters` and `tests` separately. A zero test count says nothing about driver coverage. The inventory excludes type-only declarations, general record options, geometry, assets, generated JS and consumers outside the repository. Each row provides one reference where available. The responsibility column is a reading aid, not a claim that each binding deserves a separate public name.

#### Removal trials

The local branch `codex/authoring-surface-audit` isolates each edit. No API was removed from the frozen branch.

| Trial                              | What the caller would have to decide                                                                                                                                                    | Recommendation                                                                                                                                                                                                                                                                      |
| ---------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `f2d10c7c` · Minerva and Petalodus | Both users of `onCastResult` supplied the same combat gate, target relation and warning policy. The wrapper knew only that the event was a cast.                                        | Put the gate with `HuntMarkerTarget`. Derive the match and lookup from one ability table. Keep each hunt's messages at the call site. The single Petalodus ID now uses a one-element selector. 64 northern hunt tests passed.                                                       |
| `67bfca96` · instanced markers     | Removing the unused binding compiles in this snapshot. In `codex/decision-trial` at `4268d6a1`, Slaughtershed uses it to keep personal spread suppression independent of stack markers. | Hold this removal. The alternative would force the author to recreate an instance binding or change the declaration.                                                                                                                                                                |
| `22f22b02` · consuming casts       | Sally, Urna Variabilis and Traverse 71–80 would have to specify the same read time, missing-evidence mapping and consumption policy.                                                    | Keep `consumeOnCast` at the call site. Implement it using the same attack reader as `rule` and `onEach`, with `OnAttempt`. This removes the dependency on a timer-capable reducer for these casts. Retain the separate documented `react` capability for explicit message handling. |
| `90e8393d` · R12S Sobat            | Two decisions used a separate cast record, severity conversion and identity binding. The existing boss methods already express both deadlines and return the required decision.         | Use `boss.decideCast` for Snaking Kick and Esoteric Finisher. Preserve the 100 ms facing read, suppression, cast-end role read and diagnostic for unknown role. Retain the role and guidance types. 13 Sobat tests passed.                                                          |

The removal trial through `90e8393d` changed nine source files (+44/−137). Commit `c944dbfa` restored the marker binding. This leaves the recommended three changes (+44/−132 in source). Checks, build and all 7,740 tests across 349 files passed at both revisions. The trial changes source compatibility for removed entry points. It establishes neither external compatibility nor live game behavior.

**Counterexample.** Expanding R5S Twist from one `onEach` call into a `rule` passed 61 tests. The explicit version added ten lines, including cast start, latest Flip, success-only consumption and conversion of guidance to output. P9S also needs impact timing, and R2S reuses an assignment. The expansion was discarded. A working rewrite does not by itself justify removing the original form.

**Single-file cases worth keeping.** In P11S the tether opens a 500 ms window while color only contributes evidence. Folding `on(link).read(assignment)` into `on(assignment)` would let the wrong observation start the clock. In R12S meteors, `RaidCollector.onGain` derives both the filter and dispatch from three effect mappings. Repeating the IDs in a hand-written match and a handler switch would introduce a second place to maintain the same list. Conversely, the two hunts demonstrate that even several callers can share the wrong abstraction.

**Adoption order.** Review the Sobat replacement and hunt ownership change independently. The reader consolidation can proceed without changing declarations. Recheck the intended Slaughtershed implementation before touching the marker binding. For any further removal, name the decision the caller would regain, show its new owner, and test a caller with a different policy before generalizing.

### How much of the API must an author see first?

Keep one import. Teach the next operation where the guide first needs it. A smaller import reduced the number of names in scope, but made authors choose a spelling based on how often other encounters use a response.

The previous inventory spans several modules. At `e1b1585f`, `EncounterDefinition` alone declares 150 top-level values, three modules and 112 types. Of 499 encounter ReScript files, 394 open it directly, including 191 of 201 files ending in `Encounter.res`. This measures names supplied by the import. Methods on `boss`, other modules such as `Mechanic` and editor completion behavior are separate concerns.

On `codex/author-entry-trial`, we kept the implementation and changed what the files opened. We screened by compiler references to unqualified values, then compiled the candidates. A 14-name selection covered the value references in 34 files. Adding nine common matching and binding names raised that estimate to 61. The trial module also re-exported eleven types, including the constructors for abilities and message values.

| Cumulative result                                               | Files of 394 | Entry points of 191 | Entry and local siblings of 191 | Hunts of 40 | Raids of 47 |
| --------------------------------------------------------------- | -----------: | ------------------: | ------------------------------: | ----------: | ----------: |
| Change only the import (`69625864`)                             |           51 |                  29 |                              26 |          13 |           5 |
| Also qualify up to three calls per additional file (`3f51da45`) |          169 |                  90 |                              78 |          30 |          14 |

The last three columns require every file opening the original module in the entry point's directory to switch. This checks nearby helpers, without tracing dependencies across directories. Ten of the first 61 candidates still needed other types or constructors. Of 158 additional candidates, 118 compiled with 228 explicit qualifications. For example, Zelenia Extreme still needed the type `countedEffectMatch`. We kept the selection fixed after seeing these failures. The cutoffs describe two experiments on existing code, not a minimum API or a forecast for new fights.

In [R2S](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res), the second trial produced these two lines.

```rescript
boss.cast("raidwide", ["9183", "9C24", "9C25", "9C26", "918F"], aoe()),
boss.cast("rotten-heart", ["91AA"], EncounterDefinition.bigAoe()),
```

A change in warning strength now requires knowing which module supplies the response. Adding `bigAoe` to the shortlist would repair this pair while leaving the same problem for other responses. The import also leaves the choice of when to read a stored assignment untouched.

**A first lesson in guide order.** Start with `enemy` and a single `boss.cast` with its response. When the guide distinguishes attacks by ID, introduce `boss.casts` beside that mapping. When it says to reuse the stored move on each attack, introduce `Mechanic.onEach` there and show why R2S uses `Repeat`. A guide that ends after a fixed warning can stop after the first line. Keep the full response family available throughout.

Both revisions passed `bun run check`, production build and all 7,740 tests in 349 files. This verifies the tested behavior. To measure ease of writing, give a new author a different guide and observe where they first need to search for an example, change an import or rearrange an earlier step. No author study or live game run was performed.

### Would one registration function make the first warning simpler?

The [registration trial](encounter-api-growth.md#what-can-disappear-from-the-first-lesson) replaced 41 uses of `casts` and `timeline` with `define`. The smallest Starcrier example still used four audited names. Of the 37 encounters registered through `casts`, 19 already mix casts with other event kinds. Explain that fact when extending a copied hunt.

### Can a guide author predict the effect of an edit?

The [existing authoring guide](content-authoring.md#writing-in-guide-order) already explains how to choose a declaration. A second test follows from treating the API as a small language for encounter guides. After reading one working example, can the author predict what to change when **one sentence of the guide changes**? Record the gameplay choice the author needs to make and any extra engine detail required to predict the result. This is a source review and one executable edit at `2bfd97ec`. It does not establish cactbot's design intent or measure novice performance.

| Edit to the guide                                           | Current expression                                                                                                      | What the author must know                                                                                                                                                                                   |
| ----------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Add another raidwide or move its warning to cast end        | `boss.cast` with a response and optional `~at`                                                                          | The enemy, ability IDs, response and timing. The rest of the fight can stay untouched.                                                                                                                      |
| Stop announcing the stored formation but still use it later | [R2S](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res) uses a cast table, a preview and two `onEach` readers | The rule called `store` only announces. Each reader acquires its own history from the table.                                                                                                                |
| Let one attack consume the formation                        | [R5S](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res) uses `Once`                                           | Consumption belongs to a reader. A silent successful decision can spend the value. A second reader would still have its copy.                                                                               |
| Lock the launch number but use the latest route             | [Geryon](../src/content/encounters/06-ew/dungeons/the-sildihn-subterrane/SildihnGeryon.res) uses `Mechanic.at`          | The distinction between capture and read follows the guide. The author must also know that the update precedes capture to understand the zero-based index.                                                  |
| Suppress another call while still remembering new evidence  | [Circuit and Bubble Net](#three-guide-steps-under-the-freeze) expose the difference                                     | An ordinary rule may suppress its own update. An `onEach` reader continues collecting. Group suppression on `at` blocks the group's collectors. Moving a condition between forms can change future answers. |

**R2S preview edit.** In temporary compiled copies, remove only `assignments.on("store", ...)` and replace the assertion for the preview with an assertion of silence. Keep all four assignment IDs crossed with all four attack IDs, the initial call, the 1,600 ms reminder, the impact at 5,000 ms and the failure checks. All 58 [Honey Savage tests](../tests/rescript/encounters/HoneySavageCalls_test.res) passed with that change and again after restoring both files. This confirms that the preview is independently removable. It also identifies a reading hazard. A plausible name points to the wrong owner of memory. The assignment table defines meaning, the preview announces it and each later reader remembers it.

**Assessment.** Keep `boss` as the ordinary entry point and observations as inputs to the rule that needs them. Introduce `Once` only when the guide says what spends a fact. For an irregular sequence, a local ReScript record and a pattern match can name the steps directly. There is no requirement to pass through every helper on the way to that code. The cost worth investigating is a change of declaration that forces the author to revisit an unrelated choice, such as who remembers a value while speech is suppressed.

**Next authoring test.** Give an author the working R2S declaration and ask them to silence the preview without losing the later calls. Then ask which of those calls would see a replacement assignment between reminder and impact. Record the prediction and the first place they need to look outside the encounter. Repeat with R5S Twist and ask which attack can spend Flip. The existing tests supply behavioral answers. No author has performed this exercise as part of this review.

### Can the declaration grow as the guide becomes clearer?

This trial reconstructs partial explanations of three implemented fights at `ec4daee9`. The order is invented. We knew the final mechanics and reused the existing encounter shells, catalogs, state shapes and fixture drivers. No novice author or live game session participated. The trial measures what had to change in these drafts. It cannot tell us which design an unfamiliar author would discover first.

Build each draft as ReScript and run the selected driver scenarios through the ordinary encounter registrations. Assert the call or silence at each step, replacing an expectation only where the guide has changed. Start without the later declarations. Short synthetic intervals and the overlapping reminder fixture distinguish policies. They are not claims about feasible raid timings. The drafts and their provisional expectations were removed after the trial.

| Newly learned instruction                                                      | Edit to the previous draft                                                                                                                                                    | What the earlier example could establish                                                                                   |
| ------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| **R2S** Dodge Beeline, then learn Twist                                        | Start with one `boss.cast`. Append a second for Twist. Each covers two IDs.                                                                                                   | Both initial dodges work without a history.                                                                                |
| Announce spread or partners                                                    | Add a four-ID `boss.casts` table and one preview.                                                                                                                             | Both dodge lines survive unchanged.                                                                                        |
| Recall the formation 1.5 seconds into each attack                              | Replace the two fixed calls with one attack table, its initial call and an inline `onEach` reader.                                                                            | All four initial messages survive. A first reminder cannot distinguish `Once` from `Repeat`.                               |
| Read again on impact, then silence the preview                                 | Extract the reminder callback into a local helper, add an impact reader, then delete only the preview.                                                                        | The 1,600 ms reminder sees spread. The 5,000 ms impact sees the replacement partners. Both survive removal of the preview. |
| **R5S** Give Twist direction and hit count, then add variants                  | Start with A728 as a mapped attack. Expand the table to 24 IDs in six groups.                                                                                                 | One example per group preserves direction, count and 10 s duration.                                                        |
| Announce Flip, then use it on the next Twist                                   | Append a preview. Replace `twist.on(..., Decide(...))` with `onEach`. The callback changes from a state and a mapped value returning a decision to a pair returning guidance. | The direction table and message values survive. The first use cannot establish whether another use is valid.               |
| **R11S** Only warn me for my own spread marker, then add the stack alternative | Narrow the marker warning with a personal condition. Append the stack cast.                                                                                                   | A different player's marker is silent. This tells us nothing about whether to remember it.                                 |
| After three assaults, announce the opposite comet                              | Preserve the personal warning. Add collection of the opening mechanic and count subsequent casts.                                                                             | An earlier silent marker must still determine the warning at cast end.                                                     |

**Three discriminating checks**

1. [R2S](../tests/rescript/encounters/HoneySavageCalls_test.res). Cast at 100 ms, assign spread at 200, check silence at 1,599 and the reminder at 1,600, replace with partners at 2,000 and hit at 5,000. All four ID cases passed even with `Once` on both readers. In the existing overlapping case the 1,900 ms reminder then said `none` instead of `partners`. The previous reminder had spent its copy. With `Repeat` and the preview removed, all 15 selected checks across the three fights passed. An earlier run accidentally retained the preview while expecting silence and failed all four preview assertions. Removing that declaration fixed them.
2. [R5S](../tests/rescript/encounters/RaidR5s_test.res). For each of A728, A4DC, A4DD, A733, A739 and A4E0, send an unassigned Twist, A781, A780, then two Twists. With `Repeat`, the second Twist still said role group in all six cases. Changing just the access argument to `Once` restored the unknown formation without changing direction or count. A draft annotation also assumed a nonexistent `R5sState.state` type. Letting ReScript infer the type fixed this author error.
3. [R11S](../tests/rescript/encounters/RaidR11s_test.res). Giving the collector the same personal condition as the warning passed the immediate checks but lost `puddlesThenStack` at 5,100 ms after someone else's marker. Removing that condition from the collector alone fixed it. The durable test at `a87017a2` covers personal spread, another player's spread and stack through the same three casts, the tick just before the deadline, delivery and a fourth cast.

**How much was rewritten?** Counting nonblank lines in the edited fragments only, the R2S reminder replaced two lines with ten. Extracting a helper for the impact replaced five with ten. R5S changed five lines to five when introducing the assignment reader, then one line to correct its lifetime. R11S added 49 lines and replaced one when bringing in the full collection and three-cast logic. The final fix removed one condition. These are draft-specific diffs, excluding fixtures and pre-existing state declarations. The largest addition implemented new fight logic. The smallest changes decided whether later calls were correct.

**Verdict under the freeze.** A first useful call can stand alone. R2S and R5S both reached a rewrite when a previously independent attack acquired a dependency on another event. The most consequential early choice was the lifetime of a read. The API requests that choice before the first example can distinguish the answers. Keep explicit access for now. Teach it with a second use _without replacement_, and teach collection with a silent input whose later effect is observable. Splitting an initial warning from collection in R11S preserved the original player instruction.

### Who remembers a fact when the call goes silent?

At `b9b76948` the staged edits had shown that the first call could not distinguish a single use from repeated access. We next compiled three ways to write each of the same three fights. The question was which decisions an author must revisit when changing an announcement. Keep the original tables, outputs, fixture drivers and reset boundaries.

- **A — current declarations.** Keep the production mixture of readers and explicit state. R2S uses `Repeat`, R5S uses `Once` and R11S already records the first comet and bounded progress.
- **B — explicit working state.** Use ordinary encounter fields and return updated state from callbacks. This models the freedom to remember, read and clear values directly in a cactbot-style implementation. All runs used our ReScript engine. No cactbot runtime was compared.
- **C — recorded observations.** Record what happened and derive eligibility from it. Reading an assignment does not delete it. Use only local types and existing hooks. A second R5S variant separates recording from delivery.

| Fight                                                                | B                                                                                         | C                                                                                                     | Editing consequence                                                                                                                             |
| -------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| [R2S](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res)    | Store one nullable formation in the preview decision. Both reactions read it at delivery. | A separate `Collect` updates the same field. The preview only speaks.                                 | B and C remember exactly the same fact. A and C allow the preview declaration to be deleted. B must retain its write.                           |
| [R5S](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res)    | Set a pending formation on Flip. Read it and clear it on Twist.                           | Remember the latest formation and the number of Twists at Flip. Compare with current progress.        | B makes expiration explicit. C keeps the old fact but still has to define which Twist it applies to. A already expresses that rule with `Once`. |
| [R11S](../src/content/encounters/07-dt/raids/r11s/R11sEncounter.res) | Count down from three, clear the opening on delivery and leave the countdown at zero.     | Keep the opening and the first three eligible assault IDs. Determine completion from the list length. | All need the opening even when another player is marked. Only the length was used. A's count already represents the guide well.                 |

#### The same silence can mean different things

The [R5S test added at 8c369042](../tests/rescript/encounters/RaidR5s_test.res) runs A780, A728, A735, A780, A735, A728. Expect a role-group assignment, an unknown formation, another role-group assignment and another unknown formation on the four Twists. An equal value can be a new occurrence.

For the temporary silence trial, omit just the two-hit west Twist warning. Cast A780, A728, A735, A780 and A735. The first A735 must have no assignment and the second must have the fresh role-group assignment. These compact sequences are driver probes. They do not assert a particular raid timeline.

| Implementation            | Correct silent branch                                          | Change that lost progress                                         |
| ------------------------- | -------------------------------------------------------------- | ----------------------------------------------------------------- |
| A                         | Return `Silent`. The reader spends Flip.                       | `MissingEvidence` keeps Flip for a retry.                         |
| B                         | Return the cleared state without alerts.                       | Returning `{}` preserves the pending assignment.                  |
| C, update in the decision | Return the incremented Twist count without alerts.             | Returning `{}` omits the observation.                             |
| C, update at receipt      | Return `{}` from the decision. The count has already advanced. | The decision can now be silent without having to return progress. |

In the first C variant the pending Twist sees `flip.afterTwists == state.twists` before incrementing. In the receipt variant the decision already sees the increment. Here is the essential change from that trial.

```rescript
let recordTwist = ({state}: context) => {...state, twists: state.twists + 1}

let announceTwist = ({state, event}: context): decision<state> => {
  let {hits, direction} = twist.decode(event.abilityId)
  let mechanic = switch state.latestFlip->Null.toOption {
  | Some(flip) if flip.afterTwists + 1 == state.twists => flip.formation
  | _ => "unknown"
  }
  if hits == 2 && direction == "W" {
    {}
  } else {
    {alerts: [
      authoredAlert("twist." ++ mechanic, ~options={durationMs: 10000.0})->withValues(
        dict{"direction": Text(direction), "hits": Numeric(Int.toFloat(hits))},
      ),
    ]}
  }
}
```

The same `bindAbility` matched `twist.match`, with `updateState: recordTwist` and `postRun: announceTwist`. This protects the update from a silent result. A condition that rejects the entire rule can still prevent the update. The actor and attack filters remain essential.

#### Verification and decision

Each of A, B, C and the receipt variant passed all 168 tests in `HoneySavageCalls_test`, `RaidR5s_test` and `RaidR11s_test`, including the existing wipe and cancellation checks. A separate 11-case selection changed the R2S preview expectation to silence, kept the reminder and resolution assertions, added the silent R5S scenario and included the R11S comet and wipe cases. Each correct version passed all 11. Each of the first three incorrect silent branches failed just the R5S case and leaked role group into the next Twist. Deleting B's entire R2S preview instead of keeping its state write failed five of the 11, including the overlapping reminders. These are deliberately altered implementations, not failures of the restored encounters.

Keep A in production. In R2S a shared formation field is viable when another game decision needs it. In R5S the explicit ordinal requires more knowledge about callback timing than the one-use rule. In R11S the extra IDs answered no additional gameplay question. The transferable lesson from C is to put an observation that must survive silence before the optional announcement. That choice is independent of how compactly the observation is stored. The trial does not establish a general preference for one style or measure novice effort. Temporary alternatives were restored. The regression test remains.

### Which helpers would we rebuild from plain rules?

Start with three guide sentences. Rrax shows three safe directions in order. R2S announces a formation and uses it again for the attack. R5S remembers a Flip for the next Twist. Add the marker instructions in both raids. Where does ordinary ReScript first make two rules depend on the same implementation choice?

At `14845fdb` we rewrote these slices in place, starting with direct boss calls, low-level event bindings, state updates and decisions. We knew the originals. The encounter shells, player matching, unrelated rules and game-specific ID groups stayed available. This was a reconstruction with the existing engine. It cannot establish what a new author would discover unaided.

| Cumulative draft                                        | Nonblank lines | What the author had to keep in agreement                                                                                                                                         |
| ------------------------------------------------------- | -------------: | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Plain rules                                             |            339 | Four attack tables had local code for extracting IDs and looking up a value. R2S and R5S each supplied that code.                                                                |
| Restore `matchAbility`                                  |            330 | A table now supplies both operations. Each binding still has to match the right source and pair the table's keys with its decoder.                                               |
| Restore boss declarations and Rrax helpers              |            307 | `boss.casts` ties recognition to interpretation. R2S can reuse the same attacks for the cast and same-ID execution. Rrax keeps its ordinary calls and a local sequence decision. |
| Restore the shared Deep Cut mechanic                    |            293 | The first target disappears from encounter state. Clearing Flip no longer has to preserve a half-finished pair, and finishing a pair no longer has to preserve Flip.             |
| Restore `Mechanic.onEach`                               |            266 | The assignment and Flip fields disappear. The author still answers whether a second use without replacement can read the value. R2S says yes (`Repeat`), R5S says no (`Once`).   |
| Restore `Mechanic.onTargets` with direct decisions      |            226 | Two R2S waves no longer need separate buffers, a collector registered before the opener, or manual cleanup around the delayed decision.                                          |
| Original, including `Mechanic.guidance` in `warnSpread` |            227 | One place now applies the state change to every answer, including silence and missing evidence.                                                                                  |

Counts cover the formatted files `RraxEncounter`, `R2sEncounter`, `R2sState`, `R2sHearts` and `R5sEncounter` only. They exclude shared implementations. Several changes travelled together, especially in the boss step. The counts describe the drafts and cannot rank individual helpers.

**The marker rules give opposite answers to a tempting shortcut.** In R2S, ask whether I am among the distinct targets in a 100 ms wave. The first marker can belong to someone else. In R5S Deep Cut, ask whether either of two marker events named me. Both events may name the same player. The plain versions made the difference visible.

| Change to the plain draft                                          | Observed failure                                          |
| ------------------------------------------------------------------ | --------------------------------------------------------- |
| Stop collecting after the R2S opener                               | The tank marker test missed the player on the second row. |
| Ignore the second Deep Cut marker when its target equals the first | The coincident-target test never got the pair's call.     |

Each shortcut failed one of 171 tests. All seven complete drafts passed all 171 in `HoneySavageCalls_test`, `RaidR5s_test`, `HuntRrax_test` and `HuntFieldHunts_test`. We restored the sources. These checks exercise existing fixtures and do not prove equivalent scheduling for every possible log.

**What earns a place in the first example?** Start Rrax with `boss.cast`. Introduce a mapped declaration when matching and interpreting an attack must agree across rules. Introduce mechanic memory when the next sentence needs a previous observation. Choose a collector from the unit the guide counts. Keep paired events in the shared cleave mechanic. Teach `onTargets` with a wave where the player is marked second.

The weakest case for a compulsory step was presentation. In R2S the direct switch worked, but repeated `next` in all four branches. With `Mechanic.outcome(guidance, ~state=next)` the author can see that even a silent answer ends the opportunity. That is a reason to use it when branches share a transition. A single unconditional call supplies no such reason. Keep the API frozen.

### When should an author learn the next declaration?

The [first exercise](content-authoring.md#first-exercise-from-a-raidwide-to-flip-and-twist) delays a choice until the guide gives the reader a way to check it. The [earlier editing trial](#can-the-declaration-grow-as-the-guide-becomes-clearer) asked how much code had to change. Here the question is which new idea an author can verify with the next example.

At `1c3c5dd5` we temporarily reduced R5S to the rules in each lesson and ran one focused scenario per draft through the registered encounter. We kept the boss, catalog and encounter shell, adding the existing Twist decoder and renderer for the reader step. These synthetic cast sequences isolate decisions. They do not assert a live rotation.

| Draft                                                     | Observable check                                                            |
| --------------------------------------------------------- | --------------------------------------------------------------------------- |
| Raidwide alone                                            | `A723` produces one alert.                                                  |
| Add two direct Flip calls                                 | `A780`, then `A781` preview role groups, then light parties.                |
| Replace those calls with a mapped preview                 | Both message keys stay the same. At this point either representation works. |
| Add the Twist reader                                      | `A735` uses the latest Flip. `A728` reports an unknown formation.           |
| Remove the preview                                        | Both Flips are silent. Both Twist keys stay the same.                       |
| Change only the reader in the preceding draft to `Repeat` | The final assertion fails. `A728` still announces light parties.            |

All five intended drafts compiled and passed. The sixth compiled and failed only at the second Twist. The temporary scenarios were removed after restoring R5S. The [R2S tests](../tests/rescript/encounters/HoneySavageCalls_test.res) provide the converse example where successive hits retain the latest assignment.

Teaching direct calls first costs one local rewrite when the guide reveals a second use. If the guide already names both uses, start with the table. Either path can teach access with the second read and independent observation by deleting the preview. A reader who only needs a raidwide can stop after one line. We verified the steps, not how quickly a novice learns them.

### What does a copied encounter teach?

We simulated a first contribution at `e138f4c0`. The task was to recreate the five Cat's Eye casts as a separate encounter from [Starcrier](../src/content/encounters/07-dt/hunts/starcrier/). The target already exists, so its [field hunt cases](../tests/rescript/encounters/HuntFieldHunts_test.res) supplied independent expectations for each cast. We had seen the target implementation. This tests which details the examples expose, not whether an unfamiliar author can discover them unaided.

The copy used a fresh directory, module and ID (`dt-hunt-copy-eye`). The normal registry discovered it. Starcrier gives a complete pattern for the raidwide, including severity and bilingual actor names. Its catalogs contain only names. [Neyoozoteel](../src/content/encounters/07-dt/hunts/neyoozoteel/) supplies two missing examples, a local message using shared text and a duration in milliseconds. Only the duration option transfers to the landing warning. Copying the surrounding execution handler would change when the warning fires.

Each row below describes a separate replay run against the copy. The five cast checks included message and speech keys, severity, timing and both translations. From the second row onward a sixth check compared the registered zone with the target's expected zone.

| Draft                                             | Result                                                                       |
| ------------------------------------------------- | ---------------------------------------------------------------------------- |
| Keep Starcrier's zone `4A5`, test Korean casts    | All five casts pass.                                                         |
| Same draft, add the zone check                    | Only the zone check fails. Cat's Eye needs `4A8`.                            |
| Use the correct zone, omit both landing durations | Both landings show for 3 seconds instead of 7.5. The other four checks pass. |
| Restore durations, keep Starcrier's Korean name   | All five Korean casts produce no alert. The zone passes.                     |
| Correct copy, Korean casts                        | Six pass.                                                                    |
| Correct copy, English casts                       | Six pass.                                                                    |

[HuntFixture.run](../tests/rescript/helpers/HuntFixture.res) selects an encounter by ID and enters its first registered zone. That is useful for testing reactions. It cannot tell whether the author copied the wrong zone. We kept an independent zone assertion for the three hunts in the cast table and removed the experimental registration. No production API changed.

The [copy exercise](content-authoring.md#start-by-copying-a-hunt) therefore starts with a folder and a test. Start from a fight with the same trigger timing, borrow a missing option locally, and check the facts that the replay gets from the copy itself. This trial covers direct casts. It leaves open how well a copied example teaches the lifetime of a remembered assignment.

### Can a copied cast grow its first memory?

At `b853a617` we continued the [copy exercise](#what-does-a-copied-encounter-teach) with a new temporary hunt, `dt-hunt-first-memory`. We knew Rrax and reused its catalogs and replay expectations. The experiment measures edits and observable behavior. It cannot measure an unfamiliar author's search time.

Start from Starcrier. Keep the front warning and call left or right on four direction IDs, grouping IDs as in [Kirlirger](../src/content/encounters/07-dt/hunts/kirlirger/KirlirgerEncounter.res). Then reveal the next instruction, “repeat the last three directions in order on 9132”. Two obvious edits failed independently at compile time. The function returned by `castFrom` rejects `~updateState`. The outer `casts` rejects `~initialState`. Neither error means the front warning has to move.

| Draft                                                                                                                                     | Replay result                                                                                                                                                          |
| ----------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Original `castFrom` inside `casts`, then `boss.cast` inside `casts`, then `boss.cast` inside `HuntCasts.encounter` without an initializer | Each passed the same five immediate-call cases.                                                                                                                        |
| Give the hunt an initializer. Append a direction code on each left or right cast. Read and clear the array at release.                    | All 14 cases passed with ordinary array append and again with `HuntCasts.collectTriple`. The existing helper bounds storage while retaining evidence of a fourth cast. |
| Restore only the front warning to `castFrom`, sharing the source name with `enemy`                                                        | 14 passed. The untouched instruction can stay in the old spelling.                                                                                                     |
| Use `define` with an initializer and no root actor                                                                                        | 12 passed. The failures involved a different caster and re-entry into the same territory.                                                                              |
| Keep the hunt wrapper but omit the reset at release                                                                                       | 7 passed, 7 failed. In two complete rounds the first call was correct and the second gave `unknown` instead of `sequenceRLL`.                                          |

The guide gives two distinct reasons to start fresh. A release ends a sequence for the same boss. A new caster starts a different hunt. Teach the first with ordinary casts before explaining actor identity. We kept the [two-round test](../tests/rescript/encounters/HuntRrax_test.res) and removed the temporary hunt.

The earlier [P5N trial](#what-changes-when-the-encounter-starts-without-state) began with boss methods. Copying the shortest hunt introduced an extra change of vocabulary. For a known sequence, the [authoring exercise](content-authoring.md#when-the-next-cast-needs-the-last-three-directions) starts with the hunt wrapper and boss calls, leaving the state type until the guide needs it. For a fixed warning alone the short example still works. No new public declaration is needed.

### Which declarations must an author replace as a rule grows?

The [growth audit](encounter-api-growth.md) classifies the 266 entries in the earlier inventory and eight hunt helpers. Of eleven fixed warning forms compiled with the same edits, nine accepted a condition and only `boss.cast` accepted a direct state update. Expanding the R2S personal marker exposed a second risk. A static call copied into the response field passed ReScript but failed encounter validation. The [authoring guide](content-authoring.md#alerts-and-shared-responses) now shows the working conversion. Keep the API frozen while the existing forms cover these cases.

### Can the author keep the first event declaration?

The [five-event trial](encounter-api-growth.md#can-the-first-call-grow-all-the-way-to-a-delayed-decision) kept the selector fixed through a condition, a state update, a computed answer and a delay. Existing bindings, a pipeline and a record all produced the expected calls. The record kept the first short call by changing the return type of a local `callout`. It also left the R2S heart deadline on the existing binding. Keep the API frozen. Evaluate future proposals against both a shared response and that deadline.

### Does reusing the existing rule remove a decision?

The [four adapters for the existing rule](encounter-api-growth.md#can-the-event-helper-fill-in-the-existing-rule) reused the shared warning producers and handled R2S Heart's computed timing, suppression and cancellation. The shortest fixed calls permitted an empty rule. The most flexible edits could overwrite the selector they were meant to preserve. Keep the current declarations and the regression coverage for two later Heart deadlines and the Origenics stack and tankbuster. A replay must reach the deadline of a warning that should stay silent.

### Which gameplay decisions survive a method change?

The [method change trial](encounter-api-growth.md#what-survives-a-change-of-method) followed all five literal `boss.cast` and `boss.execute` declarations with receipt conditions or updates. Moving the same predicate across a delay changed the Whisper result. Recreating a shared message by key changed Poison Heart severity. Muting a direction with a condition also removed it from Rrax's sequence. Preserve the time of each read, the effect of a silent input and the owner of message defaults when judging a rewrite.

### Why can the same instruction have different result types?

The [six-path comparison](encounter-api-growth.md#why-do-six-forms-produce-the-same-message) produced identical alert fields for one instruction. The key difference was what the caller can do during silence. A mechanic can spend an assignment, a decision can update state, and a response selection can report missing evidence without committing state. Orthos worked with a direct cast decision in place of the only custom `asResponse` call. A separate experiment rejected four invalid selections at compile time. The API remains frozen.

### Which decision types can share a definition?

The [decision type audit](encounter-api-growth.md#which-decision-types-represent-different-gameplay) found one guidance variant already shared by raid and mechanic readers. Common output fields can be factored without changing author syntax. R12S callbacks that read encounter state can return a local decision when only their notification history changes. A generic result covering both state owners also passed the replays but did not simplify a call site. Keep the API frozen and preserve the distinction between a visible fallback and a successful read.

### How much type information survives copying?

The [return annotation experiment](encounter-api-growth.md#which-result-annotations-can-authors-omit) removed 563 of 770 selected annotations together with identical generated JavaScript. All 40 explicit mechanic and timed decision returns needed context in their current bodies. Moving R5S guidance out of a typed callback required restoring a type on the named helper. Preserve the guide's order when choosing where to put that helper.

The [follow-up on all 40 returns](encounter-api-growth.md#why-did-all-40-mechanic-returns-need-annotations) found that specifying the record family was enough for the compiler to infer the type arguments. All 21 single-use callbacks tried inline received that context from the existing rule. Keep longer steps named so the reader can still scan the sequence of attacks.

### When is a decision record easier to write?

The [record census](encounter-api-growth.md#what-do-authors-actually-put-in-decision-records) counted 1,749 expressions. An ordinary single alert benefits from `announce`. Constructing guidance just to pass an existing array or a state update to `Mechanic.outcome` added text at every tested site. Two independent replacements lost opposite branches of the Orthos response because both helpers supplied a forbidden state property. Keep the response selection explicit.

### How much context does a short condition need?

The [input experiment](encounter-api-growth.md#where-does-a-callback-get-its-input-type) found that 2,046 of 2,425 sampled patterns unpacked one or two fields. Moving 113 short conditions inline enabled no additional inference. Supplying the context at registration worked for all 42 direct ability and effect cases tested, at the cost of 35 local functions. Keep the input annotation and the guide's order unless several rules already share a meaningful binding.

### Should the boss own the context?

The [typed enemy experiment](encounter-api-growth.md#can-the-boss-supply-the-input-context-once) compiled six of seven cast cases with one fixed input type. Fatebreaker required two contexts. All seven worked with the existing callback annotations. R12S Portent shared a context across two effect rules with no source filter. Keep the enemy responsible for source matching and let each rule choose the input it reads.

### Can event types replace local input declarations?

The [event context experiment](encounter-api-growth.md#can-the-event-supply-the-input-type) inferred the state for seven cast cases from existing initializers after adapting Fatebreaker. Replacing just one condition's type failed in all 39 tested rules, even though 33 bodies compiled alone. R12S Portent worked when both rules shared the new context, with two additional event coercions. Keep the existing API and avoid asking authors to register an initializer twice.

### Can one initializer reach named steps across files?

The [multi-file experiment](encounter-api-growth.md#can-one-initializer-type-a-fight-across-files) registered the initializer once in the shared state module. All nine named steps needed type information at their definitions. A short input alias worked for all nine with the existing enemy and registration. R12S Twisted Vision reused the cast event with its own world type. The typed boss rejected a mismatched callback, but a completed trigger could still be registered in the wrong fight. Keep the public API frozen.

### Which inputs actually repeat?

The [input inventory](encounter-api-growth.md#which-event-and-world-types-can-encounters-share) covers 421 declarations. Replacing 52 local ability ID records with the existing `castId` passed the content suite. Only 11 of 72 local world records accepted `WorldState.queries` through the project build. The 28 identical-looking `{player: player}` records contained 14 different player declarations. Compare the queries that the mechanic calls before sharing the world.

### What does a narrower world buy?

The [world contract experiment](encounter-api-growth.md#why-do-world-signatures-disagree) widened 53 of 72 records after 140 caller edits. Required string IDs and omitted age arguments often encode the same normal lookup with fewer decisions for the author. An actual age limit can change the result. Changing the position matcher alone touched 67 files. Keep the local contracts and separately remove the unused string job fields from the two roster declarations.

### Can the engine own the short calls?

A [shared engine view](encounter-api-growth.md#can-the-engine-own-the-short-calls) compiled across 33 of 72 records without changing encounter calls. Removing 44 local type declarations preserved the generated encounter code. Callback delivery still used the existing runtime object. The adapter was exercised separately.

### Can the same instruction survive a change of reader?

The [meaning audit](encounter-api-growth.md#when-does-spelling-predict-behavior) found 14 repeated final names among 266 entries. R5S retained all 62 passing tests when its one-use reader became a general reader with consumption on success. Keeping the formation indefinitely broke eight tests. Include a second attack when comparing two declarations.

### Can the author write the next line from the guide?

Two opening slices on `codex/guide-first-probe` used the [P5N guide](https://ffxiv.consolegameswiki.com/wiki/Abyssos:_The_Fifth_Circle) and [P8N guide](https://ffxiv.consolegameswiki.com/wiki/Abyssos:_The_Eighth_Circle), local timelines for candidate IDs, and the authoring manual. The author already knew the API. The target encounter implementations and tests were held back until commit `7afa14ef`. This was a simulation with synthetic inputs, not a novice study or a live trace.

1. **First warning** (`49556ed8`). An attempt to type a standalone trigger array ran into the five parameters of `logRule`. Putting each first cast inside the documented `define` let inference handle it. Both compiled.
2. **Next instruction** (`7afa14ef`). The reflected ray and the two familiar responses were appended without changing the earlier casts. Running them required consulting the test driver, catalog compiler and a hunt test for zone setup. Both examples also needed the guide’s unit initializer removed. Both tests passed with IDs chosen by the author.
3. **Change the evidence before changing the rule** (`d3dfafd9`). Feeding the draft the follow-up IDs from the existing P8N implementation lost both safe-zone responses. A separate copy of the manual’s first example failed at initialization. Correcting the two IDs and omitting the initializer made all three probes pass. Together with the existing P5N and P8N suites, 17 tests passed.

| Guide instruction                                                                                                         | What the first draft missed                                                                                                                                                                                                                                         |
| ------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [P5N](../src/content/encounters/06-ew/raids/p5n/P5nEncounter.res) · get behind, then cross the wall for the reflected ray | The two cast IDs agreed. The simple wall response only covers the opening. Later the same `76D8` call also depends on Acidic Slaver and pending stones. The [existing test](../tests/rescript/encounters/RaidP5n_test.res) changes the expected call across expiry. |
| [P8N](../src/content/encounters/06-ew/raids/p8n/timeline.kdl) · sides for serpent, center for phoenix                     | The draft treated Sunforge impact IDs `78EC/78ED` as warning casts. The [existing rules](../src/content/encounters/06-ew/raids/p8n/P8nEncounter.res) use `78EE/78EF` for the follow-up attacks. The probe checks separated casts, leaving suppression untested.     |

**Decision.** Keep the cast API frozen. Pair each guide step with an independently selected event row and expected call before writing the trigger. A test generated from the author’s own ID guess can reproduce the same mistake perfectly. For the next study, supply real rows up front and reveal a later use of the same attack with a changed response. Count edits to the first declaration separately from test setup.

**Follow-up · P5N reflected ray.** On `codex/ray-growth`, `b77958d2` pins both opening calls. A fixed `boss.cast` for `76D8` passed the opening and failed only the later stone combination. In `5f498728`, the author changed that one line to three in place, retaining the name, ID and order. The separate switch from `castFrom` to `enemy` also touched three fixed casts. The encounter already collected the phase and stone count and cleared stones after nine seconds. This measures the cost of reading existing state.

```rescript
boss.decideCast("searing-ray-reflected", ["76D8"], ({state}: stateContext) =>
  announce(state.acidicSlaver && state.stoneCount > 0 ? "goFrontAvoid" : "global.goFront")
),
```

All seven P5N tests passed. Dropping the stone check broke the call after expiry. Dropping the phase check passed. The [reference timeline](../tests/fixtures/cactbot/p5n.txt) places the first reflected ray before the first stones. It supplies no example of a pre-acid reflected ray with active stones. Keep the original condition pending independent evidence. No raw P5N capture was found locally, so the synthetic expiry test establishes the rule’s behavior only. The trial gives no reason to add another boss method.

### What changes when the encounter starts without state?

On `codex/ray-from-zero`, `RayGrowth_test.res` builds a P5N slice using the public boss methods. Each new requirement first failed on the preceding implementation. The author knew the existing fight. The synthetic cases isolate edits and check message keys and issue times.

| Step                                            | What the author had to revisit                                                                                                                              |
| ----------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Opening rays · `b09e913b`                       | Two fixed casts, no initializer.                                                                                                                            |
| Skip the first stones · `65b53651`              | Add a state record, its initializer and an impact decision. Both rays stay intact.                                                                          |
| Count each set · `228c3421`                     | Extend the record and initializer. Count casts and change the impact decision to spend the count. Both rays still stay intact.                              |
| Reuse stones for the reflected ray · `10358433` | Add the phase flag and its cast. Change only the reflected ray and the stone decision. Move the reset to a second execution rule nine seconds after impact. |
| Alternative deadline · `80f96f99`               | Reset at impact and save an expiry time for the ray. This removes the second execution rule but adds a field and moves the phase check to impact.           |

Both variants passed five cases including separate rays 8,999 and 9,100 ms after impact. The deadline version also passed alongside the six existing P5N tests, which exercise the production encounter separately. Neither result establishes equivalent behavior before impact or at the exact deadline.

**Keep the delayed reset for P5N.** The existing rule reads the phase and count when the ray starts. Saving the answer at impact assumes those inputs are already final. The guide can still introduce the rules in order. The decision worth revisiting is when the last reader finishes with the count. The first use of a counter alone gives no reason to add a timer.

### Can the stones own their history with the existing API?

Yes. On `codex/ray-owned`, the opening `76D7` stayed a single `boss.cast` throughout. The first three cases passed with a local counter and both rays outside the mechanic. Once `76D8` needed the count, the reflected ray had to move inside the group. The encounter no longer needed an initializer. The author still had to declare and initialize each field.

| Version of `RayGrowth_test.res`      | Where a new reader or deadline goes                                                                                                                     |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Shared state · `10358433`            | Change the existing ray in place. Two execution rules name the impact.                                                                                  |
| `Mechanic.make` · `3cb825e3`         | Keep each match beside its handler. One impact matcher feeds the immediate and delayed handlers. Both handlers use the same local record.               |
| `Mechanic.Timed` · `5196bb87`        | The impact decision schedules `After(9000.0, Clear)`. Each external input needs a message, a listener and a branch in the reducer.                      |
| Timed with `boss.casts` · `772d6cfd` | A single table maps the three casts to messages. They share one reaction ID, so this grouping assumes no independent suppression or replacement policy. |

The same seven synthetic cases passed on each version. They check keys and due times, including two target rows for one impact and an explicit reset with cleanup pending. The reset case deliberately compresses time to expose stale work. It makes no claim about encounter timing in play. The final run also passed the six production P5N tests.

**Recommendation.** Keep the existing P5N implementation. For a new, isolated group with one fixed expiry, start with `Mechanic.make` if the benefit of local state warrants moving its readers. Use the timed form when the decision itself needs to choose or cancel future work. The mapped version keeps the cast list short but still separates each name from its behavior. None of the variants eliminates the decision about when to clear the count.

## What do encounters remember?

The [field inventory](encounter-memory.csv) covers the 201 registered encounters at `ee210b09`. **Several fields can encode one decision.** An encounter can both count events and remember a number supplied by a log. Those operations need different semantics.

| Authored state paths | Built-in readers | Encounters |
| -------------------- | ---------------- | ---------: |
| Present              | Absent           |        121 |
| Present              | Present          |         15 |
| Absent               | Present          |          4 |
| Absent               | Absent           |         61 |

The last row can still schedule, suppress or use world data. Only persistent encounter and local snapshots were counted. The inventory excludes task captures, engine queues, world caches and values computed within one callback.

**Counting method.** Load every compiled encounter definition and evaluate its initializers. Cross-check against the normal test registry after binding. The 113 encounter initializers and 157 local rule bindings agreed on 186 distinct encounter or local snapshots after grouping local handlers by encounter and owner ID. This includes 20 built-in observation histories and four target batches. Each gets one `reader` row. Their internal keys are implementation details.

Expand nonempty records to leaf paths. Keep arrays, empty maps and nullable values as single slots. This gives 1,033 encounter and 64 local `initial` paths. Inspect tagged alternatives, empty local records and handlers writing local data without an initializer to add 27 `conditional` paths, including P3N's flight time and the per-instance tile in R1N. Conditional paths are source findings, not a guarantee that every optional payload has been enumerated. Count shared normal and savage implementations once per registration. A `none` row keeps encounters without matching state visible.

In the CSV, `*` means encounter scope. Other owners are local IDs. Source candidates are ReScript module names and line numbers from the entry point and imported encounter modules. They are lexical leads and can include a namesake. Roles are first-pass hypotheses from initial shape, field names and source usage. The broad `value` category makes no assumption about first versus latest, derivation or consumption. The counts below combine initial and conditional paths.

| Candidate roles                                  | Paths | Question to ask at the use site                                       |
| ------------------------------------------------ | ----: | --------------------------------------------------------------------- |
| value 391, first 25, result 12, calibration 10   |   438 | Which observation wins, and could the answer be computed at delivery? |
| collection 189, index 108, sequence 10, links 10 |   317 | Do identity, ordering or relationships matter?                        |
| flag 114, milestone 32                           |   146 | Can the fact become false again? Does the current event count yet?    |
| counter                                          |   129 | What advances it, and is the old or new count needed?                 |
| time 36, progress 34                             |    70 | Which clock or phase defines validity?                                |
| output                                           |    24 | Does this describe the fight or what the player has already heard?    |

**Check the two proposed shortcuts.** Of 129 counter candidates across 45 encounters, 127 had a same-name increment by one in the reachable source. The other two are [R11S conditional axis counts](../src/content/encounters/07-dt/raids/r11s/R11sEncounter.res). Even a direct increment can be capped like [P7S roots](../src/content/encounters/06-ew/raids/p7s/P7sEncounter.res), reconciled with another index like [P9S towers](../src/content/encounters/06-ew/raids/p9s/P9sLimitCut.res), or kept alive for a later reader like P5N stones. [R9S satisfiedCount](../src/content/encounters/07-dt/raids/r9s/R9sEncounter.res) is a parsed log value and was excluded.

The 30 initialized milestone candidates span 20 encounters and each has a same-name write of true. Two additional paths track Zeromus Sable Thread occurrences. [Vanguard](../src/content/encounters/07-dt/dungeons/vanguard/VanguardEncounter.res) asks whether a previous rush was handled, changes the answer after the call and resets at arena opening. [P5N](../src/content/encounters/06-ew/raids/p5n/P5nEncounter.res) asks about previous stones at impact but reads Acidic Slaver from a separate cast. [R12S](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res) also remembers whether it already announced an answer. Treating all three as “seen this log ID” loses the distinction between receipt, resolution and delivery.

**Design consequence.** Keep the API frozen. Describe each candidate in guide order by identifying the event that changes it, the first call allowed to see that change, and the event that invalidates it. Keep a reader's one-time use separate from invalidation for everyone. Test the narrower question “has a previous occurrence completed?” on Vanguard, P5N and Zeromus before designing a generic counter. Reject a shortcut if the author must reconstruct the previous value or duplicate the reset policy.

### Does “seen” mean a previous occurrence completed?

P5N asks about a prior impact. The first impact advances the rule while deliberately staying silent. Ask **which event changes the next answer, and does this call see the old answer or the new one?** before choosing storage.

On `codex/previous-occurrence`, commit `1bc5c34a` added three boundary tests to the existing Vanguard and Zeromus coverage. The unchanged implementations passed 412 tests across 12 files. Five deliberately incorrect substitutions failed 11 tests. The alternatives in `9eeb9e2c` used the frozen API and passed all 412. The trial also passed checks, a production build and all 7,743 tests across 349 files. These are synthetic checks of the current contracts. Late joins, missing primaries and the 199 ms bait probe do not establish normal encounter ordering.

| Encounter                                                                                   | Substitution that broke the call                                                                                                    | Passing alternative and its cost                                                                                                                                                                                      |
| ------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [Vanguard](../src/content/encounters/07-dt/dungeons/vanguard/VanguardEncounter.res)         | Using the Rush cast as its own latest input gives the later warning on the first cast. The reader already includes the current row. | Store the next message and replace it after the call. This removes one branch but splits the two message keys across initialization and delivery. Arena opening still resets the answer independently of suppression. |
| [P5N](../src/content/encounters/06-ew/raids/p5n/P5nEncounter.res)                           | Marking the first stone cast spends the opening before the first impact.                                                            | A local opening flag in `Mechanic.make` changes at impact. Reading count and acid from encounter state requires a shared handler with explicit delivery and decision types.                                           |
| [Zeromus EX](../src/content/encounters/06-ew/trials/ZeromusSableThread.res)                 | Advancing only when a primary row issues a call can give six hits on the second execution.                                          | Advance on execution and store its ordinal beside the pending action key. This keeps the pending target and count together but adds a second place to represent the ordinal.                                          |
| [R4S](../src/content/encounters/07-dt/raids/r4s/R4sWitchHunt.res)                           | Switching bait collection at cast receipt starts the later suppression window too soon.                                             | Name the two modes `Basic` and `Alternating`. Switch at the 200 ms decision even when no alert is issued. Both collection policies remain necessary.                                                                  |
| [Zodiark EX](../src/content/encounters/06-ew/trials/zodiark-ex/ZodiarkExtremeEncounter.res) | Tracking only Adikia misses the progress established by clearing adds.                                                              | Store the next fallback message. Both events must now write the same message key, and observed animal positions still take priority.                                                                                  |

**Decision.** Keep the production declarations. A global `seen` helper would require the author to specify which rows count, when progress becomes visible and which other events advance or reset it. In the five trials these decisions stayed with the encounter. The narrower opportunity is a single repeated call that changes after its first accepted delivery. Vanguard alone does not justify adding that API.

### Does a counter really mean “what comes next”?

The [counter review](encounter-counters.csv) traces all 129 counter candidates across 45 registrations at `354dc42f`. Each row names one advance and one use by ReScript module and line. Join to the [memory inventory](encounter-memory.csv) by encounter, owner and path. The 15 repeated normal and savage dungeon paths have matching advance and use sites. Counting each pair once leaves 114 implementations. The labels reflect the main decision a change would affect. They are judgments, and some fields have secondary uses.

| Primary use | Paths | Shared pairs counted once | What a replacement must preserve                                                 |
| ----------- | ----: | ------------------------: | -------------------------------------------------------------------------------- |
| progress    |    48 |                        40 | Other rules need to know the round. A checkpoint can advance it.                 |
| gate        |    16 |                        15 | A particular occurrence enables or skips a call.                                 |
| tally       |    16 |                        14 | Accumulated evidence within a set determines an answer.                          |
| sync        |    14 |                        13 | Compare or reconcile the ordinal with another event stream, clock or assignment. |
| number      |    12 |                        10 | The call displays a number. Check whether to increment before or after speaking. |
| cursor      |    11 |                        10 | Address a slot in a pattern, observation list or strategy.                       |
| order       |     7 |                         7 | The ordinal selects a prescribed call or timing pattern, including cycles.       |
| version     |     5 |                         5 | A delayed decision must still belong to the current generation.                  |

A reset boundary cuts across these categories. For example, [Smokeaters](../src/content/encounters/06-ew/dungeons/another-mount-rokkon/RokkonShishio.res) restarts the spoken count at one and caps it at three. [P5N](../src/content/encounters/06-ew/raids/p5n/P5nEncounter.res) keeps the tally available after impact. [R4S swords](../src/content/encounters/07-dt/raids/r4s/R4sRainingSwords.res) advance a version so a stale discovery cannot affect the current swords. A generic increment handles only one part of each rule.

**Four trials in guide order.** On `codex/count-or-order`, `9a8cb5cd` pins four cast responses per case, interleaves impacts and repeats the opener after reset. The fourth occurrence probes the end policy without claiming that every fight has a fourth cast. In `fdc0bb95` the encounter stores remaining steps and removes the head on each cast. In `7254131f` P7S and Aloalo use fixed tables with clamped indices, while Ultima and Necron return to their original forms. Commit `4f3e2bc3` tries explicit defaults for P7S and Aloalo.

| Guide instruction                                                                                                                      | Simplest form observed                                                                                                    |
| -------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| [P7S Roots](../src/content/encounters/06-ew/raids/p7s/P7sEncounter.res) · quiet, platforms, then bait                                  | A switch on the capped ordinal shows the silent first step and repeated fallback in order.                                |
| [Aloalo Armaments](../src/content/encounters/06-ew/dungeons/aloalo-island/AloaloVariantEncounter.res) · two opening calls, then repeat | List just the two exceptions. The default names the repeating call once.                                                  |
| [Ultima Unreal](../src/content/encounters/06-ew/trials/ultima-un/UltimaUnrealEncounter.res) · three orb directions, then stop          | The existing array already reads in guide order. Exhaustion stops only the direction call. Knockback continues.           |
| [Necron EX](../src/content/encounters/07-dt/trials/necron-ex/NecronExtremeEncounter.res) · skip the second Memento Mori                | Keep the explicit second-cast exception. The current cast still chooses east or west. A list of booleans hides that rule. |

All four versions passed 78 tests across five files. The final trial passed checks, a production build and 7,744 tests across 350 files. Synthetic tests establish the sampled calls and due times, not live behavior or preference among human authors.

**Decision.** Keep the API frozen. For the seven order cases, write down the first call, the repeating unit and what happens after the last step before choosing a representation. Prefer an existing table when a guide lists distinct steps. Keep a direct condition for one exception. A queue introduced a second decision about empty state even when the original rule already expressed the ending. The two local edits in the last trial are independent of any engine change.

### Can the timeline answer “which occurrence” in time?

Start with the guide sentence. “During the opening” can use the existing `phase` selector, as in [Ra-la](../src/content/encounters/06-ew/dungeons/the-dead-ends/DeadEndsEncounter.res). “On the seventh hit” needs a distinction between hits. [SessionRules](../src/engine/session/SessionRules.res) checks the active phase/step. Seven named events inside that step still present one value to the rule.

The [timeline cross-check](encounter-counter-timelines.csv) joins all 129 registered counters to their ordinary increment inputs at `f4a80c52`. Keep registrations separate even for shared code. Shishio's Wailing uses `8417` and `843E` in the two difficulties. The first 71 rows cover the three most plausible uses for timeline progress.

| Use        | Fields | Same event family | Impact only | No selector match | No timeline |
| ---------- | -----: | ----------------: | ----------: | ----------------: | ----------: |
| Progress   |     48 |                15 |          26 |                 7 |           0 |
| Gate       |     16 |                 1 |           8 |                 7 |           0 |
| Order      |      7 |                 1 |           5 |                 1 |           0 |
| Other uses |     58 |                20 |          10 |                27 |           1 |
| Total      |    129 |                37 |          49 |                42 |           1 |

Read the CSV as a search index. Compare explicit shared fields beyond actor names on KDL `sync` and `enter` lines, requiring overlap on common fields. Group execution and effect with `Ability`. A same-family candidate takes precedence (`same`). All cross-family-only matches (`related`) were cast inputs with an `Ability` match. `unmatched` leaves open indirect signals and `absent` marks Ttokrrone. References after `@` are source lines. The maximum counts same-family sync lines within one step, excluding entries. Routes, loops, conditions, suppression and recovery assignments can all change the actual count.

**The closest 17.** Of the 71 priority fields, 16 have multiple same-family sync lines within a single step. The remaining one, Necron's `specterCasts`, matches a cast on entry to `fight/specters`. Four subsequent impact markers share that step. The rule needs to recognize the first cast. Across all uses, 34 of 37 same-family matches have repeated sync lines in one step.

**Three checks on the normal path.** Commit `7b3b9712` on `codex/counter-timeline` runs sparse synthetic logs through the encounter driver. Each check compares the phase before and after the input and asserts immediate message keys and due times.

- P7S Roots stays in `fight/main` for silence, platforms and bait. The three matching timeline lines are impacts. The call is due at cast start.
- Necron EX skips the second Memento Mori and calls east on the third. Both casts use `AE16` in `fight/specters` after the solo section.
- R12S Skinsplitter has seven matching executions in `p1/opening`. Only the seventh produces `fleshOutOfCoil`. Even exact impact timing leaves the ordinal unresolved.

The trial passed checks and 7,743 tests across 350 files. These examples establish the distinction without missing logs. They do not validate live timing or rule out a different signal for every field.

**Decision.** Keep the API frozen. Replace a counter with a phase condition only when the guide's distinction already exists at the decision point and every later reader can use it. For example, Ultima's four matching entry lines describe ways to join a schedule. Using their source order for the three orb directions would make a route edit change the guide. Keep those directions together beside the cast rule. For a future removal candidate, replay the same input in the two relevant steps and verify the calls before deleting state.

### Can a named event replace the count?

A guide can say “warn when the seventh hit lands” or “warn just before the seventh hit is expected.” Write the first beside the hit rule and the second with `bindTimelineCue`. Both can point at the same moment on a perfect schedule.

**How many names are available?** In the cross-check above, count distinct step-qualified event names enclosing matching sync lines. Exclude standalone clock syncs and step entries. Of 37 same-family fields, 31 have at least two names. Among the 49 impact-only fields, 43 have at least two, two have one and four have none. Names count authored definitions across routes. They say nothing about how many will fire in one pull.

The 71 priority fields yield 13 with multiple same-family names. The numbers below count those names per field.

| Encounter                                | Field and names                                           |
| ---------------------------------------- | --------------------------------------------------------- |
| R12S                                     | `flesh.splits` (7), `idyllic.pair` (4)                    |
| R4S                                      | `fieldHits` (10)                                          |
| Another Aloalo Island, both difficulties | `ketuduke.hydroRound` (7 each)                            |
| P12S, P6S, P7S                           | `engrave.round` (3), `poly` (8), `fruit` (10)             |
| Barbariccia EX, Rubicante EX, Zodiark EX | `blowAwayCount` (2), `ordeal` (8), `paradeigmaNumber` (9) |
| DSR                                      | `brightwing` (8), `diveWave` (3)                          |

**What the engine knows.** [Clock correction](../src/engine/timeline/TimelineCorrections.res) can record the selected definition ID in an optional trace. This selection resolves a clock correction among eligible signals. A [timeline cue](../src/content/EncounterDefinition.res) subscribes to a scheduled time. The trace is diagnostic data. Neither mechanism promises a callback for each observed hit.

Commit `6454afdc` on `codex/counter-events` corrects the earlier R12S probe. Its original times omitted the 119.5 s section offset. The first Skinsplitter lands at 140.7 s on the authored clock. The corrected replay retains the phase and call assertions. Separate trace checks identify `skinsplitter-1` through `skinsplitter-7` on the seven actions. For P7S Roots, all three casts have empty traces and each impact selects the named event. The cast call already had to go out.

**Substitution trial.** In [R12S Flesh](../src/content/encounters/07-dt/raids/r12s/R12sFlesh.res), temporarily replace the seventh-hit response with a zero-lead cue for `p1/opening/skinsplitter-7`. Keep all seven hits. On schedule both versions call at 170.700 s. With a tick at 170.750 s and the seventh hit at 170.900 s, the cue emits on the tick with a due time of 170.700 s. The original emits on the hit at 170.900 s. The retained test pins the original behavior. The offset is a synthetic timing probe, not a measured distribution.

**Authoring decision.** Keep the observed count. Moving one call adds a second rule while [tower placement](../src/content/encounters/07-dt/raids/r12s/R12sFleshModel.res) and personal instructions still read the count. Similarly, [P7S fruit](../src/content/encounters/06-ew/raids/p7s/P7sFruit.res) captures a wave with its egg evidence and [P6S tiles](../src/content/encounters/06-ew/raids/p6s/P6sTiles.res) uses the round to interpret safe tiles. Before replacing a counter, check what each later reader needs. Keep the guide's sequence in one place. No new public event selector is justified by these trials.

### Which counter decisions can the author stop making?

Read the [counter inventory](encounter-counters.csv) as pairs of an advance and one representative use at `354dc42f`. The new columns describe the baseline before the trials. Of 129 registered fields, 124 start at zero, three at one, P11S Styx at four and Zodiark EX Styx at six. A common seed alone tells us little about which value to announce. P11S increments before speaking. Thordan Unreal speaks the current Defamation number before incrementing.

| `advance_and_use` | Fields | What the author has to follow                                                                                  |
| ----------------- | -----: | -------------------------------------------------------------------------------------------------------------- |
| `local`           |     52 | One function or callback contains both sites. Look for a simpler fact to remember.                             |
| `callbacks`       |     10 | Separate callbacks in the same top-level binding. Check if a delay or another trigger separates the decisions. |
| `bindings`        |     67 | Different top-level bindings. Follow their callers before assuming the decisions occur at different times.     |

The pairs measure where to look. A field can have many more readers. In 24 rows `other_literal_writes_at_354dc42f` points to direct numeric record assignments outside initializers and fresh-state constructors. These include recovery values as well as resets. A blank does not establish pull lifetime. Rebuilding a record, calling a helper or clamping a value can also change progress.

**Four edits on `codex/counter-decisions` at `41c9f4f5`.** The question for each edit was which agreement between pieces of code the author could drop.

- **Barbariccia EX** — “Skip the opening Breeze.” Remember `seenBreeze`. The first cast sets it, later casts warn, and a fresh pull clears it. This eliminates the choice of which ordinal means first. The baseline already kept the decision local.
- **R11S** — “Bait on the fourth Maelstrom.” Compute the new count once and use that value for both the state and the alert in one immediate response. The reader no longer has to know whether `postRun` sees the result of `updateState`.
- **Byakko Unreal** — “Call the stake number.” An ordinary cast response uses the same new value for storage and speech. The separate 20-second cleanup still matters. The casts at 1 and 11 seconds and the cast at 22 seconds give 1, 2, 1. Restarting a timer on every cast would change the third call.
- **Summerford** — The same change works on a training log. Both numbered examples drop a local trigger binding and its numeric resolver type. The tradeoff is explicit numeric alert formatting in each response.

Keep the distinction where time matters. Byakko's Roar records the occurrence on cast and checks the count and role 14 seconds later. R12S Skinsplitter has readers beyond the immediate alert. Combining every pair mechanically would hide those requirements.

The same 136 tests across seven files passed before and after the edits, including a new Breeze reset test. The trial passed checks and 7,741 tests across 349 files. It branched from the documentation branch, so it excludes the separate timeline probes. These are synthetic and repository tests. Author effort was assessed by inspecting the code.

**Decision.** Prefer a fact when the guide distinguishes only “already happened.” For an immediate numbered response, compute the spoken ordinal once beside the call. Keep an explicit reset or a delayed read wherever the guide needs a distinct time. The trials give no reason to add counter options to the public API.

### Can a mechanic ask what happened instead of counting?

Start with the unit and the boundary. “How many distinct actions has this source executed?” and “Which hit of this field just landed?” agree only while their histories cover the same events.

**What already exists.** Grouping the [129 advance selectors](encounter-counter-timelines.csv) by input family gives 40 fields advanced exclusively by `ActionExecution`, five mixing it with cast observations and 84 without it. These are candidate inputs before conditions, suppression and recovery. [CombatSession](../src/engine/session/CombatSession.res) retains [execution identities](../src/engine/log/ActionExecutions.res) for tracked actions so multiple target rows can share an execution. The set keys contain source ID, ability ID and sequence. They do not record the mechanic's opening, the order of receipt or which rules accepted the event. [World queries](../src/engine/world/WorldState.res) expose selected facts such as the latest status application. Content has no general log query.

**Execution index probe** on `codex/counter-history`, commit `c6db488c`. A test reads the internal set after each driver input and compares a filtered count with actual encounter calls. Scanning encoded keys is confined to the test.

- R12S Skinsplitter agrees across seven actions with two targets apiece. Each second row leaves the count unchanged and produces no second call. This example covers one uninterrupted series.
- R4S Fulminous Field counts the opener as one. Feed an opener and three follow-ups, then an opener and two follow-ups. The spread call occurs at cumulative executions three and seven. Both are the third hit of their own field. The second opener restarts [the mechanic](../src/content/encounters/07-dt/raids/r4s/R4sFulminousField.res) while the set retains both series. A query would still need a boundary and the rule's admission policy.

**Local history probe.** R11 normal and savage both look for an axis observed exactly once. Normal consumes the headings at the delayed call. Savage also eliminates unsafe directions and stops once one direction remains. Keep those different endings in the encounters. Two trial commits share heading classification and the single-axis decision within R11.

| Representation          | What the author writes                                                    | What the mechanic retains                   |
| ----------------------- | ------------------------------------------------------------------------- | ------------------------------------------- |
| Axis list, `ee718296`   | Append each accepted axis and filter for each candidate at decision time. | Every accepted axis, including order.       |
| Axis counts, `84817ee8` | Increment the selected axis and compare its count with one.               | Two integers, independent of series length. |

Both versions passed the same 49 tests across three files, including moving the single horizontal heading through all three positions. The list needs a record wrapper for local state. A bare array failed four normal-mode tests. Explicitly storing the list adds copying on append and scanning on read. No timing benchmark was attempted. The shared counts version adds 15 production lines over the original separate implementations, so the benefit to weigh is one place to maintain the shared rule.

The counts trial passed project checks and 7,743 tests across 350 files. These are repository and synthetic observations. Live play was not tested.

**Decision.** Reuse a collection when the mechanic already needs its members and counts exactly those members over the same interval. For example, [R11S tethers](../src/content/encounters/07-dt/raids/r11s/R11sArena.res) uses the collected targets and checks their length. For Domination, the question is how often each axis appeared. Share that interpretation while keeping the distinct endings local. Keep the engine's deduplication index private and the public API frozen.

### Which stored facts can be recovered from other state?

The [derivation screen](encounter-state-derivation.csv) covers all 1,124 authored paths in the [inventory](encounter-memory.csv). The 24 built-in reader rows and 61 absence markers carry no additional authored fields. This scope includes both encounter and mechanic-local state. It excludes engine queues, task captures and world caches.

At `9bf102f6`, a temporary probe sampled shared and local objects during rule processing and at input completion across 7,740 tests. It recorded each object identity once. Group by encounter and owner, treating P7S's dynamic target keys as one map. Count distinct observed values when the path exists. An absent optional field does not count as a value.

| Scope     | Varied | One observed value | Unobserved |
| --------- | -----: | -----------------: | ---------: |
| Encounter |    856 |                177 |          0 |
| Local     |     82 |                  5 |          4 |

For pairs that varied together within an owner, compare equality, presence, truth, collection size and first or last element, including the initializer where available. Also check whether a small set of scalar values determines a boolean. The CSV records matches **before** follow-up tests. A blank means the screen found no such relationship. This does not test arbitrary combinations, cross-owner dependencies or all possible inputs. In particular the 186 paths with insufficient variation remain unresolved. The four unobserved paths are R12S's Mortal Slayer notification time and three conditional assignment windows in Aglaia and P7N.

**Three leads, three different explanations.**

- [Demon Tablet](../src/content/encounters/07-dt/eureka/occult-crescent-south-horn/SouthTabletRotation.res) appeared to remember whether rotation was nonzero. With the same casts, optimization and heading, changing the player's first Y coordinate from 352 to 404 changed the second call from `leftAround` to `rightBehind`. Retain the earlier facing decision.
- [Dead Stars Ooze](../src/content/encounters/07-dt/eureka/occult-crescent-south-horn/SouthStarsOoze.res) appeared to be initial exactly when the round was absent or zero. Damage independently closes the opening announcement window. The normal jump sequence can advance the round first. No evidence here establishes that damage before advancement is a playable sequence. Keep the flag pending that ordering check.
- [R12S Temporal Curtain](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res) appeared to announce as soon as the platform was known. Reversing the observations breaks that shortcut. The stronger rule is “announce when both side and platform first become known.” Both facts persist until the pattern resets. The same answer is needed again at Twisted Vision. Compute it from those two facts and compare availability before and after the observation. This removes `visionSeven.announced` and the separate update callback.

On `codex/derived-state`, `cccaf756` tests both observation orders, both dodge patterns, repeated platform evidence and the changed Tablet position. Commit `d711e73b` implements the R12S change. The same 117 focused tests passed before and after, including exactly one early call at 15,800 ms and the later platform call. The final trial passed project checks and 7,743 tests across 349 files. These are synthetic and repository checks. Live play was not tested.

**Decision.** Remove a delivery flag only when completing the evidence and issuing the call are one immediate decision, and that evidence stays complete until reset. If a later condition, cancellation or delay separates the two, readiness alone cannot tell the author what the player has heard. Keep the API frozen.

### When does the answer first become known?

Write the guide sentence before deciding what to keep. “When four spreads and two stacks are assigned, tell me my role” gives the author both a completion test and a reason to stop collecting. “Tell me after the marker window closes” gives a different trigger even if the role is already known.

**Scope.** The [source screen](encounter-completion-screen.csv) at `e6758521` covers all 201 registrations and 499 encounter modules. Each row is a registration and a reachable module. Imports are followed in compiled encounter code. The prior IDs link all 374 [earlier decisions](../agent/research/encounter-implementation.csv) to their modules, with the moved PersonalTargetWindow reference resolved by module name. A module can contain other decisions too.

The last four columns contain ReScript line numbers. Search each line before its first comment for collection size comparisons or multi-item array patterns (`group`), paired optional patterns (`pair`), conjunction or disjunction (`combination`), and identifiers suggesting a call, completion or notification (`delivery`). Across registrations, 100 have group hits, 71 have pair hits and 118 have either. These are overlapping search results. They can include unrelated checks and miss decisions split over lines, hidden inside helpers or implemented outside the encounter tree.

**Manual review.** The [28 reviewed paths](encounter-completion-review.csv) include every output candidate in the state inventory plus the Rune Axe, whisper, Dike and Ruby One markers. The two Rokkon registrations share code. Three paths proved derivable in the trials below. The other rows describe the boundary to preserve. They are not proofs of irreducibility.

| Guide instruction                                                                                                       | Information to retain                                   | When to speak                                                                                                       |
| ----------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| [DSR flames](../src/content/encounters/06-ew/ultimates/dragonsongs-reprise/DsrDragons.res)                              | Two lists of distinct targets                           | As the second quota is met. The same predicate closes collection and permits the unmarked call.                     |
| [R12S Temporal Curtain](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res)                                     | Side and platform                                       | On the transition from unknown to a complete answer, in either observation order.                                   |
| R12S Idyllic clones                                                                                                     | First known group, cardinal or intercardinal            | On the first positioned clone. The same group determines the order of the later plan and the fallback stack advice. |
| [Dancing Mad Grand Cross](../src/content/encounters/07-dt/ultimates/dancing-mad/MadGrandCross.res)                      | Wound, death or field, and whether the delayed call ran | At a surviving 100 ms check. Phase exit can cancel it.                                                              |
| [Queen Eternal EX Coronation](../src/content/encounters/07-dt/trials/queen-eternal-ex/QueenEternalExtremePositions.res) | Links, position evidence, scan state and call history   | When a personal assignment is complete or the scan closes with a fallback.                                          |

**Experiment.** Branch `codex/answer-completion` starts at the previous Temporal Curtain trial `d711e73b`. Commit `a5ab549e` pins both flame collection orders, all three personal outcomes, repeated targets, both clone groups and repeated clone observations. Commit `78b12865` derives the DSR gate from the two lists. Commit `939353e4` moves the first clone call into collection and removes a local trigger binding. Following every later reader showed that only the first direction group mattered. Commit `b171d789` stores that group and drops the clone list. The eight-slot ownership and ability evidence remains separate.

The same 71 focused tests passed before and after. The list and group versions each passed project checks and 7,748 tests across 349 files. These are repository and synthetic tests. No live-play verification was performed.

**Decision.** When the last observation authorizes an immediate call, use the same completion condition for collection and the call. Check whether later readers need the entire collection, one fact from it, or the fact that the call actually ran. Preserve an independent delivery decision when a timer, cancellation, fallback or later strategy choice can change the outcome. These cases fit the frozen API.

## Follow collection state to the decision

The [consumer inventory](encounter-collection-consumers.csv) follows all 317 registrations in the collection, index, links and sequence rows of the [memory inventory](encounter-memory.csv). It preserves encounter, owner and path in source order. The 83 encounters contain 287 distinct combinations of path and source sites. Shared implementations account for 30 additional registrations, including the two bat rings shared by R9 normal and savage.

For each path, follow the value through helpers, delayed calls and subsequent state updates. Ask what difference changing an entry could make to the player's instruction, including whether the instruction happens at all. Each row records one primary need for counting and describes the downstream use in words. A path may serve several decisions. The module and line numbers at `81287908` are navigation aids from a field search. They can include local namesakes and omit downstream helpers that rename the value. This is a static reading of normal encounter paths, without replay or live validation.

| Primary need | Rows | What can change the outcome?                         |
| ------------ | ---: | ---------------------------------------------------- |
| layout       |   82 | Positions, facing or relative geometry               |
| membership   |   71 | Who belongs to a group or remains outside it         |
| lookup       |   64 | A value associated with a particular key             |
| link         |   36 | Which observations belong together                   |
| order        |   35 | An observation's place in a sequence                 |
| identity     |   13 | Whether an observation advances the mechanic         |
| queue        |   11 | Which steps remain after earlier calls               |
| time         |    3 | Which observations still belong to the active window |
| summary      |    1 | The first clone group in R12S                        |
| phase        |    1 | Asura's opening icon count and transition to Jump    |

**Work backwards twice.** First identify what the call needs. Then identify what the collector needs to reach that answer. A short call can require more information during collection.

- Traverse 1120 says only the first and fourth landings. The middle directions still participate in the distinctness check. Cloud of Darkness already caps each actor's arts at the three slots the combo can read.
- R12S Flesh normalizes the two endpoints of a chain. Only the number of distinct pairs reaches `betaChain`, where personal order determines silence, a tether or a tower. Counting raw rows loses the identity check. South Bridge likewise calls Romeo's Ballad on the sixth distinct caster on the player's bridge.
- DSR checks two distinct glow IDs after 300 ms in Dragons, then clears them. TOP counts distinct arrow casters at the first call and saves the inside/outside choice for later dodges. Recomputing that choice from a changing list would move the decision in time.
- Jeuno checks cleave targets against the player at the delayed call. Recording a personal boolean at marker receipt would require knowing that the same player identity is available then.
- R12S Idyllic is the demonstrated reduction on the experiment branch above. The first group answers every later question about that list. The summary row counts this demonstrated case only. It does not establish a lower bound on the other 316 rows.

**Local invariant at the inventory revision.** In both versions of Another Aloalo Island, Lala starts with an empty `planar` and a false `planarResolved`. `addStatus` adds at most one new target/effect pair. The sole update sets the flag exactly when the resulting length is six, and the flag blocks further collection. The six records supply the personal number and small-two partners. Keep those records and derive completion from their length at the guard and call using one predicate. The redundant flag sits outside the 317 rows. Test a repeated pair before completion, the sixth distinct pair and a later event in both registrations. This change needs no new authoring API.

## Which state paths determine one another?

The [dependency inventory](encounter-state-dependencies.csv) keeps all 1,209 rows of the [memory inventory](encounter-memory.csv) in order. There are 1,124 authored paths in 178 encounter or local owners across 136 encounters. The 24 opaque reader registrations and 61 absence markers stay visible with empty measurements. Their internals, engine queues, world state and task captures are outside the pair count.

For each target path Y, try every other path X in the same encounter as its sole source. Two snapshots with identical X and different Y disprove the proposed function on that sample. A surviving pair may simply have unique input IDs or timestamps. Reversing the direction asks a different question.

| Result for X → Y                        | Same owner | Different owners |  Total |
| --------------------------------------- | ---------: | ---------------: | -----: |
| Same X, different Y                     |     19,267 |              598 | 19,865 |
| Y varied and no counterexample appeared |         60 |                1 |     61 |
| Y did not vary in the comparison        |      4,259 |              767 |  5,026 |
| No joint observation across owners      |          — |              268 |    268 |
| All directed pairs                      |     23,586 |            1,634 | 25,220 |

**How to read the CSV.** Each row is Y. Within an owner, subtract the ruled-out count and the number of unrefuted sources from the number of sibling paths to recover the constant count. The four `other_` columns cover cross-owner comparisons. A qualified source uses `owner:path`. Source candidates point back to the original inventory. The review column covers all surviving pairs and every pair whose observed changes always coincided.

**Measurement.** At `b0099aa9`, a temporary probe in SessionRules recorded admission commits, local collection and task settlement before assignment when the shared or local reference changed. It included the other active locals. The run yielded 30,829 records, 9,594 distinct serialized records. An uninitialized local uses its registered default on first use. Compare distinct snapshots within each owner including its initializer. Across owners use only contemporaneous records, skipping ambiguous simultaneous instances with different values. Treat a missing property as a separate symbol for comparisons. Collapse P7S dynamic target keys into one map. Excluding missing properties and added initializers from the value count, 935 paths varied, 184 had one observed value and five had none. This boundary differs from the earlier derivation screen. In particular it misses changes confined to initialization, teardown or intermediate callbacks.

The instrumented and restored runs of `vp test run --maxWorkers=2` each passed 7,700 tests with 40 skipped. These are repository samples, including synthetic cases. An observed counterexample needs a playable sequence before it can settle a gameplay question. An unobserved combination supplies no evidence either way.

### Updating together and recovering a value

- **Same change set.** In 16 unordered pairs both fields changed in exactly the same nonempty set of sampled transitions. Another 359 pairs within owners changed together on some transitions only. P12S Caloric updates the carrier and the transfer count together. The former rejects repeat gains and the latter identifies the eighth transfer. R8S likewise gets element from effect ID and group from duration. Preserve both decisions.
- **One cross-owner case.** The only shared/local pair that changed in the same sampled commit was R12S `idyllic.spawned` and `idyllic-spawn-order:announced`. The list also predicted the local flag in the joint samples. The earlier answer-completion trial establishes why the first group can replace both. The comparison alone cannot establish delivery.
- **Closure.** Simple checks for equal values, presence, size, thresholds and list endpoints found Lala's six-pair gate in both registrations and the misleading Temporal Curtain platform shortcut. A second screen tried AND and OR of two populated fields for boolean targets, requiring at least three input combinations and excluding single-input matches. It added no candidates. Reversing observation order in the earlier trial supplied the missing distinction between platform alone and platform plus sides. In Euphrosyne, Tetrapagos consumes the route after completion, so route length ceases to express closure.
- **Representation.** P2S Coherence yields apparent dependencies between stage, deadline and personal flare. The source already expresses Tracking and Decided as alternatives. Flattening the tagged union created these rows. There is no independent author decision to remove.

### Three projection trials

Branch `codex/state-projections` starts at `d6373da5`. The inventories above describe the pre-trial implementation. The same 83 focused tests passed before and after projecting all three values. Additional inputs distinguished three outcomes.

1. **Lala — derive completion** (`da677635`). Both difficulties use the same six-pair predicate before collection and after adding a status. A repeat before completion does not advance the count. The sixth distinct pair triggers one call. A repeat after completion stays silent.
2. **R4S Electrope — choose when to identify the player** (`aadaa902`). [Spark and the reminder](../src/content/encounters/07-dt/raids/r4s/R4sElectrope.res) now look up the same recipient. Only the reminder requires an active effect. Spark uses the latest recorded duration, with exactly 30 seconds classified as short. If identity first arrives between gain and Spark, the old implementation stayed silent in the test and the new one issued the personal long call. Replacing an established player resets the encounter and discards the old roster. This recovery is a behavior change.
3. **P8S Tyrant — retain the last claim** (`8193e73b`). The [standard mechanic](https://ffxiv.consolegameswiki.com/wiki/P8S) assigns four pairs. Reading the announced bit for the current wave passed the delayed, duplicate and reset tests. In a synthetic two-wave personal hit, it also called the first tower at 8,000 ms. [The original rule](../src/content/encounters/06-ew/raids/p8s/P8sFinal.res) selected only the second tower at 11,000 ms. This does not establish that multiple hits are playable. Retaining the existing number costs one field and preserves claim order without changing the shared hit tracker.

The final implementation passed project checks, 86 focused tests and 7,705 tests across the suite with 40 skipped. No live play was tested. The API remains frozen. The pair scan cannot prove minimality or enumerate arbitrary functions of multiple fields.

### Which parts of a solved plan must survive?

Branch `codex/r12s-plan-lifetime` starts at `44e6f99d`. It still uses the original spawn list. The [first-group trial](#when-does-the-answer-first-become-known) on `answer-completion` concerns a different field. This trial compared two representations of the answer after collecting eight assignments. The two changes have not been tested together.

**Can the reader solve again?** At `30bd8eb4`, all 56 tests in the Mana, Idyllic and Idyllic strategy suites passed. Temporarily calling the solvers at delivery instead of reading the stored answers failed exactly the two new driver tests.

| Input after the first complete answer                                                                            | Original call                             | Recomputed call           |
| ---------------------------------------------------------------------------------------------------------------- | ----------------------------------------- | ------------------------- |
| [Mana](../tests/rescript/encounters/RaidR12sMana_test.res) removes a water sphere before B501                    | `manaMovePlan` with west as the next side | `manaMove` without a side |
| [Idyllic](../tests/rescript/encounters/RaidR12sIdyllic_test.res) receives a conflicting tether before vision six | North and south                           | Cardinal group only       |

The Mana collector deletes departed spheres. Keep its first answer for the shape, black hole and movement calls. The Idyllic conflict is a constructed distinction. Neither test establishes event order in live play. No new recovery policy follows from these examples.

**What did the smaller plan preserve?** Both versions join each clone to its owner's lock and that lock's ability. All eight slots must resolve before the first plan is saved. A later contradiction leaves that plan intact. A contradiction before completion prevents an answer. At `758d8198` the experiment stored only clockwise stack directions. The call used the first spawn and vision to select the group for precise advice and fallback.

Filtering the clockwise list by group then ability preserves the same relative order as filtering by ability then group. To check this, a temporary comparison ran both compiled versions of `stackAlert` with all eight first directions, all 256 stack/defamation masks, lock owner offsets 0, 1 and 3 modulo eight and both vision choices. All 12,288 serialized decisions matched, including 4,608 precise calls and 3,840 of each group fallback. This compares complete synthetic models, not every ownership permutation or event sequence.

The reduced version passed project checks, 341 R12S tests and 7,707 tests across the suite with 40 skipped. No live play was tested.

**Disposition — rejected for authoring.** At `aacf270d` we restored the [complete eight-clone plan](../src/content/encounters/07-dt/raids/r12s/R12sIdyllicModel.res). Direction, player ID and ability are one assignment, solved and retained together. The [stack reader](../src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res) can select directions without making the solver depend on that particular instruction. An author can inspect who received each ability without reconstructing the earlier evidence. The smaller version removed no independent decision. We did not benchmark runtime or memory use. This is a design judgment. The output comparison remains valid for its tested scope.

## When is the authoring API complete?

Treat completion as a decision to freeze the public surface for a trial. A mechanic may need a sophisticated model. Its author should still be able to read the boss declaration and the adjacent decision code to identify the source, the evidence retained, the decision time, the event that retires the evidence and the advice. Ordinary rules should require no knowledge of handler order, engine dictionaries or reset plumbing. Keep invalid combinations out of the types where practical. Keep encounter calculations callable as ordinary ReScript functions.

### Classify before changing the API

The audit at `6aef4b1e` found 374 decision points in 295 of 497 encounter source files. A point can be a collector, a consumer or a calculation. Several points can belong to one mechanic. Give each point one provisional disposition, the reason, a source anchor and an input that could disprove the choice.

- **Direct** means an existing declaration owns the entire observation lifetime. The encounter still chooses advice.
- **Combined** means an existing shared facility owns an identifiable part, such as query delivery or hit identity. Name the remaining local decision. A generic event callback alone does not qualify.
- **Independent** means a local algorithm or state machine is the clearest owner. Explain why its transitions belong together. Check that it does not copy a general collection rule.
- **Unresolved** means a specific contract or equivalence question is open. Record the distinguishing input. Resolve it into one of the first three dispositions before sign-off. A missing convenience method alone does not justify a new abstraction.

| Audit axis          | Points | Contract to test                                        | Encounter decision                  |
| ------------------- | -----: | ------------------------------------------------------- | ----------------------------------- |
| Latest value        |     18 | Replace, read once or reuse                             | Meaning of the value                |
| Target group        |     40 | First row, duplicates, close and suppression boundaries | Required membership                 |
| Order and count     |     66 | Distinct steps, partial consumption and restart         | What advances a step                |
| Actor relationships |     57 | Identity, reassignment and removal                      | Strategy for related actors         |
| Timing              |     34 | Receipt, delivery, expiry and cancellation              | Deadlines and reasons to cancel     |
| Space and queries   |     86 | Snapshot time and stale responses                       | Geometry and safe positions         |
| Incomplete evidence |     22 | Missing, conflicting and confirmed observations         | When partial advice is safe         |
| Phase and recovery  |     49 | Shared invalidation and mid-fight entry                 | Meaning of each transition          |
| Revised advice      |      2 | Replace a pending task or retract delivered advice      | Which new evidence overturns a call |

### Change one decision at a time

Change a tell ID, switch a one-use assignment to repeated use, move a collection deadline or select a partner instead of the player. Each edit should change one authored policy. Add a second consumer without copying the collector. Change fallback advice or strategy without editing acquisition or engine code. Count independently maintained decisions, including duplicated constants and resets across files. Test expectations and translations are separate deliverables.

First try existing composition. Normally require three independent uses of the same rule before expanding the shared API. Document any correctness or engine-boundary exception. Compare the simplest local version, the existing composition and the proposal. Keep the proposal only if it removes decisions, keeps ordinary callers readable and makes its cost worthwhile. Check which previous paths can be removed.

### Acceptance trials

| Trial                                                      | Distinguishing trace                                                                                                              |
| ---------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| P9S Dualspell and Combination, P11S Divisive               | Change follow-up ID and source, omit the tell, then repeat the impact. Preserve fallback versus silence and suppression.          |
| P6S spheres, R2S laser and spread, extreme Zoraal Ja drums | Send the first row, duplicates, an empty group and late targets across both deadlines. Check the next assignment.                 |
| R4N blasts, R4S Witch Hunt, R7S stone                      | Consume one step, or invalidate the same fact through a different attack.                                                         |
| P12S cleaves and R12S replication                          | Permute rows, conflict on an index and close an incomplete group. An absent assignment needs positive evidence of completeness.   |
| Light Rampant, Omega clones and Dancing Mad towers         | Read after impact, change a weapon after capture and omit personal evidence. Check the retained fact and the general call.        |
| Orthos Octuple and R12S Portent                            | Retract a contradicted Octuple route after delivery. Replace a pending Portent task before delivery and skip removed assignments. |

Record baseline traces through the normal driver. Compare event filters, suppressed events, diagnostics, alert content and timing, cancellation, and the next read. In particular, a completed silent decision and missing evidence can emit the same empty output while spending different evidence. Exercise live input, replay and preview where they read the affected state.

### Freeze and sign-off

1. Classify every point and reserve whole encounter families before designing changes. Record which shared code the reserved cases already exercise. They test transfer to other callers, not statistical independence.
2. Group unresolved cases by shared decision. Implement trials in batches, remove superseded paths and run the edit tests above.
3. Freeze the API at a recorded revision. Try the reserved cases without changing it. If a required extension emerges, record the counterexample, reopen the design and reserve fresh cases for the next freeze.
4. Sign off only when every point has a justified final disposition, all representative and reserved traces pass, and each single-policy edit has one owner. Require zero unintended behavior changes, duplicated general lifetime rules, mirrored manual and shared facts, unexplained manual implementations of supported rules, or required extensions during the frozen trial.

Record unverified behavior explicitly. Classification alone proves neither parity nor readiness to freeze. There is no migration percentage target.

### Scope of the first internal freeze

The review of the original 374 points settled on 3 direct, 125 combined and 246 independent decisions. These counts describe ownership in the original inventory. They do not count migrations or test cases. The 43 reserved points across eight families had already informed the review at `8b178dde`. Replaying them at `c7e1c13d` checks regressions. A new claim about transfer needs fresh families, especially for revised advice, where both examples were used during design.

Keep these boundaries when adding encounters to the [authoring API](content-authoring.md).

- Use `partnerOf` for exclusive pairs. Joining A to C after A–B and C–D leaves B and D unpaired. A mechanic that allows multiple simultaneous partners needs a different relationship model.
- Capture a partner's identity, name, role and link as data. Read the relationship again at delivery only if later changes should affect the call. Keep custom link values JSON-compatible.
- Use `onTargets` when the first matching row opens one group and collection finishes before suppression expires. The declaration owns the first row and subsequent additions. The encounter decides what to say when membership is unknown. Overlapping groups need an explicit way to distinguish them.
- Give each `onEach` reader its own consumption policy. When a reminder and an impact share a strategy, bind that strategy beside the boss's attack table, as in R2S.

To challenge the boundary, reverse the internal target handlers and replay P6S, R2S and extreme Zoraal Ja. Then change only the P6S sphere ID in the declaration and the corresponding test inputs. The first row, late additions and the next window should still agree. If either edit needs a second production change, look for a duplicated decision before adding another API.

## Guide-order trial records

The [writing guide](content-authoring.md#writing-in-guide-order) contains the declaration choices. The protocols below record the original selection and scoring. Read the [normal-play reassessment](#reassessment-for-normal-play) before applying their conclusions.

### Trial protocol

Freeze the declarations, compiler, engine and semantics at `bb9ddef55a862727fdf1296c521fa604649b7c0a`. The commit introducing this protocol fixes the selection and scoring before opening the reserved files. No production edits, new shared combinators, private bindings, casts around the type system or manual copies of built-in collection are allowed during the trial.

Use the local cactbot checkout at `36b206c78`, under `ui/raidboss/data/05-shb/raid`. Select in file order, including the producers and reset conditions of the selected decision.

1. E1S, first unconditional raidwide cast.
2. E7S, first call that reads a fact stored by an earlier trigger.
3. E11S, first trigger with an explicit delay.

If a selector has no match, record a gap. Keep failures in the sample. Use a player guide to establish the instruction order before writing code. Treat timing, suppression and missing-input behavior as separate technical annotations. Use the original triggers to recover those conditions. Document discrepancies. These are selected slices of unported fights, without a claim of whole-fight coverage.

Score each case separately.

1. **Order**. Write the guide steps down first. Map them to consecutive authored expressions in increasing source order, allowing shared types, constants and pure helpers. No earlier step may require a later engine handler to be written first. Try adding the last instruction without editing an earlier gameplay decision.
2. **Ownership**. Change one tell ID or delay and its independent test input or expectation. Exactly one production declaration should change. A second reader must reuse the existing source definition.
3. **Behavior**. Exercise the normal compiler and encounter driver. Check positive and near-miss inputs, before and at any deadline, and repeated or missing evidence where applicable. Use independent expected advice and inspect failures. Run the existing suite separately for regression coverage.

All three dimensions must pass on every selected case for this trial to pass. A missing case or unverified dimension leaves the trial incomplete. A counterexample reopens the design only after recording the result. Passing this trial says nothing about untested mechanics or human authoring speed.

### Results of the guide-order trial

The [executable examples](../tests/rescript/content/ObservationBoundaries_test.res) use the ordinary compiler and driver with a synthetic zone, player and message catalog. The guide establishes what the player sees. The specified cactbot revision supplies filters, phase changes and deadlines. The tests check the resulting advice as keys and values. They do not replay cactbot itself.

| Selected slice and guide                                                                                 | Authored steps in order                                                               | Independent checks                                                                                                                                      |
| -------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [E1S Eden's Gravity](https://cavendishquests.wordpress.com/instances/raids/eden-savage-all/eden-savage/) | Identify Eden Prime, warn the party on Gravity.                                       | Reject a different source and adjacent ID. Accept the matching cast.                                                                                    |
| [E7S Betwixt Worlds](https://www.akhmorning.com/resources/caster-mitigation-guidelines/)                 | Enter Betwixt Worlds, call my tether, leave at False Midnight or Blasphemy.           | Ignore earlier tethers, other players and another source. Re-enter and exercise each exit.                                                              |
| [E11S Bound of Faith](https://tuufless.github.io/xivjp/5.0_shadowbringers/savage_raids/e11s/)            | Identify tethered players, stack on the fire target, then add the lightning response. | Prefer self. Fire can use the first other target. Lightning needs a unique other target. Check duplicates, no target, and two overlapping expiry times. |

All three slices could be written in guide order. E1S has only one instruction, so it provides little evidence about sequencing. E7S uses encounter state for the phase. The selected call only needs membership in Betwixt Worlds. Other phases and the later stack call are outside this slice. E11S uses ordered unique target IDs. The source identities needed by later clone attacks are outside the trial. Appending lightning changed neither the tether declaration nor fire. Both readers see the same collection.

The E11S selector found a cleanup. Each tether schedules a silent clear of **all** targets after 20 seconds. The first deadline removes a newer target too. The next deadline can still clear a target acquired after the first deadline. Keeping the expiry beside the receipt in one handler allows the player instructions to stay in order. The author still has to know that `preRun` sees receipt and `postRun` runs at delivery.

Changing Gravity from `3D70` to `3D72`, Betwixt Worlds from `4CFD` to `4CFE` and the tether lifetime from 20 to 19 seconds required one declaration each. The three corresponding tests failed with the original inputs and expectations. All passed after adjusting only those inputs and times. The checked-in examples retain the original values.

The trial passed for these slices with the frozen API. The examples leave one important question open. None requires a guide that explains the final answer before the tell and later revises it. Test that order separately before generalizing the result to branching strategies.

### Adversarial guide-order trial

Keep the same freeze and scoring. These four constructed guide fragments deliberately vary the order and lifetime of evidence. They are specifications for synthetic fights. No game data or live encounter parity is implied. Fix the following cases before authoring. Report every failed attempt alongside any successful composition using the frozen surface.

1. **Answer first.** On release, call the opposite of the stored side. The earlier left or right tell sets that side. Write the release decision before defining the tell. A replacement wins. An empty or repeated release reports missing evidence.
2. **Branch.** Remember a formation. A probe without a matching formation should permit retry. A confirmed safe result stays silent and spends it. A danger result calls it and spends it. Add the safe branch without changing the other two decisions. Test the next probe after each branch.
3. **Revision.** Preview a route. Keep an independent warning visible. A contradiction withdraws only the route and gives corrected advice. A repeated contradiction does nothing. A new preview can be corrected again. Check actual change IDs after delivery.
4. **Overlap.** For each clone, call whether I was targeted 100 ms after its first row. Two clones share name and cast ID. Start B 20 ms after A. Only B receives my row, 30 ms after A. Duplicates cannot move either deadline. Repeat with the roles reversed. Try the built-in target window first, then the existing instance binding. Record any required manual grouping or cleanup.

For each fragment, change one authored ID or deadline and rerun with original and adjusted expectations. Score order separately from output. An engine-order dependency, two owners for one policy, or copying a built-in lifetime counts against the design even if a local implementation produces the desired alerts. Do not extend the frozen API during this trial.

### Adversarial results

**The frozen design fails this synthetic trial.** See the [normal-play assessment](#reassessment-for-normal-play) for the production implications. All four [driver examples](../tests/rescript/content/ObservationBoundaries_test.res) can emit the requested advice. The revision case exposes an invalid declaration accepted by the type checker. The overlap case requires a second lifetime managed by the author. Keep the freeze in place for diagnosis.

| Guide fragment | Order                                                                                                  | Ownership and extension                                                                                                                  | Behavior                                                                                                                  |
| -------------- | ------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| Answer first   | Pass. `Opposite.release` accepts a tell table as an argument. Define the table next and apply it once. | One table owns both side IDs. The argument is a forward reference to data. No handler needs to run first at registration.                | The last tell wins and the next empty release reports missing evidence.                                                   |
| Branch         | Pass. `Formation` lists the tell, probes and outcomes together.                                        | Removing and restoring the safe variant, its ID and its branch left both danger decisions and the retry rule untouched.                  | A mismatch keeps the formation. A silent success and a warning each spend it.                                             |
| Revision       | Pass with the decision form. `Route` declares preview, independent warning and correction in order.    | A pre-existing static warning cannot simply acquire an ID. The decision form must be chosen before the later correction can refer to it. | The static form fails session initialization. Two owned decisions work. Only the preview ID is withdrawn, once per round. |
| Overlap        | The player steps remain in order. The author must also describe storage and cleanup.                   | Fail. `Clones` uses one key function but must maintain the keyed membership and its retirement separately from the keyed task.           | The ordinary window combines the clones. The instance binding with manual membership passes both rounds.                  |

#### Reproducing the boundaries

In `Route.rules`, substitute the following for the independent warning. It isolates the validation problem from the correction logic.

```rescript
source.cast("other", ["A302"], callout("stack", ~options={id: "formation"}))
```

The authoring type accepts this expression. Session creation rejects `encounterLogRules[1].alert.id` as an unrecognized key. Compare [callout options](../src/content/EncounterDefinition.res) with [the static and decision alert schemas](../src/engine/session/SessionCodecs.res). For the successful declaration, the driver observes the owned preview in `alertChanges`. Looking only at `alerts` misses the upsert. The test compares the actual emitted owner IDs with the removed IDs. It does not assert what a running overlay displays.

For the overlap case, replace `Clones.rule` with the following single-window declaration.

```rescript
let rule = Mechanic.onTargets(
  "clone",
  Casts({source: "Clone", abilityId: One("A401")}),
  ~afterFirstMs=100.0,
  ~suppressMs=500.0,
  (_, marked) => announce(marked == Some(true) ? "tether" : "clear"),
)
```

At 10 ms A marks someone else. At 30 ms B marks someone else, then marks me at 40 and 50 ms. At 110 ms A should say clear. The shared window says tether. This is outside the documented single-group contract of `onTargets`. The missing composition is per-source membership with the same lifetime as the per-source deadline. The [session](../src/engine/session/SessionRules.res) already keys tasks by instance. In the passing example `KeepPending` preserves each first deadline, but the author also inserts, reads and deletes entries in encounter state. Reversing the source IDs in the next round catches leftover membership.

Changing one ID in each declaration (A101, A205, A303, A401) caused exactly the four selected examples to fail. Updating only the corresponding test inputs restored all four. The checked-in traces use the original IDs. This check measures the cost of changing IDs. It cannot detect duplicated lifetime management.

### Order probes on registered content

Keep the production freeze. Separate three kinds of order in these follow-up probes. These cases have informed earlier design work and provide regression evidence only.

- **Declaration order.** In Marble Dragon's second rain, explain the first dodge before explaining how to count volleys. Compare the actual count and dodge declarations in both orders under the same initial state. Only registration changes. The first cross should still call east-southeast.
- **Event order.** In Geryon, provide the boulder route at the third launch's deadline, before or after the tick at that timestamp. In P11S, supply a personal color at the partner deadline in both orders. An event before delivery may contribute. A later event cannot rewrite delivered advice. Check whether an incomplete P11S assignment can retry.
- **Actor order.** Store one shape on Heshuala, replace the boss and store another shape. Deliver a late release from the old actor before the new actor releases. The new assignment should survive if the old packet is treated as stale. Check the hunt's actual root policy separately from this desired behavior.

### Findings from the order probes

The two same-time probes passed. The two other probes expose different limits. All times below are logical milliseconds in constructed input traces. The traces establish engine behavior. They do not establish which packet spacings or reorderings occur in live combat.

| Probe                                                                       | Input before delivery                                         | Input after delivery at the same timestamp                                                                             |
| --------------------------------------------------------------------------- | ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| [Geryon](../tests/rescript/encounters/DungeonTheSildihnSubterrane_test.res) | At 7700 the third launch sees the boulder route and warns.    | The third launch stays silent. The route update cannot replay it.                                                      |
| [P11S](../tests/rescript/encounters/RaidP11s_test.res)                      | At 700 the link sees the personal color and calls Light Near. | The decision reports missing evidence. Color alone does not restart the window. Another link at 1300 succeeds at 1800. |

These checks keep the timestamp constant and exchange the log and tick. A guide saying "by the deadline" leaves one question open. Has the decision already run? A separate lifetime choice determines whether the author can retry.

#### A counter with a different lifetime from its reader

[Marble Dragon](../src/content/encounters/07-dt/eureka/occult-crescent-south-horn/SouthMarbleRain.res) counts Blizzard volleys on receipt. A second rule captures that count during the second rain and reads the safe side at cast end. In an isolated driver starting at rain two with zero volleys, the declared order gave `global.dirESE` for a 1500 ms cross at 4000. Swapping only the count and dodge declarations gave no alert. The dodge captured zero before the counter advanced.

There is a timing consequence even in the original order. In the [registered encounter test](../tests/rescript/encounters/EurekaOccultCrescentSouthHornMarble_test.res), start rain one at 1000, rain two at 3700 and the new cross at 4000. Move the preceding cross from 3000 to 3001. At a gap of 1000 ms the new dodge calls east-southeast at 5500. At 999 ms it stays silent. Rain resets the count but the counter's suppression window survives. The dodge has a different admission condition, so it can run while counting is suppressed. Sharing one interval constant does not make the two windows identical.

A test-only composition put the increment in `Mechanic.at`'s `updateState`, alongside capture, with the existing second-rain condition. [Admission](../src/engine/session/RuleCallbacks.res) applies the update before capture. This produced the first dodge in isolation and across a 500 ms gap with a rain transition in between. It also stops counting outside rain two. No other reader of that counter was found. This demonstrates an existing composition for the tested decision. It does not prove equivalence for the entire fight.

#### What identifies a stale release?

In the [Heshuala probe](../tests/rescript/encounters/HuntHeshuala_test.res), actor A gains F89 at 100 and actor B gains F8A at 200. A loses F8B at 300, followed by B at 400. Vary only the evidence about A. The control omits A's release and always gives B's cardinal call.

| Evidence about A                       | Root after A's late release | B's call  |
| -------------------------------------- | --------------------------- | --------- |
| Death at 150 while A is still the root | B                           | Cardinals |
| Death at 250 after B became the root   | A                           | Missing   |
| Removal at 150 or 250                  | A                           | Missing   |
| No ending observed                     | A                           | Missing   |

[Actor admission](../src/engine/session/SessionActorLifecycle.res) records defeat for the current root. [Root binding](../src/engine/session/SessionLifecycle.res) excludes defeated IDs until return or reset. Removal and replacement do not prove defeat. The old release can therefore rebind A, which discards B's observation. B then rebinds with empty history. The failure happens before the shape reader can decide what to consume.

The desired stale-release behavior exceeds the documented guarantee for defeated roots. A blanket ban on any previously seen ID would also affect a legitimate return. A future design needs to distinguish events that can establish an owner from events that can only finish work for one. Keep this question separate from how the author orders the two shape declarations.

The suite retains the two same-time comparisons and the positive controls for the interval and defeat boundaries. The counterexamples above are reproduction instructions, not assertions requiring a future implementation to keep losing advice.

### Evidence and shared-event probes

Keep the same freeze. Use registered encounters and synthetic logs. The following stronger hypotheses are probes, not new gameplay requirements.

- In P6S, combine an unidentified sphere target with a known other player in both orders. Does the list distinguish unknown membership from confirmed absence? Replace the other player with self as a positive control.
- In P12S, submit conflicting victims for one execution index, then repeat either victim. Reverse the first two rows. Check whether the conflict survives until delivery and whether the next clean execution can still call a swap.
- In R2S, start a heart reminder and a spread window. A Beat cast also issues a raidwide warning. Compare the boss, another source and a duplicate Beat. Check both pending calls independently, then exercise recovery from an impact alone.
- In R12S first replication, send a personal mark and a contradictory pair of marks on someone else in either order. Compare an exact duplicate with a conflict. Check the immediate personal call and the delayed assignment separately, including which row starts the clock.

### Findings from evidence and shared events

The [P6S sphere](../tests/rescript/encounters/RaidP6s_test.res) and [P12S cleave](../tests/rescript/encounters/RaidP12s_test.res) probes both combine one identified player with a row carrying `E0000000` (no target). Reversing the rows preserves each result. The two encounters have different ways to establish absence.

| Evidence                            | P6S Dark Sphere                                                                                                                      | P12S Glaukopis                                                                                                                                                    |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| What closes the collection?         | 500 ms from the first cast row                                                                                                       | 100 ms from the second hit's execution                                                                                                                            |
| What proves completeness?           | No total is available. At least one identified player allows a membership decision.                                                  | A consistent target count and an identified victim for every index.                                                                                               |
| Another player plus a no-target row | Stack. With self instead, spread.                                                                                                    | Withhold the swap. The two-index list remains incomplete.                                                                                                         |
| What survives another row?          | [The collector](../src/content/MechanicInput.res) discards rows that add no player. The decision cannot see how many were discarded. | [The collector](../src/content/ActionTargets.res) retains an index conflict through duplicates of either victim. The next clean execution can still prove a swap. |

The stricter P6S hypothesis of withholding a stack failed in both orders. A no-target row could be incidental. The trace does not establish that an actual target was lost. The author cannot distinguish those histories through the membership result alone. The cactbot reference at `36b206c78` returns inside the first iteration of its Dark Spheres loop. Rangbot checks all identified targets. Keep the direct-hit and absence cases separate when comparing behavior.

#### One cast, three consequences

In [R2S](../tests/rescript/encounters/HoneySavageCalls_test.res), Beat 1 starts at 10 ms. A heart at 100 schedules a reminder at 17100. A personal spread marker at 200 schedules a warning at 300. Insert one event at 250 and inspect all three deliveries.

| Event                                                         | Raidwide | Spread    | Heart     |
| ------------------------------------------------------------- | -------- | --------- | --------- |
| Boss starts Beat 2                                            | Yes      | Cancelled | Cancelled |
| Boss repeats Beat 1                                           | Yes      | Kept      | Kept      |
| Beat 2 cast with a different name, same or different actor ID | No       | Cancelled | Cancelled |
| Beat 2 execution alone, boss or different actor               | No       | Cancelled | Cancelled |
| Unrelated cast from another actor                             | No       | Kept      | Kept      |

[The warning](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res) matches the boss name. [Beat progression](../src/content/encounters/07-dt/raids/r2s/R2sHearts.res) matches the ID and requires advancement. Both tasks cancel on an admitted transition. The hypothesis that every reader rejects a foreign source failed. The distinction between the cast filters also appears in cactbot's R2S Beat Tracker and second Beat warning. This does not show that another actor uses this ID in combat. An author changing the accepted sources must decide whether the change affects progression, advice or both.

#### A direct observation and a group conclusion

In [R12S first replication](../tests/rescript/encounters/RaidR12sReplicationOne_test.res), the first mark at 100 ms starts a single check at 1400. The player's fire mark gives immediate advice even when another player's marks have already conflicted. A duplicate dark mark on the peer leaves the check silent. Dark followed by fire on that peer produces an uncertain assignment and an insufficient-evidence diagnostic at 1400, regardless of whether the personal mark came first or last. Moving the conflicting mark to 1401 produces no second check through 2701.

[The model](../src/content/encounters/07-dt/raids/r12s/R12sReplicationOneModel.res) treats any conflicting player as grounds for uncertainty about the assignment. [The immediate call](../src/content/encounters/07-dt/raids/r12s/R12sFirstReplication.res) reports the observed personal mark. A guide can describe these in two sentences. The author needs to know which conclusion a contradiction invalidates and when it is still possible to revise it.

These tests characterize the frozen behavior. They make no claim that foreign Beat casts occur, that all unidentified rows hide a player, or that these policies should apply across encounters.

## Experiments worth running

These are proposals. None requires a new public method to begin testing.

| Experiment                        | Smallest useful trial                                                                                                                             | Evidence for adoption                                                                                                                                  |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Analyze bounded observations      | For Sally, enumerate the 41 abstract states and each possible next symbol. For P11S, vary the color arrival across the deadline and phase change. | The analysis detects a deliberately broken overflow or cancellation rule. Report unknown results for arbitrary callbacks the analysis cannot inspect.  |
| Derive partial advice             | Enumerate Urna's possible charges and compare movement and magnetism separately. Repeat with missing orientation evidence in Pilgrim's Traverse.  | Every emitted claim holds under the documented assumptions. Review any loss of useful advice against real traces.                                      |
| Combine simultaneous instructions | Represent region, range and formation separately for one mechanic with a known strategy. Try compatible, contradictory and sequential inputs.     | Compose only claims about the same player and time interval. Keep sequential instructions ordered, surface contradictions and verify localized speech. |

For each experiment, capture the current behavior through the normal driver first. Add a counterexample aimed at the proposed simplification. Compare the same inputs after the change, including what the next mechanic observes. Keep expected results independent of the implementation. [Development](development.md) describes the project checks.

The final review question is simple. **If a new encounter changes one game rule, how many independent places must its author understand and edit?** A useful abstraction reduces that burden while keeping the evidence, timing and exceptions readable.
