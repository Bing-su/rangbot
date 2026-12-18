# Development

This guide owns repository setup, check commands and contribution workflow. User installation is covered by the [Windows guide](windows-act-plugin.md); encounter work starts with [content authoring](content-authoring.md).

## Requirements

Use versions compatible with the checked-out manifests. Install dependencies from the lockfile.

| Tool               | Version source                                                                                                                                                                                                            |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Bun                | `packageManager` in [package.json](../package.json)                                                                                                                                                                       |
| Node.js            | `engines.node` in the installed `vite-plus` package                                                                                                                                                                       |
| .NET SDK and NuGet | [.NET 11 SDK policy](../global.json), [portable target framework](../Directory.Build.props), [ACT target framework](../dotnet/Rangbot.ActPlugin/ActBuild.props) and [NuGet package versions](../Directory.Packages.props) |
| Rust               | Stable toolchain compatible with [Cargo.toml](../Cargo.toml) and [Cargo.lock](../Cargo.lock)                                                                                                                              |

The [Windows ACT guide](windows-act-plugin.md) lists the additional requirements for live plugin checks.

```powershell
bun install --frozen-lockfile
bun run doctor
bun run dev
```

## ReScript and React

ReScript modules under `src/` share one namespace. Prefix encounter modules with the encounter ID, as in [R12sMeteor](../src/content/encounters/07-dt/raids/r12s/R12sMeteor.res). Keep timeline rows in KDL. [EncounterDefinition](../src/content/EncounterDefinition.res) registers complete ReScript encounter modules through the shared content compiler. [R12sSobat](../src/content/encounters/07-dt/raids/r12s/R12sSobat.res) shows ReScript cast triggers bound through the shared content compiler.

For immediate triggers, delayed tasks and position replies, [the session](../src/engine/session/SessionRules.res) supplies the current owner and state. [RuleTransition](../src/engine/session/RuleTransition.res) selects which [validated callbacks](../src/engine/session/RuleCallbacks.res) to run. [Rule effects](../src/engine/session/RuleEffects.res) prepare the entire alert batch before replacing pending work or publishing outputs.

| Module                                                         | Responsibility                                                  |
| -------------------------------------------------------------- | --------------------------------------------------------------- |
| [BranchWindow](../src/engine/timeline/BranchWindow.res)        | Evaluate branch conditions                                      |
| [TimelineSync](../src/engine/timeline/TimelineSync.res)        | Select clock corrections                                        |
| [SessionLifecycle](../src/engine/session/SessionLifecycle.res) | Decide when to reset an encounter or retain pending mechanics   |
| [MechanicRounds](../src/engine/session/MechanicRounds.res)     | Open and close rounds and reserve tasks that run once per round |
| [RuleSchedule](../src/engine/session/RuleSchedule.res)         | Calculate deadlines, order due tasks and decide when to retry   |
| [RuleTransition](../src/engine/session/RuleTransition.res)     | Select trigger continuations and merge completed state updates  |

The [ReScript package](../rescript.json) compiles application code, scripts and tests together. Type errors in tests fail compilation. Building and packaging never run the test suites. Run `bun run doctor` after installation to check the Bun and Node.js versions and resolve the SDK from the project root.

The Bun scripts compile ReScript before starting Vite, checks and tests. The dev server recompiles changes to ReScript sources before reloading. Run `bun run rescript build` before invoking engine scripts directly on a fresh checkout. Edit the `.res` sources and keep generated `.res.js` files out of Git. The build fingerprint includes the sources and `rescript.json`. Imports prefixed with `#src/` resolve through `package.json` in both Vite and the standalone Bun tools.

[The web entry point](../src/Main.res) mounts the [ReScript application view](../src/lib/shell/App.res) in React. [The application runtime](../src/lib/shell/Runtime.res) owns the host connection, output, and cleanup. [EncounterPage](../src/lib/encounters/EncounterPage.res) renders the encounter settings. [DiagnosticsPage](../src/lib/diagnostics/DiagnosticsPage.res) loads when the Diagnostics tab opens.

The sidebar and nested panels use [BaseTabs](../src/ui/BaseTabs.res). Use the shared [select](../src/ui/SettingSelect.res), [switch](../src/ui/SwitchControl.res), and [button](../src/ui/BaseButton.res) for controls. [The settings controller](../src/lib/settings/SettingsController.res) owns committed values and reports persistence failures. React subscribes to its snapshots and those of the [live output](../src/lib/live/LiveOutput.res) and [diagnostic controller](../src/lib/diagnostics/DiagnosticController.res).

The [diagnostic timeline](../src/lib/timeline/TimelineList.res) measures its own width and uses [TimelineLayout](../src/lib/timeline/TimelineLayout.res) to fit rows and branch lanes. [OverlayPreview](../src/lib/overlay/OverlayPreview.res) uses the local canvas painter for training and replay. The [live surface controller](../src/lib/overlay/LiveSurfaceController.res) owns host delivery and cancellation. Both canvas paths use the shared drawing code and [frame timing](../src/lib/overlay/OverlayClock.res). [ConnectionPolicy](../src/lib/live/ConnectionPolicy.res) owns status selection, timeout and reconnect decisions. The [live connection controller](../src/lib/live/LiveConnection.res) schedules the watchdog, manages subscriptions and publishes one snapshot per update. [ReplayRecorder](../src/lib/diagnostics/ReplayRecorder.res) subscribes to recording state and cancels export when the tab closes.

[ReplayInspectionView](../src/lib/diagnostics/ReplayInspectionView.res) and [ReplayPlayback](../src/lib/diagnostics/ReplayPlayback.res) render the replay inspection tab in React. [The file inspection controller](../src/lib/diagnostics/ReplayFileInspection.res) validates recordings and stops publishing when the user cancels or replaces a file. [ReplayTimeline](../src/lib/diagnostics/ReplayTimeline.res) retains checkpoints for seeking. [ReplayPlaybackStore](../src/lib/diagnostics/ReplayPlaybackStore.res) schedules the recorded cursor independently of canvas rendering.

[SummerfordScenario](../src/lib/overlay/SummerfordScenario.res) owns the training commands and scene checkpoints. [SummerfordTraining](../src/lib/overlay/SummerfordTraining.res) uses [TrainingPlayback](../src/lib/overlay/TrainingPlayback.res) to advance the training clock and handle play, pause, and restart. The host receives the same frame shown in the browser preview. [TimelineDelivery](../src/lib/overlay/TimelineDelivery.res) calculates delivery statistics for both live and training frames.

## Commands

Run commands from the repository root. Use `bun run` to list scripts, [package.json](../package.json) for their definitions, and the [verification table](#verification-by-change) to choose checks for a change.

```sh
bun run test run tests/rescript/content/AuthoringCallbacks_test.res.js
bun run test run --coverage
```

[`Rangbot.slnx`](../Rangbot.slnx) builds the portable host, packet replay tool and host checks. [`Rangbot.Act.slnx`](../dotnet/Rangbot.Act.slnx) builds the ACT plugin and its smoke test executable. The portable projects run on .NET 11. The ACT plugin and smoke tool target .NET Framework 4.8. The web and ACT builds are independent.

| Command                                        | Result                                                                                      |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------- |
| `bun run build`                                | Production web bundle in `dist/`                                                            |
| `bun run build:host`                           | Portable host library in Release configuration                                              |
| `bun run build:act`                            | Merged ACT DLL and native loaders without web assets                                        |
| `bun run build:windows`                        | Fresh web and ACT outputs with licenses and manifest in `artifacts/windows-inputs/<label>/` |
| `bun run package:windows`                      | ZIP and checksum from that exact directory, without recompiling                             |
| `bun run check:dotnet` and `bun run check:act` | Compile and check formatting for each solution without running tests                        |
| `bun run test:host`                            | Host checks and packet replay through the ReScript engine                                   |
| `bun run test:content`                         | Content tests alone. Use `bun run check:content` to include static checks.                  |

Changes to shared C# source need both C# check commands because the two solutions compile it for different target frameworks.

`bun run check` runs the ReScript compiler and checks canonical formatting across application code, scripts and tests. Vite+ type-checks [vite.config.ts](../vite.config.ts) and [playwright.config.ts](../playwright.config.ts) and checks formatting across the remaining project files. Run `bun run format` to apply formatting. The `rescript_format` step in hk also checks changed ReScript files.

[Compiler warnings](https://rescript-lang.org/docs/manual/warning-numbers/) fail the build. [rescript.json](../rescript.json) enables all warnings with three exceptions. Warning 4 flags catch-all branches that deliberately handle unrelated variants. Warning 9 flags record patterns that select only the fields a callback needs. Warning 102 flags structural equality, including comparisons of options and variants. Use explicit comparisons for functions and opaque host objects. Keep exhaustive matches for domain decisions. Annotate ambiguous records at the function boundary or declaration so declaration order cannot select a different type.

Use `bunx rescript-tools reanalyze -dce` after a build to find unused exports. Review each candidate against Vite entry points, generated imports and externally consumed record fields before removal.

The cactbot importer runs under Node.js and uses TypeScript 7.1's synchronous API to inspect source in memory. If Bun redirects `node` to its own runtime, the importer starts Node.js from the remaining entries on `PATH`.

## ACT dependency isolation

ACT discovers plugin types before calling `InitPlugin`. Plugins share an AppDomain, where another plugin may resolve a dependency by simple name and supply an incompatible version. The [ACT project](../dotnet/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj) restores a pinned ILRepack tool and merges the host, managed dependencies and WebView2 SDK into `Rangbot.ActPlugin.dll` during a normal build. Only the public `Plugin` class implements ACT's plugin interface.

The [assembly check](../dotnet/Rangbot.ActPlugin/build/CheckActAssembly.cs) reads the merged DLL's PE metadata without loading it into MSBuild, so an x64 SDK can also check an x86 build. It rejects references outside ACT and the approved .NET Framework assemblies before copying the DLL to the output directory. If a package update leaves an external dependency, check the merge inputs. The unmerged compiler output under `obj/` is unsuitable for installation.

ACT scans every type and its interfaces before calling `InitPlugin`. .NET Framework requires WebView2's COM types marked with `TypeIdentifierAttribute` to remain public. [ILRepack.exclude](../dotnet/Rangbot.ActPlugin/build/ILRepack.exclude) preserves their visibility during the merge. The build checks this constraint because Mono can accept assemblies that fail discovery on .NET Framework.

ACT can load the merged DLL from bytes, leaving its assembly location empty. The host calls `CoreWebView2Environment.SetLoaderDllFolderPath` before creating the first control, using the ACT process architecture and the registered plugin directory. Keep the native loaders under `runtimes/win-{x86,x64,arm64}/native/` in both build output and ZIPs.

After `bun run check:act`, run the dependency smoke test on Windows against the unpacked ZIP or the complete `build:windows` directory. It checks ACT discovery, merged types, loader paths and failures, TOML, JSON and input serialization without opening a window. Both the full smoke test and the dependency test run the first bow match before other regex checks. The plugin and web client share [input configuration error cases](../tests/fixtures/input-config-errors.json).

```powershell
$plugin = Resolve-Path "artifacts/windows-inputs/$(git rev-parse HEAD)/Rangbot.ActPlugin.dll"
dotnet/Rangbot.ActPlugin/tests/bin/Debug/net48/HostSmoke.exe $plugin --dependencies
```

Run the same command with `--startup` to check WebView2 initialization on Windows.

## Windows releases

From a commit that contains the release workflow, push a `vYYYY.MM.DD` tag using the public release date in Korea Standard Time. Append `.1`, `.2`, and so on for later releases that day. Use a new version whenever a published ZIP changes.

```powershell
git tag -a v2026.11.26 -m "Rangbot 2026.11.26"
git push origin v2026.11.26
```

The **Windows release** workflow builds and packages without running tests. For tag pushes it attests the ZIP and attaches the ZIP and its SHA-256 checksum to a draft. Review both files, start the release notes with the game regions, exact builds and checks performed, then publish the draft. After a game patch, follow the [client update checks](client-updates.md).

For a build check, run **Windows release** manually in Actions and download the `rangbot-windows` artifact.

To verify a downloaded release ZIP, use its filename and tag:

```powershell
gh attestation verify rangbot-2026.11.26.zip --repo Bing-su/rangbot --signer-workflow Bing-su/rangbot/.github/workflows/release.yaml --source-ref refs/tags/v2026.11.26
```

On Windows or Linux, run both commands from the same checkout.

```sh
bun run build:windows
bun run package:windows
```

For a tagged build, append `--release v2026.11.26` to **both** commands from a clean checkout of the tag. Both output directories use the version as their label for tags and the full commit ID otherwise. A development build can include uncommitted edits. The packager checks the revision, version, file list and hashes against the build manifest, then writes `artifacts/windows/<label>/`. Both steps require a nonempty plugin DLL, web entry point, native WebView2 loaders for x86, x64 and ARM64, the project license, third-party attributions and WebView2 notices. Paths that differ only in case cannot coexist in the package. Move any existing output directory aside before repeating that step. Keep the build directory unchanged until packaging completes.

ZIP entries use stable ordering and a fixed local calendar date. The packager copies the merged DLL and license files unchanged. ILRepack can produce different DLL metadata on each build, so use the checksum distributed with the specific ZIP.

## Verification by change

| Changed area                   | Verification                                                                                                     |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------- |
| Web application                | `bun run check`; behavior tests for changed logic; `bun run build` when bundling is affected                     |
| Encounter, timeline or catalog | `bun run check:content`; replay cases for affected mechanics                                                     |
| Host or shared C#              | Both C# checks, `bun run test:host` and actual ACT checks for changed integration                                |
| Native development tool        | [Rust formatting, workspace tests and Clippy](client-updates.md#check-and-exercise), plus focused behavior tests |
| UI flow or overlay             | Browser tests plus game display/audio checks when platform behavior changes                                      |
| Documentation                  | Formatting, local links, source paths and any executable examples affected by the edit                           |

## UI translations

Add interface copy to the matching screen tables in [English](../src/locales/en.toml) and [Korean](../src/locales/ko.toml). Use nested tables for scene names, statuses or related messages. Keep both files in the same section order and add context comments when the same word can mean different things.

English defines the keys. An omitted Korean entry falls back to English. Unknown Korean keys, empty messages and mismatched interpolation variables fail validation. Translators can reorder variables to suit the sentence. Run `bun run test run tests/rescript/unit/AppLocalization_test.res.js` to check the catalogs.

## Repository layout

| Location                   | Responsibility                                                                  |
| -------------------------- | ------------------------------------------------------------------------------- |
| `src/engine`               | Parsing, ordered combat state, timeline execution and replay                    |
| `src/compiler`             | Compile encounter catalogs and KDL into data shared by live and replay sessions |
| `src/content`              | Authoring API, registration, shared responses and encounter content             |
| `dotnet/Rangbot.ActPlugin` | Windows ACT integration and native overlays                                     |
| `dotnet/Rangbot.Host`      | Transport, source adapters and packet decoding                                  |
| `src/lib`                  | UI, connection and overlay presentation                                         |
| `src/locales`              | Management UI catalogs                                                          |
| `src/resources`            | Game and protocol resources                                                     |
| `scripts`, `crates`        | Import, maintenance, packaging and development tools                            |
| `tests`                    | Unit and browser tests, host checks and shared test utilities                   |
| `tests/fixtures`           | Test data and checked authoring examples                                        |

Combat decisions use the engine's logical clock. Keep rendering, timers, storage and host communication at the edges so live input and replay exercise the same logic. Validate external data at boundaries and report unavailable evidence explicitly.

Position queries use source-clock deadlines and opaque request IDs. Keep deadlines, freshness requirements, cancellation and correlation consistent across the [web sender](../src/host/HostClient.res), [C# request parser](../dotnet/Rangbot.Host/Input/PositionQueryRequest.cs) and [shared input fixtures](../tests/fixtures/position-query-input.json). See [actor and query evidence](content-authoring.md#actor-and-query-evidence) for content behavior.

## Tests and dependencies

The optional source-runtime comparison runs against a cactbot checkout at the revision listed in the [third-party attributions](licenses/third-party-attributions.md#cactbot).

```sh
CACTBOT_SOURCE=/path/to/cactbot bun run test run tests/rescript/content/CactbotUpstreamParity_test.res.js
```

Without `CACTBOT_SOURCE`, the ordinary suite runs and skips the external comparison. Use a clean checkout of the pinned cactbot revision. The [parity cases](../tests/rescript/content/CactbotUpstreamParity_test.res) validate the checkout and exercise upstream `PopupText` with synthetic logs and mocked measurements. Their assertions describe scenario coverage and intentional differences. Timeline forecasts, real audio and Windows memory acquisition require separate checks.

Add regression cases for changed behavior, including failure and cancellation paths. Use recorded, redacted fixtures for protocol evidence and fast-check for invariants across valid sequences. Generate bounded inputs, and derive expected results independently of the production algorithm. Preserve a failing property's counterexample, seed, path and dependency version; convert it into a permanent regression before removing reproduction overrides.

Tests under `tests/rescript/encounters/` share modules inside each Vitest worker. Create a fresh session for each scenario. Put tests that change globals under `tests/rescript/content/` or `tests/rescript/unit/`, where Vitest isolates each suite.

Playwright runs the compiled ReScript suites under `tests/rescript/browser/specs/`. It builds the application into `.cache/playwright-dist` for regular app tests. Fixture pages and checks that inspect Vite source modules use the development server.

Install the default browser test runtime with `bunx playwright install --only-shell chromium`, then run `bun run test:browser`. For UI mode, install full Chromium with `bunx playwright install chromium` and run `bun run test:browser --ui`. UI mode uses the development server so reruns pick up source edits.

### Compare content compilation modes

Vite precompiles encounter TOML and KDL for production builds and the default unit tests. The bundle stores parameter lists only for messages that take arguments. On first access the loader restores the full contract from the merged English catalog keys. Each encounter stores its timeline plan as a separate DEFLATE stream inside the bundled data. Reading settings translations leaves the plan compressed. The first timeline access inflates and caches it synchronously. The development server reads the catalogs on first access and compiles message contracts and timelines on demand. Use `--mode runtime-content` to build the on-demand compiler version for comparison. Both paths use the same registered triggers and encounter order.

The [Vite content loader](../src/compiler/ViteContent.res) checks that each encounter directory has exactly one entry source and its generated module. It also rejects orphaned catalogs and timelines. If a rename leaves a stale module, check the source filename and run `bun run rescript clean` followed by `bun run rescript build`. Keep the source, both catalogs and any timeline together.

The registry reads encounter metadata up front and binds each encounter's rules and assets on first use. The ACT handshake prepares the rules before subscribing to ordered input. Binding validates declared message references in both languages. Run `bun run check:content` to exercise registered encounters and translation checks. Live output initializes and caches each encounter's translator on first use, so the first timeline row or alert can render and speak on the same input that produces it.

```sh
bun run build --mode runtime-content --outDir .cache/content-comparison/baseline
bun run build --outDir .cache/content-comparison/precompiled
bun run measure:startup .cache/content-comparison/baseline .cache/content-comparison/precompiled
bun run test run tests/rescript/content/BundledContentAssets_test.res.js
```

The [startup benchmark](../scripts/CompareContentStartup.res) reports time to render the Encounter tab and output sizes for both builds. Use its output for the sample counts and timings.

To open a fixture manually, start `bun run dev --host 127.0.0.1 --port 4173 --strictPort` and open a page such as `/tests/browser/structured-timeline.html`. Without the test host, its live section waits for ACT input. Unit coverage under ignored `coverage/` excludes browser and C# execution.

When updating Vite+, align its Vite alias, the Vitest override and coverage package with the installed toolchain. Update both catalogs when changing UI text. [AppI18n](../src/AppI18n.res) loads the catalogs and validates message placeholders.

## Import tooling

The cactbot importer creates drafts from paths supplied on the command line. It needs no central encounter list or recipe. Any source directory works, including an edited checkout or an exported copy without Git. Replace the quoted source path below with that directory:

```powershell
bun run import:cactbot inspect --source "path/to/cactbot" --encounter ui/raidboss/data/07-dt/raid/r1n --out .cache/cactbot-r1n-inspection
bun run import:cactbot timeline --source "path/to/cactbot" --encounter ui/raidboss/data/07-dt/raid/r1n --out .cache/cactbot-r1n
bun run import:cactbot resources --source "path/to/cactbot" --out .cache/cactbot-global-resources
```

`--encounter` is a source-relative path, with optional `.ts` or `.txt` suffix. Inspection also accepts trigger-only content without a sibling timeline. For multiple encounters, loop over source paths and use a separate output directory for each; no registration step is required.

| Command / output | Use                                                                                                                                                            |
| ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `inspect`        | Trigger/timeline inventory, readable report and message drafts                                                                                                 |
| `timeline`       | KDL and timeline-label catalogs when conversion is supported; otherwise source rows and diagnostics in `conversion.toml`                                       |
| `resources`      | All literal shared messages, English/Korean catalog drafts and unresolved-source diagnostics; defaults to `resources/outputs.ts`, overridable with `--outputs` |
| `messages.toml`  | Original translations, variable names and source locations; dynamic or incomplete entries remain review items                                                  |

Timeline titles default to the source trigger-set ID or filename; override with `--title`. Lifecycle selection recognizes unique hidden zero-time `InCombat` starts and `ActorControl` resets. Otherwise use `--start`/`--wipe` with source event IDs listed in `conversion.toml`, or author the final KDL manually. Placeholder sync IDs (`TODO`) and unsupported jumps, conditions or translations produce a report and a nonzero exit without writing new playable KDL; existing KDL is left unchanged.

Trigger output text is extracted under draft keys such as `R1N Mouser.combo`. Variables remain explicit; the tool does not supply encounter-specific direction/strategy values or convert callbacks. Timeline label catalogs and trigger-message drafts are separate so manual output choices do not become import recipes. Shared catalog drafts convert simple `${player}` placeholders to `{{player}}`; missing translations and complex expressions remain visible in `messages.toml` instead of receiving invented values.

Review the draft, then copy or merge what is useful into maintained content. Keep generated inventories and reports in the ignored cache. Record the upstream revision, paths and applicable notices in the [third-party attributions](licenses/third-party-attributions.md). Follow the [fixture provenance convention](../tests/fixtures/cactbot/README.md#find-the-original) for copied source files. Verify the maintained behavior with tests.

`--check` optionally compares output files without writing. Identical files may be regenerated; replacing different existing output requires `--force` or a new directory so hand-written changes are not lost accidentally. The importer never executes upstream callbacks. Ordinary builds and tests need no upstream checkout.

## Replay recording envelope

The [host](../dotnet/Rangbot.ActPlugin/GameInputSession.cs) assigns a fresh source ID on each page start. During a [live subscription](../src/lib/live/LiveConnection.res), only the first `inputStarted` for an ID starts a session. Ordered messages with a valid foreign source ID are ignored before payload decoding. An invalid or absent ID still fails input validation.

The [recording schema and recorder](../src/engine/ReplayRecording.res) own the versioned envelope, validation and retention limits. See [recording and exporting](ui-settings.md#diagnostics-and-recovery) and [local replay inspection](ui-settings.md#local-replay-inspection) for the user workflow.

- Start at router creation and keep the full prefix of ordered observations, including ticks, gaps and unavailable query replies. Start a fresh recording for source, manual context, content language or registered content changes. Automatic game-log language observations stay in the recording as ordered `logLanguageChanges`. Both inspection and timeline seeking apply them before the indexed input through `replay.recordedInputs`.
- The [input ordering rules](../src/engine/input/InputOrder.res) use JavaScript numbers for safe integer sequences and elapsed milliseconds. An explicit `sourceLost` closes the recording. A later input fails playback at its index and leaves earlier diagnostics available. A missing sequence causes a recoverable discontinuity.
- Keep `overlayEvent.payload` as a string to preserve large JSON integer tokens, and preserve the original query IDs and sample times. The recorder strips imported log payloads while retaining their ordering metadata for replay.
- Use [`Replay.runRecording(availableEncounters, recording)`](../src/engine/Replay.res) to validate input and restore the full encounter order. Query invocation offsets depend on that order, including encounters inactive in the recorded zone.
- The [build fingerprint](../scripts/BuildRevision.res) identifies web source and content. Replay executes the current code, so a changed fingerprint or changed query scheduling can prevent a comparison from reproducing historical output.

The [live connection tests](../tests/rescript/unit/LiveConnection_test.res) cover synthetic capture and replay through JSON round trips. Windows WebView2 download behavior requires a host check.

For a cross-runtime timing check, use `bun run replay:timeline-projection` and `btimeline compare --json` with the same KDL and normalized recording. Compare Rangbot's `events` by `eventId` and `atMs` with btimeline rows whose `action` is `event` by `event.id` and `at_ms`. The [shared fixtures](../tests/fixtures/timeline-contract) cover transitions, cancellation and recovery. The [Rangbot parity tests](../tests/rescript/unit/TimelineReplayParity_test.res) also exercise forecast behavior.

## Documentation maintenance

Update documentation in the same change as the behavior it describes. Keep each rule in its owning guide and link to it from other guides.

| Change                             | Update                                                                                                |
| ---------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Navigation or controls             | [Settings UI](ui-settings.md)                                                                         |
| Storage format or version handling | [Settings](settings.md), codec and persistence tests                                                  |
| Authoring API                      | [Content authoring](content-authoring.md), typed examples and their tests                             |
| KDL grammar or execution           | [Timeline reference](timeline-contract.md), reader/runtime tests and KDL examples                     |
| Catalog semantics                  | [Translation reference](translation-contract.md), catalogs and translation tests                      |
| CLI or file protocol               | [Client updates](client-updates.md) or [opcode JSON](opcode-json.md), schema/serializer and fixtures  |
| Imported source or dependency      | [Third-party attributions](licenses/third-party-attributions.md), notices and affected behavior tests |
| File move or renamed heading       | Inbound links, examples, imports and the [documentation index](index.md)                              |

Document stable behavior, failure modes and runnable examples. Link to manifests, schemas and tests for values and lists they already define. Put build-specific verification in release notes or the change that gathered the evidence. Keep raw captures and generated reports out of published documentation. Preserve required legal notices verbatim.
