# Implementation plan

Status: in progress. The repository has a portable engine, a synthetic browser preview, and an experimental ACT/WebView2/overlay spike. A diagnostic build displayed the preview and counted live callbacks in Windows ACT; an initial borderless-game overlay and click-through check passed. Input contents and wider host behavior remain unverified, and there is no supported live plugin or encounter yet. The [overlay design](overlay-design.md) records the selected visual direction.

The [input and host audit](input-audit.md) records the current source evidence and the Windows observations still needed before selecting live encounter coverage.

The [Windows host spike](windows-host-spike.md) records how to build and validate the experiment. [Content provenance](content-provenance.md) distinguishes the partial historical candidate from supported content.

The [host research](host-research.md) compares existing ACT plugins and records the current Windows initialization failures.

## Goal and scope

| Area      | First release                                                                                                                                                                 |
| --------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Host      | A Windows ACT plugin with settings embedded in its ACT tab and an independently hosted in-game overlay. OverlayPlugin is not required.                                        |
| Input     | ACT and the FFXIV ACT plugin; support for each input and region must be established by actual observations.                                                                   |
| Raidboss  | A vertical timeline and configurable text, sound, speech, image, and illustrated alerts. Alerts do not display time to execution.                                             |
| Content   | Project-owned TypeScript triggers and timelines, with authoring and replay-based verification. Selectively migrate existing content with provenance and license information.  |
| Languages | Korean and English management UI; separate management, log-parser, and content-display languages. Preserve available translations when migrating content.                     |
| Settings  | GUI configuration, preview, connection status, recent-alert diagnostics, and preservation of saved settings.                                                                  |
| Later     | Jobs, Eureka, oopsy, a user-facing replay player, and external display-module installation. Existing user-trigger compatibility and a visual trigger editor are not required. |

The first release needs an explicit published list of supported encounters, languages, regions, and game/plugin versions; it must not imply complete cactbot coverage. Select representative encounters and set the release coverage target after the input audit.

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

| Module                     | Responsibility and contract                                                                                                                                                      |
| -------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ACT plugin                 | Own registration, the ACT-provided settings tab, event subscriptions, lifecycle, and error status. Stop subscriptions and pending work when disabled.                            |
| Input adapter              | Normalize supported ACT/FFXIV inputs with source identity, received order, timestamps, and explicit unavailable states. Distinguish live events from imported logs.              |
| Session and content engine | Process ordered events and explicit time; own encounter selection, trigger state, timeline synchronization, cancellation, and resets. Remain independent of UI and Windows host. |
| Presentation               | Consume current timeline and alert state; render independently adjustable timeline and alert areas. Reopening a view must restore current state without replaying stale sounds.  |
| Canvas instructions        | Render semantic instructions such as a 3×3 arena target with an explicit orientation and readable text equivalent. Unknown input must not become a guessed destination.          |
| Settings                   | Validate versioned data, persist changes safely, expose load/save failures, and preserve unsupported or corrupt files for recovery.                                              |
| Replay and authoring       | Feed recorded or fixture inputs and time into the live engine. Report missing state; do not substitute invented or live data for absent historical input.                        |

Use TypeScript for the engine, content, and Svelte UI; use C# for the ACT integration. Use Zod for untrusted TypeScript boundaries and gustave where executable function contracts add value. The C# side validates messages and settings it accepts independently; shared fixtures verify agreement across the boundary.

The ACT plugin receives a native tab from `IActPluginV1.InitPlugin` ([ACT API](https://advancedcombattracker.com/apidoc/html/M_Advanced_Combat_Tracker_IActPluginV1_InitPlugin.htm)). Embedding Svelte in that tab and displaying a transparent game overlay are separate technical problems. WebView2 in WinForms is a candidate for the settings tab ([Microsoft documentation](https://learn.microsoft.com/en-us/microsoft-edge/webview2/get-started/winforms)); the overlay renderer, process arrangement, IPC mechanism, and ACT-compatible target framework remain unchosen until the host spike passes. The current `net10.0` scaffold does not establish ACT load compatibility.

## Data and content strategy

1. Inventory the representative encounters' logs, player and party state, combatants, timers, and host requests. For every required item, record the producing component, observed format, region and version, ordering, and failure behavior.
2. Separate FFXIV-plugin log lines from events originally supplied by OverlayPlugin. For example, the [log guide](https://github.com/OverlayPlugin/cactbot/blob/main/docs/LogGuide.md) identifies additional OverlayPlugin line types; ACT log subscription alone does not prove these are available. Test actual data without OverlayPlugin installed and choose a supported replacement or explicitly exclude dependent content.
3. Define a small typed input/output contract from observed data. Include an explicit source-loss/reset event, unknown values, and a monotonic session sequence; keep original timestamps for diagnostics.
4. Author a new test encounter and migrate one representative existing encounter. Inventory its source files, dependencies, translations, assets, and license notices; keep the migrated content in this repository without vendoring or requiring the upstream repository at build time.
5. Require fixture logs and expected outputs for migrated mechanics. Expand coverage encounter by encounter, including the 3×3 instruction when a suitable real input is available.

Existing TypeScript callbacks may depend on original helpers or host calls. Decide per encounter whether to rewrite them or implement narrowly scoped compatibility; do not assume automatic conversion or original user-trigger compatibility.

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

| Phase                        | Work                                                                                                                                                    | Exit criteria                                                                                                                                                                                                   |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 0. Input and host audit      | Record dependencies, versions, event sources, regional coverage, ACT plugin framework requirements, representative encounter needs, and locale sources. | A reproducible input inventory identifies what is observed, missing, and required for the first vertical slice, including log-language detection.                                                               |
| 1. Windows host spike        | Load a minimal plugin in ACT, put a settings surface in its tab, and display a separate transparent, click-through overlay without OverlayPlugin.       | On actual Windows/ACT, demonstrate startup, disable/re-enable, window positioning and scaling, bright/dark backgrounds, and an observed ACT event arriving in the overlay. Record versions and failure results. |
| 2. Engine vertical slice     | Build the event/time and locale contracts, deterministic session transitions, a minimal trigger, a synchronized timeline, and reset/cancellation.       | Fixture replay and live input use the same engine; tests cover ordering, synchronization, delayed work, wipe/zone change, source loss, and separate parser/display locales.                                     |
| 3. Display and instructions  | Implement the selected compact vertical timeline, separate image/text alerts, and Canvas diagram rendering.                                             | Verify multiple visible timeline rows, no alert countdown, a 3×3 example with explicit orientation, missing-input behavior, and text alternative. Inspect real overlay readability and click-through.           |
| 4. Settings and localization | Implement the chosen light ACT-tab design, preview, position/size controls, audio, locale preferences, connection state, and recent-alert diagnostics.  | Keyboard-accessible controls and preview work in ACT, settings survive restart, failures preserve existing data, and Korean/English UI and fallback are tested.                                                 |
| 5. Content and authoring     | Ship one newly authored test encounter and migrate representative existing content; document the authoring workflow and test fixtures.                  | Contributors can add a TypeScript trigger and timeline, run verification, and identify unsupported dependencies without editing the engine. Provenance and licenses are present.                                |
| 6. Release                   | Add installation, version compatibility, diagnostics, safe update/rollback, and the agreed supported-content inventory.                                 | A clean Windows machine can install and use the plugin without development tools; upgrade, failure recovery, disable/re-enable, and actual game behavior are recorded.                                          |

Phase 1 is a go/no-go gate: do not claim host feasibility or proceed to a release architecture based only on ordinary browser tests. Work on pure engine fixtures may proceed independently while Windows access is unavailable.

## Verification and acceptance

| Layer            | Evidence                                                                                                                                                                             |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Static and unit  | Existing strict TypeScript/Svelte and C# checks; contract, parsing, timeline, session reset, and coordinate-reference tests.                                                         |
| Browser          | Playwright tests for settings, preview, localization, and failure states; validate Canvas instructions against expected diagram data and representative rendered output.             |
| Integration      | Actual plugin-to-engine messages, ordering, malformed input, disconnect/reconnect, settings round trips, and repeated replay without live data.                                      |
| Windows and game | Actual ACT loading, tab resizing, overlay transparency, click-through, DPI/monitor behavior, sound/speech, long-running sessions, and representative encounters per declared region. |
| Distribution     | Exact artifact identity and compatibility, clean installation, retained settings, failed-update recovery, and removal of subscriptions/processes on shutdown.                        |

For each real-host run record Windows, ACT, FFXIV plugin, game region/language, artifact version, and observed results. An ordinary browser or synthetic fixture does not establish game integration. Runtime performance and memory use should be measured during sustained combat before choosing thresholds or optimizing.
