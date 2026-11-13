# Development

This guide owns repository setup, check commands and contribution workflow. User installation is covered by the [Windows guide](windows-act-plugin.md); encounter work starts with [content authoring](content-authoring.md).

## Requirements

Use versions compatible with the checked-out manifests. Install dependencies from the lockfile.

| Tool                                        | Version source / requirement                                                                                                           |
| ------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| Bun                                         | `packageManager` in [package.json](../package.json)                                                                                    |
| Node.js                                     | Required by the installed Vite+ toolchain; Node.js 24 or later for this configuration                                                  |
| .NET SDK                                    | Must build the target framework in [Rangbot.Host.csproj](../dotnet/Rangbot.Host/Rangbot.Host.csproj)                                   |
| ACT build references                        | [Rangbot.ActPlugin.csproj](../dotnet/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj) and [Directory.Build.props](../Directory.Build.props) |
| Rust                                        | Stable toolchain compatible with [Cargo.toml](../Cargo.toml) and [Cargo.lock](../Cargo.lock)                                           |
| Windows, ACT, FFXIV_ACT_Plugin and WebView2 | Required for live plugin checks                                                                                                        |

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
| Collect unit coverage                             | `bun run test:coverage`                                 |
| Install the browser test runtime                  | `bunx playwright install --only-shell chromium`         |
| Run browser tests                                 | `bun run test:browser`                                  |
| Build and check portable C# host/replay           | `bun run check:dotnet`                                  |
| Build and check ACT projects                      | `bun run check:act`                                     |
| Check Rust formatting                             | `cargo fmt --all -- --check`                            |
| Lint Rust tools                                   | `cargo clippy --workspace --all-targets -- -D warnings` |
| Test Rust tools                                   | `cargo test --workspace`                                |
| Package a revisioned Windows ZIP                  | `powershell -File scripts/package-windows.ps1`          |

Build web assets before ACT checks. Changes to shared C# source need both C# check commands because the portable host and ACT plugin compile it for different target frameworks. The packaging script builds assets and release binaries, validates registered content and includes license notices; output is under ignored `artifacts/windows/<revision>/`.

| Changed area                   | Verification                                                                                 |
| ------------------------------ | -------------------------------------------------------------------------------------------- |
| Web application                | `bun run check`; behavior tests for changed logic; `bun run build` when bundling is affected |
| Encounter, timeline or catalog | `bun run check:content`; replay cases for affected mechanics                                 |
| Host or shared C#              | Both C# checks after the web build; actual ACT checks for changed integration                |
| Native development tool        | Rust checks and focused behavior tests                                                       |
| UI flow or overlay             | Browser tests plus game display/audio checks when platform behavior changes                  |
| Documentation                  | Formatting, local links, source paths and any executable examples affected by the edit       |

## Repository layout

| Location                   | Responsibility                                                      |
| -------------------------- | ------------------------------------------------------------------- |
| `src/engine`               | Parsing, ordered combat state, timeline execution and replay        |
| `src/content`              | Authoring API, registration, shared responses and encounter content |
| `dotnet/Rangbot.ActPlugin` | Windows ACT integration and native overlays                         |
| `dotnet/Rangbot.Host`      | Transport, source adapters and packet decoding                      |
| `src/lib`                  | UI, connection and overlay presentation                             |
| `src/locales`              | Management UI catalogs                                              |
| `src/resources`            | Game and protocol resources                                         |
| `scripts`, `crates`        | Import, maintenance, packaging and development tools                |
| `tests`                    | Shared fixtures, host checks and browser tests                      |
| `docs/examples`            | Public examples checked alongside runtime code                      |

Combat decisions use the engine's logical clock. Keep rendering, timers, storage and host communication at the edges so live input and replay exercise the same logic. Validate external data at boundaries and report unavailable evidence explicitly.

Position queries carry `sourceId|issuedSequence|requestId|maxAgeMs|expiresAtMs|notBeforeMs|required|selection` after the `rangbot:query-positions:` command prefix. `issuedSequence` is the nonnegative safe-integer input sequence that issued this attempt. `requestId` is an opaque, connection-local correlation token (1–128 ASCII letters, digits, `_`, `.`, `:`, `-`); its format never determines ordering. The restricted alphabet keeps the delimiter protocol and JSON reply safe. The host validates source/order separately and echoes the ID unchanged. `maxAgeMs` and `expiresAtMs` are nonnegative safe integers in source-clock milliseconds. The engine supplies the absolute deadline, including any shorter watch deadline, so bridge latency never renews the budget. Actor queries reuse a satisfying cache or request one shared scan, then wait for periodic samples until that deadline. The inclusive `notBeforeMs` defaults to zero; `required` is an empty or comma-separated list of `heading` and `health` (actor/NPC selectors only). Missing requested fields or samples before the lower bound keep acquisition pending; an empty NPC selection remains a valid result. There are at most 4096 pending actor queries per host session. The engine retains timeout delivery and validates freshness again on receipt. Cancellation uses `rangbot:cancel-position-query:sourceId|requestId`; closed owners, territory/player/source changes and page teardown discard pending acquisition. The shared memory scan itself continues for other consumers. The session matches the pending ID and requires a reply sequence later than the issue sequence. Retry attempts use distinct IDs. Update the TypeScript sender, C# parser and ACT bridge fixtures together when this internal protocol changes.

## Tests and dependencies

Add regression cases for changed behavior, including failure and cancellation paths. Use recorded, redacted fixtures for protocol evidence and fast-check for invariants across valid sequences. Generate bounded inputs, and derive expected results independently of the production algorithm. Preserve a failing property's counterexample, seed, path and dependency version; convert it into a permanent regression before removing reproduction overrides.

Browser fixture pages require Vite's transforms. Start `bun run dev --host 127.0.0.1 --port 4173 --strictPort` and open the fixture through that server, for example `/tests/browser/structured-timeline.html`. Without the test host, its live section waits for ACT input. Unit coverage under ignored `coverage/` excludes browser and C# execution.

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

Review the draft, then copy or merge what is useful into maintained content. Inventories and reports can stay in the ignored cache. No manifest, checksum refresh or exact regeneration is required after editing content. Keep source attribution and licenses as described in [provenance](content-provenance.md), and test the resulting behavior.

`--check` optionally compares output files without writing. Identical files may be regenerated; replacing different existing output requires `--force` or a new directory so hand-written changes are not lost accidentally. The importer never executes upstream callbacks. Ordinary builds and tests need no upstream checkout.

## Documentation maintenance

Update documentation in the same change as the behavior it describes. Keep each rule in its owning guide and link to it from other guides.

| Change                        | Update                                                                            |
| ----------------------------- | --------------------------------------------------------------------------------- |
| Navigation or controls        | [Settings UI](ui-settings.md) or [overlay controls](overlay-controls.md)          |
| Storage format or migration   | [Settings](settings.md), codec and migration tests                                |
| Authoring API                 | [Content authoring](content-authoring.md), typed examples and their tests         |
| KDL grammar or execution      | [Timeline reference](timeline-contract.md), reader/runtime tests and KDL examples |
| Catalog semantics             | [Translation reference](translation-contract.md), catalogs and translation tests  |
| CLI or file protocol          | The relevant opcode guide, schema/serializer and fixtures                         |
| Imported source or dependency | [Provenance](content-provenance.md), required notices and affected behavior tests |
| File move or renamed heading  | Inbound links, examples, imports and the [documentation index](index.md)          |

Document stable behavior, failure modes and runnable examples. Keep toolchain versions in project manifests where possible; label protocol versions when they are part of the contract. Keep investigation logs, task plans, machine-specific results, raw captures and generated reports outside published documentation. Preserve required legal notices verbatim.
