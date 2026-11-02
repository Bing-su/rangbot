# Implementation plan

Status: in progress. The repository has a portable engine, a synthetic browser preview, and an experimental ACT/WebView2/overlay spike that feeds selected live inputs into the engine. A diagnostic build counted live callbacks and passed an initial borderless-game overlay and click-through check; a later Summerford test build reportedly displayed its timeline and delayed alert. Wider host behavior and input coverage remain unverified, and there is no supported live plugin or encounter yet. The [overlay design](overlay-design.md) records the selected visual direction.

The [input and host audit](input-audit.md) records the current source evidence and the Windows observations still needed before selecting live encounter coverage.

The [Windows host spike](windows-host-spike.md) records how to build and validate the experiment. [Content provenance](content-provenance.md) distinguishes synthetic source coverage from supported live content.

The [host research](host-research.md) compares existing ACT plugins and records the current Windows initialization failures.

## Goal and scope

| Area      | First release                                                                                                                                                                        |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Host      | A Windows ACT plugin with settings embedded in its ACT tab and an independently hosted in-game overlay. OverlayPlugin is not required.                                               |
| Input     | ACT and the FFXIV ACT plugin; support for each input and region must be established by actual observations.                                                                          |
| Raidboss  | A vertical timeline and configurable text, sound, speech, image, and illustrated alerts. Alerts do not display time to execution.                                                    |
| Content   | Project-owned TypeScript triggers and KDL timeline rows, with authoring and replay-based verification. Selectively migrate existing content with provenance and license information. |
| Languages | Korean and English management UI; separate management, log-parser, and content-display languages. Preserve available translations when migrating content.                            |
| Settings  | GUI configuration, preview, connection status, recent-alert diagnostics, and preservation of saved settings.                                                                         |
| Later     | Jobs, Eureka, oopsy, a user-facing replay player, and external display-module installation. Existing user-trigger compatibility and a visual trigger editor are not required.        |

The first release needs an explicit published list of supported encounters, languages, regions, and game/plugin versions; it must not imply complete cactbot coverage. Select representative encounters and set the release coverage target after the input audit.

The long-term input goal is to independently implement **all event formats provided by OverlayPlugin**, including their meaningful fields and behavior, for the new project's own engine. Inventory both numbered log lines and non-log event messages against a pinned source revision; update the inventory as the baseline changes. The first release remains raidboss-first and may cover a documented subset while the rest is developed. This is an event-coverage goal, not a requirement to implement OverlayPlugin's third-party overlay protocol, plugin APIs, or compatibility with third-party overlays. Existing user-trigger compatibility is also not required.

## Host and module boundaries

```text
ACT + FFXIV plugin -> ACT input adapter -> session and content engine
                       |                       |
                       |                  presentation state
                       |                       |
                 ACT settings tab       overlay + sound/speech
                       |
                   settings store

recorded test input -> the same session and content engine
```

| Module                     | Responsibility and contract                                                                                                                                                                                                               |
| -------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ACT plugin                 | Own registration, the ACT-provided settings tab, event subscriptions, lifecycle, and error status. Stop subscriptions and pending work when disabled.                                                                                     |
| Input adapter              | Normalize supported ACT/FFXIV inputs with source identity, received order, timestamps, and explicit unavailable states. Distinguish live events from imported logs.                                                                       |
| Session and content engine | Process ordered events and explicit time; own encounter selection, trigger state, timeline synchronization, cancellation, and resets. Remain independent of UI and Windows host.                                                          |
| Presentation               | Consume current timeline and alert state; render independently adjustable timeline and alert areas. Reopening a view must restore current state without replaying stale sounds.                                                           |
| Canvas instructions        | Render composable Canvas instructions using shapes, images, markers, and paths, with an explicit coordinate reference and readable text equivalent. A 3×3 arena grid is one example. Unknown input must not become a guessed destination. |
| Settings                   | Validate versioned data, persist changes safely, expose load/save failures, and preserve unsupported or corrupt files for recovery.                                                                                                       |
| Replay and authoring       | Feed recorded or fixture inputs and time into the live engine. Report missing state; do not substitute invented or live data for absent historical input.                                                                                 |

Use TypeScript for the engine, content, and Svelte UI; use C# for the ACT integration. Use Zod for untrusted TypeScript boundaries and gustave where executable function contracts add value. The C# side validates messages and settings it accepts independently; shared fixtures verify agreement across the boundary.

The ACT plugin receives a native tab from `IActPluginV1.InitPlugin` ([ACT API](https://advancedcombattracker.com/apidoc/html/M_Advanced_Combat_Tracker_IActPluginV1_InitPlugin.htm)). The experimental host uses WebView2 in that tab and a separate WinForms window for the overlay. The web app renders frames and sends them to the host through WebView2 messages. The spike targets .NET Framework 4.8 and has loaded in the user's ACT installation; that observation does not establish compatibility with other setups or make it a release architecture. See [the host spike](windows-host-spike.md) for the observed behavior and remaining Windows checks.

## Data and content strategy

The adopted [content directory layout](content-authoring.md#adopted-content-layout) groups encounters by expansion, category, and encounter, from `00-misc` through `08-evercold`, with no `01-legacy` directory. Existing candidates, synthetic content, encounter tests, imports, and registration now use this layout. Empty expansion directories are not created, and this source migration does not establish live encounter support.

1. Inventory the representative encounters' logs, player and party state, combatants, timers, and host requests. For every required item, record the producing component, observed format, region and version, ordering, and failure behavior.
2. Separate FFXIV-plugin log lines from events originally supplied by OverlayPlugin. For example, the [log guide](https://github.com/OverlayPlugin/cactbot/blob/main/docs/LogGuide.md) identifies additional OverlayPlugin line types; ACT log subscription alone does not prove these are available. Independently implement replacement sources for all inventoried event formats, prioritizing raidboss and reporting any not yet available as incomplete. Verify actual data without OverlayPlugin installed.
3. Define a small typed input/output contract from observed data. Include an explicit source-loss/reset event, unknown values, and a monotonic session sequence; keep original timestamps for diagnostics.
4. Author a new test encounter and migrate one representative existing encounter. Inventory its source files, dependencies, translations, assets, and license notices; keep the migrated content in this repository without vendoring or requiring the upstream repository at build time.
5. Require fixture logs and expected outputs for migrated mechanics. Expand coverage encounter by encounter, including Canvas instructions when suitable real input is available.

Existing TypeScript callbacks may depend on original helpers or host calls. Decide per encounter whether to rewrite them or implement narrowly scoped compatibility; do not assume automatic conversion or original user-trigger compatibility.

For each original event format, record its fields, units, ordering, source, regional and game-version dependencies, and unavailable-state behavior. Normalize independently obtained inputs into an internal event contract and provide a mapping for content such as btimeline YAML; preserve original-format field meanings even if the internal representation differs. Never substitute ACT encounter state for local game combat or infer absent fields. Test parsed and network forms where applicable, field mapping, duplicate and malformed inputs, version mismatch and source loss with fixtures; verify real behavior on Windows for each supported environment. The event inventory and completion state belong in the [input audit](input-audit.md).

## Internationalization from the start

Define locale handling before implementing the first engine or screen; adding translations only after the UI is built is not sufficient.

| Concern                | Initial contract                                                                                                                                                                                                |
| ---------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Management UI          | Provide Korean and English catalogs from the first user-facing screen. Use stable message keys and localized placeholders; avoid hard-coded display strings.                                                    |
| Game-log language      | Track the language of the actual input separately from display preferences. Detect it only when the source supports reliable detection; otherwise let the user select it or report it as unknown.               |
| Content language       | Define translations for trigger text, timeline labels, and illustrated-instruction text alongside each encounter. Preserve available original translations and their provenance during migration.               |
| Fallback               | Fall back to English when a requested translation is missing, then show a diagnostic if English is also unavailable. Do not substitute display translations for missing log-language parsing rules.             |
| Preferences            | Persist UI, log-parser, and content-display choices independently. Apply locale changes consistently to preview, overlays, and speech; document any change that requires reconnecting.                          |
| Formatting and layout  | Format numbers and units for the selected display locale, interpolate named parameters safely, and allow text expansion. Avoid assumptions about a fixed character width.                                       |
| Replay and diagnostics | Record the input language and relevant display settings with test/replay inputs so results can be reproduced. Identify missing translations or unsupported log languages rather than silently claiming support. |

Use i18next for localization and TOML for human-authored translation catalogs and other structured content where appropriate. The first engine fixture must include at least Korean and English content text and verify that changing display language does not change event matching. Add language-specific real-log fixtures as they become available. Tests must cover missing keys, fallback, placeholders, locale preference persistence, and both UI languages; actual game-region and speech behavior remain separate host checks.

## Milestones

| Phase                        | Work                                                                                                                                                    | Exit criteria                                                                                                                                                                                                      |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 0. Input and host audit      | Record dependencies, versions, event sources, regional coverage, ACT plugin framework requirements, representative encounter needs, and locale sources. | A reproducible input inventory identifies what is observed, missing, and required for the first vertical slice, including log-language detection.                                                                  |
| 1. Windows host spike        | Load a minimal plugin in ACT, put a settings surface in its tab, and display a separate transparent, click-through overlay without OverlayPlugin.       | On actual Windows/ACT, demonstrate startup, disable/re-enable, window positioning and scaling, bright/dark backgrounds, and an observed ACT event arriving in the overlay. Record versions and failure results.    |
| 2. Engine vertical slice     | Build the event/time and locale contracts, deterministic session transitions, a minimal trigger, a synchronized timeline, and reset/cancellation.       | Fixture replay and live input use the same engine; tests cover ordering, synchronization, delayed work, wipe/zone change, source loss, and separate parser/display locales.                                        |
| 3. Display and instructions  | Implement the selected compact vertical timeline, separate image/text alerts, and composable Canvas instructions.                                       | Verify multiple visible timeline rows, no alert countdown, Canvas examples with explicit coordinate references, missing-input behavior, and text alternatives. Inspect real overlay readability and click-through. |
| 4. Settings and localization | Implement the chosen light ACT-tab design, preview, position/size controls, audio, locale preferences, connection state, and recent-alert diagnostics.  | Keyboard-accessible controls and preview work in ACT, settings survive restart, failures preserve existing data, and Korean/English UI and fallback are tested.                                                    |
| 5. Content and authoring     | Ship one newly authored test encounter and migrate representative existing content; document the authoring workflow and test fixtures.                  | Contributors can add a TypeScript trigger and timeline, run verification, and identify unsupported dependencies without editing the engine. Provenance and licenses are present.                                   |
| 6. Release                   | Add installation, version compatibility, diagnostics, safe update/rollback, and the agreed supported-content inventory.                                 | A clean Windows machine can install and use the plugin without development tools; upgrade, failure recovery, disable/re-enable, and actual game behavior are recorded.                                             |

Phase 1 remains a release gate: the initial Windows observations establish that the spike can load and display the test overlay in one environment, but do not satisfy every listed check. Do not claim general host compatibility from ordinary browser tests. Work on pure engine fixtures may proceed independently while Windows access is unavailable.

## Verification and acceptance

| Layer            | Evidence                                                                                                                                                                             |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Static and unit  | Existing strict TypeScript/Svelte and C# checks; contract, parsing, timeline, session reset, and coordinate-reference tests.                                                         |
| Browser          | Playwright tests for settings, preview, localization, and failure states; validate Canvas instructions against expected diagram data and representative rendered output.             |
| Integration      | Actual plugin-to-engine messages, ordering, malformed input, disconnect/reconnect, settings round trips, and repeated replay without live data.                                      |
| Windows and game | Actual ACT loading, tab resizing, overlay transparency, click-through, DPI/monitor behavior, sound/speech, long-running sessions, and representative encounters per declared region. |
| Distribution     | Exact artifact identity and compatibility, clean installation, retained settings, failed-update recovery, and removal of subscriptions/processes on shutdown.                        |

For each real-host run record Windows, ACT, FFXIV plugin, game region/language, artifact version, and observed results. An ordinary browser or synthetic fixture does not establish game integration. Runtime performance and memory use should be measured during sustained combat before choosing thresholds or optimizing.

## Linux completion pass — 2026-11-02

| Priority                  | Implemented evidence                                                                                                                                                                        | Remaining boundary                                                                                                                                |
| ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1. Input contract         | input-inventory.md pins consumer and producer revisions; 57 numbered declarations, 20 consumer events and 15 built-in producer events, fields, units, ordering, gaps and encounter mapping. | Runtime availability and region/game/plugin versions need Windows observations; opaque/undeclared fields remain unsupported.                      |
| 2. Representative content | E3N 13 source triggers, 79 flat KDL rows, execution anchors/windows/repeat, en/ko, hashes, license and golden synthetic replay.                                                             | No original InCombat start or automatic wipe reset; no recorded-game fixture or live support claim.                                               |
| 3. Regression checks      | Delay boundaries, cancellation, sequence gaps/duplicates, malformed input, source names, repeated replay, asymmetric windows and jump rearming.                                             | Real transport and game timing remain unverified.                                                                                                 |
| 4. Settings/locales       | Existing version migrations and independent preferences plus corrupt/failed-save preservation and missing-variable/alternative-parity checks.                                               | Actual WebView2 profile backup/recovery and speech voices need Windows verification.                                                              |
| 5. Browser/accessibility  | Existing Canvas/orientation/image-failure/multi-alert tests plus E3N 320px long targets, keyboard language selection, multi-row timeline and loss cleanup.                                  | In-game contrast, DPI, click-through and assistive technology beyond browser semantics need Windows observation.                                  |
| 6. Authoring              | Auto-discovered registrations, check:content command, examples, expected outcomes and unsupported-dependency report table.                                                                  | Rich timeline 1 documents are still parser/display studies; live content uses flat KDL.                                                           |
| 7. Windows handoff        | windows-validation.md environment/acceptance/install/upgrade/rollback record; package-windows.ps1 revisioned experimental bundle with payload checks and hashes.                            | PowerShell packaging, real ACT compilation/loading, signing, dependency license review and clean-machine upgrade/rollback not certified on Linux. |

## Structured timeline execution — 2026-11-02

| Work              | Current evidence                                                                                                                              | Remaining boundary                                                                                  |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| Portable executor | Immutable lifecycle, phase, branch, merge and loop execution; scoped occurrences; correction, ambiguity, cancellation and bounded advancement | Broader actor/query inputs and representative candidate migration                                   |
| Timeline cues     | Checked scheduling declarations, lead times, scoped deduplication and read-only active-row projection                                         | Full authoring hooks, typed host queries and measured waits                                         |
| Hydaelyn example  | All four synthetic full-fight routes replay through the executor; opening browser preview uses the same clocks                                | Synthetic records do not establish game timing, regional support or available host lifecycle inputs |

See [the runtime contract and checks](timeline-runtime.md). The existing flat-KDL live registry remains in place; structured documents are not silently flattened or partially executed by it.

## Structured host session integration — 2026-11-02

| Work                    | Implemented evidence                                                                                                                                         | Remaining boundary                                                                                     |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------ |
| Shared live/replay path | Session accepts a structured KDL source; ordered adapter, routing, exact chat subscriptions, catalogs and display use the same executor                      | Existing Summerford/E3N candidates retain their current flat format                                    |
| Fixed timeline alerts   | Lead points, delay, presentation/audio metadata and occurrence ownership; logical closure times cancel equal/later delivery without losing earlier deadlines | General authored hooks, async queries and measured waits are explicitly rejected until supported       |
| Failure behavior        | Root resets, sequence gaps, zone/player invalidation, ambiguity and concurrent-loop failure; localized unresolved/skipped warnings                           | Windows/ACT transport, real encounters and regional compatibility remain unverified                    |
| Timing decision         | Live and ordered replay process received records on source-local elapsed time; equal timestamps preserve receive order                                       | Explicit normalized batches have their own grouping boundary; no btimeline recording-equivalence claim |

The host-message browser fixture exercises the production app and includes an ambiguous-control case that clears pending alerts and live rows. This fixture is not added to the default encounter registry and does not imply a newly supported game encounter.
