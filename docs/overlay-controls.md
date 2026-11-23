# Overlay controls and preview

Timeline and alerts use separate windows. Select the window you want to change in the overlay settings.

## Controls

| Control                 | Behavior                                                                                                 |
| ----------------------- | -------------------------------------------------------------------------------------------------------- |
| Timeline / Alerts       | Select the surface being configured                                                                      |
| Visibility              | Show or hide its live output; hiding does not start a preview or mute combat audio                       |
| Move / resize           | Open a draggable sample with resize edges; Finish saves geometry and Cancel restores it                  |
| Width / height          | Set physical window dimensions, including through keyboard controls                                      |
| Text and icon scale     | Scale content within the saved window without resizing it                                                |
| Background opacity      | Change window/card backgrounds independently of foreground content                                       |
| Content opacity         | Change text, icons, bars and diagrams together                                                           |
| Reset position and size | Restore the selected surface's default geometry and bring an off-screen sample onto an available monitor |

Each surface retains its own position, dimensions and opacity. Other preference changes made while positioning do not commit temporary geometry. The positioning border remains visible when content or backgrounds are transparent. Accepted values and defaults are defined by the sources linked from [settings](settings.md#format).

## Preview

**Training replay** runs built-in training content without game commands. Select a scene, then use Play/Pause, Restart and End preview. The **Diagrams** scene shows a rotated grid, a danger sector with a safe spot and a route to a lettered marker. Status identifies elapsed time, the current stage and whether preview output owns the game overlays.

Ending the preview or closing its panel stops its output and restores live presentation. Use it to inspect both surfaces, branch alternatives, loops, alerts and audio. Confirm real game visibility, display scaling, click-through and physical audio separately. For real-input training commands, see the [Summerford test](windows-act-plugin.md#summerford-test).

## Reading combat guidance

The alert window prioritizes urgent warnings. When space gets tight, it fits action text before allocating room to diagrams or the `… (+N)` count of hidden alerts. Short windows can use compact text or place the countdown below an action. Arena diagrams mark north with `N`. The 3×3 grid also outlines the target cell.

### Timeline

| Display                | Meaning                                                                                                                           |
| ---------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| Active row             | An event is inside its authored display duration                                                                                  |
| Confirmed upcoming row | The selected path has an absolute predicted time                                                                                  |
| Alternative lanes      | Paths appear side by side when their first action and timer fit. `~` is a scheduled countdown and `+` is an unknown-origin offset |
| Countdown track        | Imminent events use a ten-second scale. Active rows show time left in the authored display duration.                              |
| Loop icon and `×N`     | The current loop iteration                                                                                                        |
| Limited height         | Active and imminent mechanics get priority. The first action of each path gets space before distant events and deeper path rows.  |

The stopwatch marks fight elapsed time and the clock marks the countdown column. An active row follows the authored display duration. Each path's `(+N)` counts its omitted actions. The timeline's `… (+N)` counts all omitted paths and can appear in the header of a short window. Rendering and visibility do not choose branches or advance execution. Hidden timeline rows may still synchronize and trigger cues; author-controlled audience filters are described in [content authoring](content-authoring.md#timeline-cues).

## Placement problems

An unreachable live window is cleared and reported without discarding the saved position. Start positioning to bring its sample onto an available monitor, then Finish. If native dimensions differ from configured dimensions, diagnostics report the mismatch. Recheck placement after changing monitor arrangement or display scaling.
