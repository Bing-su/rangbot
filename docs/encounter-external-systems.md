# What an encounter engine can learn from other event systems

This comparison follows the [event inventory](encounter-event-knowledge.md) and the [three callback experiments](encounter-callback-inputs.md). It proposes tests for an engine change. The examples describe design choices, not new public syntax. The baseline is Rangbot at `7329082a`. The external evidence comes from source, documentation and papers, without running the other engines.

## Three questions hidden in “what input does this rule need?”

1. **What occurred?** The producer knows whether a cast carries a cast time and whether a hit has a target.
2. **What must we remember?** A mechanic knows that two observations identify the same clone, that a lock belongs to the second round, or that an assignment has been used.
3. **What does this function read, and when?** A condition may need the target at receipt. A delayed decision may need the current player and the assignment remembered earlier.

A smaller answer to the third question does not imply a smaller answer to the second. The existing [theory of occurrences and facts](encounter-theory.md) explains why their lifetimes differ. The systems below suggest where to express each answer.

## How encounter authors work

| System and evidence                                                                                                                                                                                                 | Existing solution                                                                                                                                                                                                                      | Consequence for Rangbot                                                                                                                                                                                   |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [cactbot RaidbossGuide at the comparison revision](https://github.com/OverlayPlugin/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/docs/RaidbossGuide.md)                                                    | The condition gates preRun. The delay follows preRun and precedes the promise. Several callbacks use the same data, matches and output vocabulary. The guide recommends a later ability or damage event for a follow-up when possible. | Keep a predictable order and familiar context at the registration site. An observed impact is a better cause for an impact call than an estimated timer. A warning _before_ impact still needs a clock.   |
| [BigWigs BossPrototype, boss:Log](https://github.com/BigWigsMods/BigWigs/blob/master/Core/BossPrototype.lua#L1450-L1468)                                                                                            | Event, callback and one or more spell IDs are adjacent. The callback receives a keyed argument table. This registration path explicitly exits in modern mode, so the comparison concerns its legacy combat-log path.                   | Preserve the short boss method for a direct cast. A single wide argument table would lose the distinction between a target on a hit and an execution without a target.                                    |
| [WeakAuras watched triggers](https://github.com/WeakAuras/WeakAuras2/wiki/Custom-Triggers#watched-triggers) and [Trigger State Updater](<https://github.com/WeakAuras/WeakAuras2/wiki/Trigger-State-Updater-(TSU)>) | A trigger can observe the state table of another trigger keyed by clone ID. The updater can replace, update and remove individual entries. A clone here is a display instance.                                                         | A single collector can serve several decisions. Use game identities for storage. A display clone, a player and an in-game clone can all have different lifetimes. Avoid linking rules by trigger numbers. |

**R12S provides a counterexample to deriving a mechanic from its log schema.** In [collectTether](../src/content/encounters/07-dt/raids/r12s/R12sReplication.res#L160-L184), tether 0175 records a clone on the first pass and a lock on the second. In the latter case the boss identity affects whether direction is needed. The engine can supply a typed tether in both cases. Only the encounter can interpret the round. A registry keyed by event and ID alone would have to import encounter state to answer the question.

In [Replication One](../src/content/encounters/07-dt/raids/r12s/R12sReplicationOneModel.res#L25-L48), six marked players are evidence for an unmarked assignment only with a known party of eight. Filtering to the local player before collection would erase that evidence. A personal warning may still consume just the resulting assignment.

## What a typed consumer can ask for

[Bevy observers](https://docs.rs/bevy/latest/bevy/ecs/observer/struct.Observer.html) combine a typed triggering event with additional system parameters for world access. Observers for the same event have arbitrary relative order. We can borrow the independent inputs while retaining our own order. Running collection and decision as unrelated observers would require a new rule to decide which state the decision sees.

[Axum extractors](https://docs.rs/axum/latest/axum/extract/index.html) let each handler declare inputs separately. [State and FromRef](https://docs.rs/axum/latest/axum/extract/struct.State.html#substates) allow a component to depend on part of the application state. The single-use request body must be consumed last. This distinction matters here. Reading a target can be repeated. Spending an assignment or replacing a pending warning changes what the next rule sees. Keep those operations visible in the mechanic, outside ordinary input access.

[Ahn's executable specification of row polymorphism](https://arxiv.org/pdf/1707.07872) gives a precise model of a function requiring a named field while leaving the rest of the record open. [Real World OCaml on GADTs](https://dev.realworldocaml.org/gadts.html) illustrates a separate property, where choosing a constructor refines a type. The former explains a reusable target check. The latter explains why selecting a gain should establish the presence of duration. Neither establishes what the ReScript compiler can infer for this API.

The earlier unrestricted callback trial allowed unrelated inputs. A useful test for an implementation is whether a function requiring a target can be applied to **every** payload admitted by its registration. The author can already satisfy this by passing a field to an ordinary function. Compare any new engine mechanism with that baseline before adding extractors or type witnesses.

## Matching, memory and output

[A Second-Order Approach to Complex Event Recognition](https://arxiv.org/pdf/1712.01063) studies patterns over sets of event positions. Its projection operator permits an event to be required for a match while absent from the result. This is projection of matched events, distinct from selecting record fields. It explains why a collector may need evidence that a final call never prints. It does not prescribe keeping an entire history.

[Snowflake MATCH_RECOGNIZE](https://docs.snowflake.com/en/sql-reference/constructs/match_recognize) separates row classification, output measures, one versus all rows per match, and where matching resumes. Consider one attack with eight target rows. Producing one execution, preserving eight personal hits, and deciding when another attack begins are three decisions. Rangbot already uses source, ability and action sequence for execution identity. A one-row output limit or a time-based suppression interval alone cannot establish that identity.

[Amazon EventBridge input transformation](https://docs.aws.amazon.com/eventbridge/latest/userguide/eb-transform-target-input.html) lets a rule adapt the original event for its target through JSON paths and templates. [Zod object schemas](https://zod.dev/api#pick) can select a subset of a known shape directly. For Rangbot, prefer a schema reference for wire validation and a plain field read for gameplay. Adding string paths for each callback would repeat the lookup problem found in LogInput. A schema subset alone cannot compute the meaning of tether 0175 or express which world snapshot to use.

## Remembering time

[Apache Beam state and timers, section 11.3](https://beam.apache.org/documentation/programming-guide/#timers) associates a timer with a key and timer identity. Setting the same timer again replaces its timestamp. Event-time timers depend on watermarks, while processing-time timers follow the processing clock. Our local replay does not need distributed watermark policy. The transferable question is **which scheduled action does this observation replace?**

| Situation                                  | Preserve                                                 | Check at delivery                                                                               |
| ------------------------------------------ | -------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| Independent overlapping casts              | Each cast occurrence and its deadline                    | The intended cast still owns this warning                                                       |
| A reminder that explicitly follows refresh | The latest applicable deadline for this owner and effect | The relevant effect is still active if required by the mechanic                                 |
| A follow-up caused by removal              | The assignment needed after removal                      | The removal or subsequent action occurred. A blanket active-effect check would discard the call |

The event supplies duration. The mechanic decides replacement and cancellation. The scheduler executes the chosen deadline. A shared duration field cannot decide between these policies.

## Recommended experiment

Keep the current boss call and registration order as the control. First compare direct typed registration functions for cast and gain against the existing approach of extracting values in small gameplay functions. Try a shared internal representation only if these two implementations still copy the same binding decisions. Keep external method names stable during the comparison.

| Change to the encounter                                                           | What should change                                                                        | What must remain stable                               |
| --------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- | ----------------------------------------------------- |
| Add duration collection to a personal gain                                        | Collector and its stored fact                                                             | Existing recipient check and warning syntax           |
| Change a delayed call to consult world.player                                     | Decision and the time of that read                                                        | Captured event, registration and collection           |
| Add a second consumer of R12S clone information                                   | The second decision                                                                       | Tether decoding, round interpretation and collection  |
| Use execution where a target is required, or loss where expiry is required        | Compiler rejects the input at declaration                                                 | No runtime fallback or author-selected execution mode |
| Replay two hits of one action followed by a second action inside suppression time | Two executions before notification policy, with both original hits retained for the first | Group identity, order and personal hit access         |

Compare edited author declarations, repeated engine field lists, errors on invalid examples, and ordered traces of collection, delivery and cancellation. A registration count alone cannot catch a read at the wrong time. Reject a design that saves engine lines by making each author choose an extraction scheme, declare an event twice or separate a simple warning from its trigger.

The [callback comparison](encounter-callback-inputs.md#follow-up-at-3ba40150--direct-reads-versus-typed-projections) records the implementation and replay results.

The [ECS integration trial](encounter-ecs.md) tests position and R12S assignment queries against Map, Miniplex and bitECS in isolated builds.
