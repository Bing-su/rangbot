# Encounter design

An author should be able to write the fight in the order a guide explains it. When one rule changes, the author should know which decision to edit. **Count the independent decisions the author must keep in agreement.** A short rule that depends on a distant reset or an undocumented callback order still costs two places to reason about.

Use the [authoring guide](content-authoring.md#writing-in-guide-order) for supported declarations, [theory](encounter-theory.md) for the reasoning and [experiments](encounter-experiments.md) for adoption status and counterexamples.

When choosing a collector, finish the sentence “I have enough evidence when …”. Two markers on one player complete R5S Deep Cut. R2S needs membership in a wave of distinct targets. The [reconstruction from plain rules](encounter-experiments.md#which-helpers-would-we-rebuild-from-plain-rules) shows how that distinction changes the code.

See the [proposed API and engine boundaries](encounter-api-proposal.md) for worked declarations, possible removals and the implementation sequence.

The [author choice audit](encounter-api-choices.md) compares cast syntax, target predicates, event tags and lifetime choices against the compiled encounters.

## Research conclusion

**Close the broad API exploration. Keep the current authoring surface as the default.** At `3ccb58a2` we recommend reopening only the specific changes in the [integration review](encounter-experiments.md#integration-review). The public API remains frozen pending that review. A new encounter can use the existing declarations without waiting for a redesign.

Consider the instruction “warn me about my marker”. In [R2S and P3S](encounter-api-growth.md#which-concepts-arrive-too-early-or-too-late) both authors want a personal call. R2S can ignore another player's puddle. P3S needs another player's first marker to interpret mine. Filtering at entry changes the second call from 3 to 1. That distinction is worth teaching at the first marker. The author can learn how the compiler resolves context records when a new input actually requires changing one.

### Decisions to keep

| Question while reading the guide | Default                                                                                                             | Evidence that would change the choice                                                                                                                                                   |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Can I say it in one line?        | Start with `boss.cast` or the matching event helper. Introduce a table when two rules need the same interpretation. | A second target or a different impact ID changes which events count. [Check the second event](encounter-api-growth.md#when-does-spelling-predict-behavior).                             |
| Who remembers this?              | Give one mechanic the typed facts and their reset. Each reader owns its consumption and suppression.                | An independent mechanic needs the same history. [Check both readers](encounter-theory.md#when-does-a-read-spend-the-assignment).                                                        |
| What must survive?               | Keep the game concept recognizable, including a complete assignment when the mechanic creates it as one unit.       | Removing a fact eliminates an independent update, and no future call distinguishes the histories. [Check the next call](encounter-theory.md#how-much-history-must-a-mechanic-remember). |
| When does it become true?        | Capture what the guide fixes now. Sample changing facts when deciding. Let the scheduler track pending work.        | A replacement, interruption or phase transition changes the instruction. [Check the clock and lifetime](encounter-theory.md#when-does-a-rule-read-its-inputs).                          |
| How much must I learn?           | Teach the next gameplay choice beside the example. Keep a typed signature when copying it.                          | A required input changes or a hidden default would change a valid call. [Check the first edit](content-authoring.md#what-do-i-need-to-learn-for-this-instruction).                      |

### Stop rule

Start with two ordinary sequences that need different calls. Change one sentence in the guide and identify the decisions that must move together. If a local edit preserves the other calls and leaves the next step readable, stop there. Reopen a shared contract when independent fights expose the same missing decision, or when a reproducible contract defect warrants a focused fix. Retain the counterexample as a test. Check a fresh fight before generalizing a new abstraction.

We judge these designs by the decisions an author must maintain. A line-count target alone cannot capture that cost. In [R12S Idyllic](encounter-experiments.md#which-parts-of-a-solved-plan-must-survive), shrinking eight assignments obscured the mechanic. In [R5S](encounter-api-growth.md#different-spellings-of-the-same-instruction), expanding a short reader exposed a conversion the author would otherwise never manage. Both favor the representation that keeps the next change local.

## Write one gameplay step at a time

1. **Start with the player's instruction.** Keep an ordinary call as direct as `boss.cast("collective-agony", ["8E79"], stack())`. If the next sentence changes the answer, expand that step. An answer-first guide may name the answer before explaining its inputs. The reader should never have to reconstruct callback registration order.
2. **Give each rule one owner.** Let the boss declaration recognize and interpret attacks. Share a mapping when several readers must agree on it. Let the mechanic own its evidence, transitions and reset. Share encounter state only when independent mechanics need the same history. The engine implements scheduling and cancellation. The author specifies which gameplay event starts or invalidates work.
3. **Name the decision time.** Which event starts the wait? Which values are fixed then? Which can change before delivery? Keep a simple delay when the original event determines the deadline. If the decision itself authorizes more work, keep that choice beside the decision. A silent first answer can still require a follow-up.
4. **Test the next step.** Select an input independently of the declaration. Check the call, its timing, silence where appropriate and what a later reader sees. Change one gameplay rule and check how many declarations must move together.

Before combining a collector and a warning, ask what the next silent input must still change. If suppressing a warning would also discard needed evidence, keep those policies separate. See [Assault, Circuit and Bubble Net](encounter-experiments.md#three-guide-steps-under-the-freeze).

Check whether an author can predict the effect of changing one sentence. In the [R2S preview edit](encounter-experiments.md#can-a-guide-author-predict-the-effect-of-an-edit), removing the rule named `store` silenced the preview and preserved both later calls. Name the operation for what it actually does. A cast table gives an attack meaning, a preview announces it and each reader remembers its own value.

When a later step first needs memory, write the example that distinguishes the two plausible rules. Try the same reader twice without replacing its assignment. Try a marker on another player and check the later call. The [staged guide edits](encounter-experiments.md#can-the-declaration-grow-as-the-guide-becomes-clearer) show why a correct first warning cannot settle either choice.

When silencing a call, decide whether the event still counts. In the [Flip comparison](encounter-experiments.md#who-remembers-a-fact-when-the-call-goes-silent), a deliberately silent Twist spends its assignment. Missing evidence leaves it available. For explicit state, preserve the write even when returning no alerts.

## Decide what to remember

**Keep the mechanic recognizable.** Prefer the representation an author would use to explain the mechanic. In [R12S Idyllic](encounter-experiments.md#which-parts-of-a-solved-plan-must-survive), one completed assignment gives each clone a direction, a player and an ability. The stack call selects the directions it needs. Keeping all three fields adds no independent update or reset. Before shrinking a record, name the decision the author can stop managing or the measured cost the change removes. An unused field alone is insufficient reason. The [state model survey](encounter-experiments.md#how-closely-does-state-follow-the-guide) shows how to check whether the next call reads the fact an author would expect.

| Question                                                 | Default                                                                     | Example                                                                         |
| -------------------------------------------------------- | --------------------------------------------------------------------------- | ------------------------------------------------------------------------------- |
| Can the world answer at the intended time?               | Read it then. Capture an earlier value only if the earlier instant matters. | A live effect and the effect used by a past attack answer different questions.  |
| What does the collector need before the answer is known? | Keep enough identity and order to recognize the next distinct observation.  | R12S Flesh counts distinct endpoint pairs even though the call uses an ordinal. |
| Can every later reader recover the answer?               | Derive it while the inputs are stable. Check every write and reset.         | Lala stops at six entries. Tetrapagos consumes its route after closing preview. |
| Can equal observations lead to different future advice?  | Keep the distinguishing fact, including a past choice, claim or delivery.   | A list of claimed waves can lose the order in which the player claimed them.    |
| Do two readers use the same observation differently?     | Share the observation and give each reader its own consumption rule.        | A reminder can repeat an assignment that an impact spends once.                 |

These examples include [experiments outside the baseline](encounter-experiments.md#state-and-delivery). Separate a change in ownership from a change in representation. Issuing the Idyllic announcement on the first insertion removes a flag even if the author keeps every spawn. Choosing to retain only the opening group is a second decision with its own tradeoffs.

## When to reconsider the API

Start with a playable sequence and the logs a working client normally emits. Give demonstrated recovery cases local handling. Label synthetic stress cases explicitly. A constructed failure can expose a hidden assumption without establishing a new gameplay requirement.

Prefer the existing declaration and the smallest local edit. Reopen the shared API when independent fights force authors to repeat the same decision or rely on engine internals. Show the competing edits, a counterexample and a fresh transfer case. Keep simple boss methods simple. Apply the [freeze criteria](encounter-experiments.md#freeze-and-sign-off) before treating the result as a new contract.
