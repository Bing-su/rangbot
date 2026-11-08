# Cactbot converter fixtures

These unmodified source files are copied from cactbot. They are Apache-2.0 material; see the [license](../../../docs/licenses/cactbot-apache-2.0.txt) and [content provenance](../../../docs/content-provenance.md).

| Fixture      | Original source                       | Purpose                                                                           |
| ------------ | ------------------------------------- | --------------------------------------------------------------------------------- |
| `r1n.txt`    | `ui/raidboss/data/07-dt/raid/r1n.txt` | Independent source rows for repeatable parsing and conversion tests               |
| `r1n.ts.txt` | `ui/raidboss/data/07-dt/raid/r1n.ts`  | Static translation extraction; the `.txt` suffix prevents executing upstream code |

Converter tests exercise these source examples without an upstream checkout. They check extraction and loop/source mapping independently of maintained Rangbot content. Encounter tests verify actual timing and lifecycle behavior; they do not require the encounter to match generator output. These are authoring sources, not recorded game logs; no real player observations are included.
