# Settings UI

Use the ACT tab to configure Rangbot. Labels follow the selected interface language; combat-content and game-log languages are independent.

| Area        | What to configure or inspect                                                       |
| ----------- | ---------------------------------------------------------------------------------- |
| Common      | Interface language                                                                 |
| Encounter   | Overlay placement and appearance, combat audio, languages and encounter strategies |
| Diagnostics | Connection and input checks, plugin logs, packet capture and replay                |
| Info        | Plugin and host versions                                                           |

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

Timeline and alerts have independent visibility switches. Select a surface before changing its geometry or opacity. The management tab's palette is separate from the game overlay theme. For placement, preview and countdown interpretation, see [overlay controls](overlay-controls.md).

## Combat strategies

Open **Encounter → Combat** and choose a fight from the list grouped by expansion and content type. You can also search by name or shorthand, such as `Lindwurm` or `R12S`. On narrow windows, use **Choose encounter** to open the list. **Open current encounter** appears when the active fight has settings. Use it to switch explicitly while editing another fight.

## Diagnostics and recovery

Full Test shows results and next actions. Expand technical details for codes and expected/actual values. A sample result covers synthetic input; live checks require the relevant game event and observation.

Plugin Log copies the currently filtered entries as JSON, including collapsed details. Recent alerts have a separate copy action. Review copied data before sharing. Packet recording and saving are explicit actions; see [capture procedures](opcode-updates.md#capture-and-replay).

Enable **Record combat decisions** in Plugin Log before reproducing missing or late guidance. It keeps up to 100 recent execution records separately from errors and connection history. Turning it off stops collection but retains existing entries for copying; it defaults to off each time Rangbot starts. Content errors and their failure metadata are still recorded while it is off. The detailed records include rule outcomes, ownership, intended times, cancellations and query freshness/field requirements, but omit raw logs, captured values, requested actor IDs and target names. They explain decisions rather than reconstructing a complete combat replay. No data is uploaded automatically.

**Replay recording** captures raw inputs for local reproduction. Select **Record next connection**, then reconnect the input; arming does not reset the current fight. Recording defaults off, is limited to 8 MiB of serialized JSON and stops on context or content-language changes, source loss or invalid input. **Save raw recording** downloads the retained portion without stopping collection. **Discard recording** clears memory and cancels a pending recording. A new recording replaces the previous one; closing or reloading Rangbot loses retained data. Files contain player names, identifiers and host responses and are explicitly not anonymized. Review them before sharing. Browser downloads are tested; Windows WebView2 download behavior still requires host verification.

Storage failures and invalid settings remain visible. Back up the WebView2 profile before manual recovery. See [installation and profile handling](windows-act-plugin.md#upgrades-settings-and-rollback) and the [settings format](settings.md).

## Local replay inspection

In **Replay recording**, use **Open recording file** to select a JSON file. Import is limited to 20 MB, allowing whitespace beyond the recorder's compact JSON size. Recordings from another source build can be replayed for comparison, with both fingerprints available in the build notice. Results use the current code and translations. The importer validates the format, encounter registrations and input order. No code is fetched to satisfy a recorded build identity.

Replay uses an isolated router and the recording's content language, without playing audio or changing live input. The table retains the latest 100 guidance changes, including display updates and withdrawals, while counts cover all processed inputs. Its times are input receipt times. Expand a row to see the engine’s speech request and the kind of guidance change. The summary counts input gaps, disconnections, content failures and timeline suspensions separately. **Go to first issue** shows the first detected problem and up to three guidance changes on either side, even after that context has left the main table. Cancel or select another file to stop the old replay. Leaving the tab cancels it and releases its results. Partial results remain labeled when cancelled or rejected.
