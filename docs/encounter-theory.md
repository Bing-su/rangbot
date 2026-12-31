# Reasoning about encounter triggers

An encounter author knows what a mechanic means. The engine sees a sequence of observations. The design problem is to turn those observations into useful advice while keeping each game rule in one place.

Consider two questions about the same status effect. **Is it active now?** **Has this attack already used it?** A status lookup can answer the first question. The second requires a record of the attack, even if the effect is still visible. Confusing these questions can make a perfectly accurate status lookup produce the wrong call.

Use the [research conclusion](encounter-design.md#research-conclusion) for current decisions and [content authoring](content-authoring.md#writing-in-guide-order) for supported syntax. The [experiment register](encounter-experiments.md) distinguishes integrated changes from trials. The [timeline contract](timeline-contract.md) governs predictions and recovery.

## From research to an encounter decision

A paper supplies a way to ask a question. The applicable gameplay assumptions and the behavior of the driver have to be established separately. The first column links to the original sources and worked explanations below.

| Research lens                                                                            | Question for the author                                                    | Repository evidence and limit                                                                                                                                                                                                                                                                                                                                         |
| ---------------------------------------------------------------------------------------- | -------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [Parnas and information hiding](#start-with-a-change-the-author-might-need-to-make)      | What must change together when a patch changes one attack?                 | [P5N and P8N](encounter-experiments.md#can-the-author-write-the-next-line-from-the-guide) show why one mapping can own the IDs while tests need independent evidence. Editing trials do not measure how quickly a newcomer learns.                                                                                                                                    |
| [TeSSLa, RTLola and reactive sampling](#when-does-a-rule-read-its-inputs)                | Which input schedules a decision and which supplies the latest value?      | [Darklit and Glaukopis](encounter-experiments.md#local-follow-up-under-the-freeze) remove ordering dependencies locally. [R4S](encounter-experiments.md#three-projection-trials) changes the answer by sampling identity later.                                                                                                                                       |
| [Snoop and parametric monitoring](#which-events-belong-together)                         | What identifies one occurrence, actor or pair?                             | [R12S chain links and DSR glows](encounter-experiments.md#follow-collection-state-to-the-decision) need distinct identities during collection even when only the count reaches the call.                                                                                                                                                                              |
| [Event Calculus](#when-does-a-fact-stop-being-useful)                                    | What starts, replaces or terminates a fact?                                | [Previous occurrences](encounter-experiments.md#does-seen-mean-a-previous-occurrence-completed) distinguish receipt from resolution. A timer expiring and an attack consuming a fact need not coincide.                                                                                                                                                               |
| [Functional dependencies](#can-one-field-replace-another)                                | In the sampled states, does the same input ever produce different answers? | [The pair screen](encounter-experiments.md#which-state-paths-determine-one-another) suggests Lala's closure rule. [Temporal Curtain](encounter-experiments.md#which-stored-facts-can-be-recovered-from-other-state) exposes a missing observation order.                                                                                                              |
| [State equivalence](#how-much-history-must-a-mechanic-remember)                          | Could a future input distinguish two histories after compression?          | [Idyllic](encounter-experiments.md#when-does-the-answer-first-become-known) needs only the first spawn group for ordering. The [complete assignment](encounter-experiments.md#which-parts-of-a-solved-plan-must-survive) serves a separate purpose. [Tyrant](encounter-experiments.md#three-projection-trials) illustrates a lost distinction in a constructed trace. |
| [Partial information and certain answers](#what-can-we-safely-say-from-incomplete-input) | Which claims hold in every plausible completion of the evidence?           | [Direct observation and group advice](encounter-experiments.md#a-direct-observation-and-a-group-conclusion) can justify different calls. [Normal play](encounter-experiments.md#reassessment-for-normal-play) determines which completions matter.                                                                                                                    |

## Start with a change the author might need to make

Suppose a patch gives a boss another cast ID for an existing attack. Ideally the author adds one entry to a mapping and an independent replay case. If the author also has to change a filter, a decoder and a cleanup rule, several places encode the same decision.

Parnas's [On the Criteria To Be Used in Decomposing Systems into Modules](https://john.cs.olemiss.edu/~hcc/csci658/notes/localcopy/Parnas_Criteria_Decomposing.pdf) suggests organizing modules around the design decisions they hide. Moseley and Marks's [Out of the Tar Pit](https://curtclifton.net/papers/MoseleyMarks06a.pdf) gives a related test for state. If a value can be derived from authoritative inputs, storing another copy creates a synchronization obligation.

In Rangbot, try the following questions in order.

| Question                                                      | Where to look                                                            | Example                                                                  |
| ------------------------------------------------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------ |
| Can a single event determine the call?                        | [Enemy methods and match tables](../src/content/EncounterDefinition.res) | Map a cast ID to its meaning once with `boss.casts(entries)`.            |
| Does the engine already know the answer at the required time? | [World queries](../src/engine/world/WorldState.res)                      | Read the player's current Force color.                                   |
| Do several events contribute to a decision with one lifetime? | [Mechanic inputs](../src/content/MechanicInput.resi)                     | Gather models until Sally executes them.                                 |
| Does one mechanic own all transitions and resets?             | [Typed mechanic state](content-authoring.md#state-owned-by-one-mechanic) | Track Ashen Eye from takeoff through two impacts.                        |
| Do separate mechanics need the same history?                  | Encounter state                                                          | Spend a train prediction while retaining the train's identity and speed. |
| Is the call a prediction about a future point in the fight?   | [Timeline](timeline-contract.md)                                         | Tie a cue to the owning step and its cancellation rules.                 |

A shared helper earns its place when a change to one rule updates all affected callers correctly. Try the converse too. If one caller can legitimately change without the others, leave that choice visible. Tests keep their own expected answers so a faulty mapping cannot rewrite its own evidence.

The [staged guide edits](encounter-experiments.md#can-the-declaration-grow-as-the-guide-becomes-clearer) expose a form of premature commitment. A first read of an assignment gives the same advice whether the reader will spend it or retain it. Even two correct calls can hide the distinction if a replacement arrives between them or they have independent readers. Repeat the same reader before any replacement. R2S and R5S require opposite answers. This is the authoring counterpart of [distinguishing histories](#how-much-history-must-a-mechanic-remember). Ask which next observation would reveal a mistaken interpretation before choosing a representation.

The [plain-rule reconstruction](encounter-experiments.md#which-helpers-would-we-rebuild-from-plain-rules) gives a practical test of information hiding. A collector can hide how it schedules a delayed read. The author still needs to see what counts as evidence. Deduplicating by player preserves membership in an R2S wave and can erase the second event that completes R5S Deep Cut. Sharing the log event type alone gives little reason to share the completion rule.

## Two authoring concepts

An enemy such as `boss` describes what to recognize. A `Mechanic` describes how long a fact matters and when to use it. A reusable input such as `Mechanic.latestExecution(stocks)` describes a value. It acquires memory when a mechanic installs it. This lets two mechanics read the same attack table with separate consumption rules.

In [Ihnuxokiy](../src/content/encounters/07-dt/hunts/ihnuxokiy/IhnuxokiyEncounter.res), each Smog deadline consumes the latest stock attack. A second timer can still fire and use a replacement. The [paired input test](../tests/rescript/content/Observation_test.res) exercises the same rule with a side and a color. After the first check consumes both, a new color alone leaves the second check incomplete.

The distinction matters for [R12S First Replication](../src/content/encounters/07-dt/raids/r12s/R12sFirstReplication.res). It has to retain actor identity and track whether a layout has already been resolved. Those transitions belong to its own state in `Mechanic.Timed.make`. Both forms install handlers in one mechanic instance and use the same scheduler.

## When does a rule read its inputs?

**Stream runtime verification** describes a monitor as a computation over timestamped input streams. [TeSSLa](https://arxiv.org/abs/1808.10717) treats sparse, asynchronous events as first-class inputs. [RTLola](https://rtlola.cispa.de/playground/tutorial/events-and-periods) distinguishes a stream's value type from its evaluation schedule, called its pacing. Rangbot uses this distinction to explain when a call runs. Its ReScript types do not prove that every input is available at that moment.

In [P11S Dark and Light](../src/content/encounters/06-ew/raids/p11s/P11sDarkLight.res), the first matching tether starts the timer. The player's color helps determine the answer. A color change alone cannot start the timer.

```rescript
let assignment = Mechanic.pair(myPair, colors(Mechanic.player))
let rule = Mechanic.on(myPair, ~afterFirstMs=500.0).read(assignment).oncePerPhase("dark-light-pair", ~phase, ~cancelOn=onPhaseChange, announceAssignment)
```

The following illustrative trace assumes an active phase and a known player. The times are relative to the first tether.

| Time   | Input              | Consequence                                                        |
| ------ | ------------------ | ------------------------------------------------------------------ |
| 0 ms   | Player linked to A | Schedule a decision at 500 ms.                                     |
| 120 ms | Player gains Light | Record Light.                                                      |
| 350 ms | Player linked to B | Replace the partner. Keep the original deadline.                   |
| 499 ms | Player gains Dark  | Replace Light with Dark.                                           |
| 500 ms | Decision runs      | Read B and Dark together. A successful call closes this phase key. |

If the color is missing at delivery, the rule retains its evidence. A later matching tether can start another attempt. A late color alone still cannot start one. A phase change can cancel the pending decision. See the [observation tests](../tests/rescript/content/Observation_test.res) and [P11S replays](../tests/rescript/encounters/RaidP11s_test.res).

Two other traditions help explain the API.

- [Functional Reactive Animation](https://www.cs.csustan.edu/~mmartin/teaching/CS4100S13/Lectures/p263-elliott.pdf) distinguishes discrete events from values that vary over time. Sampling a changing value when an event occurs is a useful model for an immediate call.
- [ReactiveX's comparison of CombineLatest and WithLatestFrom](https://reactivex.io/documentation/operators/combinelatest.html) explains why the choice of triggering input matters. Rangbot adds an explicit delay and lifetime. With a delay, the leading event schedules a read of the latest facts at delivery.

For a delayed mechanic, test a change between scheduling and delivery. If the answer must stay fixed, capture the relevant fact at admission. If the answer must follow later evidence, read it at delivery. [R2S Beeline and Twist](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res) read the assignment again at execution because it can change after the reminder.

## Does one gameplay event read as one step?

The [state model survey](encounter-experiments.md#how-closely-does-state-follow-the-guide) distinguishes the cost of remembering a fact from the cost of keeping a rule correct. Of 1,121 authored paths, 1,006 describe facts, progress or solutions. That count says little about how many decisions the author must coordinate. It counts a record once even if its elements describe eight assignments. It can also count one integer whose meaning depends on two declarations executing in the right order.

Apply [information hiding](#start-with-a-change-the-author-might-need-to-make) to the transition as well as the data. Ask the author to describe one change in the fight, then identify everything they would have to edit to preserve it. Four questions make this concrete.

1. **What exists?** In Idyllic, one assignment relates a clone, its owner, direction and ability. Keep the relation when one operation constructs it and one boundary retires it. Project the stack directions when making the call.
2. **What changed?** In Moonlight, a shadow takes its place in the sequence. If two rules must recognize exactly the same packet and the second assumes the first already ran, changing the packet match requires coordinating both rules.
3. **When was it true?** [Reactive sampling](#when-does-a-rule-read-its-inputs) distinguishes the slot fixed at execution from the facing learned later. Two shadows can be waiting for positions simultaneously. Reading the latest count on reply silently gives both the same slot.
4. **Who maintains the order?** A documented step within one rule can own the transition. Ordering two otherwise independent declarations puts that responsibility on the encounter author. Swap them while keeping the input fixed to expose the dependency. A surviving swap is inconclusive until a test observes the affected call.

For Moonlight, the [admission implementation](../src/engine/session/RuleCallbacks.res) evaluates the update before capture. A condition sees the incoming state. For a known sequence with three shadows, admit the fourth, advance to four and capture four. Testing the old count against “at most four” would also admit a fifth. Check the opening separately when the pull itself can establish order.

This reasoning has a limit. A dash can advance progress without scheduling any warning. A condition that admits only the second dash would prevent the first increment. Compare the simpler separate counter with any combined version on silent steps, scheduled work, cancellation and guide order. The [Moonlight trial](encounter-experiments.md#moonlight-exposes-a-hidden-ordering-rule) combined shadow numbering with acquisition in both difficulties and retained separate dash checks. A new Savage test exposed a dependency that the original suite missed.

The [same-input survey](encounter-experiments.md#which-rules-cooperate-on-one-input) separates three observations. Sharing an event establishes a possible relationship. Reading the state that another handler just wrote can determine admission, the deadline or a saved value. Depending on the same fact at delivery can leave admission completely unchanged. Test these moments separately. For example, hiding a tether update during R12S personal-lock admission leaves the scheduled work intact, while hiding the collected tether and clone at delivery would remove information needed by the call. Only the first intervention was measured.

### Can collection and action share an admission rule?

An observation can change what the player knows even when no warning is due. Write down what happens to the next observation while a warning is suppressed. In the [three guide-step trials](encounter-experiments.md#three-guide-steps-under-the-freeze), Bubble Net kept every deadline but changed the wait after collection. Assault stopped collecting when the third cast made the answer final. Circuit had to keep the actor list independent of the request cooldown.

The engine gives these choices different times. [Suppression and conditions](../src/engine/session/RuleCallbacks.res) can prevent an update. The computed delay sees the updated state. A [guard](../src/engine/session/RuleTransition.res) can stop delivery after the update has happened. Moving a condition between these points changes the history available to the next input. To test a proposed merge, check the state after a silent input, the work left pending and the next observable call.

The [58-pair follow-up](encounter-experiments.md#do-collection-evaluation-and-delivery-have-the-same-conditions) compares three separate choices. Accept a fact, start an evaluation, then decide whether to speak. A single rule can own all three while keeping different conditions for each. For Statice missiles, every link starts a check, two distinct targets end the wait and personal membership determines the call. For darts, the ordinary check must stay closed during Pinwheeling even though the target list still matters. An author can test this distinction by naming the next observation that would be lost if the warning condition also controlled collection.

Six of the ten pairs that ran together on every sampled input had different eligibility rules in source. Agreement on an observed history is weak evidence for combining rules. Look for a playable branch that separates them, such as another attack that advances the same count without requiring the same call. When the second rule produces only state, follow the later reader before drawing conclusions about silence.

The [three implementation trials](encounter-experiments.md#who-remembers-a-fact-when-the-call-goes-silent) distinguish history representation from the act of recording it. A pending Flip and a Flip indexed by attack count can answer the same next-attack question. Both lose progress if an optional warning returns early before committing the change. Moving the count update to receipt protects it from that edit. It also changes which ordinal the decision sees. A first silent attack followed by another attack before any new Flip exposes the difference.

## Which events belong together?

**Complex event processing** studies how primitive occurrences form composite events. [Snoop](https://www.sciencedirect.com/science/article/pii/0169023X9490006X) makes the choice of participating occurrences part of the specification. The same input can support several valid interpretations.

For the synthetic input `A₁ A₂ B₁ B₂`, let each B request a match with A.

| Policy                                     | Matches    |
| ------------------------------------------ | ---------- |
| Read the latest A and retain it            | A₂B₁, A₂B₂ |
| Overwrite on A and consume the latest on B | A₂B₁       |
| Queue A occurrences and consume in order   | A₁B₁, A₂B₂ |

These are examples of policies, not a list of Rangbot operators. [R5S Flip and Twist](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res) follows the second policy. The second Twist still gives partial advice with an unknown assignment. All variants share one consumer. Giving each variant a separate rule would let each spend the same Flip.

Identity is another independent decision. [Parametric monitoring](https://lmcs.episciences.org/710) studies how to split a trace by bindings such as object identities. In an encounter, ask which actor, pair, pull or phase owns an observation. Then ask whether two occurrences for the same actor count twice.

- [R5S Deep Cut](../tests/rescript/encounters/RaidR5s_test.res) counts two markers even when both name the same target.
- [Shinryu Earthshakers](../tests/rescript/encounters/TrialShinryuUn_test.res) waits for two distinct targets.
- [R8S Predation and Purge](../tests/rescript/encounters/RaidR8sPack_test.res) share marker ID `0017` and have different reset boundaries.

A generic “collect two” helper would still have to express all three choices. Keep the differences explicit until an abstraction makes them easier to see.

## When does a fact stop being useful?

In [Event Calculus](https://www.doc.ic.ac.uk/~mjs/teaching/KnowledgeRep491/version2016autumn/EvCalculus_491-2x1.pdf), a **fluent** is a property whose truth can change over time. Events can initiate or terminate it. Inertia lets a fact persist between relevant changes. [Incremental Event Calculus for Run-Time Reasoning](https://www.ijcai.org/proceedings/2023/793) applies this tradition to online recognition with delayed or revised inputs. Rangbot has specific validity checks and timers. It does not implement a general logic solver or retroactively revise spoken calls.

Separate the lifetime of a fact in the game from the lifetime of its use by a rule.

| Fact                                                                                                  | Becomes available                                               | Stops contributing                                                                                                                                                                  |
| ----------------------------------------------------------------------------------------------------- | --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [Sephirot Force](../src/content/encounters/06-ew/trials/sephirot-un/SephirotUnrealEncounter.res)      | The known player gains a matching effect                        | A newer application supersedes it, it is removed or expires, or the player or encounter scope changes.                                                                              |
| [Sally's model sequence](../src/content/encounters/07-dt/hunts/sally/SallyEncounter.res)              | A matching model cast arrives                                   | Every execution attempt spends the sequence, including an incomplete attempt.                                                                                                       |
| [P11S assignment](../src/content/encounters/06-ew/raids/p11s/P11sDarkLight.res)                       | Tethers and colors arrive in an enabled phase                   | Success closes the phase key. Missing evidence allows another attempt.                                                                                                              |
| [Doomtrain prediction](../src/content/encounters/07-dt/trials/doomtrain-ex/DoomtrainExtremeAdds.res)  | Position and speed support a direction at the prediction marker | Assignment spends the direction and personal cleave marker together. Train identity and speed remain available.                                                                     |
| [Zeromus Dark Beckons](../src/content/encounters/06-ew/trials/zeromus-ex/ZeromusExtremeEncounter.res) | A stack marker supplies the target                              | Even a silent decision spends the target and personal lightning flag. Buster identities survive until Dark Matter cleanup. Rend the Rift can invalidate the target during the wait. |

For mutually exclusive statuses, **select the latest application before checking whether it is active**. If Might is followed by Magic and Magic disappears, filtering for active effects first could resurrect Might. [StatusEffects](../src/engine/world/StatusEffects.res) and [the status tests](../tests/rescript/unit/StatusApplications_test.res) illustrate the distinction.

- `world.latestStatusApplication` can return a removal and spans encounter resets in the same territory.
- `world.currentPlayerEffect` requires a currently active application observed within both the player and encounter boundaries.
- `Mechanic.effectOn` remembers a gain or loss targeting the named enemy. [Heshuala](../src/content/encounters/07-dt/hunts/heshuala/HeshualaEncounter.res) maps each gain to a pair of messages. The preview rule consumes its observation immediately. The release rule uses `onEffectLoss` to read the latest gain when Charge is lost. The loss supplies the timing and carries no stored value. Only that rule needs to retain history between events, so the encounter declares no shared state.
- `Mechanic.personalEffect` remembers a matching gain targeting the player at gain time. Its use ends according to the rule's lifetime. It does not query current status validity.

Sharing an observation definition across rules gives each rule its own memory. If several readers must see one shared update, or one consumer must invalidate another reader's evidence, make that ownership explicit.

## Can one field replace another?

Huhtala, Kärkkäinen, Porkka and Toivonen's [TANE](https://dm-gatech.github.io/CS8803-Fall2018-DML-Papers/tane.pdf) studies discovery of functional dependencies in relations. Treat a snapshot as a row and a state path as a column. Group rows by X. If each group contains just one value of Y, the sample satisfies X → Y. The repository uses this single-source test. It does not implement the full TANE search.

Three different questions arise when applying this idea to code.

1. **Does it hold in the sample?** The [dependency inventory](encounter-state-dependencies.csv) tests both directions. Unique actor IDs, timestamps and sparse coverage can leave no repeated X to challenge the hypothesis. Constant targets are reported separately.
2. **Does the program preserve it?** In Lala, the initial list is empty. Each observation adds at most one distinct pair. Collection closes at six. These facts establish the guard by induction over accepted observations. In Tetrapagos, a later impact removes entries without reopening preview. The same length test loses its meaning after the first consumption.
3. **Can we remove the state without changing future calls?** In R4S, looking up a recipient needs the player's identity as well as the map. When identity arrives late, Spark can now issue a previously missing call. That is an explicit change in sampling time. A dependency between two columns alone cannot justify it.

For the remaining question, hold the future inputs fixed and compare the advice, including timing, silence and consumption. The [projection trials](encounter-experiments.md#three-projection-trials) use this test on concrete histories.

## How much history must a mechanic remember?

A useful test from [state equivalence and minimization](https://web.iitd.ac.in/~debanjan/ELL_318_Lecture8_StateMinimization_DBRevised.pdf) is to compare two histories by their possible futures. If every allowed continuation produces the same future outputs, the histories can share a state for that specification. One continuation with different outputs proves that the distinction matters.

For a real encounter, include time advances, resets and missing input in the continuations. Compare the output properties the contract exposes, including timing, cancellation, diagnostics and silence. Two rules that show the same text now may have different pending reminders.

The [R12S plan trials](encounter-experiments.md#which-parts-of-a-solved-plan-must-survive) separate three questions.

1. **When is the answer fixed?** The first complete plan can outlive the observations that produced it.
2. **What can a reader distinguish?** For the tested stack calls, keeping only the clockwise stack directions produced the same advice as reading all eight assignments. This result is relative to the chosen outputs.
3. **What should the author maintain?** The [information hiding test](#start-with-a-change-the-author-might-need-to-make) asks what would change if a new strategy needed a clone's owner. The complete assignment lets the author change the reader alone. Saving only stack directions would also require changing the stored result. Both representations have one completion rule and one lifetime.

Use state equivalence to test whether a reduction preserves behavior. Use the [design criteria](encounter-design.md#decide-what-to-remember) to decide whether the reduction helps an author.

### Worked example — Sally needs 41 states

Restrict the model to three model symbols (`Out`, `In`, `Cardinals`) and two finisher symbols (forward and reverse). Allow any order and repeated symbols. Start empty. A finisher reports the ordered triple if exactly three models arrived, otherwise it reports insufficient evidence. Either outcome clears the sequence. Ignore other actors, time, localization and the rest of the session.

| History since the last finisher | Number of distinct states |
| ------------------------------- | ------------------------: |
| Empty                           |                         1 |
| One symbol                      |                         3 |
| Two symbols                     |                         9 |
| Three symbols                   |                        27 |
| Four or more symbols            |                         1 |
| **Total**                       |                    **41** |

This is both an upper and a lower bound for that model.

1. Keeping the first three symbols and an overflow flag suffices. Once the sequence overflows, additional models cannot change the next outcome. All overflow histories can share a single state.
2. Take any two different model sequences of length at most three since the last finisher. Append enough identical symbols to bring the first history to length three, then a forward finisher. If their lengths differed, only the first produces a triple. If their lengths matched, the two triples differ.
3. The same continuation distinguishes any valid prefix from overflow. This also explains why an empty sequence and an overflow cannot share a state, even though an immediate finisher fails for both.

The [sequence collector](../src/content/MechanicInput.res) stores one extra entry to detect overflow. It can retain more concrete information than the abstract model needs. The proof concerns observable behavior of this small model, not the memory layout or minimality of the engine. The author specifies three meanings and a limit. The [Sally tests](../tests/rescript/encounters/HuntFieldHunts_test.res) exercise order, overflow and consumption.

A practical use of this test is to challenge a proposed state deletion. After a Doomtrain assignment, two histories with different train speeds can produce different directions on the next prediction. The same histories with different spent personal markers should agree. [The replay](../tests/rescript/encounters/TrialDoomtrainEx_test.res) checks that distinction.

## What can we safely say from incomplete input?

[Runtime Verification for Timed Event Streams with Partial Information](https://arxiv.org/abs/1907.07761) models gaps through sets of possible traces. Research on [certain answers](https://ijcai.org/proceedings/2015/609) studies which query results hold across possible completions of incomplete data. Both suggest a way to review callouts.

Fix the time, player, strategy and assumptions about missing input. List the plausible situations consistent with the observations. Break the advice in each situation into independent claims. A claim common to every situation is a candidate for an unconditional call.

For [Urna Variabilis](../src/content/encounters/07-dt/hunts/urna-variabilis/UrnaVariabilisEncounter.res), assume cast `98C5` is known and the missing charge could have either polarity.

| Possible charge | Movement | Magnetic interaction |
| --------------- | -------- | -------------------- |
| Positive        | Out      | Repel                |
| Negative        | Out      | Attract              |

“Out” survives both possibilities. The magnetic interaction does not. This explains why `Mechanic.optional(charge)` is useful. If the attack itself is unknown, this argument no longer establishes the movement.

An absence can have several meanings. In [Pilgrim's Traverse](../src/content/encounters/07-dt/deepdungeons/pilgrims-traverse-71-80/Traverse7180Encounter.res), an unobserved Shadow of Death currently selects the normal orientation. That preserves existing behavior. Its correctness under late entry depends on whether the relevant gain could have been missed. Establish that from logs or protocol guarantees before changing the fallback. A replay with a deliberately dropped gain tests the consequence of the assumption, not its truth in the game.

The current engine uses explicit fallbacks and `MissingEvidence`. It does not enumerate possible worlds. The [timeline ambiguity policy](timeline-contract.md) makes a related distinction. Conflicting control paths can suspend prediction while independent log reactions continue.

## Evolving the authoring API and engine

The following is a design direction. The [authoring guide](content-authoring.md) lists the interfaces available in this revision. Keep a simple warning as short as `boss.cast("raidwide", ["A723"], bigAoe())`. Introduce a named event when several uses need the same interpretation.

### Separate an occurrence from a fact

An **event definition** describes which occurrences count and how to interpret each one. A **fact** answers a question at a particular time. One definition can support several facts. For example, a Flip cast can produce an immediate announcement and also supply the latest assignment for Twist. A sequence of casts from the same source would answer a different question.

[R5S](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res) implements this split for cast starts. `boss.casts(entries)` binds the boss, normalized IDs and meanings once. Twist references `~latest=flip`, so Twist remembers each Flip independently of the preview. Twist reads the latest ID once. [The contract tests](../tests/rescript/content/Observation_test.res) exercise aliases, source filtering, consumption and independent memory.

There are three different kinds of sharing to consider.

| What can be shared?           | Required evidence                                                                                               |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------- |
| Definition and decoding table | The source, event kind, normalization and meanings agree.                                                       |
| Computation for one input     | Matching and decoding are pure, and the same input and matching context reach both readers.                     |
| Memory across inputs          | Readers share an owner and replacement boundary. Track consumption separately when each reader has its own use. |

### Make time explicit before adding lifetime syntax

Consider an attack observed at 0 ms, a charge change at 200 ms and a decision due at 500 ms. If the attack locks the charge at cast start, capture that value at receipt. If the player can still change the outcome, read the current charge at 500 ms. In both cases a position check might need the latest position. Delaying presentation of an already chosen message is a separate concern. It cannot turn an early choice into a fresh decision.

The [charge and marker tests](../tests/rescript/content/ObservationBoundaries_test.res) give this example two overlapping attacks. A later charge cannot fill a gap at an earlier cast. A marker arriving one millisecond before delivery can still change the answer. `Mechanic.at` registers both inputs in the same rule. Each attack keeps its own capture on the scheduler and reads the latest marker at its deadline. A successful decision and a missing marker both leave the replacement charge intact. Geryon uses the same operation with explicit encounter state because a new seal invalidates earlier launches. The choice between `State` and `Observed` determines who maintains the value. The choice between `capture` and `read` determines when to sample it. The tests exercise all four combinations of input sources.

A proposed “remember until attack” operation must say whether the attack can read the expiring value, whether failure spends it, and whether a delayed decision can erase a replacement received during the wait. Test the last case by issuing a second attack. A captured value from the first attack must never clear a newer assignment intended for the second. Keep the transition explicit in encounter state when these answers differ between facts.

A scheduled deadline and a later event can coincide in a replay. They have different failure modes. [R2S](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res) reads its assignment at `OnCast(AfterStart(1500.0))` and again at `OnImpact`. Missing the execution leaves only the reminder. Missing the start still permits the execution call. Neither reader consumes the other's evidence. [R4S](../tests/rescript/encounters/WickedThunderSavageElectrope_test.res) schedules both the initial and expiry reminders from a gain. A corrected duration replaces both pending deadlines, and removal invalidates them.

Sharing a definition leaves the identity of each reaction intact. [Assignment tests](../tests/rescript/content/Observation_test.res) exercise two independent uses of the same fact and cancellation of one reminder during a refresh. [Condenser](../tests/rescript/encounters/WickedThunderSavageElectrope_test.res) also shows why declaration order matters. When Witchgleam and the spread are due together, Witchgleam must run first. The two effect reactions can be defined together while keeping their original positions in the trigger list.

### Which past events can still change a future call?

Compare two histories by appending the same future inputs to each. If a future input can distinguish them through alerts, timing or diagnostics, keep the distinction in state. Include pending tasks in this comparison. A scheduled reminder can already hold everything it needs after the encounter forgets the original observation.

| Mechanic and replay tests                                                   | When the choice becomes fixed                         | What survives                                                                                                          |
| --------------------------------------------------------------------------- | ----------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| [Geryon](../tests/rescript/encounters/DungeonTheSildihnSubterrane_test.res) | Each launch fixes its index and seal.                 | Each deadline reads the latest route. A new seal invalidates warnings from the previous seal.                          |
| [Nechuciho](../tests/rescript/encounters/HuntUrqopacha_test.res)            | Impact selects the reminder and consumes the order.   | A new order replaces any older direction. Delivery leaves later orders alone.                                          |
| [Spit Tail](../tests/rescript/encounters/HuntShaaloani_test.res)            | A matching impact captures the second side.           | The next cast replaces the stored follow-up, even when its side is unknown. An admitted reminder retains its own copy. |
| [Ihnuxokiy](../tests/rescript/encounters/HuntFieldHunts_test.res)           | Each smog deadline reads and clears the latest stock. | A replacement just before the deadline affects that call. Stock received between deadlines belongs to the second call. |

Half Circuit illustrates why a common cast table can support different lifetimes. [Normal](../tests/rescript/encounters/TrialZoraalJa_test.res) spends the latest side at each deadline, just as [Quantum Lashings](../tests/rescript/encounters/FinalVerse_test.res) spends it immediately at the laser. Both use `Once`. In [Extreme](../tests/rescript/encounters/TrialZoraalJaEx_test.res), recovery can clear the side during the 300 ms wait and advance the phase. That transition belongs to the encounter. [Lala](../tests/rescript/encounters/DungeonAloaloIsland_test.res) also needs an explicit transition because each deadline clears the opening and the boss turn together while preserving the player's turn.

[Marble Dragon](../tests/rescript/encounters/EurekaOccultCrescentSouthHornMarble_test.res) locks the volley number at cast start and reads the safe side at cast end. Each scheduled `CastEnd` belongs to its original cast, including its coordinates. A shorter second cast can finish first. Geryon uses `AfterStart(6500.0)` because its warning has a fixed offset. Its counter and dodge rule share the cast table and suppression interval, but only the dodge rule requires the second rain. Keep those admission conditions separate.

For Nechuciho, once a new order arrives, both combo and impact prefer it. The older direction can be discarded immediately. The announcement flag still matters. A second combo without a fresh order reports an unknown direction and removes the old impact cue. This gives a concrete test for each piece of memory we keep.

The shared API can derive the set of possible impacts from a cast table when IDs coincide. Correlating an impact with a particular cast and deciding when to spend a fact remain encounter decisions. The three replays above would give different answers to a single automatic expiry policy.

### When does a read spend the assignment?

[R5S Flip](../src/content/encounters/07-dt/raids/r5s/R5sEncounter.res) and [R2S assignments](../src/content/encounters/07-dt/raids/r2s/R2sEncounter.res) both remember one cast. The difference becomes visible on a second attack.

| Input        | R5S Twist                   | R2S Beeline or Twist                                           |
| ------------ | --------------------------- | -------------------------------------------------------------- |
| Assignment   | Replace the previous value. | Replace the previous value.                                    |
| Attack cast  | Spend this reader’s turn.   | Schedule an independent reminder with this attack's direction. |
| Reminder due | No reminder.                | Read the latest value and keep it.                             |
| Impact       | No assignment read.         | Read again and keep it, even if the cast was missed.           |
| Reset        | Forget the assignment.      | Forget the assignment and cancel reminders.                    |

The [overlap replay](../tests/rescript/encounters/HoneySavageCalls_test.res) starts two Beelines and a Twist 100 ms apart. The first reminder sees spread. An assignment change then makes the other two see partners, with their original directions. Coalescing timers would drop a call. Remembering only the latest attack would change the earlier directions.

Each reader stores one ability ID. A completed `Once` decision clears that ID. A `Repeat` decision leaves it in place. Another matching cast writes its ID again, even if the meaning repeats. At delivery the scheduler supplies the original attack and the reader’s current memory, so an overlapping reminder cannot restore an older assignment.

The [mixed-reader test](../tests/rescript/content/Observation_test.res) combines two single-use readers and a repeatable impact with a preview. Each reader collects its own copy. In the R2S overlap replay two assignments produce four local writes instead of two shared writes. This costs one extra matcher for the second reader and removes the shared state entry, cross-rule lookup and per-reader record of spent sequence numbers. The number of writes grows linearly with the number of readers.

A visible instruction is poor evidence of a completed assignment. In the [fallback replay](../tests/rescript/content/Observation_test.res), the first read tells the player the side is unknown. The next read can still use the original left assignment. The converse also occurs when the player has no action to take and the assignment is spent silently. The [decision type audit](encounter-api-growth.md#which-decision-types-represent-different-gameplay) connects these observations to the reader's consumption policy. The message describes what the player hears. The policy determines which future histories remain distinguishable.

### What counts as a new assignment?

Try recording the collector's latest input sequence in each reader after a successful decision. Run a single-use reader and a repeatable reader against the same observation. After one update, both should answer. Without an update, only the repeatable reader should answer. The next input distinguishes four cases.

| Observation      | Next input                                | Can the collector sequence identify a fresh assignment?                |
| ---------------- | ----------------------------------------- | ---------------------------------------------------------------------- |
| Latest cast      | Same cast again                           | Yes. Even an identical direction can be assigned twice.                |
| Latest marker    | Same icon on a different actor            | Yes for a global marker. A personal marker would need a target filter. |
| Effect by target | Another player receives a matching effect | No. The collector advanced while my gain stayed the same.              |
| Bounded sequence | First step after a finisher               | No. Spending a read leaves the previous steps in memory.               |

The [boundary cases](../tests/rescript/content/Observation_test.res) distinguish **which event starts the clock**, **whose value is read**, and **when a batch closes**. In a party table another player's gain can start the clock. Selecting my row at delivery still returns my color. Use `personalEffect` when only my gains should start the clock. Comparing decoded colors would also lose a second gain of the same color.

For a sequence limited to two steps, let two finishers observe `L R`. The first closes its batch. After one more `R`, the second sees overflow and closes its own batch even though it cannot announce. A final `L` leaves `R L` for the first and `L` for the second. Sharing the declaration works because each `consume` owns its batch. A shared list with a single spent input number per reader cannot recover those boundaries.

Keep `Once` scoped to cast assignments. The marker case describes a possible extension if an encounter needs it. It does not expose a marker reader through `onEach`.

### Preserve semantics through compilation

[Mechanic inputs](../src/content/MechanicInput.res) register collectors and build event groups. [EncounterCompiler](../src/content/EncounterCompiler.res) lowers those groups to rules. [SessionRules](../src/engine/session/SessionRules.res) processes matching rules in order and can commit an immediate decision before the next rule runs. [RuleTransition](../src/engine/session/RuleTransition.res) handles competing tasks, including keeping the first deadline.

An observation can play a different role in each rule. `on` selects the leading input for that rule. Additional inputs and dependencies such as a partner lookup are sampled at delivery. Neither the order in which events arrive nor the number of times a source is referenced selects the leading input.

A pair can also be sampled by a different event. The [cast replay](../tests/rescript/content/ObservationBoundaries_test.res) captures a charge and marker together, then reads the same pair at delivery. Both reads share two collectors. A marker arriving after the cast cannot repair an incomplete capture.

The state type enters at the `State` or `Observed` boundary of `at`. Giving every observation the encounter state type leaves an unconstrained type variable in module-level values such as Sally's sequence. It also ties a reusable marker to its first state type. Keeping `pair` independent of state allows the same observation to be wrapped separately for each encounter.

The [partner replay](../tests/rescript/content/Observation_test.res) uses two 100 ms windows over the same inputs. A tether at 10 ms starts the first window. A color gain at 50 ms starts the second. At 110 ms the first rule sees the original partner's light color. A new tether at 120 ms changes whose color the second rule reads at 150 ms without moving its deadline.

Each rule registers its inputs once and installs the collectors before any separate reaction. A cast can supply its own input while previews retain their authored order. The same `latest` observation stores and decodes cast IDs in all three paths.

| Entry point | What starts a decision?                                  | What happens to incoming evidence?                                                           |
| ----------- | -------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| `on`        | The leading observation starts the window.               | Further observations can update the batch while the first deadline stays fixed.              |
| `at`        | Each admitted cast captures its inputs.                  | Group suppression also blocks updates to the observations.                                   |
| `onEach`    | Each admitted cast or impact schedules its own decision. | Collection continues during reader suppression and cannot cancel work waiting for an attack. |

In the [combined replay](../tests/rescript/content/ObservationBoundaries_test.res), a left assignment changes to right during suppression. The batch reader reports both in succession. At the same deadline the suppressed group still sees left and the independently collecting reader sees right. The [cancellation cases](../tests/rescript/content/Observation_test.res) also remove the preview and first reader and check the surviving deadline.

### What a completed decision means

A decision has two independent consequences. It can produce an alert or diagnostic, and it can change which evidence is available next. The window and assignment readers share the guidance contract in [Mechanic inputs](../src/content/MechanicInput.res). A captured cast can also return explicit encounter state changes.

| Rule                          | Show or Silent                         | MissingEvidence                                 |
| ----------------------------- | -------------------------------------- | ----------------------------------------------- |
| Sally, Heshuala release, Enuo | Close the current window               | Close it to avoid mixing attempts               |
| P11S Dark and Light           | Close the phase key                    | Keep evidence for another attempt in this phase |
| R5S Twist                     | Spend the current Flip for this reader | Leave the assignment available                  |
| R2S Beeline and Twist         | Keep the assignment                    | Keep the assignment                             |

A fallback alert counts as `Show`. For example, R5S still announces the known direction without a Flip. An independent attack gets a separate deadline. A collection window such as Enuo's first 100 ms intentionally keeps only its first deadline.

Two [reduced replay cases](../tests/rescript/content/ObservationBoundaries_test.res) exercise the limits of these abstractions. They model assumptions for the experiment, not verified encounter implementations.

- E12S Stock moves one pair of tethers into a saved batch. Cast reads the new batch and Release reads the saved batch. The fixture treats incomplete Stock as replacing the previous pair. An explicit transition makes both batches visible without retaining arbitrary history.
- O12S Archive All requires five distinct marked players including exactly one stack in the fixture. A duplicate cannot establish absence. Once the set is complete, a marked player finishes silently and an unmarked player receives the stack target. The completeness condition belongs to the mechanic.

Further experiments should compare replays before changing execution order.

1. Check what the declarations prove. Examples include duplicate normalized IDs, invalid bounds and missing references. Treat opaque ReScript callbacks as unknown. A delayed feedback loop can be legitimate even when an instantaneous dependency cycle would be ambiguous.
2. For a group of new declarative rules, try collecting all matches for one input before reading them. Test an input that matches both a collector and an immediate decision. Reverse their declaration order and compare the calls and the evidence left for the next input.
3. Keep existing sequential rules on their current path during the experiment. Require explicit tests for a deadline tied with a new input, a phase cancellation at that deadline, and a failed decision before changing scheduling or commit order.

### Keep uncertainty and presentation separate

Expose a concise world query when every missing case leads to the same advice. Retain the detailed evidence path when removal, expiration and a missing observation require different actions. Before increasing the number of queries, measure the cost on a long replay. The current latest-application lookup scans the observed effects.

For guidance, try deriving individual claims such as direction, range and formation before translating them. Keep the language-specific rendering in the catalogs. A successful trial must preserve sequential instructions, silent reminders and strategy-specific phrasing as well as the final movement. The author should be able to opt into this only where combining claims improves the call.

For proposed tests see the [research backlog](encounter-experiments.md#experiments-worth-running). Check the [register](encounter-experiments.md#how-to-read-the-results) before treating a proposal as implemented.

The [external systems comparison](encounter-external-systems.md) applies these distinctions to typed callbacks, multi-actor collection and timer replacement.
