# Input parser matrix

Status: implementation catalog with Windows evidence scope clarified on 2026-11-06. See [parser coverage](parser-coverage.md) for current-writer corrections. The supported target is the latest game client/parser for each declared region; historical layouts are outside scope.

"Both" means network and ACT display syntax. A raw record is retained only for its input frame; the same session path runs in live input and ordered replay. "Raw only" means no domain observation is fabricated. Historical ACT callback/overlay observations and partial Korean captures exist in the [Windows evidence ledger](windows-validation.md#retained-windows-evidence). The **Windows** column below means complete current-code, per-format live acceptance in the declared environment. "Unverified" in that column does not mean no Windows observation or raw capture exists. Missing independent producers remain implementation blockers, separately from missing acceptance evidence.

| Decimal code | Source definition      | Syntax | Host candidate forwarding | Typed observation      | Producer evidence            | Windows    |
| ------------ | ---------------------- | ------ | ------------------------- | ---------------------- | ---------------------------- | ---------- |
| 00           | GameLog                | Both   | Content-filtered          | gameLog                | ACT callback forwarding      | Unverified |
| 01           | ChangeZone             | Both   | Yes                       | zone                   | ACT callback forwarding      | Unverified |
| 02           | ChangedPlayer          | Both   | Yes                       | player                 | ACT callback forwarding      | Unverified |
| 03           | AddedCombatant         | Both   | Yes                       | AddedCombatant         | ACT callback forwarding      | Unverified |
| 04           | RemovedCombatant       | Both   | Yes                       | RemovedCombatant       | ACT callback forwarding      | Unverified |
| 11           | PartyList              | Both   | Yes                       | party                  | ACT callback forwarding      | Unverified |
| 12           | PlayerStats            | Both   | Yes                       | playerStats            | ACT callback forwarding      | Unverified |
| 20           | StartsUsing            | Both   | Yes                       | StartsUsing            | ACT callback forwarding      | Unverified |
| 21           | Ability                | Both   | Yes                       | Ability                | ACT callback forwarding      | Unverified |
| 22           | NetworkAOEAbility      | Both   | Yes                       | NetworkAOEAbility      | ACT callback forwarding      | Unverified |
| 23           | NetworkCancelAbility   | Both   | Yes                       | NetworkCancelAbility   | ACT callback forwarding      | Unverified |
| 24           | NetworkDoT             | Both   | Yes                       | NetworkDoT             | ACT callback forwarding      | Unverified |
| 25           | WasDefeated            | Both   | Yes                       | WasDefeated            | ACT callback forwarding      | Unverified |
| 26           | GainsEffect            | Both   | Yes                       | GainsEffect            | ACT callback forwarding      | Unverified |
| 27           | HeadMarker             | Both   | Yes                       | headMarker             | ACT callback forwarding      | Unverified |
| 28           | NetworkRaidMarker      | Both   | Yes                       | NetworkRaidMarker      | ACT callback forwarding      | Unverified |
| 29           | NetworkTargetMarker    | Both   | Yes                       | NetworkTargetMarker    | ACT callback forwarding      | Unverified |
| 30           | LosesEffect            | Both   | Yes                       | LosesEffect            | ACT callback forwarding      | Unverified |
| 31           | NetworkGauge           | Both   | Yes                       | NetworkGauge           | ACT callback forwarding      | Unverified |
| 32           | NetworkWorld           | Both   | Yes                       | Raw only               | ACT callback forwarding      | Unverified |
| 33           | ActorControl           | Both   | Yes                       | ActorControl           | ACT callback forwarding      | Unverified |
| 34           | NameToggle             | Both   | Yes                       | NameToggle             | ACT callback forwarding      | Unverified |
| 35           | Tether                 | Both   | Yes                       | Tether                 | ACT callback forwarding      | Unverified |
| 36           | LimitBreak             | Both   | Yes                       | LimitBreak             | ACT callback forwarding      | Unverified |
| 37           | NetworkEffectResult    | Both   | Yes                       | NetworkEffectResult    | ACT callback forwarding      | Unverified |
| 38           | StatusEffect           | Both   | Yes                       | StatusEffect           | ACT callback forwarding      | Unverified |
| 39           | NetworkUpdateHP        | Both   | Yes                       | NetworkUpdateHP        | ACT callback forwarding      | Unverified |
| 40           | Map                    | Both   | Yes                       | Map                    | ACT callback forwarding      | Unverified |
| 41           | SystemLogMessage       | Both   | Yes                       | SystemLogMessage       | ACT callback forwarding      | Unverified |
| 42           | StatusList3            | Both   | Yes                       | StatusList3            | ACT callback forwarding      | Unverified |
| 43           | StatusEffectListForay3 | Both   | Yes                       | StatusEffectListForay3 | ACT callback forwarding      | Unverified |
| 249          | ParserInfo             | Both   | Yes                       | Raw only               | ACT callback forwarding      | Unverified |
| 250          | ProcessInfo            | Both   | Yes                       | Raw only               | ACT callback forwarding      | Unverified |
| 251          | Debug                  | Both   | Yes                       | Raw only               | ACT callback forwarding      | Unverified |
| 252          | PacketDump             | Both   | Yes                       | Raw only               | ACT callback forwarding      | Unverified |
| 253          | Version                | Both   | Yes                       | Raw only               | ACT callback forwarding      | Unverified |
| 254          | Error                  | Both   | Yes                       | Raw only               | ACT callback forwarding      | Unverified |
| 256          | LineRegistration       | Both   | Yes                       | LineRegistration       | Host registration            | Unverified |
| 257          | MapEffect              | Both   | Yes                       | MapEffect              | Single and 4/8/12 batches    | Unverified |
| 258          | FateDirector           | Both   | Yes                       | FateDirector           | Build-gated network callback | Unverified |
| 259          | CEDirector             | Both   | Yes                       | CEDirector             | Build-gated network callback | Unverified |
| 260          | InCombat               | Both   | Yes                       | InCombat               | Build-gated memory poll      | Unverified |
| 261          | CombatantMemory        | Both   | Yes                       | CombatantMemory        | Global candidate memory poll | Unverified |
| 262          | RSVData                | Both   | Yes                       | RSVData                | Build-gated network callback | Unverified |
| 263          | StartsUsingExtra       | Both   | Yes                       | StartsUsingExtra       | Global/KR network callback   | Unverified |
| 264          | AbilityExtra           | Both   | Yes                       | AbilityExtra           | Global/KR; CN/TC single      | Unverified |
| 265          | ContentFinderSettings  | Both   | Yes                       | ContentFinderSettings  | Build-gated memory poll      | Unverified |
| 266          | NpcYell                | Both   | Yes                       | NpcYell                | Build-gated network callback | Unverified |
| 267          | BattleTalk2            | Both   | Yes                       | BattleTalk2            | Build-gated network callback | Unverified |
| 268          | Countdown              | Both   | Yes                       | Countdown              | Build-gated network callback | Unverified |
| 269          | CountdownCancel        | Both   | Yes                       | CountdownCancel        | Build-gated network callback | Unverified |
| 270          | ActorMove              | Both   | Yes                       | ActorMove              | Build-gated network callback | Unverified |
| 271          | ActorSetPos            | Both   | Yes                       | ActorSetPos            | Build-gated network callback | Unverified |
| 272          | SpawnNpcExtra          | Both   | Yes                       | SpawnNpcExtra          | CN candidate callback        | Unverified |
| 273          | ActorControlExtra      | Both   | Yes                       | ActorControlExtra      | Build-gated network callback | Unverified |
| 274          | ActorControlSelfExtra  | Both   | Yes                       | ActorControlSelfExtra  | Build-gated network callback | Unverified |

GameLog uses the existing active-content filter before host forwarding; unrelated chat is not collected. Unknown numbered codes, including the reserved gap 255, are ignored. Known malformed structures are invalid. This matrix does not claim semantic interpretation of every named string field; current typed observations still expose only their declared fields while the raw record preserves the rest.

For codes 249–254, “Both” includes synthetic display syntax. The 3.0.3.3 producer suppresses all six diagnostic families from its display callback. Five carry one text field. PacketDump carries an ordered series of hex words. These fields are available in the protocol record and remain outside game observations. NetworkWorld stays opaque because the guide describes it as unused and the direct writer review found no producer. See [producer evidence](parser-coverage.md#remaining-documented-ffxiv_act_plugin-observations).

## Observation contracts used by the engine roadmap

### Retained evidence versus current acceptance

| Scope                                          | Evidence already retained                                                                                                                                   | Current remaining task                                                                                                                                                                                           |
| ---------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ACT callback stream / overlay                  | October 30–31 Windows/game observations include live callback delivery, test output, click-through and recovery.                                            | Revalidate the changed host/runtime paths (R1–R4 in the [Windows record](windows-validation.md#change-driven-revalidation)). Callback counts alone do not close any individual numbered-format row.              |
| ActorControlSelf backing lines 258/274         | Korean 40-byte payloads were captured; a separate sample includes FATE-progress categories.                                                                 | Preserve length evidence. Verify the relevant categories, decoded fields and current independent event delivery; the shared packet is not proof that both log formats were exercised.                            |
| ActorCast / line 263                           | Korean 32-byte payloads, 16 samples.                                                                                                                        | Current Korean field/delivery acceptance; Chinese/TC layouts still require implementation after resolving heading evidence.                                                                                      |
| AbilityExtra / line 264                        | Korean Ability1 124 bytes / 56 samples and Ability8 636 bytes / 9.                                                                                          | Current field/delivery acceptance; other slot counts and Chinese/TC multi-target layouts remain separate gaps.                                                                                                   |
| SpawnNpcExtra / line 272                       | Korean NpcSpawn 656 bytes / 81 samples.                                                                                                                     | Korean producer/extension mapping is still missing; do not ask for the length again as though it had never been captured. Chinese candidate mapping and other regions have their own open field/layout evidence. |
| Recorded inputs including lines 11, 12 and 257 | [432,124 stored records](parser-coverage.md#recorded-log-engine-ingress-audit--2026-11-06) pass current parsing and synthetic-clock ingress/world handling. | Revalidate changed live mapping R5; stored records do not certify the current independent packet or memory producer.                                                                                             |

Exact capture counts and regional scope are recorded in the [Korean/Chinese comparison](opcode-updates.md#compare-the-korean-and-chinese-profiles). Missing code is listed separately under [remaining input implementation](windows-validation.md#remaining-input-implementation). The current acceptance column stays open without discarding these earlier observations.

The host forwards opaque World (32), LineRegistration (256), and parser diagnostic records without treating them as proof that game input has started. A process notification after only these records leaves the initial territory query eligible to retry.

| Evidence                    | Fields and units                                                                                                                                         | Lifecycle and producer boundary                                                                                                                                                       |
| --------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| PlayerStats (12)            | Decimal job ID and a role derived from the job table. Receipt sequence and elapsed milliseconds are preserved. Other fields stay in the protocol record. | ACT forwards the parsed record. A pull reset preserves the sample. Territory change, player invalidation or source loss drops it.                                                     |
| InCombat (260) and callback | Separate ACT and game flags, plus numbered transition bits. Freshness uses receipt milliseconds.                                                         | Build-gated host polling supplies game evidence. An unavailable signal drops the sample without synthesizing a game transition. Timeline lifecycle requires an authored match.        |
| MapEffect (257)             | Hex flags and location, with an optional instance value. Parsing accepts the numbered record independently of packet layout.                             | The producer handles 4, 8 and 12 slots plus the pinned 16-byte single-entry layout in all four profiles; live acceptance follows the [regional capture procedure](opcode-updates.md). |

`world.localJob(maxAgeMs)` and `world.combatState(maxAgeMs)` report available, stale or unobserved evidence. Omit the age limit to read the last retained sample. A combat query never infers an end of combat from a stale or unavailable sample.

## Built-in event messages

The ACT callback prefers a recognized numbered `originalLogLine` and queues a single record. It uses the display line when the original is unavailable or unrecognized. For GameLog, filtering the original prevents display text from admitting an unmatched chat line.

All 15 pinned envelopes pass through the same ordered `overlayEvent` ingress and retain JSON text plus frozen validated fields in `session.messages` for that frame. The C# input queue and browser bridge support this envelope; independent live producers still need to call it. These are distinct requirements.

| Source message      | Validated payload                                                                                       | Current frame behavior                                                                                                   | Independent live message producer                            | Windows    |
| ------------------- | ------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------ | ---------- |
| LogLine             | String array and matching rawLine                                                                       | Same numbered parser, encounter selection, triggers and timelines; retains message and record                            | ACT network record with any specific event in producer order | Unverified |
| ChangeZone          | UInt32 zoneID, nullable zoneName                                                                        | Territory selection/reentry invalidation shared with numbered logs; source event retained without a fabricated timestamp | ACT territory record                                         | Unverified |
| ChangeMap           | UInt32 mapID, nullable place names                                                                      | Raw message                                                                                                              | ACT map record                                               | Unverified |
| ChangePrimaryPlayer | UInt32 charID, nullable charName                                                                        | Shared player identity, self targeting and cancellation; unknown names/sentinel IDs stay unavailable                     | ACT player record                                            | Unverified |
| GameVersion         | Nullable version string                                                                                 | Raw message                                                                                                              | FFXIV public repository snapshot                             | Unverified |
| OnlineStatusChanged | UInt32 target/status code and mapped label with Unknown fallback                                        | Raw message                                                                                                              | Build-gated network callback                                 | Unverified |
| PartyChanged        | Member field widths and ID agreement, party type, partyInfo and exact signed Int64 IDs                  | Raw message; no inference of immediate-party membership                                                                  | Global candidate memory poll                                 | Unverified |
| JobGaugeChanged     | Byte Job and original JSON Data/BaseObject; exact GaugeLayout can identify a longer current byte window | Raw message plus separate [current gauge decode](job-gauge-parsing.md); unidentified/short captures are unavailable      | Global candidate memory poll                                 | Unverified |
| EnmityTargetData    | Nullable combatants, effects and entries                                                                | Raw message                                                                                                              | Global candidate memory poll                                 | Unverified |
| EnmityAggroList     | Nullable aggro/HUD lists and nested fields                                                              | Raw message                                                                                                              | Global candidate memory poll                                 | Unverified |
| TargetableEnemies   | Nullable list of targetable enemies                                                                     | Raw message                                                                                                              | Global candidate memory poll                                 | Unverified |
| InCombat            | Separate ACT/game boolean flags                                                                         | Message from envelope or line 260; flags do not implicitly reset a session                                               | Build-gated memory poll                                      | Unverified |
| CombatData          | ACT string/null exports and string isActive                                                             | Raw message; not interpreted as a combat-state snapshot                                                                  | ACT encounter exports                                        | Unverified |
| ImportedLogLines    | String array                                                                                            | Raw message; never executes the batch as live numbered input                                                             | ACT import callback with size-bounded ordered batches        | Unverified |
| BroadcastMessage    | String source and arbitrary JSON msg                                                                    | Raw message; never executes arbitrary broadcast content                                                                  | Local WebView2 command                                       | Unverified |

The outer `imported` flag skips data before parsing while preserving source sequence/time. Unknown event types consume their input position without generating observations; known malformed payloads reject the step atomically. A discontinuity discards the gap input and clears the session. Controls and following frames clear the previous message. The live queue bounds numbered and imported lines at 16 Ki UTF-16 code units and event JSON at 256 Ki code units. Total queued text remains bounded at 32 Mi code units. Exceeding a bound signals source loss instead of truncating a snapshot. Snapshot memory/cache lifecycle and meaningful-field consumers remain runtime work, not claims made by this parser matrix.
