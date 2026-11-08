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

The overlay preview replays built-in training content without game commands. Select a scene, then use Play/Pause, Restart and End preview. Status identifies elapsed time, the current stage and whether preview output owns the game overlays.

Ending the preview or closing its panel stops its output and restores live presentation. Use it to inspect both surfaces, branch alternatives, loops, alerts and audio. Confirm real game visibility, display scaling, click-through and physical audio separately. For real-input training commands, see the [Summerford test](windows-act-plugin.md#summerford-test).

## Reading the timeline

| Display                | Meaning                                                                                  |
| ---------------------- | ---------------------------------------------------------------------------------------- |
| Active row             | An event is inside its authored display duration                                         |
| Confirmed upcoming row | The selected path has an absolute predicted time                                         |
| Uncertain preview      | An unselected path is shown as a prediction; a `+` prefix denotes a relative offset      |
| Countdown track        | Progress toward the predicted event; duration tracks represent authored display duration |
| Missing preview        | Limited height favors active mechanics and confirmed events over uncertain alternatives  |

Authored duration does not prove that a game cast was observed. Rendering and visibility do not choose branches or advance execution. Hidden timeline rows may still synchronize and trigger cues; author-controlled audience filters are described in [content authoring](content-authoring.md#timeline-cues).

## Placement problems

An unreachable live window is cleared and reported without discarding the saved position. Start positioning to bring its sample onto an available monitor, then Finish. If native dimensions differ from configured dimensions, diagnostics report the mismatch. Recheck placement after changing monitor arrangement or display scaling.
