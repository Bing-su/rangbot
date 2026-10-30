# Overlay design

This document records the agreed direction for the in-game overlay and its settings. It is a design target, not a claim that these features are implemented.

| Surface          | Direction                                                                                                                                   |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| In-game timeline | A compact vertical list of upcoming mechanics, with icons, names, remaining times, and subdued progress bars. Show several events at once.  |
| In-game alerts   | A separate, understated image and text alert. Do not display a countdown or imply that the alert time equals the mechanic's execution time. |
| Settings         | A light interface embedded in ACT's cactbot3 plugin tab, with a large preview and controls. It does not depend on OverlayPlugin.            |
| Branding         | Use the name `cactbot3` as text; do not add a logo or mascot.                                                                               |

Keep the overlay readable without obscuring the encounter. Position and size should be adjustable, and the settings layout should adapt to smaller ACT windows.

## Illustrated instructions

Canvas alerts must be able to show diagrams as well as simple icons. The content engine describes the instruction and the display module renders it, allowing text-focused and visual presentations to share the same meaning.

| Example   | Required meaning           | Possible presentation                                                                 |
| --------- | -------------------------- | ------------------------------------------------------------------------------------- |
| 3×3 arena | Move to the northeast cell | Draw a 3×3 grid, highlight the northeast cell, mark north, and show “Move northeast”. |

An instruction must specify its coordinate reference, such as arena north or the player's view; the renderer must not silently assume one. If the destination or orientation cannot be determined from available input, show an unknown state instead of guessing. Preserve a readable text equivalent for visual instructions.

The illustration model must support compositions beyond a single grid, including images and multiple shapes. Authors can combine these into multiple safe cells, danger areas, or paths; the meaning and text alternative still need encounter-specific evidence and tests.

## Verification

- Verify that diagrams and text agree for known positions and orientations, and that missing input does not produce a fabricated direction.
- Test the overlay on bright and dark game scenes, at different sizes, and in actual Windows/ACT. Static mockups do not establish readability, rendering performance, or host compatibility.
- Confirm that alerts can appear before the mechanic without presenting their display duration as time to execution.
