# Cactbot converter fixtures

The fixtures are Apache-2.0 source files from the cactbot snapshot pinned below. See [third-party attributions](../../../docs/licenses/third-party-attributions.md#cactbot) and the [license notice](../../../docs/licenses/cactbot-apache-2.0.txt).

## Find the original

Look up the fixture's basename in `ui/raidboss/data/` at the pinned revision. The result identifies the expansion and content type. Set `CACTBOT_SOURCE` to an upstream checkout to run this example.

```sh
CACTBOT_REVISION=e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b
git -C "$CACTBOT_SOURCE" ls-tree -r --name-only "$CACTBOT_REVISION" -- ui/raidboss/data |
  rg '/r12s\.txt$'
git -C "$CACTBOT_SOURCE" show "$CACTBOT_REVISION:ui/raidboss/data/07-dt/raid/r12s.txt"
```

| Fixture      | Exception                                                                                                 |
| ------------ | --------------------------------------------------------------------------------------------------------- |
| `r1n.ts.txt` | Source is `ui/raidboss/data/07-dt/raid/r1n.ts`. The `.txt` suffix keeps it as data for static extraction. |
| `r12s.txt`   | Trailing whitespace was removed from one upstream comment.                                                |

Copies may normalize line endings and the final newline. Document an exception here when a basename is ambiguous or a copy has a different revision, path, or substantive edit. Keep this baseline tied to the files in this directory when the upstream revision for new adaptations changes.

## Test evidence

Converter tests read these files as independent source inputs. Encounter tests use them for authored row, duration, sync and schedule comparisons, and use separate synthetic observations for trigger and timeline execution. The assertions beside each encounter describe its coverage. The source fixtures establish authoring and replay evidence. Live ACT delivery requires separate observations.

Record new upstream discrepancies, intentional behavior changes and evidence limits beside the relevant regression test or in the change that introduces it. Earlier comparisons, including the Endwalker migration notes and their source citations, are available at the [migration revision](https://github.com/Bing-su/rangbot/blob/f6abb8d90301aa922550a8ed67c92943bb135f3c/tests/fixtures/cactbot/README.md).
