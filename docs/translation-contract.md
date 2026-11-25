# Content translation

This reference owns combat-content catalogs, input matching and output translation. Management UI catalogs have a separate schema in [i18n.ts](../src/i18n.ts). UI, content and game-log language remain independent.

## Catalog tables

Encounter catalogs are sibling `en.toml` and `ko.toml` files. The [content API](../src/engine/content.ts) and [compiler](../src/content/compile-encounter.ts) validate and compose them.

| Table        | Key      | Value / use                                                     |
| ------------ | -------- | --------------------------------------------------------------- |
| `[messages]` | Exact ID | i18next text for alerts, speech and text alternatives           |
| `[timeline]` | Regex    | Replacement template applied to KDL event `name`, never its ID  |
| `[names]`    | Regex    | Replacement pattern applied to authored name conditions         |
| `[terms]`    | Exact ID | Reusable string or pattern fragment                             |
| `[logText]`  | Exact ID | Literal/pattern aliases for GameLog matching                    |
| `[settings]` | Exact ID | Content option labels/help, displayed in the interface language |

Tables may be omitted. Keys must be nonempty. String values must be nonempty except in `[timeline]`. An empty timeline replacement removes the matching text. A fully empty label hides the row in that language while retaining its timeline timing and synchronization. Messages, timeline, names and logText accept a string or a nonempty array of strings. Array order is significant: display uses the first alternative, while validation covers every alternative. Terms and settings accept strings only. All text referenced by a content option must exist in both English and Korean settings catalogs; these labels do not change combat-content or game-log language.

```toml
[terms]
meteor = '메테오'

[timeline]
'Meteor' = '$t(terms.meteor)'
'\(cast\)' = '$t(global.cast)'

[messages]
move = '{{player}}: 북쪽으로 이동'
target = '{{target, josa-이/가}} 대상입니다'

[names]
'Charge' = ['돌진', '충전']

[logText]
start = '예제 시작'
```

Use TOML literal strings for regex backslashes. Double-quoted TOML strings require escaping them. English catalogs supply fallback alert messages; translation availability does not establish support for a game region or input language.

## Message lookup and reuse

| Rule             | Behavior                                                                                                           |
| ---------------- | ------------------------------------------------------------------------------------------------------------------ |
| Lookup           | Exact `messageKey`/`speechKey`; requested language then English; both missing gives an explicit missing result     |
| Alternatives     | Display first entry; all entries preserve the English first entry's required parameters                            |
| Parameters       | Named `{{player}}` values; dynamic nesting contributes the union of required values from matching catalog branches |
| Local reuse      | `$t(terms.key)`                                                                                                    |
| Shared reuse     | `$t(global.key)`; registration includes global messages and terms                                                  |
| Nested options   | `lng` and translation `ns` supported for nested messages; dynamic keys require bounded fixtures                    |
| Korean particles | For example, `{{target, josa-이/가}}` selects 이/가 from the value                                                 |
| Runtime values   | Never reinterpret interpolated player data as replacement syntax or another template                               |

The `global.` prefix is reserved in every encounter table. Global messages and terms cannot export the same key. Shared catalogs live under [src/content/global](../src/content/global), with their source recorded in the [third-party attributions](licenses/third-party-attributions.md#cactbot). Composition does not automatically execute a shared regex replacement list.

Missing/circular static references fail preparation, including unused terms and alternatives. Dynamic references with no matching catalog branch also fail preparation. If an observed value selects a missing key among otherwise valid branches, rendering produces an explicit missing result identified by its root message ID without exposing the interpolated key. Term/rule references use simple `$t(terms.key)`/`$t(global.key)` syntax and resolve in their catalog language.

## Timeline replacement

Timeline labels use ordered partial replacement rather than message lookup. Keys compile with `gi`, and each rule runs once on the evolving string. Later rules see earlier output; the entire list is not repeated to a fixed point. `Meteor (cast)` can therefore combine independent name and cast-suffix replacements.

JavaScript replacement captures such as `$1`, `$<name>`, `$&` and `$$` are supported; unknown captures are errors. Every array alternative is validated, but only the first displays. Unmatched portions retain source text. Interpolation follows replacement; missing values must be reported.

TOML tables, dotted assignments and inline rule tables are accepted, including numeric keys. Authored rule order is not a priority mechanism. Order-conflict checks reject rules whose swapped application changes the result on checked inputs. Disambiguate overlapping rules with clearer patterns instead of relying on ordering.

## Matching game input

Display translation and game matching are distinct operations.

| Path                   | Matching policy                                                                                                                  |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `[names]`              | Transform authored pattern source; do not translate received actor names into identities                                         |
| Name alternatives      | Group alternatives with regex OR; whole-field final match uses `i`, without `g`                                                  |
| Fields translated      | Source, target, name, ability and effect names; never IDs, coordinates or protocol structure                                     |
| Missing name coverage  | If a source is translated by one required catalog but missing in another, fail compilation instead of borrowing display fallback |
| Untranslated condition | Preserve its authored literal/regex meaning                                                                                      |
| Compound predicates    | AND across fields/common-handler groups; OR within alternatives                                                                  |
| `[logText]`            | Explicit GameLog literal/pattern aliases, compiled into both host filters and replay conditions                                  |

For KDL, use `field "line" "@logText:start"` for literal aliases, or `regex "line" "@logText:pattern"` for complete patterns. The reference must be the sole field value. Registration requires both catalogs and expands both languages independently of display preferences. Name expansion emits whole-field regexes with `ignore-case=#true`; external tools need the expanded KDL.

Use noncapturing groups in name fragments; test captures/backreferences in compound patterns explicitly. Validate raw regexes before adding whole-field boundaries. Other authored regexes keep their case policy; an unsupported host filter option must not be silently discarded.

Use a literal term for an exact-name combatant query, never a `[names]` replacement that may contain regex syntax. Actor identity uses IDs and observation continuity; localized labels cannot replace them.

## Validation

The root [Tombi configuration](../tombi.toml) attaches a local [catalog schema](../src/engine/content-catalog.schema.json) to combat catalogs, authoring examples and synthetic catalog fixtures. It preserves authored quotes and disables schema-driven key/array sorting. UI translations, replay fixtures and other TOML formats are outside this schema's scope.

Run `tombi lint src/content tests/fixtures/timeline-authoring tests/fixtures/synthetic-example/en.toml tests/fixtures/synthetic-example/ko.toml` for structural diagnostics. The schema checks the six supported tables, nonempty keys, text outside the timeline table, and nonempty translation arrays; `settings` and `terms` accept strings only. Keep it aligned with `src/engine/content-catalog.ts` when the catalog shape changes. References, interpolation parameters and regex semantics still require the content checks below.

Run `bun run check:content` after catalog or content changes.

Run `bun run review:translations` to compare original and final Korean timeline labels for Summerford and R9S–R12S. The review lists unchanged labels and remaining English words separately from rule matching; a matched rule does not establish complete translation. The review test records approved abbreviations (currently `DPS`) and checks the reviewed content, without changing runtime fallback or the general `inspectTimeline` contract. Review legitimate untranslated words before adding an explicit exception.

The same command compares English and Korean alert/speech output from representative replay inputs: Summerford overlay and audio-only samples, R9S shared messages and named targets, R10S Pyrotation targets, R11S weapon callouts, and R12S mutations, flesh orders and short tether speech. It requires entries in each reviewed language and records the rendered text and actual speech key in snapshots; hidden display text and absent speech remain `null`. These bounded scenarios do not cover every trigger or strategy. Review snapshot changes against the intended wording instead of updating them automatically.

Preserve historical wording, punctuation, alternative order and local/shared message choices when organizing catalogs. R12S uses matching mechanic comment groups in both languages, with speech variants adjacent to display messages. Keep regex rule order unchanged. Prefer literal TOML strings only where they remove backslash or embedded-quote escaping, and compare parsed values before and after such edits.

| Check                           | Coverage                                                                              |
| ------------------------------- | ------------------------------------------------------------------------------------- |
| `verifyContent.inspect`         | Declared alert/speech keys and timeline collision rejection                           |
| `verifyContent.inspectTimeline` | Visible event labels with no matching rule in each language, including inactive paths |
| `content.inspectParameters`     | Required parameters across alternatives and static references                         |
| `content.inspectRules`          | Order conflicts on authored inputs and intermediate replacement results               |
| Registration/compiler           | Missing catalogs, malformed final patterns, reference and name expansion errors       |

Use compiled registration catalogs because they include shared dependencies. Diagnostics identify catalog/rule/key/index information rather than raw logs or interpolation values. Missing alert keys may fall back at runtime; missing timeline replacements leave source text visible. Treat these as distinct coverage outcomes.

Checks cover registered inputs and explicit fixtures, not every string an arbitrary regex accepts. Add bounded dynamic-key cases and real language/input observations when changing those paths. Keep replacement semantics here, author workflow in [content authoring](content-authoring.md), and implementation limits in the owning schema/tests.
