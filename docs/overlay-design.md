# Overlay design

This document records the agreed direction for the in-game overlay and its settings. It is a design target, not a claim that these features are implemented.

Release scope update (2026-11-03): the current experimental app is not the final plugin UI. The [production UI workstream](implementation-plan.md#production-plugin-ui--initial-release-gate) requires complete ACT settings flows, setup/readiness, overlay customization, recovery and full-screen visual/accessibility/Windows verification before initial release. Preserve the selected visual direction below while designing the complete product experience; component-level approval does not constitute release approval.

| Surface          | Direction                                                                                                                                                                         |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| In-game timeline | A small panel of upcoming mechanics with names, numeric seconds and full row-height remaining-time fills. Keep a readable font and derive visible rows from the available height. |
| In-game alerts   | A separate, understated image and text alert. Do not display a countdown or imply that the alert time equals the mechanic's execution time.                                       |
| Settings         | A light interface embedded in ACT's Rangbot plugin tab, with a large preview and controls. It does not depend on OverlayPlugin.                                                   |
| Branding         | Use the name `Rangbot` as text; do not add a logo or mascot.                                                                                                                      |

Keep the overlay readable without obscuring the encounter. Position and size should be adjustable, and the settings layout should adapt to smaller ACT windows.

## Compact branching timeline

The selected direction is the compact, unbranded Hydaelyn study. The DOM panel uses a maximum 320px content budget, 22px rows and 12px text. Panel width stays 340px before and after a choice, constrained by the available viewport. Three or more alternatives, or a narrow viewport, stack beneath the same choice group. Both columns lose distant rows together as the pixel budget tightens; there is no fixed 22-event target.

| Information                   | Presentation                                                                                              |
| ----------------------------- | --------------------------------------------------------------------------------------------------------- |
| Confirmed upcoming occurrence | Label and numeric remaining seconds over a full-height fill; the fill shrinks on a shared 60-second scale |
| Active duration               | Remaining duration over a shrinking fill, separate from its original due time                             |
| Unselected option             | Neutral rows with offsets under a fork icon; no countdown fill                                            |
| Unobserved merge              | Neutral rows with offsets under a merge icon; no invented merge time                                      |
| Selected path                 | Collapse alternative columns while preserving panel width                                                 |
| Long labels                   | Preserve the complete accessible label and native title; truncate visually to protect the numeric column  |

The earlier [Hydaelyn preview study](hydaelyn-ex-conversion.md) used the converted KDL and English/Korean catalogs to exercise both source paths and the common merge. Current [browser fixtures](../tests/browser/branch-timeline.spec.ts) cover the compact alternative layout.

Scope separators show fork/merge icons instead of visible translated text or parenthesized units. Existing localized labels are retained only as accessible names.

Time columns contain numbers only, with no `초` or `s` suffix. Numbers use locale-aware formatting directly; timeline formatting does not require a translation-catalog entry for the unit.

Live timelines use the same remaining-time calculation and compact bar treatment in DOM and Canvas. At 100% scale the host frame is 380×440 and the timeline paints 256px of that width. Canvas takes the nearest rows that fit after reserving alert space. Windows/game readability, DPI and live branch execution still need separate validation.

## Illustrated instructions

Use the current Canvas 2D renderer for noninteractive instructions. Keep geometry, validated scene primitives, and localized text separate. Unknown input can produce a text-only result. An interactive editor or world-space projection would require its own scope and evidence, including verified orientation and positions for world-space graphics.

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
