# Reasoning about encounter triggers

An encounter author knows what a mechanic means. The engine sees a sequence of observations. The design problem is to turn those observations into useful advice while keeping each game rule in one place.

Consider two questions about the same status effect. **Is it active now?** **Has this attack already used it?** A status lookup can answer the first question. The second requires a record of the attack, even if the effect is still visible. Confusing these questions can make a perfectly accurate status lookup produce the wrong call.

This note connects the current implementation to research and ends with proposals for further experiments. The [authoring guide](content-authoring.md) defines the available API. The [timeline contract](timeline-contract.md) governs KDL predictions, synchronization and recovery.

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

## How much history must a mechanic remember?

A useful test from [state equivalence and minimization](https://web.iitd.ac.in/~debanjan/ELL_318_Lecture8_StateMinimization_DBRevised.pdf) is to compare two histories by their possible futures. If every allowed continuation produces the same future outputs, the histories can share a state for that specification. One continuation with different outputs proves that the distinction matters.

For a real encounter, include time advances, resets and missing input in the continuations. Compare the output properties the contract exposes, including timing, cancellation, diagnostics and silence. Two rules that show the same text now may have different pending reminders.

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

## Experiments worth running

These are proposals. None requires a new public method to begin testing.

| Experiment                        | Smallest useful trial                                                                                                                             | Evidence for adoption                                                                                                                                  |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Analyze bounded observations      | For Sally, enumerate the 41 abstract states and each possible next symbol. For P11S, vary the color arrival across the deadline and phase change. | The analysis detects a deliberately broken overflow or cancellation rule. Report unknown results for arbitrary callbacks the analysis cannot inspect.  |
| Derive partial advice             | Enumerate Urna's possible charges and compare movement and magnetism separately. Repeat with missing orientation evidence in Pilgrim's Traverse.  | Every emitted claim holds under the documented assumptions. Review any loss of useful advice against real traces.                                      |
| Combine simultaneous instructions | Represent region, range and formation separately for one mechanic with a known strategy. Try compatible, contradictory and sequential inputs.     | Compose only claims about the same player and time interval. Keep sequential instructions ordered, surface contradictions and verify localized speech. |

For each experiment, capture the current behavior through the normal driver first. Add a counterexample aimed at the proposed simplification. Compare the same inputs after the change, including what the next mechanic observes. Keep expected results independent of the implementation. [Development](development.md) describes the project checks.

The final review question is simple. **If a new encounter changes one game rule, how many independent places must its author understand and edit?** A useful abstraction reduces that burden while keeping the evidence, timing and exceptions readable.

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

## Writing in guide order

An author should be able to write the mechanic one sentence at a time, in the order a guide explains it. Guides sometimes give the answer first ("go opposite your partner"), then explain how to identify the partner. Others start with the tell. Preserve either order. The order of arrival of combat logs is a separate concern.

Start with a short list of player-facing instructions. Give each step one identifiable declaration or branch. Keep the steps together in the encounter. Place the ID table at the first mention of a tell. A named calculation can precede its inputs when the guide starts with the answer. Pass it the domain values it needs. For a forward reference, use a function parameter or a local binding. Moving a later gameplay step ahead of an earlier one to satisfy a registration dependency is a design failure. A list of comments above reordered handlers does not recover the order.

For example, write R2S as "remember partners or spread, dodge the first hit, recall the formation, move on impact". The same assignment table supplies the first cue and both reminders. The reminder and the impact have independent lifetimes. An author adding the reminder should insert it between the dodge and impact without revisiting the earlier collection. In P11S, describe the colors, then the partner link, then the assignment. The link starts the wait even if a guide lists color first or a log reports it last.

### Frozen authoring contract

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

When two rows fit, prefer the narrower declaration. For example, one delayed cast needs no message. A delayed cast that consults a replaceable stock needs a reader. A call followed by a separate cleanup can require two messages. An all-purpose record with optional capture, timers, state, cancellation and consumption would make every simple call carry choices that belong to other steps.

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
