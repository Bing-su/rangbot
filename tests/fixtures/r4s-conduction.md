# R4S Conduction Point evidence

The cached FFLogs downloads under ignored `.cache/dawntrail/r4s/{logs,long-logs,progress-logs}/` were inspected on 2026-11-14. For ability `0x98CE`, `cast` and `calculateddamage` events were grouped into waves separated by more than one second. All events within each observed wave have the same FFLogs timestamp. Packet identity uses `packetID`; source identity uses `(sourceID, sourceInstance)`. Victims are distinct `targetID` values from `calculateddamage` events.

| Report                                                              | Fights | Packets / distinct sources per wave | Victims in first / second wave |
| ------------------------------------------------------------------- | ------ | ----------------------------------- | ------------------------------ |
| [XHp4tzGyaNrgVQMj](https://www.fflogs.com/reports/XHp4tzGyaNrgVQMj) | 15     | 4 / 4                               | 4 / 4                          |
| [tfchj9FHy2d3rWZV](https://www.fflogs.com/reports/tfchj9FHy2d3rWZV) | 20, 21 | 4 / 4                               | 4 / 4 in each fight            |
| [LzXPtWH6Trj4gfka](https://www.fflogs.com/reports/LzXPtWH6Trj4gfka) | 6, 11  | 4 / 4                               | 4 / 4 in each fight            |
| [aPv1CBWm943gT7pt](https://www.fflogs.com/reports/aPv1CBWm943gT7pt) | 4      | 4 / 4                               | 4 / 4                          |
| [TkXYn8RB1GtKPMwJ](https://www.fflogs.com/reports/TkXYn8RB1GtKPMwJ) | 55, 61 | 4 / 4                               | 4 / 4 in each fight            |
| [TkXYn8RB1GtKPMwJ](https://www.fflogs.com/reports/TkXYn8RB1GtKPMwJ) | 60     | 4 / 4                               | **5 / 4**                      |

These are nine distinct fights and eighteen waves. The cached `dWQpN368Za7tY4wK` fights 55, 60 and 61 duplicate the absolute event times of `TkXYn8RB1GtKPMwJ` and are not additional evidence. In fight 60's first wave, packet 9113 hits two different players; packets 9111, 9112 and 9114 each hit one. No player identities are retained here.

Consequently, four distinct victims do not establish a complete victim set. Rangbot requires four distinct attacking actors and complete packet target indices before inferring that an unobserved player belongs in front. A directly observed personal victim can still be told to go behind, even with an incomplete group. The collection delay remains 200 ms, and consumed/wiped groups cannot supply later packets.

[Regression tests](../../src/content/encounters/07-dt/raids/r4s/fulminous-field.test.ts) cover ordinary four-packet waves, the observed five-victim shape, a missing collateral target despite four visible victims, duplicate indices, contradictory counts, missing helpers, personal hits and wipe. Synthetic ACT-shaped inputs assign independent actor IDs to the FFLogs source instances and supply protocol target counts/indices. FFLogs does not prove those ACT fields, raw delivery order, or completeness within 200 ms in live play. If live input lacks that evidence, the front instruction is withheld rather than inferred from victim count. Silent loss of an entire later wave remains outside this check; no arbitrary timing-based reconstruction is added.
