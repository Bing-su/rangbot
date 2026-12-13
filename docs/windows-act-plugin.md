# Windows ACT plugin

Rangbot runs in an ACT plugin tab and displays separate timeline and alert overlays. Live use requires Windows, ACT, FFXIV_ACT_Plugin and WebView2. Game-build-specific decoding also requires a matching bundled profile.

## Install and connect

1. Verify the ZIP's source, then right-click it and open **Properties**. If **Unblock** appears, select it and click **Apply** before extracting the entire ZIP into a writable directory.
2. In **Plugins → Plugin Listing**, add **Rangbot.ActPlugin.dll**. Keep the packaged `web/` and `runtimes/` folders alongside it.
3. Start the game and FFXIV_ACT_Plugin, then open Rangbot's settings to select interface, content and game-log languages.
4. Use the [overlay controls](ui-settings.md#overlay-controls) to position both surfaces.
5. Open **Diagnostics → Full Test** to check the current connection, input and [audio output](ui-settings.md#language-and-audio). Produce the requested game event for checks still waiting on input.

If ACT reports `FileLoadException` with `0x80131515`, close ACT, verify the ZIP's source and check **Properties → Unblock** before extracting it again into a fresh local folder. An error naming `webview2/Microsoft.Web.WebView2.WinForms.dll` points to an older installation. Check which plugin path ACT has registered. Current packages merge the managed WebView2 SDK into `Rangbot.ActPlugin.dll` and keep the native loaders under `runtimes/`.

An unavailable profile or input source is reported explicitly. Sample replay success does not establish live regional compatibility. Imported logs do not execute encounter rules. See [settings and diagnostics](ui-settings.md) for navigation and reporting controls.

The release version in **Diagnostics** identifies the Rangbot package by its release date and any same-day revision. Check the release notes for the game regions and builds verified with that package.

## Upgrades, settings and rollback

The WebView2 profile is `Rangbot.WebView2/` beside the registered DLL. It contains settings and browser data; the plugin directory must be writable.

1. Close ACT and back up the existing profile outside the installation directory.
2. [Check the ZIP for blocking](#install-and-connect) and extract it into a separate directory.
3. Copy the old `Rangbot.WebView2/` alongside the new DLL. If a destination profile already exists, back it up and move it aside first. Do not merge profile directories.
4. Start ACT, remove the old Rangbot plugin entry and add the DLL from the new directory.
5. Check saved preferences, input, overlays and audio before removing the old installation.

For rollback, close ACT and register the previous installation with its preserved profile. A newer settings version may be unreadable by an older plugin; retain the pre-upgrade backup. Invalid or unsupported settings are preserved and reported as described in [settings storage](settings.md).

| Situation                                   | Profile handling                                                                                                                                                                                                                                          |
| ------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Moving the plugin                           | Copy the profile while ACT is closed; keep the original directory for rollback                                                                                                                                                                            |
| Upgrading from the old ACT-adjacent profile | Back up the actual old user-data directory, normally `Advanced Combat Tracker.exe.WebView2` beside ACT. Copy its contents, including `EBWebView/`, into the new plugin's `Rangbot.WebView2/`. Leave the original intact because other plugins may use it. |
| Deleting an installation                    | Back up its profile outside that directory first                                                                                                                                                                                                          |
| Dependency-load failure                     | Check package completeness and restart ACT before retesting                                                                                                                                                                                               |

## Build from source

Follow [development setup and checks](development.md). Build web assets before the ACT project and keep the complete build output together when testing it. Run `bun run package:windows` on Windows or Linux to create the installable ZIP. The package excludes ACT and user profiles.

Build-reference versions are defined by the project manifests linked from the development guide. A successful build or stub host smoke test does not establish behavior in actual ACT.

## Summerford test

This training checks actual game input. For a command-free demo, use the overlay preview instead. Enter Middle La Noscea and use commands matching the game-log language. Run one route at a time and reset before testing the other.

| Action                       | English command                               | Korean command                                   |
| ---------------------------- | --------------------------------------------- | ------------------------------------------------ |
| Start                        | `/echo rangbot start`                         | `/echo 여름여울 타임라인 시작`                   |
| Synchronize opening          | `/echo rangbot sync`                          | `/echo 여름여울 동기화`                          |
| Start a phase-local sequence | `/echo rangbot reaction`                      | `/echo 여름여울 반응`                            |
| Choose a route               | `/echo rangbot left` or `/echo rangbot right` | `/echo 여름여울 왼쪽` or `/echo 여름여울 오른쪽` |
| Merge routes                 | `/echo rangbot merge`                         | `/echo 여름여울 합류`                            |
| Enter repeating phase        | `/echo rangbot cycle`                         | `/echo 여름여울 반복`                            |
| Exit loop                    | `/echo rangbot exit`                          | `/echo 여름여울 반복 종료`                       |
| Complete phase               | `/echo rangbot complete`                      | `/echo 여름여울 구간 완료`                       |
| Finish                       | `/echo rangbot finish`                        | `/echo 여름여울 시연 종료`                       |
| Reset                        | `/echo rangbot reset`                         | `/echo 여름여울 타임라인 초기화`                 |
| Audio probe during opening   | `/echo rangbot audio`                         | `/echo 여름여울 소리`                            |
| Spacing probe during opening | `/echo rangbot spread`                        | `/echo 여름여울 산개`                            |
| Job/role during opening      | `/echo rangbot role`                          | `/echo 여름여울 역할`                            |
| Two queued speech cues       | `/echo rangbot speech`                        | `/echo 여름여울 음성`                            |
| Alert surfaces and diagram   | `/echo rangbot overlay`                       | `/echo 여름여울 오버레이`                        |
| Job interrupt capability     | `/echo rangbot silence`                       | `/echo 여름여울 침묵`                            |
| Watch dummy distance         | `/echo rangbot watch`                         | `/echo 여름여울 근접 감시`                       |
| Sample player HP             | `/echo rangbot hp`                            | `/echo 여름여울 HP 확인`                         |

Send synchronization and transition commands while their rows/windows are active. The [training timeline](../src/content/encounters/00-misc/summerford-test/timeline.kdl) defines the schedule and matching windows; [English](../src/content/encounters/00-misc/summerford-test/en.toml) and [Korean](../src/content/encounters/00-misc/summerford-test/ko.toml) catalogs define the command aliases. This table describes actions without duplicating their timing values.

The speech, overlay, interrupt, distance and HP probes do not require a running timeline. Use the overlay probe first to confirm input reaches the session.

| Probe     | Expected result                                                     | Conditions and absent output                                                                                                                                                                                                                   |
| --------- | ------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Speech    | Stack and spread alerts, with two queued spoken cues                | Physical speech requires audio output to be enabled and available; visible alerts alone do not verify it.                                                                                                                                      |
| Overlay   | Info, alarm and alert samples, with icons and a center-grid diagram | Check both configured surfaces; rendering does not establish game click-through or display scaling.                                                                                                                                            |
| Interrupt | Whether the observed job has an interrupt capability                | Unknown job data is reported separately; this does not check cooldowns or execute a skill.                                                                                                                                                     |
| Distance  | A nearby-dummy alert after a successful distance reply below 5      | Requires a player and a matching dummy accessible to the host query. A distant dummy, failed query or expired watch gives no completion alert under the current watch contract. Run again after checking proximity and connection diagnostics. |
| HP        | Current and maximum HP, or an explicit unavailable message          | Requires player identity and a query profile supplying health; position support alone does not establish HP support.                                                                                                                           |
| Job/role  | Localized job and role, or unknown values                           | Run during the opening phase; outside it the reaction does not fire.                                                                                                                                                                           |

Target a striking dummy and use `/poke` to increment the poke counter or `/laugh` for an alarm (suppressed for five seconds after firing). `/bow` starts the timeline and `/goodbye` resets it when their localized game-log messages match the dummy aliases. Countdown start/cancel also starts/resets the training timeline.

## Report a problem

Include plugin version, game build/region, whether the result was Live or Sample, and the shortest reproduction. Attach the relevant diagnostic result after reviewing it. Keep raw captures and player data local. To isolate a decoder problem, use [capture replay](client-updates.md#capture-and-replay).
