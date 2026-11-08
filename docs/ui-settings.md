# Settings UI

Use the ACT tab to configure Rangbot. Labels follow the selected interface language; combat-content and game-log languages are independent.

| Area        | What to configure or inspect                                                           |
| ----------- | -------------------------------------------------------------------------------------- |
| Common      | Interface language                                                                     |
| Encounter   | Overlay placement and appearance, combat audio, content language and game-log language |
| Diagnostics | Connection and input checks, plugin logs, packet capture and replay                    |
| Info        | Plugin and host versions                                                               |

## Language and audio

| Preference         | Effect                                                             |
| ------------------ | ------------------------------------------------------------------ |
| Interface language | Management controls and diagnostic labels                          |
| Content language   | Timeline labels, alerts and speech                                 |
| Game-log language  | Language-dependent game input; use unknown until it is established |
| Speech             | Spoken callouts; disabling it cancels queued speech                |
| Sound              | Sound effects, controlled independently of speech                  |

Changing a display language does not change actor identity or select a regional packet decoder. Catalog matching and fallback are described in the [translation reference](translation-contract.md).

Use explicit speech/sound test actions to check your audio setup. Playback status describes the browser service; confirm audibility on the selected physical output device. Expired or canceled callouts are discarded. A failed start is reported instead of automatically replaying a potentially late warning.

## Overlay preferences

Timeline and alerts are independent surfaces. Select the surface before changing visibility, geometry or opacity. The management tab's palette is separate from the game overlay theme. For placement, preview and countdown interpretation, see [overlay controls](overlay-controls.md).

## Diagnostics and recovery

Full Test shows results and next actions. Expand technical details for codes and expected/actual values. A sample result covers synthetic input; live checks require the relevant game event and observation.

Plugin Log copies the currently filtered entries as JSON, including collapsed details. Recent alerts have a separate copy action. Review copied data before sharing. Packet recording and saving are explicit actions; see [capture procedures](opcode-updates.md#capture-and-replay).

Storage failures and invalid settings remain visible. Back up the WebView2 profile before manual recovery. See [installation and profile handling](windows-act-plugin.md#upgrades-settings-and-rollback) and the [settings format](settings.md).
