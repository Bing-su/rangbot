# Opcode update plan

The independent packet reader targets Chinese, Global, Korean and Traditional Chinese (TC). Each region advances separately. The source of opcode assignments is the official [OverlayPlugin opcode table](https://github.com/OverlayPlugin/OverlayPlugin/blob/main/OverlayPlugin.Core/resources/opcodes.jsonc). Use the corresponding producer code to verify the packet layout.

Both host builds embed the checked-in [opcode table](../src/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml). The baseline is [OverlayPlugin 5b16a64](https://github.com/OverlayPlugin/OverlayPlugin/tree/5b16a642351e588fc729f3ea9cf345cb0862f9d4), with Global build `2026.10.16.0000.0000`, Chinese and Korean build `2026.10.06.0000.0000`, and TC build `2026.09.14.0000.0000`. See the [ACT plugin guide](windows-act-plugin.md) for the implemented families and the [producer matrix](parser-matrix.md) for live verification status.

## Manual edits

Each TOML region table declares one exact game build. Its `packets` table maps packet names to an integer `opcode` and `minimum_payload_bytes`. Opcodes can use decimal or `0x` hexadecimal notation. The [readable-range contract](packet-layout-contract.md) applies to every family: validate consumed fields and allow unused tails; whole wire length is not layout identity.

1. Replace the `build` value for the affected region. Keep one active build per region and require region identity when the build is shared. Each opcode selects one layout within that region.
2. Update each changed opcode and record the upstream revision or capture evidence in a comment. If the payload size or offsets change, update the C# decoder and packet fixtures alongside the table.
3. Run `bun run check:dotnet` and rebuild the ACT host to embed the edited table. Update packet fixtures that pin values for the affected build. The loader rejects duplicate or missing mappings and sizes that disagree with the decoder.

## Patch-day review

Save `opcodes.jsonc` from a specific OverlayPlugin commit and run `bun run compare:opcodes <path-to-opcodes.jsonc>`. The command compares builds and opcodes for all four regions, reports upstream sizes below the decoder minimum, and identifies missing packets. Larger upstream bodies do not fail the minimum-prefix contract. For snapshots with multiple builds per region, it compares the exact local build when present. To review another build, keep only the intended build in that region of the comparison copy.

- [ ] Record the upstream commit and verify the exact build reported by the game plugin.
- [ ] Check packet size and offsets against the producer structs. A zero upstream size is unspecified. A reported size difference can reflect a known layout such as the Global and Chinese countdown prefix.
- [ ] Review upstream-only and missing packets before editing the TOML. Leave unresolved mappings out of a release until verified.
- [ ] Run portable host checks, rebuild the Windows host, and record live verification for the changed families before publishing.

| Stage   | Action                                                                                                                                                                                                                                                                            | Acceptance evidence                                                                                                                                                         |
| ------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Detect  | On a regional game update, compare the reported build with the active profile. Watch upstream changes to `opcodes.jsonc` and the corresponding producer structs.                                                                                                                  | Record the affected region, exact build, upstream commit and changed packet names, opcodes, sizes and layouts.                                                              |
| Prepare | Select the exact build entry and compare it with the active profile. Reconcile every changed layout with the producer for that region. Treat a zero size as unspecified. Resolve conflicting size or offset evidence with an observed packet before enabling the affected family. | Reviewable per-family diff with source paths, field offsets, expected length and provenance.                                                                                |
| Test    | Check header and payload lengths, opcode collisions within the build, field mapping, malformed packets, and cross-build rejection. Keep synthetic fixtures for all supported builds.                                                                                              | Portable host checks, replay/engine regression checks and the .NET Framework host build pass.                                                                               |
| Verify  | On Windows with OverlayPlugin removed, check the exact game and FFXIV_ACT_Plugin builds. Exercise changed producers, reconnect, and process replacement.                                                                                                                          | Captured packet metadata and expected numbered events match in ACT and at the engine boundary. Record build, region, plugin version, tested families and evidence location. |
| Publish | Review and ship the validated profile in the host package. Update the support matrix for the affected region.                                                                                                                                                                     | A tagged package identifies the exact profile revision. Each region advertises only its verified build and producer coverage.                                               |

## Profile delivery and failure handling

- Review profile edits alongside decoder and fixture changes. Keep evidence for past versions in git history.
- Keep profile updates reviewable and bundled. Add a repository-side comparison command that reads the pinned upstream table, filters the four supported regions, and reports build, opcode and size changes. CI validates the checked-in data and fixtures offline. Upstream changes can open a review task once monitoring is configured, with activation gated by the checks above.
- Select the profile using the exact reported build and region from the subscribed plugin instance. Chinese and Korean countdowns share opcodes and a 16-byte prefix; their readers require at least 59 bytes at start and 56 at cancellation. Build-only lookup is allowed only when one region matches. On an unknown build, expose packet collection as unavailable and continue the direct ACT log path. Invalidate the decoder and its state on process or connection replacement.
- When an enabled profile proves incorrect, disable the affected family or withdraw the package and publish a corrected profile after verification. A previous package is usable only when its verified profile matches the running build.

## Independent opcode discovery

### Inspect a client executable

`rangbot-util` can extract Zone server-to-client opcode case RVAs from a local
`ffxiv_dx11.exe`. It reads the file without executing or modifying it. The root
command provides help and version information; extraction is a subcommand.

```powershell
cargo run -p rangbot-util -- --help
cargo run -p rangbot-util -- opcodes -c "C:\path\to\game\ffxiv_dx11.exe"
```

The command writes JSON to standard output. Redirect it to a local file to retain
the evidence. Errors go to standard error with a nonzero exit status.

| Output                  | Meaning                                                                              |
| ----------------------- | ------------------------------------------------------------------------------------ |
| `dispatcher_rva`        | Start of the identified Zone packet dispatcher, relative to the image base.          |
| `table_rva`             | Address of the extracted jump table, relative to the image base.                     |
| `opcode`                | Original 16-bit opcode, with the table's index normalization reversed.               |
| `case_rva`              | Entry point of the opcode's case block; this is not necessarily a separate function. |
| `client.client_sha256`  | Exact executable fingerprint, independent of its path.                               |
| `packets[].name`        | Host packet name for an exact registered baseline; `null` when no name is assigned.  |
| `client.profile_sha256` | Source host profile SHA-256, or `null` for an unregistered client.                   |

The first implementation supports the dispatcher signature and guarded,
image-relative jump-table form verified against Korean build
`2026.10.06.0000.0000` on 2026-11-05. It checks PE architecture, unique signature matching, recorded
function bounds, opcode range, table length and case targets. Unsupported or
ambiguous layouts fail instead of producing guessed mappings. The dispatcher
signature is based on [FFXIVNetworkOpcodes](https://github.com/gamous/FFXIVNetworkOpcodes/blob/master/signatures.json),
extended with the observed opcode load. Other regional builds and compiler
layouts require separate evidence before support is claimed.

Default table slots are omitted. Explicit cases can share a target, including a
common exit block; their presence does not prove that the client processes a
distinct packet. Case RVAs are neither file offsets nor runtime absolute
addresses. Names for registered baselines come from the bundled host profile;
the report does not infer packet meaning, payload lengths, or layouts,
and does not modify the bundled host profile. Keep the exact client build and
file hash alongside retained output. Use controlled captures to establish packet
meaning before promoting a mapping.

### Name the host's packet cases

The bundled [baseline catalog](../crates/rangbot-util/data/opcode-baselines.toml)
registers exact executable SHA-256 values with a region and build. Only an exact
fingerprint match enables names from the corresponding checked-in host profile.
The utility rejects a missing regional profile, a different profile build,
duplicate or zero opcodes, and any named opcode without an extracted case.
An unregistered executable still produces the opcode inventory, with names
unavailable; it never inherits the previous patch's labels.

The initial baseline is Korean build `2026.10.06.0000.0000`, executable SHA-256
`db9824efac6d5370ab64b02353e882931dda447e160ee1a5d9e5dcba43695728`.
The original 19 names were connected to extracted cases on 2026-11-05. The single-entry packet `MapEffect` was added on 2026-11-06 after the static field check below, giving 20 named cases. It emits the existing MapEffect log 257; it is not a new log format. `MapEffectSingle` names only its separate capture selection.

Korean `NpcSpawn` was added on 2026-11-07 after the field-consumer trace below, bringing the current reference to 21 named cases.

| Host packet      | Opcode   | Case RVA     |
| ---------------- | -------- | ------------ |
| NpcYell          | `0x0065` | `0x018D803D` |
| Ability24        | `0x009E` | `0x018D69E9` |
| BattleTalk2      | `0x00A2` | `0x018D7905` |
| Ability1         | `0x00BD` | `0x018D6956` |
| RSVData          | `0x0112` | `0x018D818C` |
| NpcSpawn         | `0x0114` | `0x018D668A` |
| MapEffect12      | `0x0137` | `0x018D7D33` |
| Ability8         | `0x013F` | `0x018D6987` |
| CountdownCancel  | `0x0173` | `0x018D767D` |
| ActorControl     | `0x0198` | `0x018D6A4B` |
| Countdown        | `0x01A4` | `0x018D764C` |
| MapEffect        | `0x01A6` | `0x018D7CD0` |
| ActorControlSelf | `0x01E6` | `0x018D6B2E` |
| CEDirector       | `0x020A` | `0x018D956C` |
| ActorMove        | `0x0217` | `0x018D67B0` |
| Ability32        | `0x0276` | `0x018D6A1A` |
| MapEffect4       | `0x02B4` | `0x018D7CF1` |
| ActorCast        | `0x0301` | `0x018D68D0` |
| MapEffect8       | `0x0323` | `0x018D7D12` |
| Ability16        | `0x0390` | `0x018D69B8` |
| ActorSetPos      | `0x03E0` | `0x018D677F` |

These are seed labels from the existing host table, not independently recovered
semantic identities. Their source revisions remain documented in that table.
Other regions' capture-only candidates are not included in this Korean reference.
Ghidra corroborated this client's dispatcher, opcode read at `+2`, normalization
by `0x65`, and table RVA `0x018D9910`; it did not recover the full switch or
independently identify these packet names. No Ghidra dependency is required by
the utility. [Opcode snapshots and comparison](opcode-snapshots.md) preserve these
names and match code across client inventories. Independent payload validation
remains necessary before a new baseline can be promoted.

### Korean single-entry MapEffect static evidence — 2026-11-06

The installed Korean executable still matches SHA-256 `db9824efac6d5370ab64b02353e882931dda447e160ee1a5d9e5dcba43695728` and build `2026.10.06.0000.0000`. The existing opcode extractor and x86 decoder establish the following bounded facts without executing or modifying it. The earlier producer-source investigation already established the 16-byte struct and the 11-byte manifest entry; these native observations are additional evidence. The producer helper reads only the manifest opcode and checks `Marshal.SizeOf(PacketStruct)`, so the manifest size is not a conflicting runtime length check.

| Location (RVA)         | Static observation                                                                                                                                                            |
| ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Case `0x018D7CD0`      | Opcode `422` reaches forwarding function `0x00847FA0` and processor `0x00B4BA60`.                                                                                             |
| Forwarder `0x00847FA0` | Passes opcode `0x1A6` and a byte count of `0x10` to the shared forwarding routine.                                                                                            |
| Processor `0x00B4BA60` | Forwards the original payload pointer to `0x00B81300`.                                                                                                                        |
| Handler `0x00B81300`   | Compares the UInt32 at `+0` to the instance; reads UInt16 flag words at `+4` and `+6`, and a byte index at `+8`. This agrees with the pinned `MapEffect_v62` producer struct. |

All four pinned regional producer helpers use the same 16-byte `MapEffect_v62` struct and write the existing log 257 through `WriteLinesFor`. Rangbot retains zero-instance omission, high-then-low flag formatting and the two empty padding fields. Its decoder consumes only nine bytes, so the current minimum-prefix contract accepts payloads of at least nine bytes. The Korean named code reference checks the actual forwarding count and processor code independently of this decoding minimum.

This does **not** establish the length delivered by FFXIV_ACT_Plugin or the observed bloom meaning. Windows callback/capture acceptance remains open for all regions. Selected capture counts readable prefixes as matching and shorter payloads as mismatched; actual lengths remain in capture JSON. Only the Korean client has the native corroboration recorded above.

### Discover packet meaning from captures

The long-term goal is to update all four regional profiles using Rangbot's own evidence. The host already receives packets from FFXIV_ACT_Plugin. The maintenance workflow must also be able to identify opcodes and verify layouts when OverlayPlugin's table or producer code is unavailable. FFXIV_ACT_Plugin remains the capture source for this plan.

| Stage    | Work                                                                                                                                                                                                                                                                                       | Acceptance evidence                                                                                                                           |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Capture  | Add an opt-in diagnostic mode for the public `NetworkReceived` callback. Record the exact region, game build, FFXIV_ACT_Plugin version, message header, opcode, length, relative time and selected payload bytes around a controlled action. Bound the capture and keep full traces local. | Repeatable capture for all four regions with a script or checklist that describes the action and expected result.                             |
| Identify | Compare repeated captures of the action with a baseline where it does not occur. Correlate packet candidates with observable events and verify which fields change under controlled inputs.                                                                                                | The candidate opcode and layout explain independent positive captures and reject unrelated packets. Record uncertainties by field and family. |
| Promote  | Produce a profile and replay fixtures from verified evidence. Commit synthetic or sanitized fixtures and provenance for the restricted local captures. Apply the same review and Windows release checks as for an upstream-derived profile.                                                | A maintainer can reproduce and ship an update for each region from local captures and repository tools alone.                                 |

For each family, track whether its evidence comes from a pinned upstream revision or an independent capture. An unresolved family stays unavailable for the new build until its opcode and layout are verified. This applies to both discovery paths.

### Korean NpcSpawn native investigation — 2026-11-07

The installed executable still matches the registered Korean `2026.10.06.0000.0000` SHA-256 `db9824efac6d5370ab64b02353e882931dda447e160ee1a5d9e5dcba43695728`. A fresh `rangbot-util opcode-compare` matched all 20 registered packet signatures. The new read-only inspection command also exposes unnamed cases without promoting them into the host profile:

```powershell
cargo run -p rangbot-util -- opcode-inspect -c "C:\path\to\game\ffxiv_dx11.exe" --opcode 276
```

| Evidence                                            | Observation                                                                                                                                   | Limit                                                                                          |
| --------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| `opcode-inspect`, opcode `276` (`0x114`)            | Case RVA `0x018D668A`; direct calls `0x00847790` and `0x00B348B0`; native forwarded count `656`. Name remains `null`.                         | The candidate name comes from the pinned capture allowlist, not independent semantic recovery. |
| Forwarder RVA `0x00847790`                          | Instructions set the fifth argument to `0x290`, set the opcode argument to `0x114`, then call `0x00849B50`.                                   | Confirms the native forwarding count; it is not a field-layout proof.                          |
| Processor RVA `0x00B348B0`                          | Copies five 128-byte blocks and one 16-byte block into a queued spawn structure.                                                              | Corroborates the 656-byte copy. Downstream field consumers still require tracing.              |
| User capture `rangbot-packets-20261107-102147.json` | All 21 opcode-276 packets have 656-byte payloads. At upstream candidate offsets `+0x58`, `+0x7C`, `+0x95`, all have `E0000000`, `0000`, `00`. | Default/sentinel values do not verify parent, tether or initial-animation semantics.           |

At this first inspection, the opcode inventory, native forwarding count and recorded payload length agreed, while field-consumer evidence was still missing. The follow-up below establishes those selected fields without copying the Chinese 624-byte length merely because the opcode is also `0x114`.

Local reproducible outputs are retained under ignored `target/opcode-analysis/`: `correspondence-20261107.json`, `inventory-20261107.json`, `npc-spawn-20261107.json`, and the focused case/forwarder disassemblies. Executables, full disassemblies and raw captures remain outside version control. These observations are static/local-replay evidence, not live field acceptance.

### Korean NpcSpawn field consumers — 2026-11-07

The follow-up used the same exact executable hash, `rangbot-util`, iced-x86 and LLVM disassembly. No running game process was read or modified. A REA raw-function Ghidra request was unavailable: the connected provider had no Ghidra installation configured and its Windows adapter did not admit raw x86-64 targets. No configuration was changed; instruction tracing continued with the installed tools.

The pointer origin matters: the dispatcher passes the payload after its internal 16-byte header. `0x00B348B0` queues the 656 payload bytes with type 2; `0x00B4DF30` routes type 2 through `0x008CD0E0` to `0x008CE800`. At `0x008CE962`, that routine passes **payload + 0x10** to common initializer `0x008CD140`. Its `RSI` therefore refers to payload + 0x10, not the start of the captured 32-byte transport header.

| Wire field / width                  | Native observation                                                                                                                                                           | Corroborated use                                                                                                                                                                                                                                                                                                                                          |
| ----------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Parent at payload `+0x58`, UInt32   | `0x008CDF37` reads `[RSI+0x48]` with a 32-bit load; `0x008CDFBD` stores the zero-extended value at actor `+0x1A38`.                                                          | `0x00AFE5EF` reads this slot, recognizes `E0000000`, and otherwise passes the ID to lookup `0x00AFAC70`. The lookup compares against each actor's `+0x78` ID. This is a referenced actor endpoint; the upstream name `parentId` does not establish universal ownership or summoning semantics.                                                            |
| Tether at payload `+0x7C`, UInt16   | `0x008CDF32` reads `[RSI+0x6C]` with a 16-bit zero-extending load; `0x008CDFAE` stores it at actor `+0x1A28`, beside the parent endpoint and an effect pointer at `+0x1A30`. | `0x00AFE611` uses it for row lookup `0x00834AB0`, while the adjacent endpoint is resolved as an actor ID. `0x008C9CE0` and `0x008CB740` clear/update the pair and release the associated effect object. This agrees with a tether definition ID, not another actor ID. The exact data-sheet name and every tether visual are not independently recovered. |
| Animation at payload `+0x95`, UInt8 | `0x008CD4A5` reads `[RSI+0x85]`; `0x008CD4B8` stores its low nibble at actor `+0xCF1`, and `0x008CD4BE` stores the high nibble at `+0xCF2`.                                  | ActorControl category `0x003E` selects case `0x00B3DF11`, calling setter `0x008BBE80` with actor `+0xA30`. The setter writes component `+0x2C1+slot`, the same `+0xCF1/+0xCF2` state slots. Line 272 preserves the original packed byte, including both nibbles; it does not flatten it to a boolean or just the low nibble.                              |

These build-matched reads and consumers corroborate the pinned producer's three selected offsets. At this investigation stage, Korean decoding required exactly 656 bytes, Chinese required 624, and Global/TC remained capture-only. The later [uniform readable-range contract](packet-layout-contract.md) supersedes those equality gates: all four regions now use the 150-byte consumed prefix. Native wire-size evidence and the nonzero parent/tether/raw animation `AB` fixtures remain useful. The bundled util reference contains 21 names; code correspondence still does not certify live nonzero-field behavior.

Retained local traces include `spawn-common-init-20261107.txt`, `spawn-state-references-20261107.txt`, `spawn-queue-consumers-20261107.txt`, `animation-control-20261107.txt`, `tether-state-update-20261107.txt` and `actor-id-lookup-20261107.txt`. The temporary scanner only examines PE unwind-bounded function bodies; equal displacements elsewhere are not treated as semantic proof. Controlled nondefault live observations remain acceptance work, rather than a missing decoder implementation.

### Capture known packet families

1. In Windows ACT, open **Rangbot → Diagnostics → Packet capture**. Verify the displayed game build and region. The inventory comes from the decoder catalog, so unobserved and unsupported families remain visible.
2. Select the relevant families, choose **Capture selected**, then reproduce the action. The capture keeps matching opcodes even when their lengths differ. Each opcode reserves space for 64 matching and 16 mismatched packets, so frequent variants cannot consume another variant's quota.
3. Choose **Stop and save capture** to write a local JSON file. Recording continues until you stop it or the source changes. Each opcode stops adding rows when its quotas are full. Canceling the save dialog retains the sample in memory.
4. Keep the raw JSON local. Headers and payloads can contain player data. Each row includes elapsed time, opcode, original payload length, the 32-byte header and up to 2,364 payload bytes. The metadata distinguishes a region reported by the source from one inferred from a unique build profile.

For new or remapped opcodes, use independently collected baseline and action traces. Keep them comparable by recording an idle baseline and repeating one controlled action in the same area. The ACT inventory selects known opcodes from an exact profile. JSON captures can declare shorter payload-prefix limits. TSV input is not supported. See [Opcode JSON formats](opcode-json.md) for the file and report contracts.

Collect separate samples for activities that exercise each packet family. Use the table to track the evidence for each region and exact build.

| Packet family                       | Capture to retain                                                                     |
| ----------------------------------- | ------------------------------------------------------------------------------------- |
| MapEffect4, MapEffect8, MapEffect12 | A separate encounter sample containing each batch size.                               |
| CEDirector                          | A sample spanning an observed Critical Engagement state change.                       |
| RSVData                             | A sample containing the full payload and the resulting RSV key/value observation.     |
| NpcYell, BattleTalk2                | Samples spanning a known NPC yell and a known battle dialogue line.                   |
| Countdown, CountdownCancel          | Samples for countdown starts of different lengths and a separate cancellation sample. |
| ActorMove, ActorSetPos              | Samples spanning continuous actor movement and a discrete actor position update.      |

### Compare captures locally

```sh
bun run compare:captures baseline.json countdown-1.json countdown-2.json
```

Use a nonempty baseline and at least two separate action captures from the same region, exact build and plugin version. Use comparable recording windows and check the reported sample counts. The comparison rejects identical packet evidence even if a capture was renamed, reformatted or assigned different relative timestamps. The command lists opcode and payload-length pairs that appear in every action capture and are absent from the baseline. Counts, first observation times and region-source labels follow the action-file order. Capture timestamps must be nondecreasing, and equal timestamps preserve packet order. The report omits raw header and payload bytes.

For a countdown candidate, repeat with a different countdown length and vary one input at a time to identify the changing payload fields. Capture a cancellation separately. A candidate may be coincidental, and a real opcode may already occur in the baseline. Verify timing and offsets against independent captures before changing the profile.

For single-entry MapEffect, capture an idle baseline and two separate bloom transitions in Zelenia Normal. The pinned OverlayPlugin table at `5b16a642` gives candidate opcodes 510 (Global), 422 (CN/KR), and 593 (TC). It lists 11 bytes for the first three regions and sets TC’s size to zero. The packed [OverlayPlugin struct](https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/LineMapEffect.cs#L14) and [BossMod struct](https://github.com/awgil/ffxiv_bossmod/blob/4707e49c27caabc56a52a21826cc46272c09fbf1/BossMod/Network/ServerIPC.cs#L1169) agree on the 16-byte layout. The [OverlayPlugin packet helper](https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/PacketHelper/PacketHelper.cs#L129) takes the opcode from the manifest and derives the minimum payload length from the struct. Select **MapEffect (single)** in Packet capture. All profiles use the 16-byte producer struct; the manifest size is not used by its packet helper. Selected capture retains matching and mismatched lengths separately. Use the same packet selection for all three samples. Include another active family in all three if needed to obtain a nonempty baseline. Compare the actual payload lengths, then confirm the instance ID, two flag words and index against line 257. The manifest size difference alone does not block implementation of the existing log 257 path. All regions still need live callback and field validation. The [capture-only build and region gate](../src/Rangbot.Host/Ffxiv/Packets/FfxivOpcodeProfiles.cs) is separate from the bundled decoder table. A new build needs its own candidate evidence before capture is enabled.

The Chinese 7.57 dissector independently maps opcode 422 to EnvironmentControl. Its reader agrees on the first 16 bytes and accepts longer payloads, so it establishes a minimum length. The exact payload length still needs a capture. [Opcode mapping](https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_type_7_57_cn.lua#L491) · [Layout reader](https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_environment_control_gen.lua#L13)

Inspect each local capture using the candidate opcode for its region. For Korea, run:

```sh
bun run compare:captures --map-effect-single 422 bloom-1.json
```

The report retains every observed payload length for that opcode. It projects instance, flags and location only for 16-byte packets. A null instance in a 16-byte packet represents zero, which line 257 renders as an empty field. Packets of another length have null projected fields. Compare those fields and the relative time against the observed transitions. A projected row represents the layout hypothesis and does not run the live decoder.

### Check coverage against the bundled profiles

```sh
bun run coverage:captures baseline.json countdown-1.json countdown-2.json
```

The command groups captures by declared region, exact game build and ACT plugin version. It lists each packet in the matching TOML profile and reports the best evidence across the group. The packet_confirmed_coverage field shows coverage from the packet-confirmed subset, or null when none exists. An unrecognized build is reported separately. The report contains no raw packet bytes.

| Status            | Evidence                                                                     |
| ----------------- | ---------------------------------------------------------------------------- |
| `complete`        | At least one sample retains the configured opcode's minimum readable prefix. |
| `truncated`       | The actual payload meets the minimum, but the retained prefix does not.      |
| `length_mismatch` | All observed payload lengths for the opcode are below the minimum.           |
| `unobserved`      | The expected opcode never appeared in the supplied samples.                  |

A complete sample can still have nonempty mismatched_bytes if other packets with the same opcode are below the minimum. Longer bodies are permitted. Coverage measures retained-prefix availability, not dynamic-count validity or field meanings; verify decoded output separately before promoting a profile.

### Replay a capture through the host decoder

```sh
bun run replay:captures countdown-1.json ko
```

Supply the game log locale (`en`, `fr`, `de`, `ja`, `cn`, `ko`, or `tc`) for records such as RSVData. The command uses the capture's region and exact build to select the bundled layout. It replays profile-matched readable prefixes in capture order through the same field decoder used by ACT; missing unused tails are allowed without zero-filling and writes numbered records and non-log JSON envelopes to standard output in capture order. The clock starts at local midnight on January 1, 2000 and advances by the captured relative time. Display timestamps wrap at midnight. If adding any submitted time would exceed the decoder clock range, replay fails before emitting records. Standard error reports separate counts for unknown opcodes, mismatched lengths and truncated payloads, followed by the recorded region source. The host decoder reports separate totals for packets that emitted records, packets that emitted none, and packets rejected by the decoder. It groups the last two counts by opcode.

Replay output can contain player names or game text. Keep it local and use sanitized or synthetic records for committed fixtures.

`bun run check:dotnet` also verifies packet replay with a synthetic capture. It checks the decoded Countdown event and confirms that only the matching actor position triggers an alert at the captured time. It also replays native line 260 and the unavailable control through ordered input to verify independent ACT and game flags, withdrawal and recovery.

### Compare the Korean and Chinese profiles

For build `2026.10.06.0000.0000`, the [pinned Korean](https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Opcodes/Korean.txt) and [Chinese](https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Opcodes/Chinese.txt) Machina tables agree on all 26 assignments. Rangbot now has 18 identical opcode and length mappings across the two profiles. Four distinct Korean captures provide the following evidence; they do not establish Chinese live compatibility.

| Packet                     | Korean payload evidence                                                     | Chinese profile and evidence                                                                                       |
| -------------------------- | --------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| ActorControlSelf (`0x1E6`) | 40 bytes, 215 packets                                                       | Configured at 32 bytes. The dissector accepts payloads of at least 32 bytes.                                       |
| Ability1 (`0xBD`)          | 124 bytes, 56 packets                                                       | Reads a 28-byte prefix; the full packed struct is 124 bytes. Neither is interchangeable with wire-length evidence. |
| NpcSpawn (`0x114`)         | 656 bytes, 81 packets. Extension fields still need verification.            | Reads the shared 150-byte prefix; the dissector needs at least 624 for its additional fields.                      |
| ActorCast (`0x301`)        | 32 bytes, 16 packets. The existing decoder uses the packed rotation layout. | Capture-only. The Chinese reader uses a float at the rotation offset.                                              |
| Ability8/16/24/32          | Nine Ability8 packets at 636 bytes. The other three opcodes were absent.    | Capture-only. Verify lengths and position fields before enabling them.                                             |

Use the Chinese assignments to select capture candidates for this build. Use captured lengths and verified fields when selecting exact decoder layouts. A dissector's minimum readable length does not establish the transmitted length.

## Implementation milestones

`OnlineStatusChanged` and numbered line 273 share the pinned Machina `ActorControl` packet, now included in the bundled table. Online status reads category `0x01F8`, the IPC header actor ID and the first unsigned parameter. A controlled status change, such as toggling AFK, can identify candidate opcodes against an idle capture. Match the build and confirm the category and parameter before marking the regional assignment verified.

The line 273 and 274 assignments come from the regional tables at [Machina 9b1c21d](https://github.com/ravahn/machina/tree/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers). Those tables agree with the existing build profiles for `ActorMove` and `ActorSetPos` in all four regions. The 24-byte ActorControl and 32-byte ActorControlSelf payload lengths come from the regional packed structs. Treat the correlation as source evidence until a matching live capture confirms the packet.

Line 258 also uses `ActorControlSelf`. Live FATE progress tracking resets when ACT reports a territory record. Packet-only replay starts with an empty tracker and cannot reconstruct territory boundaries that were outside the capture.

A Windows capture from FFXIV_ACT_Plugin 3.0.3.4 confirmed that Korean build `2026.10.06.0000.0000` delivers opcode `0x01E6` with a 40-byte payload in all 23 captured instances. Twenty-two carried FATE progress category `0x093C`. The decoder retains the existing field offsets and does not interpret the extra eight bytes. The 40-byte length is scoped to the Korean profile.

Line 272 uses the shared 150-byte extension prefix in all four regions. The Chinese opcode comes from the Chinese 7.57 `NpcSpawn` opcode from the [Chinese packet dissector at efe84ed](https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_npc_spawn_gen.lua). Its opcode agrees with pinned Machina. The dissector requires at least 624 bytes because it reads additional fields; Rangbot reads only through animation at byte 149 and requires 150 bytes. The extension fields follow the [OverlayPlugin reader](https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/LineSpawnNpcExtra.cs#L61). The two sources agree on parent actor at payload offset `0x58`. The Chinese dissector starts a status array at `0x90`, which overlaps the producer's animation byte at `0x95`. Verify that byte against known initial animation states before certifying Chinese support.

Select **NpcSpawn** to capture the implemented prefix readers at `0x17D` (Global), `0x374` (TC), or `0x114` (Chinese/Korean). Korean length 656 is already established; collect missing nondefault fields rather than repeating length-only captures. Capture a known nonzero initial animation state at Barbariccia Normal zone-in and known nonzero tether IDs after the first Superchain cast in P12N. Compare the parent, tether and animation fields against the observed spawns for first live field acceptance in each region.

Line 264 now uses the packed `ActionEffect` layouts for all four regions and all 1/8/16/24/32-slot families. The [Chinese](https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Chinese/Server_ActionEffect.cs) and [Traditional Chinese](https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/TraditionalChinese/Server_ActionEffect.cs) full declarations give exact payload sizes of 124/636/1212/1788/2364 bytes. Those complete sizes are retained as evidence. The readable-range contract now requires only 28/630/1206/1782/2358 bytes for the fields consumed by each family and permits trailing data. The single-slot packet has no position. The [shared OverlayPlugin producer](https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/LineAbilityExtra.cs) interprets the multi-target position window as packed coordinates, even though Machina calls those fields effect flags. See the [regional layout research](research/regional-packet-layouts.md#actioneffect-shared-packed-layout) for offsets, sizes and source scope.

Select **AbilityExtra** to capture all five decoded families in every region. The former capture-only **AbilityExtraAoe** selection is removed. Machina and the [Chinese 7.57 opcode map](https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_type_7_57_cn.lua) agree on the Chinese 8/16/24/32-slot opcodes `0x13F`/`0x390`/`0x9E`/`0x276`. The [Traditional Chinese table](https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Opcodes/TraditionalChinese.txt#L7-L10) lists `0x13C`/`0x133`/`0x7A`/`0x1DF`. Vary affected target counts and repeat the same ground-targeted action at distinct known positions for first live acceptance. Source-backed implementation and synthetic fixtures do not certify those regional builds against the live game.

Use `bun run compare:captures --ability-extra-aoe 319 8 aoe.json` to inspect the Chinese eight-slot opcode. Supply the corresponding decimal opcode and slot count for the other families. The report shows observed lengths, the six bytes at the disputed offset, and their candidate coordinates. Short capture prefixes remain visible with unavailable coordinates. Repeat a known action at distinct positions and compare the reported coordinates against those positions.

Line 263 uses packed 32-byte `ActorCast` payloads for Global, Korean and now TC. Although Machina's dedicated TC declaration labels heading as float, the [pinned runtime helper](https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/PacketHelper/MachinaPacketHelper.cs) explicitly selects the Global struct for TC. The Chinese float declaration conflicts with the shared producer's uint16 intent, and the wrapper performs boxed casts rather than raw-byte reinterpretation. Chinese remains capture-only; see the [research caveat](research/regional-packet-layouts.md#actorcast-packed-heading-has-explicit-producer-evidence). Capture replay and live input select the exact build and region independently of game-log locale. Without a region, a profile activates only when the build identifies a single region.

Select **ActorCast** for the Chinese capture-only opcode `0x301` or implemented TC opcode `0x35D`. The [Chinese 7.57 reader](https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_actor_cast_gen.lua#L55) reads float at payload offset 16. Compare raw bytes from casts with distinct known headings and positions before enabling Chinese line 263, or for first live acceptance of TC.

Inspect saved samples locally with `bun run compare:captures --actor-cast 769 cast.json` for Chinese or opcode `861` for TC. The report retains every observed length for the selected opcode. For the 32-byte Machina layout it shows the four heading bytes, both radians interpretations, and the position in line 263's world coordinate order. The Chinese reader can inspect the common fields starting at 30 bytes. Compare repeated casts against known headings and positions before selecting a layout.

1. Done. Store the current assignments and expected sizes in the editable table, with exact build matching and fixture validation.
2. The upstream comparison command, patch-day review checklist and ACT tab profile status are available. Per-family availability remains pending.
3. Exercise an update for each region using a recorded or live Windows capture, then document the release and rollback steps.
4. The bounded capture mode and local comparison command are available. Verify captures on Windows and prove independent discovery on controlled events before extending the evidence and fixtures to every supported packet family.
