# Windows validation and experimental distribution

Status: source and synthetic expectations prepared on Linux, **no Windows release approval**. E3N requires real input verification and explicit reset after a wipe; automatic game-combat detection is unavailable. Do not label this package a supported encounter release.

## Environment record

Copy this table for every tested environment. Fill observed values; leave unavailable data marked unknown.

| Field                                                | Observed value |
| ---------------------------------------------------- | -------------- |
| Date, tester, source commit and package SHA-256      | Pending        |
| Windows version, architecture, .NET Framework        | Pending        |
| ACT version and executable architecture              | Pending        |
| FFXIV plugin version; OverlayPlugin absent           | Pending        |
| Game patch, region, actual log language              | Pending        |
| WebView2 runtime version and actual user-data folder | Pending        |
| UI / content / parser language selections            | Pending        |
| Monitor layout, resolution, DPI, game display mode   | Pending        |
| Previous package revision, settings backup location  | Pending        |

## Build and inspect

Run from a clean committed checkout on Windows with Bun, Node.js 24+, Git and .NET SDK 10. Install Playwright Chromium with `bunx playwright install --only-shell chromium` after dependency installation. Runtime validation requires ACT and WebView2 Runtime; the package contains the WebView2 SDK/loader, not the browser runtime.

```powershell
powershell -File scripts/package-windows.ps1
```

The script runs frozen dependency installation, web checks/unit/browser tests/build and portable C# checks, then builds the `net48` ACT plugin. It writes `artifacts/windows/<revision>/rangbot-experimental-<revision>.zip`, prints the ZIP SHA-256, and includes `manifest.json` with each payload hash and the pinned ACT NuGet reference version. Existing output directories are rejected; remove only your failed build directory after inspecting it before retrying. ACT, game logs, settings and WebView2 user profiles are never staged. The bundle includes the plugin, its runtime files, web assets and license notices.

| Inspection            | Expected result                                                                                                                                |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| ZIP contents          | Rangbot.ActPlugin.dll, webview2/ with managed assemblies and native loaders, web/index.html + assets, licenses, validation docs, manifest.json |
| Manifest              | Source revision matches checkout; all listed payload SHA-256 hashes match extracted files.                                                     |
| Excluded content      | No ACT executable, raw game logs, settings, cache/profile or credentials.                                                                      |
| Host/plugin framework | Experimental net48 host; portable net10 scaffold is not loaded into ACT.                                                                       |

The packaging source has not been executed in this Linux environment. This is a build recipe with payload checks, not evidence of a usable installer or signed release. Dependency license review and signing remain release tasks.

## Installation, upgrade and rollback

| Step                    | Procedure / acceptance                                                                                                                                                                                                                                                 |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| First installation      | Close ACT. Extract to a new version-specific directory. Verify hashes. In ACT, select Rangbot.ActPlugin.dll, the only DLL at the ZIP root. Keep the webview2/ and web/ folders in place. Start ACT with FFXIV plugin and without OverlayPlugin.                        |
| Settings backup         | Close ACT and back up the actual WebView2 user-data folder recorded above. The plugin currently uses WebView2's default profile location; do not guess it from the package directory. Preserve the saved rangbot.settings TOML separately when available.              |
| Upgrade                 | Keep previous package and profile backup. Disable plugin and close ACT; extract the new package to another directory, change the ACT registration, restart, verify chosen languages, visibility, position and trigger options. Do not run two versions together.       |
| Rollback                | Close ACT, point registration back to the previous DLL directory, restore the matching profile backup if a settings migration requires it. Restart and recheck settings and one synthetic/Summerford alert. Keep the failed version and diagnostics for investigation. |
| Corrupt/future settings | Preserve original bytes before any manual recovery. The UI must report failure and preference changes must not overwrite the original. Restore a known supported backup while ACT is closed.                                                                           |
| Removal                 | Disable/remove the ACT registration and close ACT before deleting only that package directory. Retain profile backups unless the owner explicitly chooses to remove them.                                                                                              |

## Runtime acceptance matrix

| Input or action                                                | Expected result                                                                              | Evidence to record                                                           |
| -------------------------------------------------------------- | -------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| Load, disable, re-enable; reload ACT tab                       | One subscription/window; no duplicate or stale sounds/alerts.                                | Status and subscription/window count.                                        |
| Startup already in territory / later zone change               | Correct routing from a verified snapshot or 01 line; no invented territory if unavailable.   | Input kind and version, not raw player names.                                |
| Summerford `/echo testNetRegexTimeline`                        | Multiple timeline rows; delayed test alerts per windows-act-plugin.md.                       | Before/after times and screenshot.                                           |
| E3N first Tidal Roar cast, then execution                      | Raidwide alert at cast; timeline remains empty until 3FC4 execution, then anchors at 12.5s.  | Verified 20 versus 21/22 availability and timing.                            |
| E3N Tidal Wave 3FD2 cast                                       | Look for Wave after 3 seconds; Knockback after 8 seconds.                                    | Delivered delays and parser/content languages.                               |
| E3N 0017 / 003E / 00AD markers                                 | Target-specific buster / stack / knockback; self wording only with matching known player ID. | Redacted expected/actual result.                                             |
| E3N 00A9 / 0082 / 0099 markers                                 | Self-only spread / spread / donut; no self alert when identity is absent.                    | Known/unknown identity cases.                                                |
| E3N 543.4-second 3FCF execution                                | Jump to 283.8s; repeat upcoming rows without replaying prior sounds.                         | Timeline clock before/after; real timing may differ from synthetic schedule. |
| Reset / zone change / loss during wave delay                   | Both scheduled wave alerts cancelled; stale timeline removed.                                | Trigger and cancellation times.                                              |
| Wipe                                                           | Explicit reset/reconnect is required until a verified game-combat source exists.             | Mark automatic reset unavailable; do not certify it from ACT combat alone.   |
| Imported log / bad input / discontinuity                       | Imports cannot trigger live mechanics; malformed inputs fail closed; gap clears state.       | Failure status and recovery, no raw log dump.                                |
| UI ko, content en, parser ko; then swap UI/content             | Korean source matching unchanged; actual fallback text has correct lang attribute.           | All three settings before/after reload.                                      |
| Missing image, Canvas/sound/speech unavailable                 | Readable text and visible error remain; input session continues where applicable.            | Screenshot and failure status.                                               |
| 75–150% scale, DPI change, multiple monitors, bright/dark game | Readable bounded overlay, click-through, visible recoverable position.                       | Each configuration screenshot and observed dimensions.                       |
| Save failure / corrupt / future settings                       | Prior saved data remains recoverable; error visible; in-memory changes work.                 | Original/after hash and recovery procedure.                                  |
| Upgrade then rollback                                          | Prior package can load; matching settings backup restores preferences.                       | Revisions, hashes, actual profile path.                                      |

Linux fixtures in the E3N directory contain synthetic data and expected keys. `bun run check:content` verifies them against the same engine used by the host. Passing replay does not replace any Windows observation in this table. Report unsupported dependencies with event ID, required fields/units, producer/version/region, current unavailable behavior and the smallest redacted fixture; never fill missing historical input using live memory.

The [ACT diagnostics UI](act-diagnostics.md) defines in-tab tests, packet evidence and result export for future Windows runs.

## In-tab diagnostics

1. Open **Diagnostics → Full Test** in the installed ACT tab. Run all checks and copy the JSON result. Record the active Windows, ACT, FFXIV and WebView2 versions above.
2. In game, produce controlled events for the required packet families. Rerun Packets and compare decode, queue and engine delivery. Keep pending and unresolved layouts explicit.
3. In **Packet capture**, check the build and region, select the families to reproduce, then start, stop, save and replay a local sample. Confirm that replay leaves the live timeline and capture state intact. Keep raw files local.
4. Preview the native overlay over the game and confirm placement, DPI and click-through. Play and confirm audio. Disconnect and reconnect the game, then disable and re-enable the plugin in ACT. Save the before and after results.
