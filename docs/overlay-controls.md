# Overlay controls and demo

| Control                 | Behavior                                                                                                                                        |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| Timeline / Alerts       | Select either surface with one click.                                                                                                           |
| Eye                     | Toggle the selected surface's live visibility. It does not open a sample.                                                                       |
| Move / resize overlay   | Show a sample with a draggable background and resize edges. Finish saves position and physical size; Cancel restores both.                      |
| Window width / height   | Set each surface independently, including with the keyboard. Width: 240–900; height: 120–1600 physical pixels, within the shared-buffer limits. |
| Text and icon scale     | Scale content inside the saved window, without changing its width or height.                                                                    |
| Reset position and size | Restore the selected surface to its default dimensions and position. Off-screen restored positions move onto an available monitor.              |

Timeline backgrounds retain the saved height while an encounter is running, even when no events remain. Active mechanics appear first in start order, followed by confirmed upcoming events and then uncertain previews. Limited height drops previews before active mechanics. Countdown tracks span the row; cyan fills use a common 30-second horizon, while orange fills use the mechanic's authored duration. All countdowns omit units; `+4.2` denotes an unconfirmed relative offset. Authored duration is display duration, not proof of an observed cast.

Expired branch choices and finite merge previews disappear without changing runtime selection, synchronization, history, or alert processing. Unbounded merge signals remain eligible until their parent ends. Completed loops no longer produce previews.

The Overlay preview uses Rangbot's own 30-second Summerford training, the registered encounter, ordered input adapter, trigger engine and overlay renderers. Full training, unselected route, branches and loops, alert display, and speech and sound scenes need no game commands. Play/Pause, Restart and End preview control the isolated replay. Status shows elapsed time, current stage and whether test output owns the game overlays. The completion cue occurs at 28 seconds and the engine finishes at 30 seconds; press Play to restart after completion. End preview or closing the panel stops its output and restores live presentation. Existing game commands remain available for real input validation.

Diagnostics → Full Test shows translated check names, status and a next action for incomplete checks. Raw IDs, result codes and expected/actual values are under Technical details. Sample success establishes engine behavior for supplied inputs; it does not establish real game display or audible output.

Speech requests play in order while still valid; expired queued requests and expired voice-startup requests are dropped. A delayed start event cannot begin an outdated callout. Retraction cancels only speech belonging to that alert. Audio settings show request/playback status, including expiry, cancellation and service failure. A still-valid request that never starts reports failure after three seconds; it is not retried automatically because a late start could produce duplicate speech. This status is browser-service evidence, not confirmation that physical speakers produced sound.

Background and content opacity are independent for each surface. Background opacity affects the timeline window and alert cards; content opacity affects text, icons, bars and instruction graphics. Defaults are 80% background and 100% content, where 0% hides a layer and 100% renders it fully. Positioning borders remain visible at 0% so the window can still be moved or resized. Content fades as a complete layer so overlapping text outlines do not become darker.

Settings version 12 preserves earlier language, audio, visibility, theme, trigger, position and size choices. Migration from versions before 11 derives initial physical bounds from the old scale. Width/height and the two opacity preferences are saved independently for each surface. Existing settings receive the recommended opacity defaults. Invalid or unsupported settings remain preserved for recovery.

Changing another preference during positioning saves that preference without committing the temporary window size. Finish commits geometry; Cancel restores it, including after reloading the settings page.

Rendering and diagnostics use the same configured physical dimensions. Text scale does not change the expected window size; diagnostics report a mismatch when the native window differs from its configured width or height.
