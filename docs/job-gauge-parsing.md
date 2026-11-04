# Current job-gauge parsing

Status: parser implementation, 2026-11-03. This implements the 22 gauge declarations at the pinned current source revision. It does not establish game/job availability, a working memory reader, or Windows compatibility.

## Sources and identity

| Input                        | Pinned source                                                                                                                                                                                                                                                                                                                                                                     | Use                                                                                                                                                                                                                                                          |
| ---------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Native fields and properties | [FFXIVClientStructs JobGauges.cs](https://github.com/aers/FFXIVClientStructs/blob/b69073ae2d789527fc1b9a78aa7aa590e0f299dc/FFXIVClientStructs/FFXIV/Client/Game/Gauge/JobGauges.cs), [manager](https://github.com/aers/FFXIVClientStructs/blob/b69073ae2d789527fc1b9a78aa7aa590e0f299dc/FFXIVClientStructs/FFXIV/Client/Game/JobGaugeManager.cs)                                  | Offset/type metadata and non-obsolete computed properties. Adapted under [MIT](licenses/ffxiv-client-structs-mit.txt).                                                                                                                                       |
| Job numbers                  | cactbot2 `resources/util.ts` at `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`                                                                                                                                                                                                                                                                                                        | Existing job IDs 19–43; no gauge is invented for jobs absent from the native declarations.                                                                                                                                                                   |
| OverlayPlugin message        | [JobGauge74ClientStructs.cs](https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/MemoryProcessors/JobGauge/JobGauge74ClientStructs.cs), [manager](https://github.com/OverlayPlugin/OverlayPlugin/blob/5b16a642351e588fc729f3ea9cf345cb0862f9d4/OverlayPlugin.Core/MemoryProcessors/JobGauge/JobGaugeMemoryManager.cs) | Preserve its original Data/BaseObject and eight-byte RawData contract when no current capture identity is supplied. Its copied structures explicitly still contain a 6.55-to-7.0 update TODO; selecting the 7.4 provider does not make those fields current. |

The implementation baseline is `FFXIVClientStructs:b69073ae2d789527fc1b9a78aa7aa590e0f299dc`. This is a source-layout identity, not a game-version detector. Independent producers must verify the live region/build and capture contract before stamping `GaugeLayout`; the parser cannot authenticate that assertion. Older layouts have no decoder fallback.

The portable host resolves the manager reference inside the mapped image and can extract the required 8–10 bytes from a supplied manager snapshot. It checks that the active gauge points into the manager's inline union and excludes both native pointers. The Windows reader polls the Global 2026.10.16.0000.0000 candidate profile. The manager and gauge declarations match the [September 30 source snapshot](https://github.com/aers/FFXIVClientStructs/tree/39d9aa194af85edb090d3ed4d68e535503df1196/FFXIVClientStructs/FFXIV/Client/Game), which predates that build. This association is inferred from source history and still needs Windows validation. A read also checks the active gauge pointer and job before publishing. The envelope carries the raw bytes with Data set to null.

## Byte and field contracts

| Concern             | Contract                                                                                                                                                                                                                                       |
| ------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Capture origin      | RawData starts at byte `0x08` of the native gauge structure, after its eight-byte vtable. [job gauge definitions](../src/resources/ffxiv/job-gauges.ts) offsets are relative to that byte. Do not include pointers in the payload.             |
| Endianness / width  | Decode UInt8, Int8, UInt16 and Int16 with little-endian 16-bit reads. Preserve signed timer values, raw enum/flag numbers, reserved bytes and trailing evidence. No inferred gameplay caps or timer-unit conversion.                           |
| Required window     | At least 8 bytes; DarkKnight requires 10 for DeliriumStep, Viper and Beastmaster require 9 for their final declared byte. A short identified capture returns unavailable with requiredBytes and exposes no partial field map.                  |
| Maximum window      | 72 bytes, the largest declared gauge structure (`0x50`) minus the vtable (`0x08`). This is a parser bound, not permission for a producer to read unverified memory.                                                                            |
| Missing identity    | A valid message without the exact GaugeLayout remains raw evidence and gets unavailable / unidentified-layout for the current decode. Its old-looking Data keys do not select a decoder.                                                       |
| Source spelling     | Preserve names such as PalleteGauge. Numeric enum/flag values remain numeric, including unlisted values; bit fields use the declared masks.                                                                                                    |
| Computed properties | Implement non-obsolete public/bit-field properties, including Dancer CurrentStep, Sage EukrasiaActive, BLM stack/flag fields and Pictomancer motif/portrait booleans. Obsolete aliases are excluded; their underlying bytes remain in RawData. |
| Immutability        | Raw bytes are copied/validated at the boundary, arrays and decoded fields are frozen, and the shared frame's gauge result is frozen. Mutating the caller's input cannot alter decoded evidence.                                                |

| Job | Gauge       | Required bytes | Current-source details                                                                                                                       |
| --- | ----------- | -------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| 19  | Paladin     | 8              | OathGauge, ConfiteorComboTimer and ConfiteorComboStep.                                                                                       |
| 20  | Monk        | 8              | Chakra values, packed BeastChakraStacks, Nadi at relative byte 5 and BlitzTimeRemaining.                                                     |
| 21  | Warrior     | 8              | BeastGauge; unknown remaining bytes retained.                                                                                                |
| 22  | Dragoon     | 8              | Signed LotdTimer plus state, eye and focus bytes.                                                                                            |
| 23  | Bard        | 8              | RadiantFinaleCoda at relative byte 6 and SongFlags at byte 7.                                                                                |
| 24  | WhiteMage   | 8              | Signed LilyTimer, Lily and BloodLily.                                                                                                        |
| 25  | BlackMage   | 8              | ElementStance at byte 2; EnochianActive, ParadoxActive and AstralSoulStacks at byte 5.                                                       |
| 27  | Summoner    | 8              | Timers, return-summon bytes, packed AttunementType/AttunementCount and AetherFlags.                                                          |
| 28  | Scholar     | 8              | Aetherflow, FairyGauge, signed SeraphTimer and DismissedFairy.                                                                               |
| 30  | Ninja       | 8              | Ninki at byte 0 and Kazematoi at byte 2; no historical HutonTimer mapping.                                                                   |
| 31  | Machinist   | 8              | Two signed timers and heat/battery state bytes.                                                                                              |
| 32  | DarkKnight  | 10             | DarkArtsState at byte 1, ShadowTimer at byte 4 and DeliriumStep at bytes 8–9.                                                                |
| 33  | Astrologian | 8              | Signed Cards word, four card nibbles and CurrentDraw; no historical seals mapping.                                                           |
| 34  | Samurai     | 8              | Kaeshi, Kenki, MeditationStacks and SenFlags.                                                                                                |
| 35  | RedMage     | 8              | WhiteMana, BlackMana and ManaStacks.                                                                                                         |
| 37  | Gunbreaker  | 8              | Ammo, signed MaxTimerDuration and AmmoComboStep.                                                                                             |
| 38  | Dancer      | 8              | Four ordered DanceSteps and source-defined CurrentStep bounds behavior.                                                                      |
| 39  | Reaper      | 8              | Soul, Shroud, EnshroudedTimeRemaining and shroud counts.                                                                                     |
| 40  | Sage        | 8              | Signed AddersgallTimer, Addersgall, Addersting and Eukrasia.                                                                                 |
| 41  | Viper       | 9              | ReawakenedTimer, SerpentComboState at byte 8 and its packed SerpentCombo.                                                                    |
| 42  | Pictomancer | 8              | PalleteGauge, Paint, canvas/creature flags and motif/portrait properties.                                                                    |
| 43  | Beastmaster | 9              | TP/battlehorn/affinity/chain fields, packed kinship and InstinctState at byte 8. This is a source declaration, not a live job-support claim. |

## Ordered ingress

An independent producer can send the existing `overlayEvent` input with JSON text such as:

```json
{
  "type": "JobGaugeChanged",
  "GaugeLayout": "FFXIVClientStructs:b69073ae2d789527fc1b9a78aa7aa590e0f299dc",
  "Job": 32,
  "Data": null,
  "RawData": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
}
```

`GaugeLayout` is project-owned capture metadata. Only this exact identity permits an extended RawData window; unmarked producer messages retain their eight-byte shape. `overlay-event.ts` reuses the capture schema, and `overlay-input.ts` decodes its already-validated output once. The frame retains the original event/JSON and exposes the independent result as `session.messages[0]?.gauge`. Data remains null in this example; it is not replaced with guessed or decoded values. Player job/party state is not inferred from this frame.

Synthetic fixtures cover all declared fields with nonzero bytes, signed limits, endian order, packed bits, current offsets, required lengths, malformed captures, immutable evidence and ordered replay. Actual capture addresses, region/build selection, polling/change detection and Windows observations remain release blockers.
