# Reliable combat assistance

Status: implementation in progress. The stage status below separates shipped behavior, remaining acceptance work and live-host validation. Design proposals in this document are not API promises. The [authoring contract](content-authoring.md), [timeline contract](timeline-contract.md) and [translation contract](translation-contract.md) remain authoritative for current behavior.

## Product goal

Rangbot should give the player the right actionable information at the right time, recover gracefully from incomplete observations, and remain understandable to the people writing encounters. A useful assistant preserves the player's attention as carefully as it preserves evidence.

Success is measured by correct, timely assistance in actual encounters. More triggers, stricter types, more passing tests and more architectural layers are insufficient measures on their own. Internal contracts may change before release when a coherent replacement improves this outcome. Preserve external protocol meanings, user data and unrelated behavior.

The initial scope is the migrated Dawntrail content: 24 normal/savage raids, Jeuno, Windurst and six hunt/FATE registrations. Summerford is a demonstration, and other unregistered encounters are future content. Completing this roadmap does not itself establish complete Dawntrail support.

## What source parity means

Cactbot is a behavioral reference, not an obligation to reproduce mistakes or unused state. Compare against the attributed revision in [content provenance](content-provenance.md), including active callbacks, timeline control, settings, displayed text and speech. Separate three questions:

1. Does the adaptation preserve the source's useful behavior on complete input?
2. Does it behave safely and usefully when observations are missing, late or contradictory?
3. Do the real host and supported game build supply the evidence that either implementation assumes?

| Difference                                                                         | Policy                                                           |
| ---------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| Actor IDs replace names for identity                                               | Keep; localization must not change identity                      |
| Source collector, coordinate or state-consumption bug corrected                    | Keep with an independent regression and a documented explanation |
| Missing position or role produces a general warning                                | Keep when the remaining instruction is independently justified   |
| Useful warning omitted because obtainable evidence was rejected or never requested | Improve evidence acquisition; silence alone is not success       |
| Different branch representation with equivalent predictions and warnings           | Accept; compare behavior rather than virtual timestamps          |
| Disabled source triggers, unused state and upstream TODOs omitted                  | Accept; distinguish new assistance from migration work           |
| English/Korean scope and encounter-specific terminology                            | Preserve; do not standardize away FFXI homage exceptions         |
| Hunt/FATE examples contain only selected mechanics                                 | Describe as partial support and complete separately              |

Cactbot `forcejump` performs a timed jump and retains the remaining synchronization window after it. It is not an unlimited out-of-window recovery mechanism. Compare actual windows, ownership and boundary behavior before attributing a loss to structured loops.

## Observations that motivate the redesign

These are baseline examples, not permanent requirements on the implementation.

| Baseline                                                                                                                                        | Consequence                                                                                                                | Relevant implementation                                                                                                                            |
| ----------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| Host position queries return a periodically collected snapshot; the host documents a 500 ms poll, while some R12S queries require age <= 100 ms | A healthy connection can still supply an unusable reply; a request timeout does not mean waiting for the next fresh sample | [Host snapshots](../dotnet/Rangbot.ActPlugin/GameInputSession.Snapshots.cs), [R12S meteor](../src/content/encounters/07-dt/raids/r12s/meteor.ts)   |
| Timeline recovery does not reconstruct trigger state                                                                                            | A correct forecast can coexist with an initial phase or counter                                                            | [R11S timeline](../src/content/encounters/07-dt/raids/r11s/timeline.kdl), [R11S triggers](../src/content/encounters/07-dt/raids/r11s/encounter.ts) |
| Recovery eligibility depends partly on whether a waiting step is structurally empty                                                             | Adding a row can affect recovery semantics                                                                                 | [Timeline progression contract](timeline-contract.md#progression-and-joins)                                                                        |
| Position age represents current location, historical facing and remembered placement                                                            | Authors choose unrelated time limits for facts with different lifetimes                                                    | [R1S leaps](../src/content/encounters/07-dt/raids/r1s/leaps.ts), [replica evidence](../src/content/encounters/07-dt/raids/replica-position.ts)     |
| Repeated mechanics capture counters and compare guards to reject old work                                                                       | Ownership rules are repeated in encounter code                                                                             | [R8S](../src/content/encounters/07-dt/raids/r8s/wolves.ts)                                                                                         |
| Windurst explicitly closes on an observed game-combat exit                                                                                      | A useful lifecycle policy exists, but must not be applied blindly to every encounter                                       | [Windurst timeline](../src/content/encounters/07-dt/alliance/windurst-third-walk/timeline.kdl)                                                     |

## 1. Separate observed progress from predicted time

Keep four concepts distinct:

| Concept            | Meaning                                           | May advance from elapsed time alone?                       |
| ------------------ | ------------------------------------------------- | ---------------------------------------------------------- |
| Encounter lifetime | The run whose work is currently owned             | Only under an explicitly authored lifecycle policy         |
| Observed progress  | A phase or milestone established by evidence      | No                                                         |
| Predicted schedule | Expected upcoming events and possible routes      | Yes                                                        |
| Mechanic execution | One invocation owning collection and delayed work | Only when the mechanic explicitly defines a timed boundary |

A timeline step can exist for schedule organization. It must not automatically become the trigger's observed phase. Conversely, triggers must remain usable when no timeline is synchronized.

Introduce a shared way to declare an observed progress transition once. Applying an accepted transition should consistently update its progress fact, align the associated timeline, close obsolete mechanic work, and apply only state changes justified by that observation. Validate the transition before committing dependent effects. Do not run old warnings while aligning the timeline.

This is a semantic requirement, not a finalized DSL. Preserve simple declarations such as `EncounterTrigger<State>` for ordinary reactions. First compare a small shared transition declaration with the existing separate handlers. Adopt a new abstraction only if it removes duplicated rules and makes recovery easier to reason about.

### Recovery is partial knowledge

Encounter-specific recovery facts, accepted differences and remaining history limits are maintained in the [acceptance inventory](combat-assistance-audit.md).

A late unique observation can establish a phase without establishing earlier personal assignments. Recovery must identify what became known, what remains unknown, and which later observation can restore normal guidance. It must never silently convert initial counters or absent debuffs into observed facts.

Use explicit unknown values where they affect decisions. Do not wrap every state field in a generic evidence type. R2S beat recovery is an existing example of restoring a fact directly from an action rather than replaying missing history.

Separate anchor intent:

- Synchronization adjusts an existing execution's clock.
- A progress transition moves from allowed observed progress to a new position.
- Recovery establishes a position when progress is unknown.

Prefer semantic eligibility over inspecting whether a step contains events. Preserve protection against ambiguous recurring IDs, duplicate re-entry and delivered-cue replay. Evaluate current `enter`, `from-phase` and `resume-at` capabilities before adding syntax. Do not add a general route-guessing engine merely to recover a few encounters.

## 2. Give evidence the right time and lifetime

| Question                                            | Required evidence                                  | Expiration                                                               |
| --------------------------------------------------- | -------------------------------------------------- | ------------------------------------------------------------------------ |
| Where is the player now?                            | A sufficiently recent position                     | Age, movement, invalidation or source loss                               |
| Which way did the actor face at the relevant cast?  | A sample in an authored interval around that event | Reject samples outside the interval, including newer but irrelevant ones |
| Where was this replica placed for this mechanic?    | A validated placement captured for that execution  | Mechanic-specific replacement or execution closure                       |
| Where did the player land after changing platforms? | A position sampled after the change                | Another platform change or execution closure                             |

Distinguish receiving a message from measuring a value. Preserve source sequence, measurement time and receipt time where available; do not invent measurement precision that the producer does not provide. Live input and replay must interpret these times identically.

Once a placement or assignment has been established, store the domain fact in the mechanic. Its validity is not necessarily the actor's continued presence. Actor-generation checks remain necessary for queries about that actor, but removing an actor must not erase an already justified future assignment.

### Evidence acquisition

The host should return a satisfying cached sample immediately. Otherwise it should obtain or await a suitable sample within a bounded deadline, coalescing compatible requests. Report unavailable, expired and cancelled requests explicitly. Bound request concurrency and history retention, and measure Windows scan cost before increasing polling frequency.

Requests need to express the fields and time bounds that matter to the consumer. A successful transport reply is not necessarily successful evidence acquisition. A fresh read also cannot reconstruct a past facing; evaluate a bounded observation history for historical queries before adding repeated polling.

Avoid distributing the same retry loop across all encounters. Existing `request`, `watch`, generation checks and cancellation are starting points. Replace overlapping contracts coherently instead of leaving multiple subtly different acquisition paths.

## 3. Own work by mechanic execution

The original proposal was an optional execution owner for recurring mechanics. The implemented approach instead uses accepted-trigger cancellation for pending work and existing keyed outputs for presentation. Do not add another owner abstraction merely to match the proposal. First identify a mechanic whose required lifetime cannot be expressed clearly with those contracts. Collection state, pending work and displayed advice can have different valid lifetimes; cancelling one must not implicitly discard the others.

Keep game-specific counting in content. An engine execution identifier must not stand in for a mechanic's actual wave or strategy. Simple stateless reactions require no execution declaration. Facts that legitimately span mechanics retain explicitly broader ownership.

The remaining encounter-authored raw `task.cancelOn` matchers in R3S Tag Team, R4N clone preview and R4S Twilight now reference their accepted reset/combo/Special trigger. Previously those cancellation matchers checked only the ability ID while the actual trigger also required the boss name. Unrelated sources could therefore cancel pending guidance without establishing the replacement mechanic. Regression cases preserve pending guidance for those rejected sources and retain cancellation for real starts, including localized boss names. All current encounter `task.cancelOn` declarations now use accepted triggers; raw-event cancellation remains available in the engine for independently justified boundaries. Actor-generation guards and actual game counters remain separate.

R8S demonstrates a limit of raw-event cancellation: its phase handler suppresses duplicate starts for one second, while raw `task.cancelOn` runs before rule admission. An unconditional start matcher would cancel valid work on suppressed duplicates. The accepted-trigger form preserves this distinction. R12S replication collection intentionally survives into reenactment; closing the collection phase must not discard the plan needed by later advice. A regression now crosses that boundary while the final 200 ms collection window is still pending and checks the next replay warning. Its paired wipe case verifies that neither the assignment nor pending work survives an encounter reset.

Test repeated starts, missing starts, duplicate observations, late replies, actor reuse, phase transitions and wipe. Establish which signals begin an execution rather than treating every matching packet as a new invocation.

## 4. Deliver useful guidance at its original time

Implementation progress in R12S:

| Mechanic     | Independent advice                                                                                          | Original display deadline         |
| ------------ | ----------------------------------------------------------------------------------------------------------- | --------------------------------- |
| Stone III    | Avoid Earth Tower at cast start                                                                             | Cast end; also bounds acquisition |
| Doom         | Cleanse targets after the existing 100 ms collection window; avoid the earth tower unless Pyretic           | 3 seconds after intended delivery |
| Missing Doom | Avoid Earth Tower after the existing 500 ms wait                                                            | 3 seconds after intended delivery |
| Curtain Call | Avoid blobs on chain release for the north/south strategy; retain known safe spots for the default strategy | 3 seconds after release           |

Keep independently justified advice available while optional detail is pending. For example, display “Knockback, then towers” at the intended time and refine the same output to an observed side when evidence arrives. Existing owned output updates can support this; do not build a second notification system.

R11S Fire Breath and tether-puddle warnings now skip player-position acquisition when the Meteorain pattern is unknown; tether-puddle guidance also skips it when the tether destination is unknown. Coordinates alone cannot complete either decision in those states. The existing generic instruction is delivered immediately for six seconds instead of waiting up to one second for an unusable lookup. Known-pattern/destination cases retain directional acquisition. Synthetic tests cover both missing prerequisites, known directional cases and source loss during an actual pending query. Unlike the source's unconditional lookup, this path does not wait for unrelated missing mechanic history to arrive during acquisition; it does not infer a pattern or refine the already delivered fallback later.

Separate the intended delivery time, latest useful refinement time and expiry. Query latency must not silently extend an instruction past its mechanic. A later sample that describes a changed situation cannot retroactively justify the earlier instruction.

Default refinements to silent display updates. Additional speech must earn the interruption by changing a useful action before its deadline. Retract invalid guidance when its owner closes. If direction is the entire instruction and cannot be established, omit it rather than filling the silence with a vague command.

Presentation policy should live at the output boundary: preserve source severity, duration and speech semantics, and distinguish raw display-only alerts from normal callouts. The six hunt/FATE registrations now declare speech for active source callouts while preserving intentional display-only previews. A shared response should make the common choice obvious without removing deliberate display-only or audio-only behavior.

## 5. Make lifecycle policy explicit

Player combat exit, boss defeat, mechanic completion and lost input are different events. Centralize their cleanup machinery while allowing content to choose the applicable policy.

- Confirmed combat transitions can close runs for encounters where that policy is validated.
- Alliance bosses can own separate runs within one territory.
- Field encounters may be better governed by the tracked actor's lifetime.
- The first snapshot and a restored snapshot after unavailable input do not prove a transition.
- Source loss invalidates affected work without fabricating a kill or a wipe.

Define same-input ordering for lifecycle, accepted progress, state collection, synchronization and scheduled output. Preserve deterministic replay and current precedence unless a reviewed contract change requires otherwise. Do not globally add `finish` to all content as a substitute for deciding these semantics.

## 6. Verify assistance independently

Retain focused domain unit tests and engine contract tests. Add a comparison path that feeds equivalent observations into Rangbot and the attributed cactbot implementation. Prefer adapting the source runtime over reimplementing its semantics in a test helper. Prototype the adapter on a small encounter before committing to a large harness.

Compare consumer-visible traces: target, actionable instruction, delivery time, expiry, display, speech and upcoming predictions. Normalize virtual timeline coordinates only where their meaning is understood. Keep explicit expectations for accepted differences; do not create blanket exclusions or snapshots automatically derived from Rangbot output.

Use captured query results for reproducible replay, including unavailable and stale replies. FFLogs projections can validate mechanics and forecasts they actually contain, but do not substitute for ACT receipt order, native memory fields or host-query timing.

| Input variation                      | Required property                                                              |
| ------------------------------------ | ------------------------------------------------------------------------------ |
| Complete normal observations         | Preserve useful source behavior and original warning timing                    |
| Start midway through a fight         | Recover only established progress; eventually regain supported guidance        |
| Remove one prerequisite              | Keep independent advice; do not invent the missing assignment                  |
| Duplicate an observation             | Do not duplicate assignments or advance a wave unless repetition is meaningful |
| Reorder independent observations     | Preserve the result; do not reorder events whose order carries meaning         |
| Delay or invalidate a query reply    | Reject wrong-owner evidence and respect the useful deadline                    |
| Wipe, replace an actor or lose input | No stale instruction survives its owner                                        |
| Select another strategy or language  | Preserve timing, targeting, meaning and parameter completeness                 |

A suppressed warning is observable behavior. Tests must include unjustified silence as well as wrong output. Avoid replacing independent expectations with a universal helper that reproduces the solver's logic.

## Additional opportunities

These are candidates, not prerequisites for the core migration. Each needs evidence that it helps players or authors before its scope expands.

### Explain missing assistance

Provide an opt-in diagnostic trace answering why a warning fired, was withheld, expired or was cancelled. Record the owning mechanic, relevant evidence times and rejection reason. Reuse existing rule traces and execution records. Keep raw implementation details out of normal combat UI and avoid repeated spoken failure messages.

This trace should help produce a small reproducible local replay with explicit export controls. Keep original names and identifiers for local diagnosis, and explain that recordings contain private information before export. Sharing transformation and its dedicated game-name datasets have been removed in favor of raw recording. Do not silently upload combat data or require telemetry to use the assistant.

### Show support honestly

Distinguish implemented content, synthetic verification, recorded-log verification and live host verification by mechanic or capability when necessary. “R12S supported” should not imply every strategy, region, packet field and late branch has been exercised.

Expose an actionable readiness summary before combat when required capabilities are unavailable. Build it from current decoder and input capability information, without claiming that one successful query proves all native fields work. Avoid adding a per-trigger manifest that duplicates requirements already derivable from declarations.

### Preserve attention

Explore semantic grouping of simultaneous warnings and a speech queue that prioritizes actionable deadlines. Preserve independent instructions; do not merge merely because messages share a timestamp or translated text. Measure obsolete, repeated and late speech before changing priority behavior.

Offer useful visual alternatives for speech and avoid color-only distinctions. The same evidence should drive text, spoken output and any arena diagram. A diagram must not imply a more precise safe location than the evidence supports.

### Make practice reproducible

Reuse live/replay parity for offline encounter practice, strategy previews and bug reproduction. Begin with existing scenario drivers and replay inputs rather than a separate combat simulator. Label synthetic practice clearly. Strategy selection must remain explicit; the assistant should not silently switch a party's chosen strategy because another is easier to predict.

### Track patch drift at boundaries

When source content or a game build changes, compare the consumed fields, active trigger behavior and selected recordings. Identify affected mechanics instead of invalidating or approving an entire encounter from a version number. Keep external source access and updates separate from runtime combat logic.

## Staged implementation

Record a baseline for each stage before changing it. Preserve user work and update affected content, callers, schemas, tests and contracts together. A stage is complete only when its consumer-visible acceptance checks pass and remaining real-world limits are stated.

| Stage                                    | Scope and representative cases                                                                                                        | Completion criteria                                                                                                                                                      |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 0. Establish comparison evidence         | R8N facing, Windurst platform changes, R11S recovery, selected R12S assignments                                                       | Independent normal and degraded-input expectations; measurement points for timing and omissions                                                                          |
| 1. Repair acquisition semantics          | Host snapshots, query protocol, engine continuations; R8N, Windurst and R12S 100 ms requests                                          | Satisfying cache is immediate; unsuitable cache does not prematurely terminate acquisition; bounded fresh sampling; cancellation and replay agree; Windows cost measured |
| 2. Share observed progress and lifecycle | R11S recovery, R12S phase changes, Jeuno/Windurst boss boundaries                                                                     | Forecast and justified trigger state recover together; old work closes; missing personal history remains unknown; first snapshots remain harmless                        |
| 3. Introduce optional mechanic ownership | R8N Moonlight, then R12S replication                                                                                                  | Successive invocations stay isolated; redundant ownership counters/guards can be removed without hiding game rules                                                       |
| 4. Refine output from partial evidence   | Windurst platforms and representative positional callouts                                                                             | Known advice remains on time; valid detail updates one output; no expired refinement or unnecessary repeated speech                                                      |
| 5. Migrate remaining content             | All registered raids and alliance bosses; R1N legacy cache/start behavior                                                             | Source behavior and accepted differences are accounted for; fresh-start and cut-start tests include subsequent trigger output                                            |
| 6. Complete partial support              | All six registrations now implement their active source warnings; synthetic coverage and representative SS source-runtime parity pass | English/Korean display and speech covered; Rrax step-call and SS minion upstream TODOs remain separate; live ACT and actual audio remain unverified                      |
| 7. Expand player-facing tools            | Diagnostics, readiness, practice and attention improvements                                                                           | Demonstrated usefulness using existing engine paths, with accessible presentation and controlled data export                                                             |

Stages 1–3 may inform each other's contract design, but each should remain reviewable. Avoid migrating every encounter to an unproven API. Use the representative cases to refine the design, then replace the old internal path rather than maintaining indefinite compatibility layers.

### Current acceptance status

Implementation evidence below is synthetic unless explicitly stated otherwise. A representative regression is not evidence that every mechanic or live input path has been audited. The statuses apply to the acceptance criteria above, not to the mere presence of an API.

| Stage | Current repository evidence                                                                                                                                                                                                                                     | Remaining acceptance work                                                                                                                                                                                                                                                                                                                                    |
| ----- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 0     | Attributed source-runtime comparisons exercise representative normal/degraded English/Korean behavior; the 32-entry source inventory records accepted differences.                                                                                              | This is representative synthetic comparison, not universal upstream runtime or live forecast parity. Expand only for a concrete unresolved behavior.                                                                                                                                                                                                         |
| 1     | Freshness, required fields, sample lower bounds, shared scans and bounded continuations are implemented and covered by engine and host checks.                                                                                                                  | Measure scan duration and concurrent request latency on Windows; establish whether short evidence windows are attainable on the supported game build.                                                                                                                                                                                                        |
| 2     | The encounter inventory closes forecast/progress recovery, subsequent guidance and lifecycle checks for all scoped encounters; missing personal history remains explicitly limited.                                                                             | Live packet availability and ordering remain unverified. A recovered schedule does not reconstruct missing personal history.                                                                                                                                                                                                                                 |
| 3     | Accepted-trigger cancellation replaces redundant ownership counters in R8N/R8S and raw cancellation matchers in R3S/R4N/R4S; the inventory checks retained collection lifetimes, including R12S reenactment.                                                    | No further generic ownership layer is justified by the repository audit. Missing invocation boundaries remain a documented observation limit.                                                                                                                                                                                                                |
| 4     | The completed encounter audit covers positional evidence, independent early advice, expiry and speech; R11S/R12S refinement has explicit synthetic expectations and representative source comparisons.                                                          | Real acquisition latency and actual audio behavior remain unverified.                                                                                                                                                                                                                                                                                        |
| 5     | All 24 raids and both alliances have closed repository audits with attributed source accounting and recovery follow-up where an unambiguous checkpoint exists.                                                                                                  | Live ACT verification remains open; ambiguous recurring signals and unavailable history are accepted limits, not unfinished generic recovery features.                                                                                                                                                                                                       |
| 6     | All six hunt/FATE registrations have closed repository audits, bilingual display/speech coverage and representative SS source-runtime comparison.                                                                                                               | Live ACT and actual audio validation. Upstream TODOs remain outside active source migration.                                                                                                                                                                                                                                                                 |
| 7     | Opt-in decision traces, bounded live recording, source fingerprints, isolated replay inspection and explicit raw downloads are implemented. Raw export preserves live input text and serializes in a short-lived worker; no sharing transformation is provided. | Supported representative excerpts are verified; validate whole gameplay captures and resolve concrete unsupported evidence needed by those recordings. Complete-path synthetic export measurements are documented below; Windows responsiveness remains unverified. No universal future-protocol support or unrelated readiness/practice feature is implied. |

Completion audit and next work:

The [acceptance inventory](combat-assistance-audit.md) records closure separately for every encounter. Prior implementation notes below describe shipped changes; they do not by themselves close a full encounter audit.

The repository comparison is now closed for all 32 scoped registrations: 24 raids, two alliances and six hunt/FATE encounters. The inventory records source accounting, subsequent recovery guidance where an unambiguous anchor exists, positional evidence behavior, original timing and accepted history-loss limits. This completes the encounter pass in steps 1–2 below; it does not close the Windows/live gates. Raw recordings preserve actor identifiers without rewriting their numeric relationships.

1. The encounter inventory for stages 2–5 is closed for the scoped registrations. Keep its source accounting, accepted differences and subsequent-output checks authoritative; do not reopen completed migrations merely because an earlier progress paragraph was stale.
2. The replay envelope, round-trip routing, bounded capture, inspection and explicit export controls are implemented. Supported synthetic R8N, Windurst, R11S and R12S excerpts now pass through the actual recorder and raw JSON replay in both content languages, with stale/fresh query replies or cut-start follow-up guidance. See [the integrated evidence and its limits](development.md). Whole gameplay captures remain unverified. Raw export preserves unknown names and log payloads without a public-name allowlist. Cross-version inspection uses current code and translations and labels the source difference.
3. Earlier maximum-size export measurements covered the previous raw-worker implementation. Raw serialization runs in a short-lived worker; the sharing-only catalogs and conversion have been removed. Snapshot ownership is preserved. Synthetic 8 MiB runs still observed up to 80.5 ms main-thread heartbeat gaps from snapshot copying and dispatch; this is a remaining responsiveness limitation, not a frame-budget guarantee. Use actual capture sizes and WebView2 measurements before choosing a broader recorder ownership or chunked-transfer redesign.
4. Run Windows acquisition, live regional and actual audio checks. These require the real host/game environment and must remain explicitly unverified until measured; more synthetic tests cannot close them. The user confirmed on 2026-11-14 that this environment is currently unavailable. Continue independent repository verification without treating this gate as satisfied.

The additional opportunities above remain candidates, not a requirement to build every proposed feature. Conversely, unavailable live verification is not a reason to leave independent repository work unfinished.

### Encounter-specific constraints to preserve

The [acceptance inventory](combat-assistance-audit.md) owns the detailed implementation evidence. These constraints summarize what future changes must preserve.

| Cases                         | Constraint                                                                                                                               |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| R1N/R1S                       | Distinguish initial combat snapshots from a real pull; retain validated stored leap facts                                                |
| R2N/R3N and other repeats     | Missing an anchor does not identify a repeated occurrence; test late iterations separately                                               |
| R2S/R7S                       | Preserve existing action-based restoration of beat/hit state                                                                             |
| R3S/R4N/R4S                   | Preserve clone identity, source warning time, original expiry and established chain validation                                           |
| R5N/R5S/R6N                   | Retain real branches, empty Korean Stone translation and explicit uncertainty in speculative source routes                               |
| R6S/R8N/R8S/R9N/R9S/R10N/R10S | Keep justified game-logic geometry; validate its evidence instead of replacing it with arbitrary defaults                                |
| R7N                           | The source has no mechanic guidance; new assistance needs separate evidence                                                              |
| R11N                          | Unique B7BA (142.7 seconds) and B3E8 (330 seconds) actions now recover the clock; recurring Trophy Weapons cannot identify an occurrence |
| R11S/R12S                     | Recovery must exercise later phase-dependent warnings, not only timeline rows                                                            |
| Jeuno/Windurst                | Preserve observed/timed branch behavior, boss boundaries and FFXI-specific localization                                                  |
| All content                   | Do not mistake upstream omissions, disabled handlers or unused state for lost active behavior                                            |

## Measures and adoption gates

Measure outcomes by mechanic and input condition. Establish numerical targets from the baseline and actual action deadlines; avoid unsupported universal latency promises.

| Measure            | What to report                                                                                                       |
| ------------------ | -------------------------------------------------------------------------------------------------------------------- |
| Correct assistance | Wrong actionable instructions and unjustified omissions, with denominators and evidence source                       |
| Timing             | Intended versus delivered onset, remaining reaction time and late expiry, including tail latency                     |
| Recovery           | Time until useful forecasts and time until useful trigger guidance, reported separately                              |
| Evidence           | Acquisition success, stale responses, missing fields, query latency and invalidated owners                           |
| Attention          | Duplicate speech, obsolete queued instructions and unnecessary refinements                                           |
| Runtime cost       | Host scan time, query volume, retained history, allocations and replay cost on the same corpus                       |
| Authoring quality  | Whether actual callers are easier to understand and modify; duplicated domain rules and manual ownership bookkeeping |

Keep an abstraction when it consolidates a rule that must change consistently or materially simplifies real callers. Line-count reduction is useful evidence, but neither necessary nor sufficient. Reject a new ownership layer if all the old manual guards remain necessary for the same reasons.

Do not introduce a general probabilistic encounter solver, an unbounded event store, automatic strategy selection or a new plugin framework for this work. Reconsider only when concrete requirements defeat the simpler design.

## Verification and documentation responsibilities

Follow the repository's [required checks](development.md#commands), using the actual scripts in `package.json`. Host/query changes require C# and ACT integration checks in addition to engine tests. Build changes require the web build. Behavioral evidence must state whether it is synthetic, projected from FFLogs, captured from ACT or verified in live gameplay.

As each stage ships, update the owning contract and relevant provenance, then revise this roadmap's status. Keep raw captures and temporary investigation notes outside published documentation. Passing local tests must never be promoted into a claim of live regional compatibility without corresponding evidence.
