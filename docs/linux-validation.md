# Linux validation — 2026-11-02

| Check                                       | Result                                                                                                                     |
| ------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `bun run test`                              | 32 files, 237 tests passed.                                                                                                |
| `bun run check:content`                     | 9 files, 55 tests passed.                                                                                                  |
| `bun run check`                             | Formatting/lint/TypeScript passed; Svelte 0 errors, 0 warnings.                                                            |
| Playwright Chromium                         | All 60 browser tests passed, including the new E3N narrow/keyboard/long-name test and corrupt/failed-write settings tests. |
| `bun run build`                             | Passed; 4588 modules bundled.                                                                                              |
| `bun run check:dotnet`                      | Portable build: 0 errors/warnings; format verification and input buffer checks passed.                                     |
| `git diff --check`                          | Passed.                                                                                                                    |
| PowerShell package / net48 against real ACT | Not run: Windows/ACT and PowerShell unavailable in this environment.                                                       |

The default browser test command initially found the pre-existing server on port 4173. Validation used a temporary Playwright config inheriting the repository config, with both webServer URL/command and use.baseURL changed to port 4175. The existing server was left running. No production configuration was changed. Browser screenshots were inspected, including the 320px E3N timeline with concurrent long Korean target callouts; screenshots/traces remain ignored test artifacts.

## Review and correction record

| Review scope                                   | Correction / evidence                                                                                                                                                                                                   |
| ---------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Existing content-directory and catalog changes | Read callers/registration/routing, preserved the work, checked all tests/build, and committed as the baseline.                                                                                                          |
| Pinned source parity                           | Reconciled 13 trigger declarations, 79 row offsets/keys, source file hashes and source line mappings; retained original delay and severity distinctions.                                                                |
| Synchronization                                | Reused execution synchronization; added before/after windows, a destination jump and existing timeline-alert rearming. Tests cover inclusive edges, ambiguous matches, later action targets and repeated alerts.        |
| Failure ownership                              | Parser errors reject a pure session step; the app's existing catch path discards the live session and cancels presentation/audio. Documentation and tests match that boundary.                                          |
| Translation failure                            | Used the installed i18next missing-interpolation callback, including nested messages; retained existing nested job-label behavior and literal replacement text. Registry checks every message alternative's parameters. |
| Settings preservation                          | Corrupt/future raw data stays unchanged; a failed write preserves a previously saved value while the active UI choice remains usable.                                                                                   |
| Packaging source                               | Uses explicit runtime DLL allowlist, payload presence checks, immutable source revision and SHA-256 manifest; refuses dirty source and existing output directories. Windows execution remains pending.                  |

## Boundaries retained

| Boundary                                             | Consequence                                                                                                                                                                           |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| E3N has no independently sourced InCombat/wipe input | Connect/reset before the pull. First observed 3FC4 execution is treated as the first Tidal Roar at 12.5s; joining midfight cannot determine the phase. Reset explicitly after a wipe. |
| Synthetic source coverage                            | No claim of observed Korean/global game/plugin compatibility or real fight timing.                                                                                                    |
| Unknown producer/readers' units and opaque fields    | Marked unestablished/unsupported in input-inventory.md; not inferred into game state.                                                                                                 |
| Rich KDL timeline document                           | Parser/display study only; runtime E3N uses the existing flat KDL reader with synchronization data validated by the engine.                                                           |
| Windows distribution                                 | Actual loading, DPI, click-through, profile path, installation, upgrade/rollback, signing and dependency license review still need Windows evidence.                                  |

## Structured host integration pass — 2026-11-02

| Check                    | Result                                                                                                                   |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------ |
| `bun run check:content`  | Formatting/lint/types/Svelte and generated contracts passed; 24 files, 289 content/engine tests passed.                  |
| `bun run test run`       | 45 files, 430 tests passed.                                                                                              |
| Playwright Chromium      | All 62 tests passed, including structured host messages, localization, scope cancellation and ambiguous-control cleanup. |
| `bun run build`          | Passed; main chunk 502.93 kB (150.29 kB gzip). Vite emitted its 500 kB chunk-size warning; no threshold was changed.     |
| C# / Windows / real game | C# checks were not rerun for this TypeScript-only change. Windows/ACT and real-game behavior were not tested.            |

The post-commit review added exact cancellation-boundary tests, equal-source-time receive-order tests, immutable failure checks and a production-app browser failure case. No additional implementation defect was reproduced by those checks. Structured live sessions and ordered replay now share source-local received-record transactions; explicit normalized timestamp batches remain a separate documented boundary. Existing game candidates remain on their prior flat format.
