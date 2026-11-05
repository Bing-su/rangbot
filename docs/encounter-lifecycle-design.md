# Encounter lifecycle and field triggers

Status: implemented and replay/browser verified, 2026-11-05. This replaces `collectBeforeStart` and `territoryTriggers`. See the [authoring guide](content-authoring.md) for the current runtime. Actual field-instance transfer and distance/HP observations remain live ACT acceptance gates.

## Domain constraints

The user supplied these requirements for the supported hunts:

| Constraint                                                                 | Design consequence                                                                                                                 |
| -------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| One particular hunt mark exists at most once in a field instance.          | One state per content definition and territory visit is sufficient. No collection of concurrent instances of the same mark.        |
| Different marks occupy separate spawn areas and cannot be fought together. | Do not build concurrent hunt-combat arbitration, nearest-mark selection or a spatial ownership graph.                              |
| A player can observe relevant mechanics without being in combat.           | Admit matching logs independently of player combat, target and party membership.                                                   |
| Several different marks have rules for the same field.                     | Region selection makes several definitions eligible; it does not activate all their mechanics. Matchers select the relevant rules. |
| Related cards/adds can supply evidence for a boss mechanic.                | Route those recognized events to that content definition's one state. They do not become independent encounters.                   |

The earlier simultaneous-two-Rrax example was an unverified hypothetical. It is removed from the requirements. A monster reappearing later, or the player changing field instances, requires state replacement rather than parallel instance support.

These hunt constraints are content facts, not restrictions on the common engine. One shared content state can describe multiple bosses, adds and overlapping mechanics. Multiple eligible definitions remain independent; the engine must not impose a single active enemy or a global combat lock.

## Generality requirements

| Content case                            | Common contract                                                                                                                         |
| --------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Raid with several bosses                | One encounter state may describe all participating actors. Actor identity does not define the encounter lifetime by default.            |
| Boss replacement or transformation      | Preserve shared state and encounter-owned tasks unless an explicit content reset occurs. Root changes are not a universal reset signal. |
| Dungeon trash or other repeated enemies | Private rule `instance(event)` can partition actor-specific tasks and state. One encounter state does not mean one participating actor. |
| Territory-wide observer                 | Run without a timeline or initialized shared encounter state, using territory-owned rule state and effects.                             |
| Multiple content definitions            | Route and attribute their effects independently, even though the supported hunt marks cannot be fought together.                        |
| Field hunt                              | No combat gate; apply the hunt's declared reset evidence and any explicitly selected root-lifetime policy.                              |

Keep `rootActor` optional and limited to content that deliberately declares a single persistent root. Never infer that policy from the presence of an enemy cast. Definitions with multiple bosses or root replacement omit it and use explicit KDL/reset evidence. Its disappearance/death/replacement behavior below applies only when that policy is declared.

## Decisions

| Concern              | Decision                                                                                                                                                                                              |
| -------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Trigger declarations | One ordered `triggers` array. Log rules default to `scope: "encounter"`; declare `"territory"` or `"phase"` for another lifetime.                                                                     |
| Region selection     | `zoneId` accepts one eligible region or a nonempty array. Different definitions may list the same region; SS content may list several regions.                                                        |
| Encounter state      | One lazily initialized state per definition in the current territory visit. No public subject keys, instance factory or multi-instance registry.                                                      |
| Shared state         | `initialState`, `context.state`, `updateState` and `postRun.state` replace the corresponding `Fight` names.                                                                                           |
| Rule state           | Rule-local data uses `localState`, `initialLocalState`, `preRun` and `postRun.localState`. The existing rule `instance(event)` only partitions private tasks/state where an actual mechanic needs it. |
| Timeline             | Optional. Starting its clock neither starts ordinary log admission nor clears observations collected earlier.                                                                                         |
| Removed settings     | `collectBeforeStart`, the proposed `runBeforeStart`, and `territoryTriggers`. No hunt-specific execution mode.                                                                                        |

An eligible definition does not need a timeline or a combat-start signal to process a matching log. A rule that requires a particular KDL phase uses the existing phase condition or phase scope.

## Authoring interface

These fields belong to `EncounterDefinition`; there is no alternate authoring SDK.

| Definition field   | Contract                                                                                                                                                                                                                                                          |
| ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `id`               | Stable content ID, unique across registrations. Preserve existing settings keys.                                                                                                                                                                                  |
| `zoneId`           | One canonical region ID or a nonempty array of IDs. Uniqueness applies within this list, not across definitions.                                                                                                                                                  |
| `initialState`     | Shared-state factory, required when a concrete state type is declared. Otherwise use an empty record. Initialize before the first matching encounter rule's conditions run.                                                                                       |
| `rootActor`        | Optional pure `(event: LogEvent) => string \| undefined`. Identifies a known primary actor solely for lifecycle checks; it does not choose an instance or associate arbitrary nearby actors. Evaluate on relevant content events and validate returned actor IDs. |
| `resetOn`          | Optional list using the existing typed log-matcher notation. A match closes this definition's current encounter state and work. It does not create a new state.                                                                                                   |
| `triggers`         | One ordered array of log rules, event groups and KDL cues. Rule IDs remain unique within the definition.                                                                                                                                                          |
| `timelineAudience` | Existing player/role presentation metadata. It does not select a mark or admit ordinary log rules.                                                                                                                                                                |

`rootActor` is optional because stateless rules and early evidence do not always identify a boss. A cast filtered as belonging to a particular mark can return `sourceId`; an effect explicitly filtered as being on that mark can return `targetId`; a matching NPC yell can return `npcId`. A personal effect or helper combatant must not be mistaken for the primary actor.

The first known root enriches state collected before it was observed. A changed root ID replaces the old generation: cancel its work, retract its outputs and initialize fresh state. Keep no parallel state for the former root. If no root is known, do not claim that an arbitrary death/removal ended this content; use explicit reset evidence and the surrounding territory/source lifecycle.

KDL and TOML remain sibling resources discovered by the registry. Neither a root actor nor a KDL file is mandatory for a stateless log rule. Messages and direction terms remain in TOML.

### State and scope

| Scope       | Lifetime                                                                                                                                               | Hook state                                              |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------- |
| `territory` | Definition plus territory visit. Survives an individual encounter reset; ends with source loss, territory replacement or player identity invalidation. | Rule-local `localState`; shared `state` is undefined.   |
| `encounter` | This definition's current observed encounter. Begins on a relevant event and ends on reset, known root death/loss or the surrounding lifecycle ending. | Shared `state` and rule-local `localState`.             |
| `phase`     | A KDL phase of the current encounter. An absent phase does not admit the rule.                                                                         | Shared `state` and phase-owned rule-local `localState`. |

Scope controls ownership, not the available output mechanisms. Territory rules may use alarms, queries and delays while remaining unable to access shared encounter state. Log rules and event groups default to encounter scope while explicit territory scope narrows shared state to undefined. Timeline cues inherit their actual KDL ownership and do not accept a contradictory scope override.

| Previous contract | Replacement                                                                                                                                                   |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `initialFight`    | Definition-level `initialState`.                                                                                                                              |
| `context.fight`   | Deeply immutable `context.state`.                                                                                                                             |
| `updateFight`     | `updateState`, returning a complete replacement.                                                                                                              |
| `postRun.fight`   | `postRun.state`; invalid for territory rules at both type and runtime validation.                                                                             |
| `task.policy`     | Preserve `once`/`replace`: collect receipt-stage evidence before keeping/replacing pending work. A completed task may be scheduled again.                     |
| `suppressMs`      | Accept an integer or receipt-context function. Store the suppression deadline computed from the accepted event rather than recomputing it from a later event. |

## DT rule examples and evidence

Sources were inspected in the cactbot checkout at `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`.

| Content                                                                                                                                           | Representation and required behavior                                                                                                                                                                                 |
| ------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [Rrax](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/hunts/yaktel.ts#L64)               | One definition/state. Casts `912C`/`912E` append left, `912D`/`912F` append right. `9132` reads the three collected directions and clears them. Missing directions produce an unknown outcome, not invented history. |
| [Heshuala](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/hunts/heritage_found.ts#L74)   | Buffs and casts update the same definition's stored direction; a later effect removal consumes it. The mark's filtered cast/effect events can establish the root actor.                                              |
| [Pkuucha](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/hunts/kozamauka.ts#L107)        | An ordinary encounter rule observes `9B75`, waits 1,200 ms and emits its localized follow-up. No player-combat prerequisite.                                                                                         |
| [Forecaster](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/hunts/living_memory.ts#L310) | Recognized NPC yells collect/revise the forecast and recognized casts read it. Definition identity already associates these rules; no public subject resolver is needed.                                             |
| [Mica](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/hunts/living_memory.ts#L450)       | Known card NPC IDs and valid coordinates are evidence for Mica's one content state. Card removal affects that evidence, not the boss lifetime. A recognized boss event may establish the root later.                 |
| [SS rank](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/data/07-dt/hunts/ss_rank.ts#L13)           | One definition lists the supported regions. Personal effects need no source-to-instance resolution; ordinary target filters remain. Delay and suppression may depend on observed effect duration.                    |

Definitions and their matchers associate observations by supported mechanics. They do not prove complete evidence: card coordinates, direction history, actor identity and freshness still need validation at the point of use. Do not add a generic ownership graph or spatial inference for these examples.

The cactbot [network-log path](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/popup-text.ts#L1089) matches triggers without a common player-combat gate. Preserve that behavior. Do not copy a global mutable state object or an automatic local-combat reset as a necessary implementation detail.

## Lifecycle rules

| Event                                                                        | Required behavior                                                                                                                                                        |
| ---------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Relevant log before player combat or KDL start                               | Initialize this definition's state if necessary and execute the rule.                                                                                                    |
| Initial cast/yell without an earlier add record                              | Admit it. Do not require prior spawn observation.                                                                                                                        |
| Player combat changes                                                        | Update world evidence. Do not automatically clear or suspend field rules.                                                                                                |
| KDL start                                                                    | Start/resynchronize the clock; preserve existing encounter observations.                                                                                                 |
| Phase closes                                                                 | Cancel phase-owned work without resetting encounter or territory state.                                                                                                  |
| KDL wipe or `resetOn`                                                        | Reset this definition's encounter and phase state, cancel its tasks/queries, retract its outputs, and increment its internal generation. Preserve territory-owned state. |
| Bound root is defeated                                                       | Reset this definition. Match the defeated target, not the actor that dealt a killing blow to a player.                                                                   |
| Bound root is removed or explicitly invalidated                              | End its observations and cancel pending work. Record loss, not inferred death.                                                                                           |
| Root ID changes after a later appearance                                     | Replace the old generation; do not retain two encounters.                                                                                                                |
| Helper/card is removed                                                       | Update evidence; do not reset the entire content unless a rule explicitly establishes that meaning.                                                                      |
| Source loss, field-instance/territory change or player identity invalidation | End affected owners. Same zone ID does not by itself prove continuity across a field-instance transfer.                                                                  |
| No events for a while                                                        | Do not invent a wipe, death or missing phase.                                                                                                                            |
| Partial or invalid evidence                                                  | Keep committed observations and report unavailable/invalid results. Do not synthesize mechanic facts.                                                                    |

Do not switch a global active mark merely because any broad matcher or `CombatantMemory` rule was considered. Each definition has one state and only its admitted rules update it. Eligibility for several definitions in a field is not simultaneous combat support.

Do not introduce a fixed radius, nearest-mark selection or player-target requirement. A rule that needs distance uses the existing freshness-checked queries. Large-field observation coverage and same-zone field-instance transfer signals still need verification against actual ACT input.

## Internal execution and outputs

| Responsibility     | Target                                                                                                                                                                                                                   |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Source input/world | Validate, order and observe input once in the outer session. Share immutable observations with eligible definitions.                                                                                                     |
| Earlier deadlines  | Preserve existing sparse-input ordering and previous-world snapshots. Exact-deadline cancellation remains open until a tick closes that instant.                                                                         |
| Definition state   | One state/optional timeline per eligible definition, allocated lazily. No subject-keyed map of concurrent encounters.                                                                                                    |
| Identity           | Source epoch + territory visit + definition ID + reset generation. Actor ID is lifecycle evidence, not another registry dimension.                                                                                       |
| Effects            | Keep rule/group identity, private rule partitions, local task keys and output IDs. Different content definitions cannot retract each other's alerts.                                                                     |
| Ordering           | Deterministic definition declaration order and rule order after source time/sequence. One content failure does not roll back another's committed result.                                                                 |
| Projection         | Retain originating content ID for translations, preferences and diagnostics. Do not resolve every field alert through one selected catalog.                                                                              |
| Host queries       | Allocate source-wide invocation numbers so separate definitions cannot collide. Preserve `sequence:invocation[:attempt]`, owner checks and late-reply rejection. Use the actual current region for nearest-name queries. |
| Retention          | Bound pending work and world evidence using existing engine safeguards. No new arbitrary gameplay timeout or active-mark eviction policy.                                                                                |

The input protocol and saved content IDs remain unchanged. Do not parse a separate log stream or mutate a separate world for every eligible definition.

## Implementation checkpoints

| Step                 | Changes                                                                                                                                | Acceptance                                                                                                                                 |
| -------------------- | -------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| E1. Authoring        | One array with encounter-default log-rule scopes, immutable encounter state, optional root lifecycle evidence and reset matchers.      | Contextual event/group inference; reject territory encounter access and nested mutation. No permanent alternate prototype SDK.             |
| E2. Region selection | `zoneId`; allow several definitions per region and one definition in several regions.                                                  | Different marks selected by their rules, SS reuse, empty registry and saved-setting preservation. No same-mark parallel-instance scenario. |
| E3. State lifetime   | Lazy state, optional KDL, explicit reset generations and known-root loss handling.                                                     | Out-of-combat execution, mid-mechanic join, late add, reset, reappearance, stale replies and same-zone field-instance transfer.            |
| E4. Existing content | Rename fight state, remove the pre-start flag and territory array, restore full territory effects, support duration-based suppression. | Existing complex-mechanic parity, Hallowed Ground evidence, cancellation, audience, measured waits and diagrams.                           |
| E5. DT examples      | Rrax, Heshuala, Pkuucha, Forecaster, SS and Mica with TOML catalogs and provenance.                                                    | Sequential visits to different marks; delayed field alerts; partial evidence; boss/helper distinction.                                     |
| E6. Integration      | Source-wide request correlation, content-attributed output/catalogs and replay parity.                                                 | Independent local IDs, owner-specific audio/retraction, deterministic ordering and settings preservation.                                  |

E1–E6 are implemented. Authoring type tests cover cast/status callbacks, groups, immutable state and territory access rejection. Lifecycle and regional-router replays cover pre-anchor observations, optional root loss/replacement, multi-boss continuity, scoped resets, disjoint query ownership and shared world observations. Representative DT content covers all six example mechanics; existing complex-mechanic reference comparisons remain in the suite. Browser tests cover separate catalogs and independent output clearing. Same-zone field-instance transfer needs an actual source signal: duplicate same-zone records preserve timelines and must not be treated as transfers.

Acceptance must also cover the non-hunt cases above: two bosses sharing state, an actor replacement that preserves an encounter, overlapping actor-partitioned tasks, and territory effects without KDL. Hunt replays alone cannot establish the common design's suitability.

Run project checks, content/type generation, relevant replays, browser overlay tests and web build. Run .NET/ACT checks when host code changes. Keep the existing distance/HP live-validation gate; this proposal does not authorize removing the old proximity path before that verification.

| Verification, 2026-11-05          | Result                                                                                                                             |
| --------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| Full unit suite                   | 1,099 tests passed, including scalar/array region normalization and invalid-region rejection.                                      |
| Browser suite                     | 50 tests passed for the lifecycle migration; 15 overlay/timeline tests rechecked after the default-scope and state-name follow-up. |
| Content/type checks and web build | Passed; build reports the existing large-chunk advisory.                                                                           |
| Host packet-trigger replay        | Passed; no C# changes in this migration.                                                                                           |
| Live ACT/FFXIV                    | Deferred: distance/HP, field observation coverage and same-zone instance-transfer signals require capture.                         |
