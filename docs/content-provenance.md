# Content provenance

| Content                       | Status                                                                                                                  | Source and evidence                                                                                                                                                                                                                                        |
| ----------------------------- | ----------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Summerford Farms Test         | Sole bundled encounter, territory 86. Structured KDL with fixed timeline cues and English/Korean catalogs.              | Reuses selected schedule rows, emote and countdown inputs, and alert translations from `ui/raidboss/data/00-misc/test.{txt,ts}` in cactbot2 at `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`. The compressed schedule is purpose-built for engine acceptance. |
| Eden's Gate: Inundation (E3N) | Retired in `4315464`.                                                                                                   | The former flat KDL candidate adapted `ui/raidboss/data/05-shb/raid/e3n.ts` at the same pin. Its synthetic results are historical.                                                                                                                         |
| Hydaelyn Extreme              | Offline [KDL conversion study](hydaelyn-ex-conversion.md). The experimental live integration was reverted in `8731eef`. | Adapts `ui/raidboss/data/06-ew/trial/hydaelyn-ex.{txt,ts}` at the same pin. Synthetic route fixtures exercise the authored timeline.                                                                                                                       |

The reused material is covered by the [Apache License 2.0](licenses/cactbot-apache-2.0.txt).

## Summerford acceptance

| Surface  | Current evidence                                                                                                                                                                              |
| -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Input    | Ordered registry replay covers exact English/Korean echoes, selected dummy emotes, countdown start/cancel, and territory selection.                                                           |
| Timeline | The sixteen-second synthetic tour covers opening sync, a phase-local sequence, both branch alternatives, merge, loop, phase completion and finish.                                            |
| Output   | Fixed cue tests cover the Angry Dummy lead warning, speech-only Long Castbar, hidden Death alarm, clap sound and psych alert.                                                                 |
| Windows  | Older Summerford builds displayed timeline and alert output. Follow the [current ACT test procedure](windows-act-plugin.md#summerford-test) to verify the rewritten encounter and its inputs. |
