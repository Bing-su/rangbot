# ACT diagnostics

Status: implemented in the experimental ACT host. Live Windows verification remains pending.

## ACT tab

Rangbot runs inside the Windows ACT plugin tab. Keep the primary navigation in a narrow left rail and the selected section's secondary tabs along the top. Use a single-column content area that fits a narrow ACT window.

| Primary     | Secondary                             |
| ----------- | ------------------------------------- |
| Settings    | Overlay, Audio, Language              |
| Diagnostics | Full Test, Plugin Log, Packet Capture |
| Info        | Plugin information                    |

Keep existing overlay visibility, position, scale, density and style settings, speech and sound controls, and separate UI, content and game-log language settings. Reuse short localized labels across views. Show a status icon with text and give icon-only controls accessible names. Keep technical details collapsed until requested.

## Full Test

**Run all** starts every applicable automatic check in the current Windows ACT session. Continue independent checks after a failure. Give checks with missing prerequisites an explicit result and collect user actions at the end. Allow individual checks to be rerun. On-demand audio and game-overlay previews run only when requested. Tests preserve saved settings, the live encounter and any active capture.

| Check                | Automatic evidence                                                                                                    | User confirmation                                          |
| -------------------- | --------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| ACT connection       | Host initialization, WebView2 request/response and current input source                                               |                                                            |
| Game input           | FFXIV plugin subscription, process/build/region recognition, real numbered-log or event delivery to the engine        | Produce a required game event when it has yet to arrive    |
| Packets              | Subscription, profile, receive, decode and delivery results listed below                                              | Trigger events needed for missing coverage                 |
| Timeline and overlay | Isolated timeline and alert scenario, Canvas frame generation, native window, frame receipt and position/scale result | In-game visibility, DPI, placement and click-through       |
| Audio                | Speech and effect requests, errors, mute and cancellation                                                             | Audible output on the selected device                      |
| Lifecycle            | On observed disconnect, verify input and scheduled alerts clear. On reconnect, verify new source and input            | Reconnect the game and disable/re-enable the plugin in ACT |
| Settings             | Validate an isolated save/restore round trip, language independence and storage errors                                | Check persistence across an ACT restart when required      |

Use the production engine and renderer for sample checks, with a separate test session. Label evidence as **Live** or **Sample** on each result. Sample success covers the tested path only. Linux parser, replay and browser checks complement the Windows suite. The live release evidence belongs in the [Windows validation record](windows-validation.md).

When the active profile has received no callbacks, the suite allows a short receive window and checks again. Remaining input-dependent checks stay pending. A source restart or queue gap alone does not count as a game reconnect. The run correlates an observed host process loss with a cleared engine and new input from a different source.

**Preview** draws a sample in a short-lived native window and declines while the live window is displaying a frame or being positioned. **Play speech** and **Play sound** require explicit user action. The user can confirm the observed preview or audio output. A request or successful frame receipt alone does not establish what the user saw or heard.

## Packet checks

Show a single Packet row with expandable stage and family results. Measure current-connection metadata and counters without starting a raw capture. Give the operator a short reproduction action when a required packet has yet to arrive.

| Stage              | Evidence and pass condition                                                                                                                                                                                                               |
| ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Subscribe          | Public packet callback attached to the current FFXIV plugin. Record retry outcomes and attachment failures.                                                                                                                               |
| Select profile     | Exact game build and region select a compatible profile. Distinguish missing profiles from ambiguous or unavailable metadata.                                                                                                             |
| Receive            | The current connection actually delivered a callback. Successful subscription alone leaves receive pending.                                                                                                                               |
| Decode             | For each configured packet family, record observed opcode, expected and actual payload lengths, and field validation outcome. Track unobserved families separately from unresolved layouts. Synthetic decoding has its own Sample result. |
| Deliver            | Correlate accepted decoder output with the ordered queue and engine receipt for numbered logs and event messages. Distinguish decoder rejection, queue loss and engine rejection.                                                         |
| Reconnect          | On game reconnection, verify previous subscription and profile are invalidated and new input arrives. On territory changes, check CE and FATE deduplication history is cleared.                                                           |
| Capture and replay | Verify start, stop and save, plus build, region, time and replay of a captured file. Capture and save require explicit user actions. Record an unmet prerequisite if there is no authorized capture to replay.                            |

Keep unsupported layouts explicitly unavailable according to the active host profile. The single-entry MapEffect decoder is implemented; its `MapEffect` family remains pending until observed. `MapEffectSingle` is its capture-group name, not an additional unresolved decoder. Use the [parser matrix](parser-matrix.md) for input families and the [opcode and capture plan](opcode-updates.md) for regional profiles and reproducible capture procedures.

**Packet inventory** opens the live packet table from the full test. The table keeps unobserved and unsupported families visible, groups variants under the same family, and exposes opcode and size details. Select one or more supported families to record a bounded local sample. The selection is tied to the displayed build and region.

**Choose capture file** opens a locally selected capture in an isolated decoder. The result reports the capture build, region, elapsed time, decoded output count, rejected packets and truncated prefixes. A partial prefix is never decoded as a complete packet. A successful replay of one row does not hide a rejected row. Replay has Sample scope, while capture start, stop and save have separate Live results.

## Plugin Log and result export

Plugin Log shows time, level, source and a short message or stable code. Provide level/source filters and expandable detail. Full Test rows show status, duration and rerun. Failed rows expose the expected and actual evidence and a **View log** action filtered to the run and check. Use the same short status vocabulary across tests.

| Machine status | UI meaning                                     |
| -------------- | ---------------------------------------------- |
| `pending`      | Waiting for input or an observation            |
| `running`      | Check in progress                              |
| `passed`       | Observed evidence met the check's criterion    |
| `failed`       | Check ran and observed a mismatch              |
| `unavailable`  | Missing prerequisite or unsupported capability |
| `manual`       | User confirmation required                     |

**Copy result** exports versioned JSON from the actual Windows run. Keep check IDs, sample IDs, codes and field names stable across languages. The UI and any future automation entry point consume the same result contract. An agent can use a check ID and its evidence to find the failing stage and rerun that check on Windows. The export excludes raw chat, player names and raw packet bytes by default. Raw bytes live in separately requested capture files.

Each result's `recordedAt` is the UTC time at which it was collected or updated, including manual confirmations. Plugin Log orders results using that time; it does not represent the original time of every underlying host observation.

Lifecycle results include whether the browser cleared on loss, whether the host observed game-process loss, and whether the observations refer to the same source. Reconnect evidence records whether game input reached a new source, whether it matches the host's active source, and the latest observed game-input sequence. The export omits source identifiers.

An individual rerun has its own run ID and selection. The screen keeps the latest result for each group, and copying exports the latest run. Log links retain the run ID and check ID so a prior full run and a later rerun stay distinguishable.

Example packet result. The values illustrate a length mismatch.

```json
{
  "schemaVersion": 1,
  "runId": "act-run-42",
  "selection": "all",
  "startedAt": "2026-11-03T12:00:00.000Z",
  "environment": {
    "pluginRevision": "2ac57f5",
    "gameBuild": "2026.10.16.0000.0000",
    "region": "Global"
  },
  "results": [
    {
      "testId": "packets.decode.MapEffect4",
      "mode": "live",
      "status": "failed",
      "recordedAt": "2026-11-03T12:00:01.000Z",
      "durationMs": 8,
      "stage": "decode",
      "code": "PACKET_LENGTH_MISMATCH",
      "evidence": {
        "family": "MapEffect4",
        "opcode": 912,
        "minimumPayloadBytes": 19,
        "actualPayloadBytes": 18
      },
      "logIds": ["act-run-42:17"]
    }
  ]
}
```
