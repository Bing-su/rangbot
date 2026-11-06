# Pinned cactbot timeline fixtures

These unmodified source files are copied from Bing-su/cactbot2 revision `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`. They are Apache-2.0 material; see the [license](../../../docs/licenses/cactbot-apache-2.0.txt) and [content provenance](../../../docs/content-provenance.md).

| Fixture      | Original source                       | Purpose                                                                           |
| ------------ | ------------------------------------- | --------------------------------------------------------------------------------- |
| `r1n.txt`    | `ui/raidboss/data/07-dt/raid/r1n.txt` | Independent source rows for repeatable parsing and conversion tests               |
| `r1n.ts.txt` | `ui/raidboss/data/07-dt/raid/r1n.ts`  | Static translation extraction; the `.txt` suffix prevents executing upstream code |

The generated encounter's `import.toml` records the original file hashes. Tests check these copies against those hashes, regenerate KDL/catalogs/source maps without the upstream checkout, and separately assert timing and lifecycle behavior. These are authoring sources, not recorded game logs; no real player observations are included.

Git normalizes fixture text to LF. Hash checks therefore accept the LF or CRLF representation of the exact same source text; no other source changes are normalized. The source manifest retains the original upstream checkout's byte hash.
