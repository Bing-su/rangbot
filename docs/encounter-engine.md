# Encounter execution and state

An encounter describes what the player should know and when. The engine supplies the same clock, observations and delivery order to live play, replay and preview. Start with the [authoring guide](content-authoring.md) to write a fight. Use [design](encounter-design.md), [theory](encounter-theory.md) and [other event systems](encounter-external-systems.md) when deciding whether a new requirement needs a shared abstraction.

## One input through the engine

1. [SessionObservation](../src/engine/session/SessionObservation.res) updates the World. An attack can produce one row per target. A hit rule can inspect each target. An execution rule observes the action once, using source, ability and action sequence. See [action identity](../src/engine/log/ActionExecutions.res) and the [observation tests](../tests/rescript/encounters/SessionObservation_test.res).
2. [CombatSession](../src/engine/session/CombatSession.res) applies actor lifecycle and advances the timeline. A defeated actor can stop supplying signals while the clock continues. The session retains execution history so a later target row cannot repeat the action.
3. [PlannedRules](../src/engine/plan/PlannedRules.res) settles earlier deadlines against the previous frame, closes expired owners and visits the compiled handlers in declaration order. A handler sees changes committed earlier on the same input. A reset can invalidate pending work even if a new pull immediately starts in the same territory.
4. [SessionWork](../src/engine/session/SessionWork.res) handles pending decisions, cancellation and position replies. [RuleEffects](../src/engine/session/RuleEffects.res) prepares output changes. Due alerts are ordered by deadline, then author sequence and order. Keep equal-time inputs in their original order when debugging.

## Where a fact belongs

| Question                          | Owner                                         | Example                                                                |
| --------------------------------- | --------------------------------------------- | ---------------------------------------------------------------------- |
| What is true at this instant?     | [World](../src/engine/world/WorldState.res)   | The player's current job, position or active effect                    |
| What did this mechanic establish? | [Mechanic](../src/content/Mechanic.res)       | A formation that remains relevant after the effect disappears          |
| Which later read consumes it?     | The reader                                    | Flip supplies the next Twist. A second Twist can have no assignment    |
| What can still fire?              | The scheduled task and its owner              | A refresh replaces a reminder only when the rule specifies that policy |
| What should the player hear?      | The encounter decision and localized catalogs | A silent observation can still change the next call                    |

The [actor store](../src/engine/world/ActorStore.res) indexes observations by identity. It borrows the useful separation of data from processing found in ECS designs. A mechanic still owns the meaning of those observations. For example, an R12S clone can disappear while its assigned direction remains relevant. Storing the complete assignment keeps one update and one reset, even if the next call uses only one field.

[MechanicPlan](../src/engine/plan/MechanicPlan.res) compiles the scope, observation source and state owner once. [InstanceStore](../src/engine/plan/InstanceStore.res) retains the plan across resets and shares unchanged map nodes between snapshots. Seeking backwards can therefore resume from a retained frame without a later decision rewriting its local state. See [branch and deadline tests](../tests/rescript/encounters/SessionBranches_test.res).

## Warning priority

Keep Info, Alert and Alarm. Choose priority for the recipient at the time of delivery. An early formation preview can yield to another instruction, the movement call can take focus, and a final reminder for a specific player can take precedence over both. Preserve the shared response default when the fight gives no reason to change it. Check simultaneous calls, localized wording and speech separately.

## Verification

- [Registry coverage](../tests/rescript/encounters/RegistryCoverage_test.res) checks every registered territory against an independently authored gameplay or timeline expectation. [EngineReference](../tests/rescript/encounters/EngineReference_test.res) also checks ordered replay, repeatability and the [inventory](../tests/fixtures/engine-reference.tsv). Review expected outcomes before refreshing that inventory with `ENGINE_BASELINE=write bun run test --run EngineReference_test`.
- Follow [development setup](development.md) and run `bun run test --run`, `bun run test:browser` and `bun run test:host` for changes to shared execution. Include a wipe and a second pull. A passing comparison cannot detect a mistake shared by both paths.
- During migration, the previous executor and the current implementation agreed on 70,517 accepted Zeromus Extreme inputs and 37,992 R12S inputs. The first recording excluded 34,227 rows, including all action rows. The second excluded 266 gauge rows. Of 179 multi-target groups in R12S, 25 produced one execution observation each. None produced a duplicate. Those rows did not directly trigger a warning, so independent alert fixtures remain necessary.
- The release comparison found throughput and step latency within reference variation. Initializing 201 encounters cost about 6 ms more and the compiled stores retained about 0.68 MiB more. These are historical observations on one machine. When measuring another change, verify that direct and routed entry points use the intended build before timing either one.

For a live check follow the [Windows ACT instructions](windows-act-plugin.md). Confirm a mechanic, reset and second pull, including speech and any host requests. A working replay alone cannot establish plugin coexistence or support for a new client version.
