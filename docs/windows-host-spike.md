# Windows ACT host spike

`spikes/act-host` is an experiment, not the production plugin. It targets .NET Framework 4.8 because the historical cactbot plugin targeted that framework; a successful compile does not establish that the current ACT installation can load it. The spike has no OverlayPlugin dependency and does not copy or distribute ACT.

It uses the ACT-provided tab to count live and imported log callbacks separately. The tab initializes WebView2 and loads the built Svelte app through a [virtual host mapping](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/working-with-local-content). Through [WebView2 host messages](https://learn.microsoft.com/en-us/microsoft-edge/webview2/reference/javascript/webview), it sends counts and, after the page requests a new session, candidate live zone, player, cast, ability, and head-marker network lines to the local engine. It also forwards only the three exact Summerford test echo messages listed below, never arbitrary chat. Raw lines remain in bounded memory and are not displayed or saved. Imported logs only affect the count. The synthetic preview remains separate from the experimental live test.

The engine draws a vertical timeline and translated alert, including an optional composable Canvas scene, into a PNG frame for the independent, click-through WinForms window. The host checks the source, sequence, PNG dimensions and size, and source-clock expiry, and clears the overlay on navigation, loss, expiration, or missing updates. It retains only the current frame in memory. The window has a fixed position and size, displays up to six upcoming entries, and has no positioning controls. The Summerford candidate exercises timeline and text; Canvas instructions are exercised with a synthetic encounter in browser tests. Actual display, timing, transparency, and click-through behavior of this version still require Windows and game verification.

## Summerford test

After the plugin connects, enter Middle La Noscea so the engine receives a zone change. Enter these commands in the game:

| Echo                                     | Expected result                                                    |
| ---------------------------------------- | ------------------------------------------------------------------ |
| `/echo testNetRegexTimeline`             | The overlay shows four upcoming test timeline entries.             |
| `/echo cactbot test trigger countdown`   | A test alert appears after two seconds in the ACT tab and overlay. |
| `/echo cactbot 트리거 카운트다운 테스트` | The same delayed alert appears.                                    |

This implements only part of the original test encounter; see [content provenance](content-provenance.md). Commands outside this exact set are not forwarded. Do not share raw logs or character names when reporting results.

For live callbacks, the page also shows aggregate counts of candidate network and parsed zone/cast prefixes. These are prefix checks, not validated events or proof of which plugin produced the line; imported logs are not included in these shape counts. No original lines or names are displayed or stored.

The WebView requests that top-level navigation stay on its local HTTPS virtual host and that new windows be blocked. Navigation invalidates the old source; after reconnecting, the engine waits for a new zone record. A missed heartbeat, invalid input, or missing sequence clears live state. Verify these restrictions and the complete input path on Windows before relying on them.

## Build on Windows

Install the project's Bun, Node.js, and .NET SDK requirements and have an existing ACT installation. In PowerShell, build the web assets, set the ACT path, and build the spike:

```powershell
$env:ActAssembly = 'C:\path\to\Advanced Combat Tracker.exe'
bun install --frozen-lockfile
bun run build
dotnet build spikes/act-host/Cactbot3.ActSpike.csproj
dotnet format spikes/act-host/Cactbot3.ActSpike.csproj --verify-no-changes
```

The spike is intentionally outside the main solution because its build requires the user's ACT executable. The build output is `spikes/act-host/bin/Debug/net48/Cactbot3.ActSpike.dll`; keep its `web` directory, WebView2 dependencies, and runtime directories alongside it when testing. `Advanced Combat Tracker.exe` is referenced from the installation and is not copied into the output. WebView2 also requires an available runtime. Clear the session variable when finished with `Remove-Item Env:\ActAssembly`.

If NuGet is configured with only an offline source, restore the spike with `dotnet restore spikes/act-host/Cactbot3.ActSpike.csproj --source https://api.nuget.org/v3/index.json`, then build and format with `--no-restore`. This does not change the machine's NuGet configuration.

After a failed WebView2 dependency load, restart ACT before testing a corrected build. .NET Framework can cache failed assembly bindings for the process, so re-adding the corrected plugin may repeat an earlier error. See [host research](host-research.md) for the reproduced failure.

To check loading without changing an ACT installation, build the smoke test and pass it the built spike DLL:

```powershell
dotnet build spikes/act-host/tests/HostSmoke.csproj
& spikes/act-host/tests/bin/Debug/net48/HostSmoke.exe (Resolve-Path spikes/act-host/bin/Debug/net48/Cactbot3.ActSpike.dll)
```

The test loads the plugin from bytes, checks input JSON serialization and overlay message validation under .NET Framework, and uses a stub ACT object to exercise dependency resolution and two start/stop cycles. The overlay validation check has only been compiled on Linux so far. The test does not run a WebView message loop, initialize real ACT plugins, or establish live compatibility.

## Record on the Windows machine

| Check          | Evidence to record                                                                                                                                                                                                                                                                           |
| -------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Environment    | Windows, ACT and FFXIV ACT plugin versions; game region and log language; spike commit and build result.                                                                                                                                                                                     |
| Load           | Whether ACT loads the DLL and displays its supplied tab and running status. Record any error exactly.                                                                                                                                                                                        |
| WebView2       | Whether the tab shows the built synthetic preview, loads its assets, resizes with the tab, and reinitializes after disable and re-enable. Record runtime, dependency, and initialization errors.                                                                                             |
| Host messages  | Whether the experimental counts on the web page agree with the ACT tab while the encounter preview remains explicitly synthetic.                                                                                                                                                             |
| Input shapes   | With the Korean client running, observe which candidate prefix counts increase. Record aggregate counts and environment; do not treat them as validated event contents.                                                                                                                      |
| Live input     | With the FFXIV ACT plugin enabled and OverlayPlugin absent, whether live lines increment the live counter.                                                                                                                                                                                   |
| Engine path    | After entering the candidate zone, verify that matching live casts reach the separate experimental alert area; check that reload, loss, malformed input, and imports do not leave stale alerts. Do not rely on the partial candidate for combat.                                             |
| Imported input | Whether importing a log increments the import counter separately from live input.                                                                                                                                                                                                            |
| Lifecycle      | Disable and re-enable repeatedly; verify the tab and counters behave correctly and no duplicate subscriptions remain.                                                                                                                                                                        |
| Overlay        | Verify alert, timeline, and grid frames from suitable encounter content, including expiry, loss, reload, and disable. Verify PNG rendering, transparency, click-through, focus, DPI, monitor placement, bright/dark scenes, and display mode. The current E3N candidate only exercises text. |

Do not infer specific event types or region support from a counter. Verify the contents of representative inputs separately with appropriate consent, then update [the input audit](input-audit.md). If the spike fails to load, retain the error and environment details before changing framework or host design.

On Windows, a diagnostic build based on `feb8f3b` initialized in ACT 3.8.5.288 after a restart, displayed the synthetic preview and matching zero counters, and passed one disable/re-enable cycle with other plugins present. The web build, 38 unit tests, and 11 browser tests also passed. The initial [live observation](#windows-and-game-observation-2026-10-30) does not satisfy all host-spike checks; see [host research](host-research.md) for the earlier initialization failure.

## Windows and game observation: 2026-10-30

After restarting with build `6319247`, the user reported that the Summerford timeline and delayed alert appeared. The initially unresponsive attempt could not be reproduced after the restart; its cause is unknown. A provided ACT display log contained the expected parsed test echo. This observation does not independently establish the callback's raw format, overlay location, or the other Summerford features.

| Check                  | Result                                                                                                                                                                                                                                                                                                                                    |
| ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Environment            | Windows 10.0.26300; ACT 3.8.5.288; FFXIV ACT plugin 3.0.3.4; Korean game client; borderless window mode. The loaded spike was an instrumented build based on `feb8f3b`. Game version and display scaling were not recorded.                                                                                                               |
| Live callbacks         | With the game running, the live counter rose from 104 to 154. ACT's tab and the WebView page both displayed 257 live and 0 imported at the same observation. The overlay displayed live counts over the game.                                                                                                                             |
| Overlay                | The black counter label was visible over the game; the surrounding color-keyed area appeared transparent. The user dragged a game window's title bar from underneath the visible label, confirming click-through at that position.                                                                                                        |
| OverlayPlugin disabled | After disabling OverlayPlugin, its status showed `Finalized`; the spike's tab and WebView both increased from 347 to 369 live callbacks, with 0 imported. OverlayPlugin was re-enabled and returned to `Initialised`. Its assembly had already been loaded in the ACT process, so this is not a clean installation without OverlayPlugin. |

These counts show ACT callbacks, not the identity or contents of individual game events. The test did not establish which lines came from the FFXIV plugin, encounter support, imported-log behavior, non-activation, multiple monitors or DPI behavior, or readability across bright and dark scenes.
