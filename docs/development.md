# Development

This guide owns repository setup, check commands and contribution workflow. User installation is covered by the [Windows guide](windows-act-plugin.md); encounter work starts with [content authoring](content-authoring.md).

## Requirements

Use versions compatible with the checked-out manifests. Install dependencies from the lockfile.

| Tool                                        | Version source / requirement                                                                                                                      |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| Bun                                         | `packageManager` in [package.json](../package.json)                                                                                               |
| Node.js                                     | Required by the installed Vite+ toolchain; Node.js 24 or later for this configuration                                                             |
| .NET SDK                                    | .NET 10 SDK, with the target framework in [Directory.Build.props](../Directory.Build.props)                                                       |
| ACT build references                        | [ActBuild.props](../dotnet/Rangbot.ActPlugin/ActBuild.props) and [Rangbot.ActPlugin.csproj](../dotnet/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj) |
| Rust                                        | Stable toolchain compatible with [Cargo.toml](../Cargo.toml) and [Cargo.lock](../Cargo.lock)                                                      |
| Windows, ACT, FFXIV_ACT_Plugin and WebView2 | Required for live plugin checks                                                                                                                   |

```powershell
bun install --frozen-lockfile
bun run dev
```

## Commands

Run from the repository root. [package.json](../package.json) defines the Bun scripts; keep this table aligned when changing them.

| Task                                              | Command                                                 |
| ------------------------------------------------- | ------------------------------------------------------- |
| Build web assets                                  | `bun run build`                                         |
| Check web formatting, lint, types and Svelte      | `bun run check`                                         |
| Format web files                                  | `bun run format`                                        |
| Run unit tests once                               | `bun run test run`                                      |
| Run one test file                                 | `bun run test run src/content/authoring.test.ts`        |
| Verify registered content and authoring contracts | `bun run check:content`                                 |
| Collect unit coverage                             | `bun run test run --coverage`                           |
| Install the browser test runtime                  | `bunx playwright install --only-shell chromium`         |
| Run browser tests                                 | `bun run test:browser`                                  |
| Build and check portable C# host/replay           | `bun run check:dotnet`                                  |
| Build and check ACT projects                      | `bun run check:act`                                     |
| Check Rust formatting                             | `cargo fmt --all -- --check`                            |
| Lint Rust tools                                   | `cargo clippy --workspace --all-targets -- -D warnings` |
| Test Rust tools                                   | `cargo test --workspace`                                |
| Package a Windows development ZIP                 | `bun run package:windows`                               |

[`Rangbot.slnx`](../Rangbot.slnx) builds the portable host, packet replay tool and host checks. [`Rangbot.Act.slnx`](../dotnet/Rangbot.Act.slnx) builds the ACT plugin and its smoke test executable. Build the web assets before building the ACT solution. Changes to shared C# source need both C# check commands because the two solutions compile it for different target frameworks.

`vp check` and `vp lint` use the Oxlint and tsrs versions bundled with `vite-plus`. When upgrading Vite+, match the direct `@oxlint/plugins` dependency used by the local lint rules to the bundled version.

## Windows releases

Rangbot uses the public release date in Korea Standard Time. Tag the first release of the day as `vYYYY.MM.DD`. Append `.1`, `.2`, and so on for subsequent releases that day. Publish a new version whenever the contents of a published ZIP change.

From a clean checkout of the release commit:

```powershell
git tag -a v2026.11.26 -m "Rangbot 2026.11.26"
bun run package:windows --release v2026.11.26
```

The release command requires the specified tag to point to `HEAD`. It builds the web assets and ACT plugin on Windows or Linux. The ZIP and `.sha256` checksum go in `artifacts/windows/<version>/`. The ZIP name, `manifest.json` and plugin diagnostics show the release version. The manifest also records the full commit SHA as `revision`. The Windows DLL file version has four numeric parts, with revision `0` for the first release of the day.

`bun run package:windows` produces a development ZIP and checksum under `artifacts/windows/<revision>/`, named by the `HEAD` commit SHA. Existing output directories are protected from overwrite, and a failed build can be retried with the same command.

Run `bun run check:content` separately to verify registered content. Begin the release notes with the game regions and exact builds checked, and state the verification performed, such as live ACT checks or capture replay. See the [client update checks](client-updates.md) after a game patch.

## Verification by change

| Changed area                   | Verification                                                                                 |
| ------------------------------ | -------------------------------------------------------------------------------------------- |
| Web application                | `bun run check`; behavior tests for changed logic; `bun run build` when bundling is affected |
| Encounter, timeline or catalog | `bun run check:content`; replay cases for affected mechanics                                 |
| Host or shared C#              | Both C# checks after the web build; actual ACT checks for changed integration                |
| Native development tool        | Rust checks and focused behavior tests                                                       |
| UI flow or overlay             | Browser tests plus game display/audio checks when platform behavior changes                  |
| Documentation                  | Formatting, local links, source paths and any executable examples affected by the edit       |

## UI translations

Add interface copy to the matching screen tables in [English](../src/locales/en.toml) and [Korean](../src/locales/ko.toml). Use nested tables for scene names, statuses or related messages. Keep both files in the same section order and add context comments when the same word can mean different things.

English defines the keys. An omitted Korean entry falls back to English. Unknown Korean keys, empty messages and mismatched interpolation variables fail validation. Translators can reorder variables to suit the sentence. Run `bun run test run src/i18n.test.ts` to check the catalogs.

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

Position queries carry `sourceId|issuedSequence|requestId|maxAgeMs|expiresAtMs|notBeforeMs|required|selection` after the `rangbot:query-positions:` command prefix. `issuedSequence` is the nonnegative safe-integer input sequence that issued this attempt. `requestId` is an opaque, connection-local correlation token (1–128 ASCII letters, digits, `_`, `.`, `:`, `-`); its format never determines ordering. The restricted alphabet keeps the delimiter protocol and JSON reply safe. The host validates source/order separately and echoes the ID unchanged. `maxAgeMs` and `expiresAtMs` are nonnegative safe integers in source-clock milliseconds. The engine supplies the absolute deadline, including any shorter watch deadline, so bridge latency never renews the budget. Actor queries reuse a satisfying cache or request one shared scan, then wait for periodic samples until that deadline. The inclusive `notBeforeMs` defaults to zero; `required` is an empty or comma-separated list of `heading` and `health` (actor/NPC selectors only). Missing requested fields or samples before the lower bound keep acquisition pending; an empty NPC selection remains a valid result. There are at most 4096 pending actor queries per host session. The engine retains timeout delivery and validates freshness again on receipt. Cancellation uses `rangbot:cancel-position-query:sourceId|requestId`; closed owners, territory/player/source changes and page teardown discard pending acquisition. The shared memory scan itself continues for other consumers. The session matches the pending ID and requires a reply sequence later than the issue sequence. Retry attempts use distinct IDs. Update the TypeScript sender, C# parser and ACT bridge fixtures together when this internal protocol changes.

## Tests and dependencies

The optional source-runtime comparison runs against a cactbot checkout at the revision listed in the [third-party attributions](licenses/third-party-attributions.md#cactbot).

```sh
CACTBOT_SOURCE=/path/to/cactbot bun run test --run tests/unit/content/cactbot-runtime-parity.test.ts
```

Without `CACTBOT_SOURCE`, these external comparison cases are skipped; the ordinary regression suite still runs without a checkout. The comparison verifies the source revision and rejects modified runtime/content files. It executes upstream `PopupText` with synthetic logs and mocked host measurements, replacing browser display/audio boundaries rather than reproducing trigger scheduling. R8N cases compare English/Korean text, onset, duration and speech, plus missing actor/heading outcomes. R12S Stone III cases explicitly check the early generic advice, later direction-only speech and missing-position differences against the source, including each implementation's Korean wording. R11S cases verify normal and missed-transition-cast inputs through the next personal-tether-dependent stack warning, explicitly recording the improved recovery behavior. Windurst cases check all three platform callouts after movement in both languages and the deliberate omission of old-platform advice during a failed refresh. These tests do not exercise upstream timeline forecasts, real audio devices or Windows memory acquisition.

Add regression cases for changed behavior, including failure and cancellation paths. Use recorded, redacted fixtures for protocol evidence and fast-check for invariants across valid sequences. Generate bounded inputs, and derive expected results independently of the production algorithm. Preserve a failing property's counterexample, seed, path and dependency version; convert it into a permanent regression before removing reproduction overrides.

Tests under `src/content/encounters/` share modules inside each Vitest worker. Create a fresh session for each scenario. Put tests that mock modules or change globals with the isolated tests under `tests/unit/content/`.

Playwright builds the application into `.cache/playwright-dist` and uses that build for regular app tests. Fixture pages and checks that inspect Vite source modules use the development server.

For Playwright UI mode, install full Chromium with `bunx playwright install chromium`, then run `bun run test:browser --ui`. In UI mode, all tests use the development server so reruns pick up source edits.

### Compare content compilation modes

Vite precompiles encounter TOML and KDL for production builds and the default unit tests. The development server uses Vite's file discovery to track additions and removals, then compiles the data during encounter registration. Use `--mode runtime-content` to build the registration-time version for comparison. Both paths use the same TypeScript triggers and encounter order.

```sh
bun run build --mode runtime-content --outDir .cache/content-comparison/baseline
bun run build --outDir .cache/content-comparison/precompiled
bun scripts/compare-content-startup.ts .cache/content-comparison/baseline .cache/content-comparison/precompiled
bun run test run src/compiler/bundled-content.test.ts
```

The benchmark serves both builds over uncompressed loopback HTTP. After one warm-up per build, it alternates the order across 20 samples per build, launching a fresh Chromium process for each sample. It measures from navigation until the selected Encounter tab has a layout box. The JSON report includes individual timings, total and JavaScript sizes, and per-file gzip estimates.

To open a fixture manually, start `bun run dev --host 127.0.0.1 --port 4173 --strictPort` and open a page such as `/tests/browser/structured-timeline.html`. Without the test host, its live section waits for ACT input. Unit coverage under ignored `coverage/` excludes browser and C# execution.

When updating Vite+, align its Vite alias, the Vitest override and coverage package with the installed toolchain. Use project shadcn-svelte controls; generated components stay under `src/lib/shadcn` and remain subject to formatting and Svelte checks. UI message changes update both catalogs and the schema in [i18n.ts](../src/i18n.ts).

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

Timeline titles default to the source trigger-set ID or filename; override with `--title`. Lifecycle selection recognizes unique hidden zero-time `InCombat` starts and `ActorControl` resets. Otherwise use `--start`/`--wipe` with source event IDs listed in `conversion.toml`, or author the final KDL manually. Unsupported jumps, conditions or translations produce a report and a nonzero exit without writing new playable KDL; existing KDL is left unchanged.

Trigger output text is extracted under draft keys such as `R1N Mouser.combo`. Variables remain explicit; the tool does not supply encounter-specific direction/strategy values or convert callbacks. Timeline label catalogs and trigger-message drafts are separate so manual output choices do not become import recipes. Shared catalog drafts convert simple `${player}` placeholders to `{{player}}`; missing translations and complex expressions remain visible in `messages.toml` instead of receiving invented values.

Review the draft, then copy or merge what is useful into maintained content. Keep generated inventories and reports in the ignored cache. Record the upstream revision, paths and applicable notices in the [third-party attributions](licenses/third-party-attributions.md). Keep unmodified fixture sources in their fixture README and verify the maintained behavior with tests.

`--check` optionally compares output files without writing. Identical files may be regenerated; replacing different existing output requires `--force` or a new directory so hand-written changes are not lost accidentally. The importer never executes upstream callbacks. Ordinary builds and tests need no upstream checkout.

## Replay recording envelope

The internal `replayRecordingSchema` in `src/engine/replay-recording.ts` defines version 1 of a JSON recording. It reuses the ordered input protocol and session context; it does not serialize engine snapshots or executable content.

| Field             | Meaning                                                                                                                 |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------- |
| `formatVersion`   | `1`; reject unsupported versions                                                                                        |
| `revision`        | Source fingerprint of the web engine/content used to produce the recording, including uncommitted changes               |
| `encounterIds`    | All registered encounter IDs in their original order, resolved from that revision                                       |
| `sourceId`        | Input source used when creating the recorded session                                                                    |
| `context`         | Original log language and strategy options                                                                              |
| `contentLanguage` | Language used to present combat guidance, independent of log language                                                   |
| `inputs`          | Ordered protocol inputs from session creation, including initial observations, ticks, source loss and every query reply |

After JSON parsing, use `replay.runRecording(availableEncounters, recording)`. It validates the envelope, resolves all recorded encounter IDs from the available registry and restores their recorded order. Missing or duplicate registrations are errors. Available encounters not present in the recording are ignored. Replay always executes the loaded code, including when the recorded revision differs. Registration order determines query invocation offsets, including entries inactive in the current zone; loading only the active encounter would lose replies. The existing adapter continues to reject wrong sources or reversed sequences and handles observed gaps as discontinuities. Preserve query IDs, sample times and unavailable replies. Keep `overlayEvent.payload` as a string so JSON integer tokens are not rounded.

A recording must begin with a fresh router and include every subsequent input. Enabling collection midway cannot recreate earlier assignments from the current world snapshot. A recorder must stop explicitly when its retention limit is reached rather than silently discard the beginning. Changing registered content, source or context requires a new recording; ordinary territory transitions remain inputs within the same recording. The live recorder and raw-export controls enforce these boundaries.

`createReplayRecorder` provides bounded in-memory collection for that integration. Its default limit is 8 MiB of compact UTF-8 JSON, including metadata and separators; this is an export-size limit, not a JavaScript heap-size measurement. `append` validates and owns each input, returning `recording`, `limit` or `invalidInput`. Reaching the limit or receiving malformed, wrong-source, reversed-sequence or backwards-time input stops collection permanently without discarding the prefix. Observed sequence gaps remain available to the router's discontinuity handling. `stop` ends a recording without replacing an existing failure/limit status. `snapshot` returns an independent copy; avoid requesting it per frame. The caller must create the recorder at router creation, stop it on context changes and surface its status. The live connection implements that lifecycle; the diagnostics panel supplies explicit recording and raw-export controls.

This format retains raw observations, including names and identifiers. It is not the filtered diagnostic-copy format. The recording panel offers only raw downloads. Nothing is uploaded automatically.

The recorder clears `line`/`payload` for `log`/`overlayEvent` inputs marked `imported: true` before retaining or sizing them. The live adapter skips these payloads before parsing; retaining their source, time, sequence and import flag preserves both engine frames and `skippedImport` outcomes. This does not remove private information from ordinary live observations. Existing recordings remain readable and are not silently rewritten on import.

Exports retain original live names, IDs, timestamps and log text. There is no sharing transformation, public-name allowlist or automatic upload. Recordings can contain private information; review files before sending them to anyone. Export serializes a validated independent snapshot in a short-lived worker; success, failure and panel teardown terminate that worker. Snapshot copying and worker dispatch still run on the main thread, so maximum-size export is not guaranteed to fit a frame budget. Windows WebView2 download behavior and latency remain unverified.

The live connection arms one capture for the next fresh source. Context or content-language changes, source replacement/loss, failure and unsubscribe close recording without discarding its prefix. Re-arming retains the previous recording until a new source starts. Discard releases retained inputs without resetting combat processing.

The source fingerprint covers web source, public assets, dependency lockfile and build configuration, including uncommitted source. It excludes tests and documentation. Development source edits force a reload and discard in-memory recordings, so export before editing. The fingerprint identifies source contents, not identical toolchains or Windows host binaries.

For comparisons across versions, the diagnostics inspector displays recorded/current fingerprints when they differ. Format, input and registration validation still apply. It always executes current code and translations in the recorded content language; it does not load historical code or reconstruct the old output. Query scheduling or registration internals can change across versions, so recorded query replies may no longer match new requests. An observed difference requires investigation, not automatic attribution to a regression. No migration of incompatible recording formats is implied.

The [live connection tests](../src/lib/live/live-connection.test.ts) capture R8N, Windurst, R11S and R12S excerpts through the actual recorder and replay their JSON round trips. Both content languages retain independently expected warnings and timing, captured frames and forecasts. Stale/fresh replies and cut-start follow-up guidance are covered. These are synthetic excerpts, not whole gameplay captures or live-host validation.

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

Document stable behavior, failure modes and runnable examples. Keep toolchain versions in project manifests where possible; label protocol versions when they are part of the contract. Keep investigation logs, task plans, machine-specific results, raw captures and generated reports outside published documentation. Preserve required legal notices verbatim.
