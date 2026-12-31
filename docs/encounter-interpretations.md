# When one observation supports different instructions

At `eeb07335` we asked what an author can safely share when a guide gives several answers for one cue. The first question to ask is **what does this event establish before I know who I am, what happened earlier or when I need to act?** Sometimes the answer is just “read the next step now.”

The [previous survey](encounter-knowledge.md) looked for separately maintained declarations. This survey also looks inside a single rule. Of 303 groups with different message bundles for the same rule and identical serialized event, **219 had just one rule explicitly registered for that primary key**. Another 76 had several and eight had no explicit registration for that key. A broad observer can still handle those events. A search for identical selectors alone would miss most of the variation.

## Three ways to read a direction

| Encounter and cue                 | Invariant                    | Context that changes the answer                                                                                                                                   |
| --------------------------------- | ---------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R12S Ravenous Reach, B49A / B49B  | The attack hits east / west. | In the door phase call the opposite side. In Curtain, take the hit with rot, avoid it without rot, and report the hit side with uncertainty if rot is unknown.    |
| Another Mount Rokkon, 85D8 / 85D9 | The bait is far / near.      | A tethered player goes near / far. A player without a tether baits far / near once both tethers are known. One observed tether on another player is insufficient. |
| P12N second wing, 82C1            | The first wing has resolved. | Read the second safe flank from the previously collected wing plan. The hit alone has no left or right answer.                                                    |

For R12S the useful shared name would be **hit side**. The door phase currently stores the safe side in `reach`. Replacing that value with the hit side without changing its consumers would reverse the call. For Rokkon the code already reads the bait distance once and chooses the player's job locally. For P12N adding an ID-to-direction table would encode a false relationship.

Source anchors in [the encounter tree](../src/content/encounters) are `R12sDoorboss.ravenousReachOne_postRun`, `R12sEncounter.ravenousReachTwo_postRun`, `RokkonShadow.nearFarEdge_postRun` and `P12nWings` second-wing. The normal suite captured the two R12S IDs with different action sequences. A separate handler check held each ID fixed while varying rot. The Rokkon suite showed a near call and silence for 85D8. The additional check exercised both jobs and incomplete evidence for both IDs.

## What else can change?

| Question the guide asks                        | Example and source                                                                        | What the author needs to preserve                                                                                                                                              |
| ---------------------------------------------- | ----------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Am I in the group?                             | P12S Ultima Blow, `P12sGaiaochos.warnBlow`, tether 0001                                   | Stretch if any collected target is me, otherwise block. The last row's target cannot stand in for the whole set.                                                               |
| What can I do?                                 | Pilgrim's Traverse 41–50, A37A, [Responses.controlResponse](../src/content/Responses.res) | Prefer interrupt when permitted and available, then stun if allowed, otherwise stay silent. The action depends on the player's capabilities.                                   |
| What does my color mean this pull?             | TOP 7B6F, `TopHelloWorld.latentDefectTower_postRun`                                       | Compare my rot color with the observed defamation color. The same red rot can mean defamation or stack. Missing calibration has its own diagnostic.                            |
| Which effect do I have when the warning fires? | Quantum Final Verse AC62, `QuantumVerseEncounter` sin-bearer                              | Gain and loss of 11D7 set local state. The delayed decision uses that state to say stay dark or get light. Moving the choice to cast receipt would freeze it too early.        |
| Which occurrence is this?                      | Skydeep Cenote 8F4F, `SkydeepCenoteEncounter.announceThunder`                             | Opening gives stack three, repeat gives stack five. With no known occurrence the generic stack call carries less detail.                                                       |
| What step is due?                              | P7S reminder marker, `P7sEncounter.markerReminder`                                        | The corrected marker advances a stored personal sequence or alternates bonds. An observed raw 00A6 is an example, not a universal marker ID. Both spread and stack occurred.   |
| What phase and role apply?                     | R12S B4AB, `R12sSlaughtershed`, and B4B3, `R12sFlesh`                                     | B4AB distinguishes tank from party. B4B3 identifies a beta tower hit. For the relevant beta player, fewer than five splits means middle and later splits mean out.             |
| Which frame of reference does the player want? | P12S 8331, `P12sClassical`                                                                | The second-round no-flip option changes the lookup column and calls the inverted final spot. Keep the stored spot and the displayed instruction distinct.                      |
| How urgent is the same instruction?            | R8S B7D, `R8sWolves.warnPop`                                                              | Short and long applications drive separate reminders. Both can say packElement. The first uses info, the second alarm on selected surge counts. Both check the player's group. |
| Do we know enough to be specific?              | Skydeep Cenote 8F80, `SkydeepCenoteEncounter` rolling-current                             | One candidate gives a safe cell. Otherwise advise avoiding the bubbles. These two messages do not establish two different mechanics.                                           |

A useful negative control is P7N marker 016C. Two registered handlers implement one collection window in `TankCleaveMarkers.rule`. The existing suite produced no log decisions for this encounter. Two extra driver scenarios confirmed the personal and avoid calls after 300 ms. Counting the two handlers as two independently authored interpretations would misattribute the work.

## Evidence and limits

[Coverage](encounter-interpretation-coverage.csv) lists all 201 definitions. [Candidate groups](encounter-interpretations.csv) contains 1,248 rows. Search by encounter and value, then read the witness and observed columns. A plus sign joins messages prepared together in one decision. A witness shows two alternatives from one rule. A question mark denotes a field absent at capture.

- The static pass enumerated 4,653 expanded log registrations from the compiler. It grouped declared primary values by encounter and event kind. Of 5,841 explicit groups, 635 had multiple rule IDs across 95 encounters. Source, flags, other fields, conditions and phase may keep those rules apart. Repeated IDs across unrelated fights were never joined.
- The dynamic pass instrumented the generated session code temporarily after alert preparation. All 5,089 encounter tests in 226 files passed. There were 26,222 decision applications across 196 encounters and 7,686 prepared alerts across 195. North Horn recorded state alone. P7N was checked separately. R7N, Arkveld, Arkveld Extreme and Zelenia had no log registrations. Timeline cues and final overlay delivery are outside this measurement.
- The primary field is usually abilityId, effectId or markerId. Tethers, extra casts, extra abilities and system messages use id. Map effects use location where available, actor controls command or param1, and spawns use the relevant NPC or tether field. A star means the event has no selected primary field. Actor instance IDs were not used as mechanic IDs. Observed keys may differ from static ones for broad selectors and multi-field matches.
- The table keeps all multiple-registration groups plus observed contrasts. It compares ordered, nonempty message-key bundles before looking at severity, values or silence. The first applicable category below wins. Scope is an encounter, event kind, primary field and value. One rule can contribute many keys. Coverage totals for shared registrations overlap contrast totals.

| Contrast               | Groups | Test                                                                                                            |
| ---------------------- | -----: | --------------------------------------------------------------------------------------------------------------- |
| same-payload           |    303 | Same rule ID, timer depth and full serialized event, including time and action sequence, different message keys |
| normalized             |     74 | Same test after dropping only time and actionSequence                                                           |
| other-payload-or-timer |    116 | One rule produced different messages across other payloads or timer depths                                      |
| other-rule             |     78 | Different messages only across rules in the group                                                               |
| severity               |      1 | Message keys stayed the same and severity varied                                                                |
| values                 |     89 | Keys and severity stayed the same and substitution values varied                                                |
| silence                |    278 | Some applied decisions prepared alerts and some did not                                                         |

The first four categories cover 571 groups in 135 encounters. The multiple-registration remainder uses single, none or unseen for one stable bundle, decisions with no alert, or no matching trace group. A silent state update, a timer and an evidence fallback can all create apparent variation. In particular the one severity row does not measure all severity changes in the repository.

For a narrower check, 22 temporary calls to compiled handlers verified the expected messages or diagnostics for Ravenous Reach (8), Rokkon (6), Ultima Blow (2), TOP towers (3) and Deep Thunder (3). The two P7N scenarios used the normal log driver. These checks are additional to the CSV baseline. No production behavior changed. Identical serialized events can have different state, player, settings, captured evidence or deadlines. A witness establishes output variation, not its cause. The examples above were checked against source. The remaining candidates have not each been assigned a causal explanation. No live logs were used.

## Design decision

Keep ordinary rules and the existing tables. Share the hit side or bait distance when that is the invariant. Keep player membership, strategy, deadlines and evidence checks beside the decision that uses them. When the event only advances an existing plan, name the plan and read the next step. The smallest follow-up worth testing is the R12S hit-side mapping with both phases, all three rot states and the stored safe-side contract checked together.

## Trial — where does naming the fact pay off?

Starting from `d5cf0ace`, we changed all four examples below and compared each with its original. The authoring check was whether a guide correction has one obvious edit site and whether a reader can still follow the assignment without tracing extra conversions. This is a source review, not a timed study with authors.

| Case                 | Trial                                                                                                | Decision                                                                                                                                                                         |
| -------------------- | ---------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R12S Ravenous Reach  | Both selectors use `Rules.reachHitSide.keys`. B49A hits east and B49B hits west.                     | Keep. One table owns the tell. Doorboss still stores the safe side for Act 1. Curtain still chooses the warning from rot evidence at the point of use.                           |
| Another Mount Rokkon | Name Near Edge and Far Edge once in `edgeDistance`. Put the two jobs for each cast on the same line. | Keep. A guide reader can look up the cast first, then check tether membership. The two-tether evidence check remains before the choice.                                          |
| P7S Inviolate        | Extract a function returning an optional pair of next state and optional effect.                     | Revert. No active plan and advancing past an empty slot differ. The existing branches already show when state advances without a call. The extra unpacking hid that distinction. |
| TOP Latent Defect    | Compute a Defamation or Stack tag, then translate the tag to a tower message.                        | Revert. The direct color comparison already expresses the entire decision. The tag had no other consumer.                                                                        |

A useful boundary emerged. A name earns its place when a reader can use it to answer a separate question such as “which side was hit?” or “which Edge was cast?”. A name for the final answer can duplicate the message choice.

Temporary comparisons covered 74 inputs before the trial, with all four changes and with the two retained changes. The serialized results matched, including state and diagnostics. R12S covered four door-phase cases with both tank and party Act 1 follow-ups and six Curtain cases. Rokkon covered ten combinations of cast and tether evidence. P7S covered 45 combinations of bonds, index and resolution progress. TOP covered nine personal and calibrated color pairs including missing evidence. The 4,653 expanded registrations matched with functions represented by placeholders. The final encounter suite passed 5,093 tests in 226 files, including four new Rokkon log-driver cases. These comparisons used synthetic inputs.
