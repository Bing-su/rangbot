# Cactbot converter fixtures

These unmodified source files are copied from cactbot. They are Apache-2.0 material; see the [license](../../../docs/licenses/cactbot-apache-2.0.txt) and [content provenance](../../../docs/content-provenance.md).

| Fixture      | Original source                        | Purpose                                                                                                                    |
| ------------ | -------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `r9s.txt`    | `ui/raidboss/data/07-dt/raid/r9s.txt`  | Independent R9S row, timing, duration, sync and branch comparison; revision `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`     |
| `r1n.txt`    | `ui/raidboss/data/07-dt/raid/r1n.txt`  | Independent source rows for repeatable parsing and conversion tests                                                        |
| `r1n.ts.txt` | `ui/raidboss/data/07-dt/raid/r1n.ts`   | Static translation extraction; the `.txt` suffix prevents executing upstream code                                          |
| `r10s.txt`   | `ui/raidboss/data/07-dt/raid/r10s.txt` | Independent R10S row, timing, duration and synchronization comparison; revision `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b` |

Converter tests exercise these source examples without an upstream checkout. They check extraction and loop/source mapping independently of maintained Rangbot content. Encounter tests verify actual timing and lifecycle behavior; they do not require the encounter to match generator output. These are authoring sources, not recorded game logs; no real player observations are included.

`r2n.txt` is copied from `ui/raidboss/data/07-dt/raid/r2n.txt` at the revision above for independent R2N row, duration, synchronization and loop-boundary comparisons.

`r2s.txt` is copied from `ui/raidboss/data/07-dt/raid/r2s.txt` at the same revision for independent R2S row, duration, visible and hidden synchronization comparisons.

`r3n.txt` is copied from `ui/raidboss/data/07-dt/raid/r3n.txt` at the same revision for independent R3N row, duration, synchronization and repeat comparisons.

`r3s.txt` is copied from `ui/raidboss/data/07-dt/raid/r3s.txt` at the same revision for independent R3S row, duration and visible/hidden synchronization comparisons.

`r4n.txt` is copied from `ui/raidboss/data/07-dt/raid/r4n.txt` at the same revision for independent R4N normal-loop and HP-triggered soft-enrage timing comparisons.

`r4s.txt` is copied from `ui/raidboss/data/07-dt/raid/r4s.txt` at the same revision for independent R4S timing, duration and visible/hidden synchronization comparisons.
