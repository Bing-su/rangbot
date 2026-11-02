# Development

| Requirement | Version                        |
| ----------- | ------------------------------ |
| Bun         | 1.4.4                          |
| Node.js     | 24 or later, required by Vite+ |
| .NET SDK    | 10                             |

| Task                                                      | Command                                         |
| --------------------------------------------------------- | ----------------------------------------------- |
| Install dependencies                                      | `bun install --frozen-lockfile`                 |
| Start the web development server                          | `bun run dev`                                   |
| Build the web application                                 | `bun run build`                                 |
| Run web tests                                             | `bun run test`                                  |
| Verify bundled content and replay                         | `bun run check:content`                         |
| Install the browser for Playwright                        | `bunx playwright install --only-shell chromium` |
| Run browser tests                                         | `bun run test:browser`                          |
| Check web formatting, lint, TypeScript, and Svelte        | `bun run check`                                 |
| Format web files                                          | `bun run format`                                |
| Build and check C# formatting, analyzers, and host buffer | `bun run check:dotnet`                          |
| Format C# files                                           | `dotnet format Cactbot3.slnx`                   |

Vite+ and its Vite alias must be upgraded together; keep the Vitest override aligned with `vp toolchain vitest`. The main C# solution contains the portable input buffer and diagnostics; it is not an ACT plugin. The separate ACT host spike targets .NET Framework 4.8; production host compatibility remains to be established.

Browser fixture HTML files are Vite entry points, not standalone visualization documents. To inspect the structured fixture, run `bun run dev --host 127.0.0.1 --port 4173 --strictPort` and open [the server preview](http://127.0.0.1:4173/tests/browser/structured-timeline.html) in a browser. Direct file previews cannot perform the TypeScript/Svelte and raw KDL/TOML import transforms. Without the mocked host used by Playwright, the live section correctly waits for ACT input.

## Linux and Windows handoff

| Work                                                       | Where to continue                                  | Boundary                                                                                                                                                                                                                            |
| ---------------------------------------------------------- | -------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Engine, parsing, replay, content, localization, browser UI | Linux or Windows                                   | Use the commands above and the [engine contracts](engine.md). Preview and replay are synthetic; the experimental ACT spike also feeds selected live inputs into the engine.                                                         |
| ACT host implementation                                    | Either for source work; Windows for runtime checks | The spike needs an external ACT executable as `ActAssembly`. Its `net48` build and stub smoke test do not replace testing in ACT. See the [spike instructions](windows-host-spike.md).                                              |
| Live input and game overlay                                | Windows with ACT and the game                      | Confirm callback contents and source, end-to-end delivery, lifecycle, display scaling, monitor behavior, and a clean environment without OverlayPlugin. The [input audit](input-audit.md) separates observed data from assumptions. |
| Packaging and release                                      | Windows                                            | Verify installation, upgrades, retained settings, recovery, and compatibility on a clean machine before release.                                                                                                                    |

Git contains the source and synthetic fixtures; dependencies, build outputs, the ACT executable, local game logs, and the temporary diagnostic DLL used in ACT are not transferred. Rebuild on the destination machine and keep local logs and settings private. A diagnostic spike registered in an existing ACT installation may point to an ignored build output; it is not a release artifact.

## UI components

Tailwind CSS and shadcn-svelte are configured for the web application. Add components as needed with `bunx shadcn-svelte add button` (replace `button` with the desired component). Generated files are kept in `src/lib/shadcn` and excluded from linting; they remain subject to formatting and Svelte type checks. Keep project-authored code outside that directory.

## Translations

UI catalogs are human-authored TOML files in `src/locales`. They are parsed and validated before i18next initializes; English is the fallback language. Update the catalog schema in `src/i18n.ts` when adding messages. Project-owned structured content should use TOML where practical; keep formats required by external tools and protocols.

See [content authoring](content-authoring.md) for the synthetic encounter and replay workflow.

See [settings data](settings.md) for the portable versioned settings contract, and [Windows ACT host spike](windows-host-spike.md) for the external ACT reference and host validation procedure.

The [Windows validation and distribution handoff](windows-validation.md) includes the environment record, synthetic expected results, upgrade/rollback procedure and experimental packaging command. Its Windows-only observations remain pending.
