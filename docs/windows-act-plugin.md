# Windows ACT plugin

`src/Rangbot.ActPlugin` builds the Rangbot plugin that ACT loads. It targets .NET Framework 4.8 and uses the ACT-provided tab and a separate WinForms overlay. Windows compatibility is tracked in the [validation record](windows-validation.md).

Windows/game observations from October 30–31 are retained at the end of this guide. The [evidence ledger and remaining-work classification](windows-validation.md#retained-windows-evidence) distinguish those observations from implementation gaps, changed-code revalidation and first live acceptance. "Pending" for a current path does not erase an earlier build's recorded result.

It uses the ACT-provided tab to count live and imported log callbacks separately. The tab initializes WebView2 and loads the built Svelte app through a [virtual host mapping](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/working-with-local-content). Through [WebView2 host messages](https://learn.microsoft.com/en-us/microsoft-edge/webview2/reference/javascript/webview), it sends counts and, after the page requests a new session, numbered live log records and supported host messages to the local engine. GameLog lines are forwarded only when they match the registered encounters' bounded exact, prefix or suffix rules. Matching emotes can contain a character name; raw lines remain in bounded memory and are not displayed or saved. The current player name is held in session memory when supplied and may appear in a timeline label; it is not saved to settings or diagnostics. Imported logs do not execute encounter rules. See the [parser matrix](parser-matrix.md) for per-format forwarding, independent production, and verification status. Open **Diagnostics → Full Test** for live host checks and isolated previews, **Plugin Log** for diagnostic events, or **Packet Capture** for explicitly selected capture and replay operations. **Settings** opens by default with Overlay, Audio and Language tabs.

The experimental tab selects the structured Summerford test in Middle La Noscea (territory 86). Earlier Windows runs observed zone changes and the older test output. The current initial-territory snapshot and replacement structured routing need the [current-code checks](windows-validation.md#what-remains-and-why); those older observations are not treated as missing history.

The engine shows the live timeline in the ACT tab and draws the same timeline and translated alerts, including an optional composable Canvas scene, into a PNG frame for the independent, click-through WinForms window. The host checks the source, sequence, PNG dimensions and size, and source-clock expiry, and clears the overlay on navigation, loss, expiration, or missing updates. It retains only the current frame in memory. Use the ACT tab's positioning button to drag the gray overlay, then finish positioning to restore click-through. The position is stored in the WebView profile and restored if it remains visible on a connected monitor; Windows restart verification is pending. The window uses a frame rendered at the selected scale and displays up to six upcoming entries. The Summerford candidate exercises timeline and text; Canvas instructions are exercised with a synthetic encounter in browser tests. A Windows user confirmed movement and click-through after positioning; the ACT-tab live timeline and window scaling still require Windows verification.

## Summerford test

Connect the plugin and enter Middle La Noscea. Use the column matching the game-log language. Times are relative to the start echo and approximate. For an initial smoke test, send the start echo, observe the warnings, then send the reset echo.

| Time         | English command                     | Korean command                                   | Expected result                                                                                                                                           |
| ------------ | ----------------------------------- | ------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 0 s          | `/echo testNetRegexTimeline`        | `/echo 여름여울 타임라인 시작`                   | Start the fight and opening phase. The stack warning is due at 1 s, Long Castbar speech at 4 s, Final Sting warning at 6 s and hidden Death alarm at 9 s. |
| 1.8 s        | `/echo sf sync`                     | `/echo 여름여울 동기화`                          | Correct the opening phase clock.                                                                                                                          |
| 3 s          | `/echo sf reaction`                 | `/echo 여름여울 반응`                            | Start a phase-local sequence. Its reaction row is due 0.5 s later.                                                                                        |
| 4.2 s        | `/echo sf left` or `/echo sf right` | `/echo 여름여울 왼쪽` or `/echo 여름여울 오른쪽` | Select one route. Run the other route on a fresh pull.                                                                                                    |
| 6.2 s        | `/echo sf merge`                    | `/echo 여름여울 합류`                            | Observe the convergence row.                                                                                                                              |
| 9.2 s        | `/echo sf cycle`                    | `/echo 여름여울 반복`                            | Enter the cycle phase and start repeating rows.                                                                                                           |
| 13.2 s       | `/echo sf exit`                     | `/echo 여름여울 반복 종료`                       | Exit the loop before the third pulse.                                                                                                                     |
| 14.5 s       | `/echo sf complete`                 | `/echo 여름여울 구간 완료`                       | Close the phase while leaving the fight running.                                                                                                          |
| 16 s         | `/echo sf finish`                   | `/echo 여름여울 시연 종료`                       | Finish the fight and clear the timeline.                                                                                                                  |
| During a run | `/echo testNetRegexTimelineReset`   | `/echo 여름여울 타임라인 초기화`                 | Clear the timeline and cancel pending cues.                                                                                                               |

In separate runs, try bowing and bidding farewell to a striking dummy, and starting then cancelling an in-game countdown. During the opening phase, clapping and using psych on the dummy exercise sound and speech. Record the actual emote text and countdown producer in the [Windows validation record](windows-validation.md).

Concurrent alerts remain visible until their individual expiry. The ACT tab lists them all; the overlay displays at most four alert rows and summarizes any additional alerts. It may show fewer rows when diagrams need more room. Embedded raster images can look softer when enlarged.

This implements only part of the original test encounter; see [content provenance](content-provenance.md). Other chat messages are not forwarded. Do not share raw logs or character names when reporting results.

During an active Summerford pull, `/poke` counts pokes and `/laugh` emits one alert per five seconds. Start a new pull after a reset to verify the count restarts. The current parser and host filter are covered by synthetic inputs. Record actual emote and countdown delivery during Windows validation.

The experimental speech path uses [Web Speech synthesis](https://learn.microsoft.com/en-us/microsoft-edge/dev-guide/multimedia/web-speech-api) and can be muted in the ACT tab. Each new spoken callout interrupts the previous one; input loss, reset, zone change, or muting cancels it. Language follows the translated content. The preference is stored in the WebView profile; persistence across ACT restarts is not yet verified. Voice availability, autoplay behavior, and actual audio in WebView2 have not been verified on Windows.

The clap sound uses the original CC0 effect, with its [provenance](licenses/power-up.md) recorded separately. Sound effects can be muted independently of speech. WebView2 playback and autoplay restrictions still require Windows verification.

To verify the named combatant watch, start a Summerford pull near a striking dummy and enter `/echo sf watch` on an English client or `/echo 여름여울 근접 감시` on a Korean client. Begin outside the 5-unit threshold and approach the dummy within 50 seconds. Expect one proximity alert. Repeat from outside the threshold and reset the pull before approaching. Expect no alert after the reset. The watch uses the FFXIV plugin's public combatant list and reports only the measured distance and sample time. Record the threshold, cancellation and missing-target checks in the Windows validation record.

During an active Summerford pull, enter `/echo sf hp` or `/echo 여름여울 HP 확인` to read the local player's current and maximum HP through the shared query. Compare the two values with the game HUD. Repeat after taking damage or changing maximum HP so the test exercises a fresh sample. If the alert reports unavailable HP, record the game region, build and reader status. Keep the observation open for that environment until a fresh sample can be verified.

For live callbacks, the page also shows aggregate counts of candidate network and parsed zone/cast prefixes. These are prefix checks, not validated events or proof of which plugin produced the line; imported logs are not included in these shape counts. The counts do not display original lines or names.

The page shows up to 100 recent diagnostic events with time and severity, including connection, timeout, input loss or error, and overlay errors. These entries are held only in page memory and do not contain raw game logs or exception text. They are cleared when the page reloads or the plugin is disabled. Errors that prevent the page itself from loading remain in ACT's plugin status rather than this list.

A separate in-memory list keeps up to 100 recently generated, non-expired alert keys, severity, and whether the alert was audio-only. It does not record interpolated values, player names, or raw log lines; it is cleared when the page reloads or the plugin is disabled.

The WebView requests that top-level navigation stay on its local HTTPS virtual host and that new windows be blocked. Navigation invalidates the old source. A new connection attempts an initial territory snapshot; otherwise the engine waits for a new zone record. A missed heartbeat, invalid input, or missing sequence clears live state. After a heartbeat timeout, renewed host status messages trigger a fresh input session; the previous timeline and zone are not restored. Verify these restrictions and the complete input path on Windows before relying on them.

The same repository worker reads `GetGameVersion` and queues a `GameVersion` message on the ordered input stream. It publishes the first known build and subsequent changes for the active source, including when packet callbacks are unavailable or the territory is unknown. An unavailable version is retried at the snapshot cadence. Results from a superseded connection, process, or territory are discarded. The portable host checks cover repository access and queue serialization. The .NET Framework smoke test covers the host scheduling path when run on Windows.

The host also subscribes to the FFXIV plugin's public `NetworkReceived` event and produces 257 batches, 259, 262 and 266–271 as ACT display records on that stream. The build must come from the same plugin instance. The decoder checks the declared and actual lengths, opcode, and build before reading fields. Process changes clear the selected build, and plugin replacement and shutdown detach both subscriptions.

| Pinned build           | Profiles in the producer manifest | Packet families                                                                                                  |
| ---------------------- | --------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `2026.10.16.0000.0000` | Global                            | MapEffect batches, CEDirector, RSVData, NpcYell, BattleTalk2, Countdown, CountdownCancel, ActorMove, ActorSetPos |
| `2026.10.06.0000.0000` | Chinese and Korean                | MapEffect batches, CEDirector, RSVData, NpcYell, BattleTalk2, Countdown, CountdownCancel, ActorMove, ActorSetPos |
| `2026.09.14.0000.0000` | Traditional Chinese               | MapEffect batches, CEDirector, RSVData, NpcYell, BattleTalk2, Countdown, CountdownCancel, ActorMove, ActorSetPos |

Header offsets, payload fields, conversion formulas and opcode profiles follow the [pinned OverlayPlugin source](https://github.com/OverlayPlugin/OverlayPlugin/tree/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core). The [MIT notice](licenses/overlayplugin-mit.txt) accompanies the adapted code. Portable tests use synthetic packets. Live Windows capture and coexistence with another producer of the same numbered records still require verification. The intended validation setup runs ACT and FFXIV_ACT_Plugin with OverlayPlugin removed.

Use the [opcode update plan](opcode-updates.md) when the game build or the pinned producer table changes.

The initial snapshot uses the FFXIV ACT plugin's [public repository interface](https://github.com/ravahn/FFXIV_ACT_Plugin/wiki/Project-Releases,-DLLs,-and-public-interfaces). It requires exactly one loaded, started plugin, a running game process, and a nonzero territory ID. Input continues while the query runs. An observed zone change or source loss invalidates its result. The repository worker also checks that one active process owns the territory, build and locale reads. A failed or slow query is retried at most once per second until the first zone record, snapshot, or input loss. At most one plugin query can remain in progress, including a timed-out query. This path has not yet been verified in Windows: test connecting while already in Middle La Noscea, then repeat with the FFXIV plugin stopped and during a zone transition. Inputs arriving before the snapshot can still be missed by the encounter engine while its zone is unknown.

The host also attempts to subscribe to the FFXIV plugin's public `ProcessChanged` event. Once live game observations have been queued, even before the first territory, a process change or removal of the subscribed plugin queues source loss. Reconnection starts with a fresh source and territory. Startup metadata and parser diagnostics alone leave the initial territory query eligible to retry. The handler is detached on plugin replacement or shutdown. If the event is unavailable, normal log input continues without process-change detection. A process change before registration can be missed, and Windows acceptance still needs to check startup notification order when game records precede process identification, and whether older notifications can follow a newer repository observation. Once repository metadata identifies a process, a late notification for that same process leaves the source active. A different process or a confirmed detach detected by the repository invalidates the prior source before publishing new metadata. An unavailable repository read does not by itself establish detachment. Fake event and host smoke checks cover subscription and removal locally, but actual process exit, switching, plugin ordering and disable/re-enable still require Windows verification.

## Build on Windows

Install the project's Bun, Node.js, and .NET SDK requirements. In PowerShell, build the web assets and the ACT plugin:

```powershell
bun install --frozen-lockfile
bun run build
dotnet build src/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj
dotnet format src/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj --verify-no-changes
```

The plugin targets .NET Framework 4.8 and uses the pinned `AdvancedCombatTracker` NuGet package as a build reference. The build output is `src/Rangbot.ActPlugin/bin/Debug/net48/Rangbot.ActPlugin.dll`; keep the full build output together, including its `web` directory, managed dependencies, and runtime directories when testing. The ACT executable is not copied into the plugin output. Runtime testing still requires ACT and WebView2.

The ACT plugin compiles the shared `Rangbot.Host` sources into its own assembly so ACT can discover its types before the dependency resolver is registered. Portable checks and the packet replay tool compile those same sources through the `Rangbot.Host` project targeting `net10.0`. The packaged plugin embeds the remaining managed dependencies.

The repository NuGet configuration restores the pinned Jint package from its preview feed and other dependencies from NuGet.org. It does not change the machine’s NuGet configuration.

For a packaged ZIP, extract the entire archive and select **Rangbot.ActPlugin.dll** in ACT. It is the only DLL at the archive root. Keep the `webview2/` and `web/` folders alongside it. The plugin embeds its other managed dependencies.

When upgrading from an earlier build, exit ACT and extract the new ZIP into a separate directory. Open ACT, remove the old `Rangbot.ActSpike.dll` entry in **Plugins → Plugin Listing**, and add **Rangbot.ActPlugin.dll** from the new directory. Keep the previous installation directory available if you need to switch back.

After a failed WebView2 dependency load, restart ACT before testing a corrected build. An early spike could not resolve WebView2 from its empty assembly location. Looking up the path from ACT’s plugin list got past that failure, then initialization raised an invalid-path exception. Loading the failed build before the corrected build reproduced the exception in an isolated .NET Framework process. The corrected build passed in a fresh process. This is consistent with process-local binding failure caching. [Runtime binding behavior](https://learn.microsoft.com/en-us/dotnet/framework/deployment/how-the-runtime-locates-assemblies#step-2-checking-for-previously-referenced-assemblies).

To check loading without changing an ACT installation, build the smoke test and pass it the built ACT plugin DLL:

```powershell
dotnet build src/Rangbot.ActPlugin/tests/HostSmoke.csproj
& src/Rangbot.ActPlugin/tests/bin/Debug/net48/HostSmoke.exe (Resolve-Path src/Rangbot.ActPlugin/bin/Debug/net48/Rangbot.ActPlugin.dll)
```

The test loads the plugin from bytes, enumerates its types before initialization, checks input JSON serialization and overlay message validation under .NET Framework, and uses a stub ACT object to exercise dependency resolution and two start/stop cycles. To test the packaged build, pass the DLL from the extracted ZIP instead of the debug build path above. The test does not run a WebView message loop, initialize real ACT plugins, or establish live compatibility.

With the web build present, `bun run check:act` compiles and checks formatting for both .NET Framework projects. The pinned reference is ACT 3.8.4.287; verify binding and behavior against the actual installed ACT version, including its binding redirect. A stub smoke test does not establish live compatibility.

## Record on the Windows machine

| Check          | Evidence to record                                                                                                                                                                                                                                                                                                                       |
| -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Environment    | Windows, ACT and FFXIV ACT plugin versions; game region and log language; plugin commit and build result.                                                                                                                                                                                                                                |
| Load           | Whether ACT loads the DLL and displays its supplied tab and running status. Record any error exactly.                                                                                                                                                                                                                                    |
| WebView2       | Whether the tab shows the built synthetic preview, loads its assets, resizes with the tab, and reinitializes after disable and re-enable. Record runtime, dependency, and initialization errors.                                                                                                                                         |
| Host messages  | Whether the experimental counts on the web page agree with the ACT tab while the encounter preview remains explicitly synthetic.                                                                                                                                                                                                         |
| Input shapes   | With the Korean client running, observe which candidate prefix counts increase. Record aggregate counts and environment; do not treat them as validated event contents.                                                                                                                                                                  |
| Live input     | With the FFXIV ACT plugin enabled and OverlayPlugin absent, whether live lines increment the live counter.                                                                                                                                                                                                                               |
| Engine path    | After entering the candidate zone, verify that matching live casts reach the separate experimental alert area; check that reload, loss, malformed input, and imports do not leave stale alerts. Do not rely on the partial candidate for combat.                                                                                         |
| Imported input | Whether importing a log increments the import counter separately from live input.                                                                                                                                                                                                                                                        |
| Lifecycle      | Disable and re-enable repeatedly; verify the tab and counters behave correctly and no duplicate subscriptions remain.                                                                                                                                                                                                                    |
| Overlay        | Verify alert, timeline, and grid frames from suitable encounter content, including expiry, loss, reload, and disable. Verify PNG rendering, transparency, click-through, focus, DPI, monitor placement, bright/dark scenes, and display mode. Summerford exercises timeline, text and audio. Use the diagnostic preview for grid frames. |

Do not infer specific event types or region support from a counter. Verify the contents of representative inputs separately with appropriate consent, then update [the input audit](input-audit.md). If the plugin fails to load, retain the error and environment details before changing framework or host design.

On Windows 10.0.26300 with ACT 3.8.5.288 and FFXIV ACT plugin 3.0.3.4, a diagnostic build based on `feb8f3b` initialized after restarting ACT, displayed the synthetic preview and matching zero counters, and passed one disable/re-enable cycle with other plugins present. The web build, 38 unit tests, and 11 browser tests also passed. The [later live observation](#windows-and-game-observation-2026-10-30) covers a separate validation scope.

## Windows and game observation: 2026-10-30

After restarting with build `6319247`, the user reported that the Summerford timeline and delayed alert appeared. The initially unresponsive attempt could not be reproduced after the restart; its cause is unknown. A provided ACT display log contained the expected parsed test echo. This observation does not independently establish the callback's raw format, overlay location, or the other Summerford features.

| Check                  | Result                                                                                                                                                                                                                                                                                                                                    |
| ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Environment            | Windows 10.0.26300; ACT 3.8.5.288; FFXIV ACT plugin 3.0.3.4; Korean game client; borderless window mode. The loaded spike was an instrumented build based on `feb8f3b`. Game version and display scaling were not recorded.                                                                                                               |
| Live callbacks         | With the game running, the live counter rose from 104 to 154. ACT's tab and the WebView page both displayed 257 live and 0 imported at the same observation. The overlay displayed live counts over the game.                                                                                                                             |
| Overlay                | The black counter label was visible over the game; the surrounding color-keyed area appeared transparent. The user dragged a game window's title bar from underneath the visible label, confirming click-through at that position.                                                                                                        |
| OverlayPlugin disabled | After disabling OverlayPlugin, its status showed `Finalized`; the spike's tab and WebView both increased from 347 to 369 live callbacks, with 0 imported. OverlayPlugin was re-enabled and returned to `Initialised`. Its assembly had already been loaded in the ACT process, so this is not a clean installation without OverlayPlugin. |

These counts show ACT callbacks, not the identity or contents of individual game events. The test did not establish which lines came from the FFXIV plugin, encounter support, imported-log behavior, non-activation, multiple monitors or DPI behavior, or readability across bright and dark scenes.

## Windows and game observation: 2026-10-31

With build `41438a2`, ACT showed the spike as running. After a zone change and the Summerford test echoes, a user-provided screenshot showed the spike's four Korean timeline entries and countdown-test alert at the upper left of the game. The user reported that they disappeared over time and clicks passed through to the game. The existing cactbot overlay was also active and appeared separately. This run does not establish exact timing or operation without OverlayPlugin for this build.

After disabling OverlayPlugin, the user initially saw no output. After fully restarting ACT, they reported that the spike's timeline and alert appeared with OverlayPlugin still disabled. The cause of the initial failure is unknown. This is an observation with the plugin disabled, not a test on a machine where it is absent.

With the positioning build, the user confirmed that the overlay could be moved. They also reported another intermittent lack of output, followed by successful output after toggling OverlayPlugin; two subsequent timeline commands both worked without further changes. These observations do not establish the failure's cause or demonstrate that toggling OverlayPlugin fixes it.

A subsequent ACT startup reproduced the input failure while live callback counts continued increasing. A temporary diagnostic build identified the failure as a heartbeat timeout. This identifies the failure path, not why the heartbeat was delayed. After the automatic recovery change, the user restarted ACT and confirmed the test timeline appeared without disabling and re-enabling the spike.

The user later reported that click-through after positioning and multi-monitor behavior worked. The monitor arrangement, display scaling, and exact steps were not recorded; this does not establish behavior across all configurations.

A later user-provided ACT screenshot showed the recent diagnostics panel with connection-start and connection-established entries in newest-first order. The live counter and parsed zone/cast prefix counts were visible, and the page showed a connected status. The screenshot does not exercise timeout, recovery, or error entries in the diagnostic panel.
