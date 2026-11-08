# Content translation

This reference owns combat-content catalogs, input matching and output translation. Management UI catalogs have a separate schema in [i18n.ts](../src/i18n.ts). UI, content and game-log language remain independent.

## Catalog tables

Encounter catalogs are sibling `en.toml` and `ko.toml` files. The [content API](../src/engine/content.ts) and [compiler](../src/content/compile-encounter.ts) validate and compose them.

| Table        | Key      | Value / use                                                    |
| ------------ | -------- | -------------------------------------------------------------- |
| `[messages]` | Exact ID | i18next text for alerts, speech and text alternatives          |
| `[timeline]` | Regex    | Replacement template applied to KDL event `name`, never its ID |
| `[names]`    | Regex    | Replacement pattern applied to authored name conditions        |
| `[terms]`    | Exact ID | Reusable string or pattern fragment                            |
| `[logText]`  | Exact ID | Literal/pattern aliases for GameLog matching                   |

Tables may be omitted; keys and string values must be nonempty. All tables except terms accept a string or a nonempty array of strings. Array order is significant: display uses the first alternative, while validation covers every alternative. Terms accept strings only.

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

| Rule             | Behavior                                                                                                       |
| ---------------- | -------------------------------------------------------------------------------------------------------------- |
| Lookup           | Exact `messageKey`/`speechKey`; requested language then English; both missing gives an explicit missing result |
| Alternatives     | Display first entry; all entries preserve the English first entry's required parameters                        |
| Parameters       | Named `{{player}}` values, including those introduced by static nesting/terms                                  |
| Local reuse      | `$t(terms.key)`                                                                                                |
| Shared reuse     | `$t(global.key)`; registration includes global messages and terms                                              |
| Nested options   | `lng` and translation `ns` supported for nested messages; dynamic keys require bounded fixtures                |
| Korean particles | For example, `{{target, josa-이/가}}` selects 이/가 from the value                                             |
| Runtime values   | Never reinterpret interpolated player data as replacement syntax or another template                           |

The `global.` prefix is reserved in every encounter table. Global messages and terms cannot export the same key. Shared catalogs live under [src/content/global](../src/content/global); [provenance](content-provenance.md) records their origin. Composition does not automatically execute a shared regex replacement list.

Missing/circular static references fail preparation, including unused terms and alternatives. A missing dynamic reference produces an explicit missing result identified by its root message ID without exposing the interpolated key. Term/rule references use simple `$t(terms.key)`/`$t(global.key)` syntax and resolve in their catalog language.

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

Run `bun run check:content` after catalog or content changes.

| Check                           | Coverage                                                                              |
| ------------------------------- | ------------------------------------------------------------------------------------- |
| `verifyContent.inspect`         | Declared alert/speech keys and timeline collision rejection                           |
| `verifyContent.inspectTimeline` | Visible event labels with no matching rule in each language, including inactive paths |
| `content.inspectParameters`     | Required parameters across alternatives and static references                         |
| `content.inspectRules`          | Order conflicts on authored inputs and intermediate replacement results               |
| Registration/compiler           | Missing catalogs, malformed final patterns, reference and name expansion errors       |

Use compiled registration catalogs because they include shared dependencies. Diagnostics identify catalog/rule/key/index information rather than raw logs or interpolation values. Missing alert keys may fall back at runtime; missing timeline replacements leave source text visible. Treat these as distinct coverage outcomes.

Checks cover registered inputs and explicit fixtures, not every string an arbitrary regex accepts. Add bounded dynamic-key cases and real language/input observations when changing those paths. Keep replacement semantics here, author workflow in [content authoring](content-authoring.md), and implementation limits in the owning schema/tests.
