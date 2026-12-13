# Third-party attributions

## Cactbot

Rangbot adapts material from [OverlayPlugin/cactbot at e79ea7f](https://github.com/OverlayPlugin/cactbot/tree/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b) under [Apache-2.0](cactbot-apache-2.0.txt).

| Adapted material                                                 | Original paths                                                                                                                                                                                       |
| ---------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Dawntrail encounter timelines, triggers, and English/Korean text | `ui/raidboss/data/07-dt/`, including raid, alliance, ultimate, trial, dungeon, deep dungeon, field exploration and hunt definitions                                                                  |
| Endwalker encounter timelines, triggers, and English/Korean text | `ui/raidboss/data/06-ew/` (normal and savage raids, alliance raids, normal, extreme and unreal trials, standard, variant and criterion dungeons, ultimates, hunts, treasure dungeons, Eureka Orthos) |
| Shared combat messages                                           | `resources/outputs.ts`                                                                                                                                                                               |
| Log field metadata and selected examples                         | `resources/netlog_defs.ts`, `docs/LogGuide.md`                                                                                                                                                       |
| Job identifiers                                                  | `resources/util.ts`                                                                                                                                                                                  |

In the repository, `tests/fixtures/cactbot/README.md` explains how to find the pinned originals and records exceptions.

## Alert sounds

Rangbot uses the following recordings as in-app alert sounds. The recordings are covered by the [Pixabay Content License](https://pixabay.com/service/license-summary/).

| Rangbot asset | Creator          | Source                                                                                                                  |
| ------------- | ---------------- | ----------------------------------------------------------------------------------------------------------------------- |
| `info.webm`   | Universfield     | [Message Ping](https://pixabay.com/sound-effects/film-special-effects-message-ping-351298/)                             |
| `alert.webm`  | Universfield     | [Negative Notification](https://pixabay.com/sound-effects/film-special-effects-negative-notification-132470/)           |
| `alarm.webm`  | SoundShelfStudio | [UI Critical Warning Signal](https://pixabay.com/sound-effects/film-special-effects-ui-critical-warning-signal-535391/) |

The recordings were encoded as mono Opus in WebM at a target bitrate of 64 kbit/s, with the quiet lead-in and tail shortened.

## ACT build tools

The ACT project (`Rangbot.ActPlugin.csproj`) pins both NuGet packages for use during the build. The Windows ZIP excludes both tools.

- [dotnet-ilrepack](https://github.com/gluck/il-repack) merges managed dependencies into the plugin. Copyright Francois Valdy 2011-2015. [Apache-2.0](https://licenses.nuget.org/Apache-2.0).
- [System.Reflection.Metadata](https://github.com/dotnet/dotnet) reads the merged assembly's references. © Microsoft Corporation. All rights reserved. [MIT](https://licenses.nuget.org/MIT). The NuGet package includes additional notices in `THIRD-PARTY-NOTICES.TXT`.

## Other notices

| Material                                | Source                                                                                                                                      | Notice                                                                                                                  |
| --------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| Packet definitions and baseline opcodes | OverlayPlugin, revisions `5b16a642`, `43afdd59` and `93916d5e`                                                                              | [MIT](overlayplugin-mit.txt)                                                                                            |
| Job gauge fields and offsets            | FFXIVClientStructs at `b69073ae2d789527fc1b9a78aa7aa590e0f299dc`, `FFXIV/Client/Game/Gauge/JobGauges.cs` and `JobGaugeManager.cs`           | [MIT](ffxiv-client-structs-mit.txt)                                                                                     |
| Overlay icons                           | Lucide and Feather                                                                                                                          | [ISC and MIT](lucide-isc-and-feather-mit.txt)                                                                           |
| Power-up sound                          | [Power Up 02](https://freesound.org/people/GameAudio/sounds/220173/) by GameAudio, via cactbot's `resources/sounds/freesound/power_up.webm` | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)                                                           |
| Jint and associated material            | Jint and QuickJS                                                                                                                            | [Jint BSD-2-Clause](jint-bsd-2-clause.txt), [QuickJS MIT](jint-quickjs-mit.txt), [additional credits](jint-credits.txt) |
