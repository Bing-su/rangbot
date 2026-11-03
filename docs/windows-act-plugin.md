# Windows ACT plugin

`src/Rangbot.ActPlugin` builds the Rangbot plugin that ACT loads. It targets .NET Framework 4.8 and uses the ACT-provided tab and a separate WinForms overlay. Windows compatibility is tracked in the [validation record](windows-validation.md).

It uses the ACT-provided tab to count live and imported log callbacks separately. The tab initializes WebView2 and loads the built Svelte app through a [virtual host mapping](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/working-with-local-content). Through [WebView2 host messages](https://learn.microsoft.com/en-us/microsoft-edge/webview2/reference/javascript/webview), it sends counts and, after the page requests a new session, candidate live zone, player, party, player-stat, cast, ability, and head-marker lines to the local engine. GameLog lines are forwarded only when they match the registered encounters' bounded exact, prefix or suffix rules. Matching emotes can contain a character name; raw lines remain in bounded memory and are not displayed or saved. The current player name is held in session memory when supplied and may appear in a timeline label; it is not saved to settings or diagnostics. Imported logs only affect the count. Open **Diagnostics → Full Test** for live host checks and isolated previews, **Plugin Log** for diagnostic events, or **Packet Capture** for explicitly selected capture and replay operations. **Settings** opens by default with Overlay, Audio and Language tabs.

The experimental tab selects the Summerford test or E3N synthetic-replay candidate from the current territory. Other territories select no encounter; E3N now contains the pinned trigger/timeline rows with documented lifecycle differences and is not verified for combat. Switching encounters has synthetic browser coverage but still requires a Windows test.

The engine shows the live timeline in the ACT tab and draws the same timeline and translated alerts, including an optional composable Canvas scene, into a PNG frame for the independent, click-through WinForms window. The host checks the source, sequence, PNG dimensions and size, and source-clock expiry, and clears the overlay on navigation, loss, expiration, or missing updates. It retains only the current frame in memory. Use the ACT tab's positioning button to drag the gray overlay, then finish positioning to restore click-through. The position is stored in the WebView profile and restored if it remains visible on a connected monitor; Windows restart verification is pending. The window uses a frame rendered at the selected scale and displays up to six upcoming entries. The Summerford candidate exercises timeline and text; Canvas instructions are exercised with a synthetic encounter in browser tests. A Windows user confirmed movement and click-through after positioning; the ACT-tab live timeline and window scaling still require Windows verification.

## Summerford test

After the plugin connects, enter Middle La Noscea if the zone is still unknown. Enter these commands in the game:

| Echo                                                                       | Expected result                                                                                                                                                                                    |
| -------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/echo testNetRegexTimeline`                                               | The overlay shows upcoming test timeline entries.                                                                                                                                                  |
| `/echo cactbot test trigger countdown`                                     | A test alert appears after two seconds in the ACT tab and overlay.                                                                                                                                 |
| `/echo cactbot 트리거 카운트다운 테스트`                                   | The same delayed alert appears.                                                                                                                                                                    |
| `/echo test sync1` or `/echo 테스트 싱크1`                                 | Resynchronize an active test timeline to 25 seconds within its 30-second window.                                                                                                                   |
| `/echo test sync2`, `test sync3`, or `test sync4`                          | Jump to the loop, repeat part of it, or advance beyond the visible test entries when the corresponding timing window is open. Korean `테스트 싱크2`, `테스트 싱크3`, and `테스트 싱크4` also work. |
| `/echo cactbot test response` or `/echo cactbot 응답 테스트`               | Show three concurrent text alerts: alarm 1, alert 2, and info 3. The response requests speech for 4; actual WebView2 audio requires Windows verification.                                          |
| `/echo cactbot test config` or `/echo cactbot 설정 테스트`                 | Show the Summerford test output value configured in the ACT tab.                                                                                                                                   |
| `/echo cactbot lang` or `/echo cactbot 언어`                               | Show the selected game-log language, including `unknown` when it has not been chosen.                                                                                                              |
| `/echo cactbot test combatant cast` or `/echo cactbot 스킬 시전 테스트`    | Report the next observed cast's source and ability IDs once. This cannot inspect a cast already underway.                                                                                          |
| `/echo cactbot test watch` or `/echo cactbot 탐지 테스트`                  | After selecting the game-log language, approach a striking dummy within five game units. A single proximity alert should appear within the 50-second watch.                                        |
| `/echo cactbot test outputStrings` or `/echo cactbot outputStrings 테스트` | Show the local first name and localized job when identity, job and party membership are known; unknown fields show `???`.                                                                          |

The timeline emits the Angry Dummy stack alert two seconds before its entry and the hidden Death alarm at 37 seconds. After the Angry Dummy entry, the delayed test waits ten seconds, then measures a further three-second wait; tick scheduling can make the displayed elapsed value slightly longer. Repeating the synchronization echo moves the timeline but does not rearm already-fired timeline alerts; a reset, zone change, or lost connection starts a new session.

Concurrent alerts remain visible until their individual expiry. The ACT tab lists them all; the overlay displays at most four alert rows and summarizes any additional alerts. It may show fewer rows when diagrams need more room. Embedded raster images can look softer when enlarged.

This implements only part of the original test encounter; see [content provenance](content-provenance.md). Other chat messages are not forwarded. Do not share raw logs or character names when reporting results.

The original test also starts when bowing to a striking dummy or on the localized `Engage!` GameLog after a countdown, resets when saying goodbye, counts pokes, produces alerts for laughing or psyching it up, and requests speech and a sound effect when clapping. Laughing is suppressed for five seconds after a matching alert. Matching English and Korean GameLog text is implemented with synthetic tests; actual emote and engage callback formats still require Windows verification. This does not implement the original Countdown or CountdownCancel event types.

The experimental speech path uses [Web Speech synthesis](https://learn.microsoft.com/en-us/microsoft-edge/dev-guide/multimedia/web-speech-api) and can be muted in the ACT tab. Each new spoken callout interrupts the previous one; input loss, reset, zone change, or muting cancels it. Language follows the translated content. The preference is stored in the WebView profile; persistence across ACT restarts is not yet verified. Voice availability, autoplay behavior, and actual audio in WebView2 have not been verified on Windows.

The clap sound uses the original CC0 effect, with its [provenance](licenses/power-up.md) recorded separately. Sound effects can be muted independently of speech. WebView2 playback and autoplay restrictions still require Windows verification.

The proximity watch uses the FFXIV plugin's public combatant list, and sends only the measured distance to the engine. The diagnostic history records when a watch starts and when it expires without a match; it does not record names or coordinates. Unavailable data produces no alert; the ACT plugin implementation, game coordinates, polling behavior and cancellation still need Windows verification. If the target is not found, check that the selected game-log language matches the client.

For live callbacks, the page also shows aggregate counts of candidate network and parsed zone/cast prefixes. These are prefix checks, not validated events or proof of which plugin produced the line; imported logs are not included in these shape counts. The counts do not display original lines or names.

The page shows up to 100 recent diagnostic events with time and severity, including connection, timeout, input loss or error, and overlay errors. These entries are held only in page memory and do not contain raw game logs or exception text. They are cleared when the page reloads or the plugin is disabled. Errors that prevent the page itself from loading remain in ACT's plugin status rather than this list.

A separate in-memory list keeps up to 100 recently generated, non-expired alert keys, severity, and whether the alert was audio-only. It does not record interpolated values, player names, or raw log lines; it is cleared when the page reloads or the plugin is disabled.

The WebView requests that top-level navigation stay on its local HTTPS virtual host and that new windows be blocked. Navigation invalidates the old source. A new connection attempts an initial territory snapshot; otherwise the engine waits for a new zone record. A missed heartbeat, invalid input, or missing sequence clears live state. After a heartbeat timeout, renewed host status messages trigger a fresh input session; the previous timeline and zone are not restored. Verify these restrictions and the complete input path on Windows before relying on them.

The same repository worker reads `GetGameVersion` and queues a `GameVersion` message on the ordered input stream. It publishes once per active source and observed process lifetime, and can publish even when the territory is unknown or a zone log has already arrived. An unavailable version is retried at the snapshot cadence. Results from a superseded connection, process, or territory are discarded. The portable host checks cover repository access and queue serialization. The .NET Framework smoke test covers the host scheduling path when run on Windows.

The host also subscribes to the FFXIV plugin's public `NetworkReceived` event and produces 257 batches, 259, 262 and 266–271 as ACT display records on that stream. The build must come from the same plugin instance. The decoder checks the declared and actual lengths, opcode, and build before reading fields. Process changes clear the selected build, and plugin replacement and shutdown detach both subscriptions.

| Pinned build           | Profiles in the producer manifest | Packet families                                                                                                  |
| ---------------------- | --------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `2026.10.16.0000.0000` | Global                            | MapEffect batches, CEDirector, RSVData, NpcYell, BattleTalk2, Countdown, CountdownCancel, ActorMove, ActorSetPos |
| `2026.10.06.0000.0000` | Chinese and Korean                | MapEffect batches, CEDirector, RSVData, NpcYell, BattleTalk2, Countdown, CountdownCancel, ActorMove, ActorSetPos |
| `2026.09.14.0000.0000` | Traditional Chinese               | MapEffect batches, CEDirector, RSVData, NpcYell, BattleTalk2, Countdown, CountdownCancel, ActorMove, ActorSetPos |

Header offsets, payload fields, conversion formulas and opcode profiles follow the [pinned OverlayPlugin source](https://github.com/OverlayPlugin/OverlayPlugin/tree/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core). The [MIT notice](licenses/overlayplugin-mit.txt) accompanies the adapted code. Portable tests use synthetic packets. Live Windows capture and coexistence with another producer of the same numbered records still require verification. The intended validation setup runs ACT and FFXIV_ACT_Plugin with OverlayPlugin removed.

Use the [opcode update plan](opcode-updates.md) when the game build or the pinned producer table changes.

The initial snapshot uses the FFXIV ACT plugin's [public repository interface](https://github.com/ravahn/FFXIV_ACT_Plugin/wiki/Project-Releases,-DLLs,-and-public-interfaces). It requires exactly one loaded, started plugin, a running game process, and a nonzero territory ID. Input continues while the query runs; an observed zone change or source loss invalidates its result. A failed or slow query is retried at most once per second until the first zone record, snapshot, or input loss. At most one plugin query can remain in progress, including a timed-out query. This path has not yet been verified in Windows: test connecting while already in Middle La Noscea, then repeat with the FFXIV plugin stopped and during a zone transition. Inputs arriving before the snapshot can still be missed by the encounter engine while its zone is unknown.

The host also attempts to subscribe to the FFXIV plugin's public `ProcessChanged` event. Once a zone has been observed, a process change or removal of the subscribed plugin queues source loss; a fresh zone record is then required. The handler is detached on plugin replacement or shutdown. If the event is unavailable, normal log input continues without process-change detection. A process change before registration can be missed, and the ordering of process notifications against already queued ACT logs is not established. Fake event and host smoke checks cover subscription and removal locally, but actual process exit, switching, plugin ordering and disable/re-enable still require Windows verification.

## Build on Windows

Install the project's Bun, Node.js, and .NET SDK requirements. In PowerShell, build the web assets and the ACT plugin:

```powershell
bun install --frozen-lockfile
bun run build
dotnet build src/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj
dotnet format src/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj --verify-no-changes
```

The plugin targets .NET Framework 4.8 and uses the pinned `AdvancedCombatTracker` NuGet package as a build reference. The build output is `src/Rangbot.ActPlugin/bin/Debug/net48/Rangbot.ActPlugin.dll`; keep the full build output together, including its `web` directory, managed dependencies, and runtime directories when testing. The ACT executable is not copied into the plugin output. Runtime testing still requires ACT and WebView2.

The plugin references the `net48` build of `Rangbot.Host`. The portable checks and packet replay tool use the same project targeting `net10.0`. The packaged plugin embeds the shared assembly and its managed dependencies.

If NuGet is configured with only an offline source, restore the plugin with `dotnet restore src/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj --source https://api.nuget.org/v3/index.json`, then build and format with `--no-restore`. This does not change the machine's NuGet configuration.

For a packaged ZIP, extract the entire archive and select **Rangbot.ActPlugin.dll** in ACT. It is the only DLL at the archive root. Keep the `webview2/` and `web/` folders alongside it. The plugin embeds its other managed dependencies.

When upgrading from an earlier build, exit ACT and extract the new ZIP into a separate directory. Open ACT, remove the old `Rangbot.ActSpike.dll` entry in **Plugins → Plugin Listing**, and add **Rangbot.ActPlugin.dll** from the new directory. Keep the previous installation directory available if you need to switch back.

After a failed WebView2 dependency load, restart ACT before testing a corrected build. .NET Framework can cache failed assembly bindings for the process, so re-adding the corrected plugin may repeat an earlier error. See [host research](host-research.md) for the reproduced failure.

To check loading without changing an ACT installation, build the smoke test and pass it the built ACT plugin DLL:

```powershell
dotnet build src/Rangbot.ActPlugin/tests/HostSmoke.csproj
& src/Rangbot.ActPlugin/tests/bin/Debug/net48/HostSmoke.exe (Resolve-Path src/Rangbot.ActPlugin/bin/Debug/net48/Rangbot.ActPlugin.dll)
```

The test loads the plugin from bytes, checks input JSON serialization and overlay message validation under .NET Framework, and uses a stub ACT object to exercise dependency resolution and two start/stop cycles. On Windows, the smoke test passed against build `41438a2`. The test does not run a WebView message loop, initialize real ACT plugins, or establish live compatibility.

With the web build present, `bun run check:act` compiles and checks formatting for both .NET Framework projects. The pinned reference is ACT 3.8.4.287; verify binding and behavior against the actual installed ACT version, including its binding redirect. A stub smoke test does not establish live compatibility.

## Record on the Windows machine

| Check          | Evidence to record                                                                                                                                                                                                                                                                           |
| -------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Environment    | Windows, ACT and FFXIV ACT plugin versions; game region and log language; plugin commit and build result.                                                                                                                                                                                    |
| Load           | Whether ACT loads the DLL and displays its supplied tab and running status. Record any error exactly.                                                                                                                                                                                        |
| WebView2       | Whether the tab shows the built synthetic preview, loads its assets, resizes with the tab, and reinitializes after disable and re-enable. Record runtime, dependency, and initialization errors.                                                                                             |
| Host messages  | Whether the experimental counts on the web page agree with the ACT tab while the encounter preview remains explicitly synthetic.                                                                                                                                                             |
| Input shapes   | With the Korean client running, observe which candidate prefix counts increase. Record aggregate counts and environment; do not treat them as validated event contents.                                                                                                                      |
| Live input     | With the FFXIV ACT plugin enabled and OverlayPlugin absent, whether live lines increment the live counter.                                                                                                                                                                                   |
| Engine path    | After entering the candidate zone, verify that matching live casts reach the separate experimental alert area; check that reload, loss, malformed input, and imports do not leave stale alerts. Do not rely on the partial candidate for combat.                                             |
| Imported input | Whether importing a log increments the import counter separately from live input.                                                                                                                                                                                                            |
| Lifecycle      | Disable and re-enable repeatedly; verify the tab and counters behave correctly and no duplicate subscriptions remain.                                                                                                                                                                        |
| Overlay        | Verify alert, timeline, and grid frames from suitable encounter content, including expiry, loss, reload, and disable. Verify PNG rendering, transparency, click-through, focus, DPI, monitor placement, bright/dark scenes, and display mode. The current E3N candidate only exercises text. |

Do not infer specific event types or region support from a counter. Verify the contents of representative inputs separately with appropriate consent, then update [the input audit](input-audit.md). If the plugin fails to load, retain the error and environment details before changing framework or host design.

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

## Windows and game observation: 2026-10-31

With build `41438a2`, ACT showed the spike as running. After a zone change and the Summerford test echoes, a user-provided screenshot showed the spike's four Korean timeline entries and countdown-test alert at the upper left of the game. The user reported that they disappeared over time and clicks passed through to the game. The existing cactbot overlay was also active and appeared separately. This run does not establish exact timing or operation without OverlayPlugin for this build.

After disabling OverlayPlugin, the user initially saw no output. After fully restarting ACT, they reported that the spike's timeline and alert appeared with OverlayPlugin still disabled. The cause of the initial failure is unknown. This is an observation with the plugin disabled, not a test on a machine where it is absent.

With the positioning build, the user confirmed that the overlay could be moved. They also reported another intermittent lack of output, followed by successful output after toggling OverlayPlugin; two subsequent timeline commands both worked without further changes. These observations do not establish the failure's cause or demonstrate that toggling OverlayPlugin fixes it.

A subsequent ACT startup reproduced the input failure while live callback counts continued increasing. A temporary diagnostic build identified the failure as a heartbeat timeout. This identifies the failure path, not why the heartbeat was delayed. After the automatic recovery change, the user restarted ACT and confirmed the test timeline appeared without disabling and re-enabling the spike.

The user later reported that click-through after positioning and multi-monitor behavior worked. The monitor arrangement, display scaling, and exact steps were not recorded; this does not establish behavior across all configurations.

A later user-provided ACT screenshot showed the recent diagnostics panel with connection-start and connection-established entries in newest-first order. The live counter and parsed zone/cast prefix counts were visible, and the page showed a connected status. The screenshot does not exercise timeout, recovery, or error entries in the diagnostic panel.
