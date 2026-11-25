---
name: migrate-raid-content
description: Migrate cactbot raid timelines and triggers to Rangbot KDL, TypeScript, and TOML, or review and fix migrated behavior, translations, recovery anchors, regressions, and readability.
---

# Migrate raid content

Preserve the source encounter's meaning in Rangbot content that humans can maintain. Matching source row or trigger counts is supporting evidence. Preserve actual branches, synchronization, warning timing, and the meaning of displayed and spoken messages.

Code paths and commands are relative to the repository root. When reviewing an existing migration, begin at the relevant step and stay within the encounters and mechanics requested by the user.

## 1. Establish the source and scope

1. Inspect `git status --short`, staged and unstaged diffs, and untracked files. Work in progress may already define the current contract; do not revert APIs based only on HEAD.
2. Identify the source repository, revision, and actual files. Inspect not only `.txt` files but also inline timelines, `timelineTriggers`, `timelineReplace`, trigger callbacks, and shared outputs in `.ts` files. Locate the source checkout in the current environment.
3. Map source timelines, hidden syncs, branches/loops, log reactions, delayed tasks, state, and translations to migration destinations and validation evidence. Record unsupported items explicitly.
4. Read the [third-party attributions](../../../docs/licenses/third-party-attributions.md) and `tests/fixtures/cactbot/README.md`. Update revisions, paths, and licenses when introducing sources or test inputs. Do not assume existing attribution covers every raid.

Completion criterion: every source behavior in scope has a migration destination or an explicit reason for deferral. Assess source fidelity separately from correctness in live gameplay.

## 2. Extract drafts and reconstruct behavior

Use `inspect`, `timeline`, and, when needed, `resources` from the [import tooling](../../../docs/development.md#import-tooling). Write outputs to separate directories under `.cache/`. The tool neither executes callbacks nor automatically migrates trigger logic. Read conversion failure reports and unresolved entries in `messages.toml`, then manually assemble the maintained content.

Before implementation, read relevant sections of the [timeline contract](../../../docs/timeline-contract.md) and [content authoring API](../../../docs/content-authoring.md). Use the [encounter reference](references/raid-lessons.md) for branch modeling and validation examples. For candidate times, reusable blocks, repeated entry or arena-seal recovery, read [the R1S, R2N and Jeuno lessons](references/raid-lessons.md#authoring-decisions-from-r1s-r2n-and-jeuno).

Consider one or two major recovery checkpoints when adding an encounter, following the [cold-start recovery checks](references/raid-lessons.md#cold-start-recovery). This is a small starting scope, not a quota: explain unavailable or ambiguous checkpoints and what happens when the last safe anchor is missed.

| Source behavior                        | Migration checks                                                                                                                                         |
| -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Schedule and synchronization           | Preserve start conditions, time units, clock origins, sync fields/windows, and duration. Logs provide observations, not forecasts of future events.      |
| Virtual time ranges and jump/forcejump | Model actual encounter choices, phases, and repetitions. Do not copy large virtual timestamps and jumps directly or turn them into real waiting periods. |
| Hidden rows                            | Use standalone `sync` for synchronization-only rows. Preserve any separate control or alert purpose; commented examples are inactive.                    |
| Branch previews                        | Distinguish committed paths from possible alternatives. Previews must neither mutate state nor execute warnings from unselected paths.                   |
| Log triggers                           | Compare matching conditions, suppression, receipt-time state, execution-time state, role/target conditions, and output priority.                         |
| Closure and restart                    | Check whether old warnings, tasks, or positions survive into a new encounter after a wipe, phase end, boss replacement, or input loss.                   |

Export `encounter = defineEncounter(...)` and place the KDL and TOML beside it. Follow the [encounter files example](../../../docs/content-authoring.md#encounter-files) for automatic registration. Split mechanic logic into small modules when useful.

Completion criterion: every migrated branch's entry, selection, merge, and exit is explained by observed signals or explicit timing rules.

## 3. Triggers and observed evidence

- Prefer existing `alert`/`resolve` declarations and shared responses for simple warnings. Combine identical reactions with multi-ID matching only after comparing conditions, timing, suppression, task identity, cancellation scope and output priority; verify successive and repeated casts remain independent.
- Compare IDs with `world.player.matches` / `world.actor(...).matches`. Do not infer actor identity from translated names. Read a fresh world view after a delay; verify generation when the original actor must still be present.
- Use the current `world.actorPosition` contract for coordinates. Distinguish default `encounter` scope from explicit `territory` scope, and handle age, loss, and invalidation outcomes. Check what the shared world already provides before duplicating position-ID tracking per encounter.
- Do not fill missing coordinates, HP, or roles with zero or an arbitrary direction. Report missing mechanic evidence through the current API's failure outcomes, such as `insufficientEvidence`.
- Distinguish receipt-time capture from execution-time state. Verify that delays, task replacement/cancellation, and suppression retain their source meaning.
- Use `watch` for repeated queries. When expiry handling is needed, follow the `onExpire` and `lastQuery` contracts and keep expiry separate from success hooks. Test both sides of the deadline, late ticks, and absence of output after cancellation.
- Consider `ActionEffect` for reactions accepting both single-target and multi-target logs. Avoid duplicating rules in ways that execute state changes or suppression twice.
- Test mechanic state across successive uses, not only isolated casts: distinguish collected, consumed and reset evidence. See [R1S stored leaps and Jeuno state](references/raid-lessons.md#mechanic-state-and-source-corrections).
- For nested state updates, use `produce` from `$src/content/api` according to the project Immer guidance. Preserve whether decisions use the original or updated state, especially collection thresholds; return alerts outside the draft callback. See [state and test refactoring examples](references/raid-lessons.md#state-and-test-refactoring) when consolidating callbacks or shared evidence handling.

When an API is insufficient, report content defects separately from contract changes. Within an authorized contract change, update callers, tests, and documentation together; do not hide runtime defects behind workaround state in content.

## 4. Review TOML and rendered output

Separate input matching from output translation using the [translation contract](../../../docs/translation-contract.md). `[messages]` uses exact-key lookup; `[timeline]` uses partial regex replacement. UI, content, and log languages are independent.

- Preserve existing Korean wording and shared terminology. Correct mistranslations, omissions, and incorrect mechanic instructions with evidence, without standardizing vocabulary across historical content.
- When converting `${name}` to `{{name}}`, check supplied values, nested references, Korean grammatical particles, and parameters in every alternative. Never reinterpret player names as templates.
- Prefer TOML literal strings for regexes where appropriate. Verify that quote-style changes preserve parsed values. Do not arbitrarily sort arrays or replacement rules.
- Author fixed actor names as literal `source` conditions in KDL and TypeScript. Localization does not require authored regexes; follow the [R2N name-matching checks](references/raid-lessons.md#literal-names-and-catalogs), especially for punctuation.
- Group large catalogs such as R12S by mechanic and update referenced keys together. Do not force semantically different outputs into shared keys merely because their wording looks similar.
- Reuse `tombi.toml` and `src/engine/content-catalog.schema.json`. TOML validation alone does not prove translation references, replacement conflicts, or final wording correct.
- Check final labels for every alternative in `src/content/timeline-review.test.ts`, and executed display/speech output in `src/content/alert-review.test.ts`. Connect new content to the necessary review fixtures. Inspect residual English and partial translations without mechanically rejecting approved abbreviations.

Completion criterion: English/Korean display and speech, dynamic branches, and interpolation have been reviewed, and semantic changes can be distinguished from structural changes.

## 5. Validate and fix defects

1. Run affected mechanic and timeline tests first. Reproduce defects with a minimal observation sequence and identify whether expected behavior comes from the source, contract, or recording.
2. Compare source timing, duration, hidden syncs, conditions, and windows, not just row names. For reconstructed branches, verify the mapping from source virtual timestamps to actual phase times.
3. Runtime tests should cover relevant choice paths, boundary times, late synchronization, duplicate/missing observations, restart after a wipe, and absence of output from unselected branches. For combination tests, assert actual direction, target, order and warning time where relevant, using independent expectations rather than only successful execution or message keys.
4. Narrow failures through input normalization → lifecycle/clocks → branching/scheduling → mechanic calculations → translation/display. If the cause lies in a shared layer, search its callers and fix that layer. Do not conceal failures by updating snapshots.
5. Run `bun run check:content` for types, lint, Svelte, and content validation, plus tests for changed shared layers. Run `bun run build` when the web build is affected; for C# changes, run `bun run check:dotnet` and affected ACT checks. Confirm exact scripts in the current `package.json`.
6. When working with recordings or the timeline runtime, add the projection/parity procedures in the reference. Do not report synthetic fixture success as live or regional compatibility validation.

Completion criterion: explain failure before the fix and success afterward, and identify relevant regression checks and remaining unverified scope.

When reorganizing tests, share lengthy observation procedures between mechanic tests and rendered-output review while retaining intermediate frames and abnormal-input cases. For substantial changes to test responsibilities, use a representative temporary fault when it would establish detection strength; restore it and rerun affected tests. See [state and test refactoring examples](references/raid-lessons.md#state-and-test-refactoring) for shared procedures, contract checks and fault selection.

## 6. Review readability and the final change

- Keep calculations in pure functions and timers, queries, and output at engine boundaries. Express complex conditions through small functions named for mechanic concepts and explicit branches.
- Distinguish information guaranteed by the current API from state owned by content instead of copying large source callbacks or persistent mutable state wholesale. Retain only state fields needed by subsequent observations.
- Use comments to explain branch criteria, coordinate orientation, timing offsets, and observation limits. Reduce comments that repeat row names or code.
- Name tests after evidence and behavior. Separate encounter models from triggers only when that improves understanding. Simplify expressions before adding type assertions, lint suppressions, or generic abstractions.
- Review the final diff for connected callers, catalog keys, attribution, fixtures, and documentation. Do not change existing contracts, such as same-territory notifications, based on speculation.
- Consolidate identical entry predicates with the existing child `from` list, and remove unused catalog entries after checking dynamic references. For validation restrictions, show the actual ambiguity they prevent and verify distinguishable signals remain accepted.

Report migration scope, intentional differences, actual defects fixed, checks run, and behavior not verified in live gameplay. Commit only when the user requests it.
