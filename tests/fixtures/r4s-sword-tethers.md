# R4S Raining Swords observations

`r4s-sword-tethers.json` contains reduced FFLogs observations from report [TkXYn8RB1GtKPMwJ](https://www.fflogs.com/reports/TkXYn8RB1GtKPMwJ), fights 55, 60 and 61, fetched on 2026-11-11 through the FFLogs API. These are three distinct fights; duplicate uploads of these fights are not counted as additional evidence.

Each event is `[millisecondsFromFightStart, tetherIdHex, sourceSwordInstance, targetSwordInstance]`. Target instance `0` denotes Wicked Thunder. Sword instances 1–4 are left and 5–8 right, each south to north; this mapping was checked against the swords' `9617` cast coordinates. The original report groups the swords under one actor ID with separate instances. Tests assign synthetic consecutive ACT actor IDs to those instances. Player identities, unrelated combat events and report actor IDs are omitted.

All three fights contain eight triplets. The first triplet uses `0117` and targets the boss; subsequent `0118` triplets target the preceding swords. Tests derive grouping from those targets, not timestamps. The original timestamps verify the six-tether start and eighteen-tether route announcement times. Expected routes were independently derived from the sword cast positions and all four observed pairs of triplets.

| Fight | Start call (s) | Route call (s) | Last tether (s) | Left route | Right route |
| ----- | -------------: | -------------: | --------------: | ---------- | ----------- |
| 55    |        600.634 |        608.856 |         612.967 | 2,1,3,4    | 3,2,1,4     |
| 60    |        601.111 |        609.298 |         613.391 | 2,4,1,3    | 3,1,2,4     |
| 61    |        600.968 |        609.159 |         613.250 | 3,4,1,2    | 2,3,1,4     |

These are projections into ACT-shaped test input, not captured ACT lines. They validate observed mechanic relationships and engine output timing, not raw ACT delivery order, arbitrary packet loss, or live regional compatibility. The unrelated full raw downloads remain in the ignored `.cache/dawntrail/r4s/` directory.
