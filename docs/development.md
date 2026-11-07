# Development

## Work and evidence

| Area                                    | Start here                                                                                                                                                                                                                                                             |
| --------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Agent instructions                      | [AGENTS.md](../AGENTS.md) defines repository rules and required checks.                                                                                                                                                                                                |
| Maintainer and content author workflows | This guide covers development. [Content authoring](content-authoring.md) covers the registered encounter workflow.                                                                                                                                                     |
| Current behavior                        | [Engine](engine.md), [parser matrix](parser-matrix.md), [settings](settings.md), and [content provenance](content-provenance.md) describe their respective boundaries.                                                                                                 |
| Remaining work and release decisions    | The [first-release plan](implementation-plan.md) owns scope, workstreams, and exit criteria. Design and research notes supply context for those decisions.                                                                                                             |
| Automated evidence                      | Run the portable checks below. Dated results belong in [portable validation](linux-validation.md).                                                                                                                                                                     |
| Actual ACT and game evidence            | The [Windows host guide](windows-act-plugin.md) covers setup. Use [Windows validation](windows-validation.md) to run and record checks on the target environment. A maintainer uses that evidence to decide which environments and encounters to publish as supported. |

## Code and data

| Responsibility             | Location and boundary                                                                                                                                                                                                                                                                                                    |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Combat execution           | [Engine](../src/engine) owns parsing, ordered state, timeline execution, and replay.                                                                                                                                                                                                                                     |
| Host and presentation      | [ACT plugin](../src/Rangbot.ActPlugin) owns the Windows integration. [Host](../src/Rangbot.Host) owns transport and source adapters. [Web app](../src/app.svelte) and [UI modules](../src/lib) consume engine output.                                                                                                    |
| Encounter source           | [Encounters](../src/content/encounters) keep TypeScript rules next to their KDL timelines and TOML catalogs. [Pilots](../src/content/pilots) exercise experimental or acceptance scenarios.                                                                                                                              |
| Shared runtime data        | [UI catalogs](../src/locales), [game and protocol resources](../src/resources), and [host opcode profiles](../src/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml) live beside the systems that consume them. Follow the [resource](resource-plan.md) and [opcode](opcode-updates.md) guides for source and update policy. |
| Test and example data      | [Fixtures](../tests/fixtures) and [checked examples](examples) support verification and authoring. Keep raw captures and local settings out of Git.                                                                                                                                                                      |
| Tooling and generated code | [Scripts](../scripts) handle development, data updates, and packaging. Rust development tools live in [crates](../crates). Generated UI components live in [shadcn](../src/lib/shadcn).                                                                                                                                  |

## Prerequisites

| Requirement | Version                                 |
| ----------- | --------------------------------------- |
| Bun         | 1.4.4                                   |
| Node.js     | 24 or later, required by Vite+          |
| .NET SDK    | 10                                      |
| Rust        | Stable, for Rust development tools only |

| Task                                                      | Command                                                 |
| --------------------------------------------------------- | ------------------------------------------------------- |
| Install dependencies                                      | `bun install --frozen-lockfile`                         |
| Start the web development server                          | `bun run dev`                                           |
| Build the web application                                 | `bun run build`                                         |
| Run web tests                                             | `bun run test`                                          |
| Verify bundled content and replay                         | `bun run check:content`                                 |
| Install the browser for Playwright                        | `bunx playwright install --only-shell chromium`         |
| Run browser tests                                         | `bun run test:browser`                                  |
| Check web formatting, lint, TypeScript, and Svelte        | `bun run check`                                         |
| Format web files                                          | `bun run format`                                        |
| Build and check C# formatting, analyzers, and host buffer | `bun run check:dotnet`                                  |
| Format C# files                                           | `dotnet format Rangbot.slnx`                            |
| Check Rust formatting                                     | `cargo fmt --all -- --check`                            |
| Lint Rust tools                                           | `cargo clippy --workspace --all-targets -- -D warnings` |
| Test Rust tools                                           | `cargo test --workspace`                                |

Vite+ and its Vite alias must be upgraded together; keep the Vitest override aligned with `vp toolchain vitest`. The main C# solution builds the portable host and packet replay tool for .NET 10. For changes to the host or any shared C# source, run both `bun run check:dotnet` and `bun run check:act` after building the web app. The ACT project compiles the shared source for .NET Framework 4.8.

Browser fixture HTML files are Vite entry points, not standalone visualization documents. To inspect the structured fixture, run `bun run dev --host 127.0.0.1 --port 4173 --strictPort` and open [the server preview](http://127.0.0.1:4173/tests/browser/structured-timeline.html) in a browser. Direct file previews cannot perform the TypeScript/Svelte and raw KDL/TOML import transforms. Without the mocked host used by Playwright, the live section correctly waits for ACT input.

## Linux and Windows handoff

| Work                                                       | Where to continue                                  | Boundary                                                                                                                                                                                                                            |
| ---------------------------------------------------------- | -------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Engine, parsing, replay, content, localization, browser UI | Linux or Windows                                   | Use the commands above and the [engine contracts](engine.md). Preview and replay are synthetic; the experimental ACT spike also feeds selected live inputs into the engine.                                                         |
| ACT host implementation                                    | Either for source work; Windows for runtime checks | The plugin builds against the pinned ACT NuGet reference. Its `net48` build and stub smoke test do not replace testing in ACT. See the [ACT plugin instructions](windows-act-plugin.md).                                            |
| Live input and game overlay                                | Windows with ACT and the game                      | Confirm callback contents and source, end-to-end delivery, lifecycle, display scaling, monitor behavior, and a clean environment without OverlayPlugin. The [input audit](input-audit.md) separates observed data from assumptions. |
| Packaging and release                                      | Windows                                            | Verify installation, upgrades, retained settings, recovery, and compatibility on a clean machine before release.                                                                                                                    |

Git contains the source and synthetic fixtures; dependencies, build outputs, the ACT executable, local game logs, and the temporary diagnostic DLL used in ACT are not transferred. Rebuild on the destination machine and keep local logs and settings private. A diagnostic spike registered in an existing ACT installation may point to an ignored build output; it is not a release artifact.

## UI components

Tailwind CSS and shadcn-svelte are configured for the web application. Add components as needed with `bunx shadcn-svelte add button` (replace `button` with the desired component). Generated files are kept in `src/lib/shadcn` and excluded from linting; they remain subject to formatting and Svelte type checks. Keep project-authored code outside that directory.

## Utility libraries

Use platform APIs for straightforward operations and named utility functions when they make actual callers easier to read. Import functions directly from the relevant es-toolkit entry point, for example `import { partition, uniqBy } from "es-toolkit/array"`; no project wrapper or chain API is needed. The lockfile records the installed version.

| Library                                         | Decision                                                                                                                    | Repository use or boundary                                                                                            |
| ----------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| [es-toolkit](https://es-toolkit.dev/usage.html) | Added 1.53.1 (MIT). Provides typed utilities and supports tree shaking.                                                     | `partition` separates due and future alerts; `uniqBy` deduplicates normalized chat subscriptions in first-seen order. |
| [Remeda](https://remedajs.com/docs/)            | Evaluated; not added alongside es-toolkit. Its data-first/data-last and pipeline APIs overlap the current collection needs. | Prefer direct named functions for these callers; reconsider only for a concrete unmet need.                           |
| Zod and Immer                                   | Already installed; keep their existing validation and immutable-transition roles.                                           | Utility helpers do not replace boundary validation or source-specific update rules.                                   |

Keep event deduplication separate from collection helpers: identical log text does not prove duplicate game occurrences. Domain scheduling uses the runtime's logical clock; library debounce, throttle, delay and random helpers must not introduce ambient time or randomness into combat decisions. Review mutation, ordering, duplicate-key and special-property behavior at each call site before replacing protocol code. No performance improvement is claimed without repository measurements.

## Translations

UI catalogs are human-authored TOML files in `src/locales`. They are parsed and validated before i18next initializes; English is the fallback language. Update the catalog schema in `src/i18n.ts` when adding messages. Project-owned structured content should use TOML where practical; keep formats required by external tools and protocols.

See [content authoring](content-authoring.md) for the synthetic encounter and replay workflow.

See [settings data](settings.md) for the portable versioned settings contract, and [Windows ACT plugin](windows-act-plugin.md) for the external ACT reference and host validation procedure.

The [Windows validation and distribution handoff](windows-validation.md) includes the next-run checklist, environment record, expected results, upgrade/rollback procedure and experimental packaging command. Historical Windows/game observations and isolated loader checks are retained there; current-code live acceptance and release approval remain open.
