# Opcode maintenance

This guide owns regional profile updates and capture/replay workflow. [Executable comparison](opcode-snapshots.md) describes code correspondence, and [JSON formats](opcode-json.md) defines saved results.

For the complete game-patch checklist, including memory signatures, ACT dependencies and content, start with [game client updates](client-updates.md).

## Profile selection

The host embeds [ffxiv-opcodes.toml](../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml). Each region declares an exact build and named packet mappings. Use build/region metadata from the subscribed plugin instance; when several regions share a build, build alone is insufficient. Unknown builds report packet decoding unavailable while direct ACT log input continues.

Profile selection and parser acceptance do not establish live compatibility. Verify the affected packet fields on that exact region/build before publishing support.

Shared-build regional opcodes can be updated together when the source confirms equality. Keep the region keys and layout decisions independent; equal opcodes do not prove equal packed structs or native memory fields. The [client update guide](client-updates.md#shared-global-chinese-and-korean-build) records the current sharing evidence and its limits.

## Update a profile

| Step          | Procedure                                                                                                                                 |
| ------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| Identify      | Record game build, region, affected families and source revision                                                                          |
| Compare       | Save upstream `OverlayPlugin.Core/resources/opcodes.jsonc` at a specific commit and run `bun run compare:opcodes "path/to/opcodes.jsonc"` |
| Verify        | Compare consumed offsets/types with the corresponding producer and independent captures                                                   |
| Edit          | Change `build`, `opcode` and `minimum_payload_bytes` for the affected region; update decoder and fixtures together if layout changes      |
| Check         | Run the host/ACT checks in [development](development.md#commands); rebuild both embedded profiles                                         |
| Exercise live | Check changed families, reconnect and process replacement in ACT                                                                          |
| Publish       | Keep profile, decoder, fixtures, source evidence and compatibility claims aligned                                                         |

The comparison handles Global, Chinese, Korean and Traditional Chinese (`TC`). It prefers the exact local build when upstream lists several. To inspect a different build, retain only that build in a local comparison copy. Upstream size zero is unspecified. Larger unused tails do not violate a minimum-prefix decoder contract; a whole body length alone does not identify a layout.

Keep uncertain mappings unavailable. If an enabled profile proves incorrect, disable the affected family or withdraw the package. A previous package is usable only if its verified profile matches the running game. The profile and decoder catalogs, not this guide, own active build numbers and per-family constants.

## Capture and replay

1. Open **Rangbot → Diagnostics → Packet Capture** and verify the displayed build and region.
2. Select the relevant known families, start capture, then reproduce one controlled action.
3. Stop and save a local JSON capture. Canceling the save dialog retains the sample in memory; source changes stop recording.
4. Keep raw headers, payloads and replay output local because they may contain player data.

The inventory keeps unsupported and unobserved families visible. Per-opcode quotas preserve matching and mismatched lengths separately. Capture metadata distinguishes reported region evidence from profile/operator selection. [JSON formats](opcode-json.md#packet-capture) owns retained-byte limits and structural constraints.

For comparison, record a nonempty idle baseline and at least two independent action samples with the same region, exact build and plugin version. Keep recording windows comparable and vary one input at a time.

```powershell
bun run captures baseline.json action-1.json action-2.json
bun run captures --coverage baseline.json action-1.json action-2.json
bun run captures --replay action-1.json ko
```

| Command                       | Result                                                                                            |
| ----------------------------- | ------------------------------------------------------------------------------------------------- |
| `bun run captures`            | Opcode/length pairs found in every action and absent from the baseline, without raw bytes         |
| `bun run captures --coverage` | Retained-prefix availability against the matching bundled profile, grouped by region/build/plugin |
| `bun run captures --replay`   | Numbered records and event envelopes from the same decoder used by ACT, in capture order          |

Renamed/reformatted copies of the same packet evidence are not independent samples and are rejected by comparison. A candidate may be coincidental; a genuine action packet may also appear in the baseline. Confirm field meanings with independent observations.

Replay takes a game-log locale accepted by the [replay CLI](../scripts/packet-replay/Program.cs), for example `ko` above. ACT diagnostics and the CLI share the same capture replay. Replay allows missing unused tails without zero-filling and reports unknown opcodes, length mismatches, truncated prefixes and decoder rejections separately. The CLI reports emitted records and emitting packets as separate counts. Its synthetic clock starts at midnight on January 1, 2000; display timestamps wrap at midnight. This clock reproduces relative ordering, not the original wall time.

## Interpret coverage

| Status            | Meaning                                                       |
| ----------------- | ------------------------------------------------------------- |
| `complete`        | At least one sample retains the minimum readable prefix       |
| `truncated`       | Original payload meets the minimum, but saved prefix does not |
| `length_mismatch` | Every observed body for the opcode is below the minimum       |
| `unobserved`      | No supplied sample contains the opcode                        |

Other mismatched lengths remain visible even with `complete`. Packet-confirmed coverage is reported separately and is `null` without that evidence. Coverage measures byte availability; it does not validate dynamic fields, producer identity or live support.

When changing this workflow, update CLI help, schemas, fixtures and the [format reference](opcode-json.md) together. Keep one-off captures and investigation ledgers outside published docs.
