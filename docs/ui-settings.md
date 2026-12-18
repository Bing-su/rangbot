# Settings UI

Use the ACT tab to configure Rangbot. Labels follow the selected interface language; combat-content and game-log languages are independent.

| Area         | What to configure or inspect                                             |
| ------------ | ------------------------------------------------------------------------ |
| Encounter    | Combat strategies, shared overlay appearance, audio and content language |
| App settings | Interface language and game-log language                                 |
| Diagnostics  | Connection and input checks, plugin logs, developer tools, and versions  |

Select the connection indicator below the navigation to open **Diagnostics → Full Test**. The indicator distinguishes waiting for ACT, connecting or reconnecting to the input source, waiting for game input, receiving input and disconnection. If ACT sends statistics but cannot accept input requests, the indicator reports an unavailable input bridge. In a narrow window, focus or hover over an icon to read its label.

## Language and audio

**App settings** controls how Rangbot displays its interface and interprets shared game input. **Encounter → Content language**, **Overlay**, and **Audio** apply to all encounters. **Combat strategies** stores choices for the selected encounter.

| Preference         | Effect                                                                                                                                                                                        |
| ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Interface language | System language, Korean or English. Rangbot reads the browser's language preferences when it starts and uses English if none are supported.                                                   |
| Content language   | Follow interface language, Korean or English. Applies to timeline labels, alerts and speech.                                                                                                  |
| Game-log language  | Follow FFXIV plugin (default), Korean or English. Rangbot displays the language reported by the active plugin or Unspecified when it has no observation. A manual choice overrides detection. |
| Alert output       | Sound + text, Sound only, Text only, or None                                                                                                                                                  |
| Speech             | Spoken callouts; disabling it cancels queued speech                                                                                                                                           |
| Sound effects      | Combat cues for information, caution and danger                                                                                                                                               |

Changing a display language does not change actor identity or select a regional packet decoder. Catalog matching and fallback are described in the [translation reference](translation-contract.md).

The alert output mode gates both audio channels and the live alert overlay. **Speech** and **Sound effects** apply independently when the mode includes sound. The **Alerts** overlay switch applies when the mode includes text. Timeline visibility has its own switch. When one input produces several effects at once, Rangbot plays the highest severity effect.

Use **Diagnostics → Full Test** to try speech or sound effects on the selected output device. Expired or canceled callouts are discarded. Speech stops when the alert expires, even if the voice service never reports that playback ended. A failed start is reported instead of automatically replaying a potentially late warning.

## Overlay controls

Timeline and alerts use separate windows. The two visibility switches control the live overlay windows. The surface selector sets which window to preview, move, resize or adjust for opacity. Hiding a window leaves combat audio active. The ACT tab's palette and the game overlay theme have separate settings.

| Control                      | Behavior                                                                                 |
| ---------------------------- | ---------------------------------------------------------------------------------------- |
| Move / resize                | Open a draggable sample with resize edges. Finish saves geometry and Cancel restores it. |
| Width / height               | Set the window's physical dimensions. Keyboard controls are available.                   |
| Text and icon scale          | Scale content within the saved window.                                                   |
| Background / content opacity | Set background opacity separately from text, icons, bars and diagrams.                   |
| Reset position and size      | Restore default geometry and bring an off-screen sample onto an available monitor.       |

The sample's positioning border stays visible at zero content or background opacity. While positioning, changing another preference leaves the temporary geometry pending until you select Finish.

### Preview

Under **Encounter → Overlay**, **Show in game** previews the selected surface. **Training replay** runs built-in content without game commands. Select a scene and use Play/Pause, Restart or End preview. The **Diagrams** scene demonstrates a rotated grid, a danger sector with a safe spot and a route to a lettered marker. Status shows elapsed time, the current stage and which output owns the overlays.

Leaving the overlay tab, switching targets or starting training ends the short sample. Training takes control of both windows, so end training before positioning or showing another sample. Ending training or closing its panel restores live presentation. Use the [Summerford test](windows-act-plugin.md#summerford-test) to exercise actual game input. Check game visibility, display scaling, click-through and audio on the physical output device separately.

On a connected host, select **Measure timeline for 5 seconds** in **Diagnostics → Full Test** while a live timeline is moving, or in **Training replay** while a training timeline is moving. The sample counts acknowledged timeline redraws. FPS includes idle time at both ends of the measurement. A resize or source change restarts the five-second sample. At least two acknowledged frames are required. The result shows the measured duration, longest gap including the edges, and 95th-percentile frame interval, pixel-copy time and host acknowledgement latency. These readings cover the overlay connection up to the host's reply.

### Reading combat guidance

Urgent alerts and their action text take priority when the warning window is short. A number beside an alert can count down to its action deadline. The alert can remain visible at zero. Diagrams mark north with `N` and the 3×3 grid outlines the target cell. An alert count of `… (+N)` indicates additional alerts.

| Timeline display                | Meaning                                                                                                                                      |
| ------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| Stopwatch / clock               | Fight elapsed time / countdown column.                                                                                                       |
| Active row                      | An event is within its display duration. Its bar shows time left.                                                                            |
| Confirmed upcoming row          | The event has a predicted time on the selected path. By default, bars cover the next 15 seconds and countdowns show tenths below 10 seconds. |
| Alternative lanes               | `~` marks a scheduled countdown and `+` marks an offset whose start time is unknown.                                                         |
| Repeat in the header            | The active iteration. A total appears when the encounter defines one. The inline loop marker can also accompany forecast rows.               |
| Now and recent mechanics        | The line and history use spare height. Completed mechanics stay eligible for two seconds across repeat and phase changes.                    |
| Lane `(+N)` / timeline `… (+N)` | Additional actions in that lane / additional paths.                                                                                          |

Amber shading and a left stripe mark active mechanics. When none are active, the next confirmed mechanics at the same time share the highlight. Later progress bars use teal. Violet marks path confirmations, repeats and merges. A check and a brief right stripe identify the selected path. Both light and dark styles use these cues.

Active and imminent mechanics have priority in short windows. When none are imminent, the next confirmed mechanic retains space. Lanes show their first action before later actions when space allows. When space is tight, the overlay compares column widths and shares height across consecutive choices to show as many first actions as possible. Visible paths keep their original order. As the window grows, the Now line and history appear only when the visible lanes still fit. Resizing or temporarily hiding the history leaves the original two-second window intact. Hidden rows can still synchronize the timeline and fire cues.

Narrow headers can shorten route and repeat labels to `#2` and `2/3`. Hiding transition labels keeps the selected lane's movement. Between recorded inputs, replay advances the displayed timeline to the playback position without moving the recorded input cursor.

The header reserves space for omitted paths, then displays the latest transition or current route and repeat status alongside the phase name when space allows. A direct recovery into a join target does not announce a merge. When a visible path is confirmed, its lane gets a check mark and its mechanics move into the main list with their live countdowns. The previous and current repeat labels briefly overlap as their opacity changes. A repeat marked **scheduled** has yet to begin.

In **Encounter → Overlay**, expand **Advanced timeline settings** to change the target frame rate, motion, recent history, progress range, transition labels or countdown precision. Active casts animate for their full duration regardless of progress range. On short overlays, recent history yields space to imminent mechanics. When rows would overlap during a transition, the list settles into its new positions immediately and the selected lane can still expand horizontally. Pausing training or replay freezes transitions and notices until playback resumes. Reduced motion keeps the new layout in place while changing emphasis.

### Placement problems

When a live window becomes unreachable, Rangbot clears it and reports the problem while preserving its saved position. Start positioning to bring its sample onto an available monitor, then select Finish. Check diagnostics for a native-size mismatch and recheck placement after changing monitor arrangement or display scaling.

## Combat strategies

Open **Encounter → Combat strategies** and choose a fight from the list grouped by expansion and content type. You can also search by name or shorthand, such as `Lindwurm` or `R12S`. On narrow windows, use **Choose encounter** to open the list. **Open current encounter** appears when the active fight has settings. Use it to switch explicitly while editing another fight.

## Diagnostics and recovery

Full Test shows results and next actions. Expand technical details for codes and expected/actual values. A sample result covers synthetic input; live checks require the relevant game event and observation.

The overlay diagnostic preview uses the configured timeline width and the same pixel transport as live overlays. It opens a temporary window while the overlays are idle and reports success after the host displays it.

Plugin Log copies the currently filtered entries as JSON, including collapsed details. Recent alerts have a separate copy action. Review copied data before sharing. See [capture and replay](client-updates.md#capture-and-replay) for packet recording and saving.

Enable **Record combat decisions** in Plugin Log before reproducing missing or late guidance. It keeps up to 100 recent execution records separately from errors and connection history. Turning it off stops collection but retains existing entries for copying; it defaults to off each time Rangbot starts. Content errors and their failure metadata are still recorded while it is off. The detailed records include rule outcomes, ownership, intended times, cancellations and query freshness/field requirements, but omit raw logs, captured values, requested actor IDs and target names. They explain decisions rather than reconstructing a complete combat replay. No data is uploaded automatically.

Under **Diagnostics → Developer tools**, **Replay recording** captures raw inputs for local reproduction. Select **Record next connection**, then reconnect the input; arming does not reset the current fight. Recording defaults off, is limited to 8 MiB of serialized JSON and stops on manual changes to the effective log language, encounter options or content language, source loss or invalid input. Automatic plugin language updates keep recording. Each change is saved in `logLanguageChanges` with the zero-based index of the first affected input. Replay applies it before that input, preserving earlier observations even when detection was initially unavailable. **Save raw recording** downloads the retained portion without stopping collection. **Discard recording** clears memory and cancels a pending recording. A new recording replaces the previous one; closing or reloading Rangbot loses retained data. Files contain player names, identifiers and host responses and are explicitly not anonymized. Review them before sharing. Browser downloads are tested; Windows WebView2 download behavior still requires host verification.

Storage failures and invalid settings remain visible. Back up the WebView2 profile before manual recovery. See [installation and profile handling](windows-act-plugin.md#upgrades-settings-and-rollback) and the [settings format](settings.md).

## Local replay inspection

In **Replay recording**, use **Open recording file** to select a JSON file. Import is limited to 20 MB, allowing whitespace beyond the recorder's compact JSON size. Recordings from another source build can be replayed for comparison, with both fingerprints available in the build notice. Results use the current code and translations. The importer validates the format, encounter registrations and input order. If a file contains inputs after the connection ended, inspection stops at the first such input and keeps the results up to disconnection. No code is fetched to satisfy a recorded build identity.

Recordings with a timeline offer **Timeline playback** after inspection. Play, pause or seek with the timeline position slider. A seek rebuilds the displayed state at the selected input time and resets the visual transitions. It restores the current path and repeat without replaying past transition notices. Playback stays inside the inspection panel.

Replay uses an isolated router and the recording's content language, without playing audio or changing live input. The table retains the latest 100 guidance changes, including display updates and withdrawals, while counts cover all processed inputs. Its times are input receipt times. Expand a row to see the engine’s speech request and the kind of guidance change. The summary counts input gaps, disconnections, content failures and timeline suspensions separately. **Go to first issue** shows the first detected problem and up to three guidance changes on either side, even after that context has left the main table. Cancel or select another file to stop the old replay. Leaving the tab cancels it and releases its results. Partial results remain labeled when cancelled or rejected.
