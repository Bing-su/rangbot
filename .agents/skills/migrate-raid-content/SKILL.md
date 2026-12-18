---
name: migrate-raid-content
description: Migrate cactbot raid timelines and triggers to Rangbot KDL, ReScript, and TOML, or review and fix migrated behavior, translations, recovery anchors, regressions, and readability.
---

# Migrate raid content

Assume normal live input is continuous. Preserve the source encounter's intended branches, clocks, warning timing, and defaults on that path. Use checkpoints to resume after a missed entry or a late join. Follow [AGENTS.md](../../../AGENTS.md) for project-wide design and testing rules. For reviews, start at the relevant step.

## Coordinate subagents

- Use subagents to port independent encounter groups in parallel. Hand off §2 results as each group becomes ready and defer the affected work while a shared contract is unresolved.
- Give each implementer distinct encounter and test paths. The coordinator owns shared runtime, catalogs, snapshots, and provenance files or assigns one owner per file. Bring proposed shared changes and their affected callers to the coordinator so they can share the decision with the group.
- Send each group to §5 review when its validation is complete. The §2 verifier can review a group they did not implement. The coordinator leads integrated review and validation.

## 1. Establish the source

1. Inspect staged, unstaged, and untracked work. Treat the current worktree as the starting point for the migration.
2. Pin the source revision. Inspect both the timeline and trigger set, including inline timelines, `timelineTriggers`, `timelineReplace`, callbacks, and shared outputs. Follow relevant cactbot behavior in `ui/raidboss/timeline.ts` and `ui/raidboss/popup-text.ts` for clock starts, jumps, combat exit, and timer cancellation.
3. Cross-check action fields used by both timeline and triggers. Cast warnings and effect syncs can legitimately use different signals. Resolve mismatches with source evidence and document intentional differences or unsupported behavior. Check [attribution](../../../docs/licenses/third-party-attributions.md) when adding source material. Follow the [fixture provenance convention](../../../tests/fixtures/cactbot/README.md#find-the-original) when copying source files.
4. Confirm upstream bugs by tracing the pinned source's execution path. Record the source location, actual behavior, and evidence of intent beside the regression test or in the change that adds it. Use the corrected behavior as the regression expectation and implement it in Rangbot.

## 2. Assign pre-migration verification

Assign verification as the batch's first work item. When delegating, give verification and implementation of the affected mechanics separate owners. Prioritize stateful triggers, branches, delayed warnings, and unresolved shared rules.

Record brief, checkable completion criteria in the working plan. For risky mechanics, state the normal result and what invalidates its evidence. Add recovery criteria where there is a concrete gap to handle. If multiple encounters need an unresolved shared rule, settle it with one representative replay before porting the affected callers.

Build and run source-derived synthetic replays before porting. Derive inputs and expected outcomes independently from the pinned source, the [Rangbot timeline contract](../../../docs/timeline-contract.md), and documented intentional differences. Use the evidence available now. An existing recording can supplement these cases.

1. For each distinct transition, identify its active predecessor, matching signal fields or deadline, and destination. Derive the window on the predecessor's clock and the destination's origin or resume offset from the source rows and jump destination. Check opening and repeat timings independently. Identify which observations can advance progression and which only correct an active clock.
2. Replay the normal sequence first. Vary the inputs that change the outcome and check that equivalent inputs preserve it. Test meaningful window and deadline edges at input precision. For repeating stateful triggers, use two different results to check that evidence is consumed, expires, or cancels correctly.
3. Add focused omission cases for supported recovery paths or concrete stale-state risks. Keep later observations at their original times. Check that recovery resumes at the supported position and skips past cues. Test combined omissions when they expose a distinct failure.
4. Run the cases with the [replay helpers](references/raid-lessons.md#boundary-replays) on the existing encounter or an unregistered minimal draft. Use the [import tooling](../../../docs/development.md#import-tooling) under `.cache/` if it helps prepare the draft. Assert the active step, the next event and its time or absence, and relevant warnings or cancellations. Reproduce defects before editing. See [worked transition cases](references/raid-lessons.md#source-derived-transition-replays).

Complete verification when each criterion has a runnable case that verifies it or a documented evidence limit and the behavior it supports. Hand off the cases, expectations, and limits before implementing the affected mechanics. Independent ports under established contracts can proceed while shared decisions are pending.

## 3. Migrate the content

Assemble registered [encounter files](../../../docs/content-authoring.md#encounter-files) from the verified behavior. Review any import diagnostics and resolve relevant gaps.

- Express virtual jumps as explicit choices, steps, or loops. Use `sync` for clock-only observations and preserve separate control or alert behavior where the source gives a row multiple roles. Show genuine unselected routes as conditional previews. Keep the ordinary entry and timing on its source signals. Choose supplemental checkpoints using the [cold-start recovery examples](references/raid-lessons.md#cold-start-recovery) and see the [authoring examples](references/raid-lessons.md#authoring-decisions-from-r1s-r2n-and-jeuno) for branches and repeats.
- Accept encounter-local schedule duplication when it keeps previews and recovery simple, and check both schedules against the source.
- For each cactbot `Ability` trigger, use `ActionExecution` when the mechanic acts once per action and only needs its caster and ability identity. Use `ActionEffect` when the mechanic reads a row's target or snapshot. Follow [execution and scheduling replays](references/raid-lessons.md#when-shared-contracts-are-involved) to cover mixed lines 21 and 22, interleaved batches, and a missing first target.
- Use the [actor and query evidence contracts](../../../docs/content-authoring.md#actor-and-query-evidence) for identity, freshness, and scope. Preserve receipt-time captures, decision-time queries, and the source default when no target or status applies. Use a generic output or `insufficientEvidence` when a required field is unavailable or the observed state is contradictory. See [mechanic state examples](references/raid-lessons.md#mechanic-state-and-source-corrections) for delayed decisions and collectors.
- Apply the [translation contract](../../../docs/translation-contract.md). Preserve established Korean wording and correct demonstrated errors. Convert `${name}` to `{{name}}` as appropriate and check parameters and Korean particles. Author fixed log actor names as literal `source` fields and use the [localized matching examples](references/raid-lessons.md#literal-names-and-catalogs) for aliases and punctuation.

## 4. Validate the migration

1. Update the §2 criteria and cases when implementation or review changes behavior, evidence rules, or output lifetime. Rerun the cases against the migrated encounter. Compare source schedule rows and syncs separately from executed `enter`, `when`, and `after` behavior. Check that an unselected route produces no cue and that reset or exit cancels pending work where applicable.
2. Verify rendered timeline alternatives and affected display and speech output in English and Korean. When a warning is refined, assert what stays visible and which speech is emitted after the update. Check or add encounter IDs in `tests/rescript/content/TimelineTranslationReview_test.res` and scenarios in `tests/rescript/content/AlertTranslationReview_test.res`. The timeline suite checks Korean labels, so verify English labels separately. Review interpolation and intentional snapshot changes.
3. Run targeted tests and the [development checks for the changed layers](../../../docs/development.md#verification-by-change). For [shared timeline contracts](references/raid-lessons.md#additional-validation-tools-and-evidence-limits), compare Rangbot and btimeline with the same boundary inputs. Use the [relevant contract tests](references/raid-lessons.md#when-shared-contracts-are-involved) for shared triggers and queries. See [test refactoring examples](references/raid-lessons.md#state-and-test-refactoring) when moving test responsibilities.

## 5. Assign post-migration review

Assign review as a work item after §4. When delegating, give it to someone who did not implement the changes under review. Hand off the files in scope, including untracked files and shared dependencies, at the revision or snapshot used for §4. Include the §2 criteria, §4 results, and candidates for reuse.

Compare ordinary behavior with the pinned source first. Check scoped recovery cases and consistency across content, catalogs, fixtures, and attribution. Reproduce behavior findings where possible and report each finding with its evidence and impact. Flag readability, duplication, unnecessary constraints, and API issues when they create concrete misuse or maintenance costs.

In integrated review, compare candidates for shared responses, catalogs, and mappings across groups and existing callers. Record the reuse decision, keep mechanic-specific policy at the call site, and regression-check affected callers.

Resolve confirmed findings within the requested scope and rerun the affected checks. Record new evidence that changes a criterion. Report the findings and their disposition, intentional differences, and what the checks establish. Treat live ACT and regional behavior as verified only to the extent observed. Commit only when requested.
