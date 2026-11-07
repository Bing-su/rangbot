# Regional packet layout evidence

Inspected on 2026-11-07. This note separates source declarations from live packet acceptance. Offsets below exclude the 32-byte IPC header unless explicitly marked otherwise. The current [readable-range contract](../packet-layout-contract.md) checks consumed prefixes instead of whole wire sizes; source struct sizes below remain evidence, not equality gates. This note does not certify a region against a live game build.

## Source pins and scope

| Source                 | Pin                                        | Evidence and license                                                                                                                                                                                                                                                                                                        |
| ---------------------- | ------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| OverlayPlugin          | `5b16a642351e588fc729f3ea9cf345cb0862f9d4` | Producer interpretation and formatting; [MIT license][overlay-license]. Rangbot already preserves the notice in `docs/licenses/overlayplugin-mit.txt`.                                                                                                                                                                      |
| Machina                | `9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98` | Regional opcode tables and packed structs. ActorCast files carry GPL-3.0-or-later notices; [repository license][machina-license]. Record protocol field facts rather than copying implementation.                                                                                                                           |
| FFXIV-Packet-Dissector | `efe84edc08a35857469ef60df9ac94e024a386bf` | Chinese 7.57 opcode map and generated readers; [GPL v3 license][dissector-license]. Its [README][dissector-readme] limits its packet verification to Chinese servers and identifies generated schemas as `@ffcafe/elpis-network` / `@ffcafe/elpis-struct`; its [generator package][generator-package] pins both to `0.1.0`. |

| Rangbot profile     | Build                  | ActorCast opcode | NpcSpawn opcode | Opcode source                                           |
| ------------------- | ---------------------- | ---------------- | --------------- | ------------------------------------------------------- |
| Global              | `2026.10.16.0000.0000` | `0x07F`          | `0x17D`         | [Global table][global-opcodes]                          |
| Chinese             | `2026.10.06.0000.0000` | `0x301`          | `0x114`         | [Chinese table][cn-opcodes], [7.57 Chinese map][cn-map] |
| Korean              | `2026.10.06.0000.0000` | `0x301`          | `0x114`         | [Korean table][kr-opcodes]                              |
| Traditional Chinese | `2026.09.14.0000.0000` | `0x35D`          | `0x374`         | [Traditional Chinese table][tc-opcodes]                 |

These are Rangbot's configured build bindings. An opcode table agreement is source evidence, not an independent observation of each configured client build.

## ActorCast: packed heading has explicit producer evidence

| Field                              | Payload offset         | Encoding                                        | Evidence                                                                                            |
| ---------------------------------- | ---------------------- | ----------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| Action ID                          | `0x00`                 | Little-endian uint16                            | All four Machina regional declarations                                                              |
| Cast time                          | `0x08`                 | Little-endian float32                           | All four declarations                                                                               |
| Target actor                       | `0x0C`                 | Little-endian uint32                            | All four declarations                                                                               |
| Heading                            | `0x10`                 | Read the first two bytes as uint16 for line 263 | [OverlayPlugin ActorCast producer][cast-producer] explicitly rejects Machina's float interpretation |
| Position X, elevation, north/south | `0x18`, `0x1A`, `0x1C` | Little-endian packed uint16 coordinates         | Machina declarations and producer; ACT output order is X, north/south, elevation                    |
| Final word                         | `0x1E`                 | Unknown uint16                                  | Machina declarations give a 32-byte packed body                                                     |

Machina's [Global][cast-global] and [Korean][cast-kr] declarations use a uint16 heading followed by interruptible and unknown bytes; its [Chinese][cast-cn] and [Traditional Chinese][cast-tc] declarations label the same four-byte window as float radians. The [Chinese generated reader][cast-dissector] also reads float32 and requires only 30 readable bytes. That minimum omits the final unknown word and does not establish a 30-byte wire body.

The [OverlayPlugin producer][cast-producer] explains the protocol intent: north is packed zero and each increment is 1/65536 of a counterclockwise turn. Its [conversion functions][conversions] compute `heading * 0.009587526 * 0.0099999998 - Math.PI` and `coordinate * 3.0518043 * 0.0099999998 - 1000.0`. For example, packed heading `0` produces approximately `-pi`; packed `0x8000` produces approximately zero.

There is an upstream implementation caveat: [MachinaPacketHelper][machina-helper] chooses Global structs for TC, but Chinese uses its dedicated struct. Its `MachinaPacketWrapper.Get<T>` casts a boxed field value; it does not reinterpret raw bytes. Thus the producer's `Get<UInt16>("Rotation")` expresses a packed-heading intent but cannot prove successful Chinese execution against the pinned float declaration. Confidence: sufficient source evidence for a source-derived TC 32-byte implementation; Chinese retains conflicting field evidence.

| Region  | Decision                                                                                                                                                                        | Remaining evidence                                                                                                                        |
| ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| TC      | Enable the existing packed decoder with its 30-byte readable prefix. The pinned producer explicitly selects the Global struct for TC.                                           | Controlled heading/position capture for live acceptance                                                                                   |
| Chinese | Keep capture-only. Both the dedicated Machina declaration and dissector read float32; the shared producer intends uint16 but cannot successfully perform that boxed conversion. | Build-matched raw heading bytes from known distinct directions, or equivalent field-consumer evidence, before selecting an interpretation |

## ActionEffect: shared packed layout

The pinned [Chinese ActionEffect declarations][effects-cn] and [Traditional Chinese declarations][effects-tc] have the same packed field sizes as the existing Global/Korean decoder. The [OverlayPlugin AbilityExtra producer][effects-producer] supplies explicit position overlays shared by the regional wrappers. This permits reusing Rangbot's formatter without copying GPL implementation code.

| Slots | Complete payload bytes | Position payload offset | Chinese opcode | TC opcode |
| ----- | ---------------------- | ----------------------- | -------------- | --------- |
| 1     | 124                    | Absent                  | `0xBD`         | `0x1BE`   |
| 8     | 636                    | `0x270`                 | `0x13F`        | `0x13C`   |
| 16    | 1212                   | `0x4B0`                 | `0x390`        | `0x133`   |
| 24    | 1788                   | `0x6F0`                 | `0x9E`         | `0x7A`    |
| 32    | 2364                   | `0x930`                 | `0x276`        | `0x1DF`   |

The packed header carries animation target uint32 at `0x00`, action ID uint32 at `0x08`, global effect counter uint32 at `0x0C` and heading uint16 at `0x1A`. Multi-target effects have target IDs at `48 + 64 * slots` and the three uint16 coordinates at `48 + 72 * slots`. The producer's full-packet position offsets include the 32-byte IPC header; subtract it to obtain this table. Output order is X, north/south, elevation. For example, payload words `65535, 32767, 0` produce ACT coordinates approximately `1000, -1000, -0.015` after reordering.

Machina calls the position window effect flags; the MIT producer explicitly reads packed coordinates there. The [Chinese generated single-target reader][effects-dissector] checks only a 120-byte minimum; multi-target minimums similarly omit the final four-byte padding. These guards accept longer bodies and cannot justify using the minimum as an exact length. The current contract requires only the consumed 28-byte single-target prefix or 630/1206/1782/2358-byte multi-target prefix, and enables all five families for Chinese and TC. All five families use **AbilityExtra** capture selection. Fixtures check all four regions, every slot count, nonzero identity, heading/axis conversion and rejection of missing consumed fields while permitting unused tails. Matching live regional captures remain required for acceptance.

## NpcSpawn: shared extension prefix does not establish full length

| Field / constraint | OverlayPlugin evidence                         | Chinese dissector comparison                                        | Consequence                                                            |
| ------------------ | ---------------------------------------------- | ------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Parent actor       | uint32 at `0x58`                               | uint32 at decimal 88                                                | Independent agreement on field location                                |
| Tether             | uint16 at `0x7C`                               | No named tether field there                                         | Producer evidence only                                                 |
| Animation state    | byte at `0x95`                                 | Status array starts at decimal 144 (`0x90`), 30 entries of 12 bytes | Overlapping interpretations; Chinese animation meaning is unresolved   |
| Readable prefix    | Explicit struct reaches byte `0x95`            | Reader requires at least 624 bytes                                  | Neither establishes exact wire length                                  |
| Complete body      | No complete declaration in pinned Machina tree | `len < 624` guard accepts larger bodies                             | Cannot infer Global/TC body lengths or certify Chinese exact 624 bytes |

The [OverlayPlugin NpcSpawn producer][spawn-producer] explicitly supplies the same `Server_NpcSpawn_Global_6_51` custom struct for Global, Chinese, Korean and TC. Its fields are a useful source-derived prefix layout, despite the historical struct name. This is not a full spawn definition. The pinned [Machina tree][machina-tree] has NpcSpawn opcode entries but no NpcSpawn struct. The [Chinese generated reader][spawn-dissector] calls its status decoder beginning at `0x90`; byte `0x95` is inside the first status entry. It also reads fields beyond that array, ending with a ten-byte field at decimal 614. The exact guard is a minimum, not an equality assertion.

| Region      | Implementation decision justified by this research                                                                                     | Remaining evidence                                                                                                              |
| ----------- | -------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| Global / TC | Enabled the shared 150-byte readable prefix, following OverlayPlugin. Unknown full lengths do not prevent reading the selected fields. | Live nondefault parent, tether and animation values                                                                             |
| Chinese     | Enabled the same prefix; animation meaning remains explicitly unverified because source interpretations conflict.                      | Controlled animation field comparison                                                                                           |
| Korean      | Preserve separate existing native/capture evidence; it is not evidence for other regional full lengths.                                | Live nondefault-field acceptance recorded in [opcode updates](../opcode-updates.md#korean-npcspawn-field-consumers--2026-11-07) |

Useful producer examples are documented directly in [LineSpawnNpcExtra][spawn-producer]: Barbariccia Normal zone-in animation `01`, P10N initial animation `01` followed by ActorControl category `003E` clearing it, and P12N first Superchain spawns with tether IDs `00E4` / `00E5`. These examples define comparison targets; they do not establish current regional compatibility.

[overlay-license]: https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/LICENSE.txt
[machina-license]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/LICENSE.md
[dissector-license]: https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/LICENSE
[dissector-readme]: https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/README.md
[generator-package]: https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/packages/wireshark-generator/package.json
[global-opcodes]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Opcodes/Global.txt
[cn-opcodes]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Opcodes/Chinese.txt
[kr-opcodes]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Opcodes/Korean.txt
[tc-opcodes]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Opcodes/TraditionalChinese.txt
[cn-map]: https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_type_7_57_cn.lua
[cast-producer]: https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/LineActorCastExtra.cs
[cast-global]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Global/Server_ActorCast.cs
[cast-kr]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Korean/Server_ActorCast.cs
[cast-cn]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Chinese/Server_ActorCast.cs
[cast-tc]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/TraditionalChinese/Server_ActorCast.cs
[cast-dissector]: https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_actor_cast_gen.lua
[conversions]: https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/Integration/FFXIVRepository.cs
[machina-helper]: https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/PacketHelper/MachinaPacketHelper.cs
[spawn-producer]: https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/LineSpawnNpcExtra.cs
[spawn-dissector]: https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_npc_spawn_gen.lua
[machina-tree]: https://github.com/ravahn/machina/tree/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers
[effects-cn]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/Chinese/Server_ActionEffect.cs
[effects-tc]: https://github.com/ravahn/machina/blob/9b1c21d64618a8b1bef58a162d9cc9d58c4bcb98/Machina.FFXIV/Headers/TraditionalChinese/Server_ActionEffect.cs
[effects-producer]: https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/NetworkProcessors/LineAbilityExtra.cs
[effects-dissector]: https://github.com/zhyupe/FFXIV-Packet-Dissector/blob/efe84edc08a35857469ef60df9ac94e024a386bf/src/ffxiv_ipc_effect_gen.lua
