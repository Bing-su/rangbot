# Packet readable-range contract

Updated 2026-11-07. This contract replaces exact full-payload-length matching across the host, capture selection, offline coverage/replay and diagnostics. It does not relax build, region, opcode, frame, category or field-value validation.

| Boundary            | Contract                                                                                                                                                                                                                                                                 |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Profile             | Exact build and region select one opcode-to-layout mapping. TOML `minimum_payload_bytes` must match the decoder's required prefix. Whole wire sizes are evidence, not decoder identity.                                                                                  |
| Live frame          | The header's declared total length must equal the received buffer length. Invalid timestamps and short headers remain rejected.                                                                                                                                          |
| Fixed fields        | Require bytes through the final consumed field. Additional trailing bytes are ignored. Missing required bytes reject the packet before reading.                                                                                                                          |
| MapEffect batches   | Check count in `1..slots`, then require `2 + 4 * slots + count` payload bytes before accessing the parallel arrays.                                                                                                                                                      |
| RSVData             | Require the 52-byte count/key prefix, count at most 1,028, and all declared value bytes. Do not truncate or fabricate the string.                                                                                                                                        |
| Captured prefix     | Preserve the original header and actual payload length. `DecodeCaptured` allows a missing unused tail, then uses the same field decoder as live input. It does not allocate or zero-fill that tail.                                                                      |
| Capture quota       | A known opcode with at least the configured minimum uses the matching quota; shorter payloads use the mismatch quota. Capture-only candidates have no field layout.                                                                                                      |
| Diagnostics         | `minimumPayloadBytes` is the lower bound, displayed as `≥N`. `actualPayloadBytes` retains the actual observed length. `lengthMismatches` / `lastMismatchBytes` track insufficient prefixes, not harmless extra bytes. Dynamic count/value failures use `decodeRejected`. |
| Offline coverage    | `minimum_bytes` describes the required prefix. `complete` means that prefix was retained, not that fields or live delivery were accepted. Only lengths below the minimum appear in `mismatched_bytes`.                                                                   |
| Offline replay      | Skip unknown opcodes, payloads below the minimum, or captures missing that minimum. Submit readable prefixes to the shared decoder, which still validates dynamic lengths and semantic fields.                                                                           |
| Upstream comparison | A nonzero upstream size below the local minimum is incompatible. A larger upstream body is not a size failure; offset changes still require review.                                                                                                                      |

## Required payload prefixes

Offsets exclude the 32-byte IPC header. A minimum includes every byte through its final field, including any gaps before it.

| Family                  | Minimum bytes                   | Last required field / additional validation                         |
| ----------------------- | ------------------------------- | ------------------------------------------------------------------- |
| MapEffect               | 9                               | Location at offset 8                                                |
| MapEffect4 / 8 / 12     | 19 / 35 / 51                    | First location; count determines remaining location bytes           |
| CEDirector              | 16                              | Fields through offset 15                                            |
| RSVData                 | 52                              | Fixed key; then the declared value length                           |
| ActorCast               | 30                              | Position word at offset 28                                          |
| Ability1                | 28                              | Heading word at offset 26; no position                              |
| Ability8 / 16 / 24 / 32 | 630 / 1206 / 1782 / 2358        | Position window `48 + 72 * slots`, three uint16 words               |
| NpcYell                 | 14                              | Yell ID at offset 12                                                |
| BattleTalk2             | 40                              | Final uint32 at offset 36                                           |
| Countdown               | 43 TC; 59 Global/Chinese/Korean | 32-byte name at offset 11 plus the regional prefix                  |
| CountdownCancel         | 40 TC; 56 Global/Chinese/Korean | 32-byte name at offset 8 plus the regional prefix                   |
| ActorMove               | 12                              | Final coordinate word at offset 10                                  |
| ActorSetPos             | 20                              | Final float at offset 16; finite coordinates required               |
| NpcSpawn                | 150                             | Animation byte at `0x95`; parent `0x58`, tether `0x7C`              |
| ActorControl            | 20                              | Final forwarded parameter at offset 16; category allowlist retained |
| ActorControlSelf        | 32                              | FATE parameter at offset 28; category allowlist retained            |

Global and TC NpcSpawn now use the shared source-backed prefix, as OverlayPlugin does; their unknown full body lengths no longer block implementation. Chinese NpcSpawn animation meaning still conflicts with the dissector's status interpretation. Chinese ActorCast remains capture-only because changing length policy cannot resolve the float-versus-packed heading conflict. See [regional evidence](research/regional-packet-layouts.md).

## Regression scope

Host checks cover every configured family in all four regions at the minimum, one byte short, and with 64 extra nonzero bytes; they compare output and capture quotas. Captured prefixes exercise the same decoder while live framing remains exact. Separate cases reject truncated declared MapEffect entries and RSV values. Replay preparation tests cover a retained prefix with an omitted unused tail, and coverage tests accept larger payloads while retaining short-length failures.

This checks bounds and consistent policy. It cannot detect a field moving inside an otherwise readable prefix; build-scoped source review and controlled live field comparisons remain required.
