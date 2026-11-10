# Lessons from R9S–R12S

Paths are relative to the repository root. These files provide design and testing examples; inspect their current contents when making subsequent changes. Do not copy particular test or event counts as completion criteria for new content.

## Timeline models by encounter

| Example                               | Files to read                                                                                                 | Reusable judgment                                                                                                                                                                                                       |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R9S: remove virtual time ranges       | `src/content/encounters/07-dt/raids/r9s/timeline.kdl`, `timeline.test.ts`                                     | Replace virtual source ranges with actual phases and ultrasonic-order choices. Subtract the source origin when comparing actual times, durations, and sync windows. Map hidden anchors to their respective clocks.      |
| R10S: fixed progression               | `src/content/encounters/07-dt/raids/r10s/timeline.test.ts`                                                    | Keep schedules simple when branching is unnecessary. Test full progression, hidden anchors, timing corrections from later observations, and restart after a wipe separately. Commented examples are not active signals. |
| R11S: choices and previews            | `src/content/encounters/07-dt/raids/r11s/timeline.test.ts`                                                    | Distinguish actual left/right and comet routes from uncommitted alternatives. Verify that unselected routes produce no warnings and projection does not commit state.                                                   |
| R12S: multiple phases and P2 recovery | `src/content/encounters/07-dt/raids/r12s/timeline.test.ts`, `tests/fixtures/fflogs/r12s-p2-observations.json` | Recover a missing P2 start through documented alternative observations. Duplicate entry observations must not execute phases or events twice. Verify combinations of successive choices and each phase clock's origin.  |

## Finding mechanic and output defects

| Area                           | Reference files                                                                                                        | Questions to answer                                                                                                                                    |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| R9S bat positions              | `src/content/encounters/07-dt/raids/r9s/bats.ts`, `bats.test.ts`                                                       | How do missing positions, directional boundaries, prior-encounter evidence, and player movement affect calculations and state?                         |
| R10S output selection          | `src/content/encounters/07-dt/raids/r10s/encounter.test.ts`, `waves.test.ts`, `snaking.test.ts`                        | Do the direction, target, and mechanic instructions selected for each observation match the rendered wording?                                          |
| R11S translations and branches | `src/content/encounters/07-dt/raids/r11s/ko.toml`, `timeline.test.ts`                                                  | Are all routes translated? Does any part of a composite label remain untranslated?                                                                     |
| R12S display and speech        | `src/content/encounters/07-dt/raids/r12s/idyllic.ts`, `idyllic.test.ts`                                                | Are detailed strategy-specific display messages separated from concise speech? Are fallback speech keys and values valid when no strategy is selected? |
| R12S large mechanic modules    | `src/content/encounters/07-dt/raids/r12s/replication-one-model.ts`, `replication-one.ts`, `replication-replay.test.ts` | Are pure calculations separated from observation/output wiring? Is state correct during sequential replay, beyond individual calculation tests?        |
| Rendered output review         | `src/content/alert-review.test.ts`, `src/content/timeline-review.test.ts`                                              | Have final display, speech, alternatives, and parameters been checked beyond static key existence? Have snapshot changes been reviewed by a human?     |

## When shared contracts are involved

For position scope, read `src/content/position-scope.test.ts` together with `src/engine/world/actor-positions.ts`. The default encounter scope excludes observations before the encounter boundary, but does not indiscriminately discard valid observations received before the first start. Specify territory scope only for content that needs it. Follow current tests for precise contract boundaries.

For repeated queries, consult `src/content/position-query.test.ts` and the Summerford tests. Territory tasks must expire even without an encounter owner. Distinguish exact deadlines from late ticks, input ordering between success and expiry, and cancellation after reset/sourceLost. Do not replace the expiry callback's logical time with the tick's actual arrival time.

The current agreement for same-territory notifications is to clear player/world information while preserving the ordinary timeline, and to execute explicit `zone-exit` declarations. These tests establish that contract:

- `src/engine/input/input-adapter.test.ts`: same-territory logs after the initial snapshot, and ignoring late snapshots.
- `src/engine/overlay/overlay-identity.test.ts`: identity invalidation and clock preservation on same-territory notifications.
- `src/engine/timeline/timeline-session.test.ts`: timeline preservation on duplicate territory notifications and explicit closure.

These tests are not evidence of duplicate-notification frequency in live gameplay. Do not change the contract based only on assumptions about input paths. If a change is needed, investigate the actual producer path or recordings and decide separately.

## Additional validation tools and evidence limits

Validate ordinary content changes with targeted tests and `check:content`. Add the following checks when modifying the relevant layer or comparing recordings.

| Check                        | Command / reference                                                                            | What it establishes                                                                                                                                                            |
| ---------------------------- | ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Final translation review     | `bun run review:translations`                                                                  | Display/speech output and timeline translations for selected fixtures. Verify overall mechanic execution coverage separately.                                                  |
| Recording projection replay  | `bun scripts/replay-timeline-projection.ts <timeline.kdl> <projection.json> <new-report.json>` | Validates the envelope's timeline hash and replays observations. Requires a new report path. Preserve `not_checked` in the result.                                             |
| Cross-runtime comparison     | `bun scripts/check-timeline-parity.ts --btimeline <executable>`                                | Compares Rangbot and btimeline on contract fixtures in `tests/fixtures/timeline-contract`. This does not validate all raids or live gameplay.                                  |
| Live ACT/regional validation | `docs/client-updates.md`, `docs/windows-act-plugin.md`                                         | Input production, regional packets, and native queries are verified only to the extent observed in that environment. Content test results cannot substitute for this evidence. |

The projection's `input_sha256` is provenance information passed into the report. This script does not reread the original input file to verify its hash. Do not count unrecorded behavior or `not_checked` items as passed. Avoid circular validation by deriving fixture expectations directly from the current implementation's output.
