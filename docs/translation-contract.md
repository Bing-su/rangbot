# Combat-content translation contract

This contract separates KDL timeline labels, input name patterns, and alert messages.
UI catalogs keep their own schema. English and Korean catalogs do not establish additional game-region support.
See [content authoring](content-authoring.md), the [implementation plan](translation-implementation-plan.md), and the pinned [cactbot research](cactbot-translation-research.md).

## Catalogs

| Table        | Key              | Value                               | Consumer                              |
| ------------ | ---------------- | ----------------------------------- | ------------------------------------- |
| `[timeline]` | Regex            | Replacement template                | KDL event `name`, never event ID      |
| `[names]`    | Regex            | Replacement pattern template        | Authored English name or regex source |
| `[messages]` | Exact message ID | i18next message                     | Alerts, speech, instructions          |
| `[terms]`    | Exact identifier | Reusable string or pattern fragment | Explicit file-local references        |
| `[logText]`  | Exact identifier | Existing literal/pattern aliases    | Explicit GameLog filters              |

All tables may be omitted. Keys and string values must be nonempty.
Timeline, names, messages and logText accept nonempty arrays of nonempty strings; nested arrays and non-string alternatives are invalid.
Terms accept strings. Arrays preserve author order.

```toml
[terms]
meteor = '메테오'

[timeline]
'Meteor' = '$t(terms.meteor)'
'\(cast\)' = '$t(global.cast)'
'\(damage\)' = '$t(global.damage)'
'Wave (\d+)' = '$1번째 파동'

[messages]
meteorWarning = '$t(terms.meteor): {{player}}에게서 멀어지세요'

[names]
'Copy Cat' = 'felin(?:e|er|es|en) Nachahmung'
'Charge' = ['돌진', '충전']
```

The German pattern illustrates syntax, not a supported German input environment.
Use TOML literal strings to preserve regex backslashes. Double-quoted TOML strings require escaping backslashes.

## Ordered replacement

| Concern         | Rule                                                                                                                           |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| Flags           | Timeline and names keys compile with `gi`; no authored flags setting                                                           |
| Scope           | Partial substring replacement, not whole-input rule selection                                                                  |
| Execution       | Apply each rule once in `Object.entries` order to the evolving string; authored rule order has no priority meaning             |
| Repeated input  | Replace every occurrence, including repeated names separated by a slash                                                        |
| Cascades        | Later rules see previous results; do not repeat the entire list to a fixed point                                               |
| Timeline arrays | First alternative is displayed; every alternative is validated                                                                 |
| Names arrays    | Group each alternative and combine with regex OR; never concatenate without grouping                                           |
| Captures        | JavaScript replacement syntax, including `$1`, `$<name>`, `$&` and `$$`; unknown captures are errors                           |
| TOML forms      | Tables, dotted assignments and inline tables are accepted, including numeric keys. Array alternative order remains significant |

`Meteor (cast)` becomes `메테오 (시전)` through two independent rules.
`A → AA` runs once for that rule; it does not recursively consume its new output.
Two rules may affect one input when their results are independent of application order.

Timeline rendering uses `content.translateTimeline(instance, event.name, options)`.
Unmatched portions retain their English source; partial translation is not proof of complete localization.
Interpolate player-specific row values after replacement and report missing parameters.
Do not resolve a timeline label through `[messages]` or use its text to identify an occurrence.

## Reuse and alerts

| Concern           | Rule                                                                                                                                                |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| Local reuse       | `$t(terms.key)` references the current file's terms                                                                                                 |
| Global reuse      | `$t(global.key)` references an explicitly included common term or message                                                                           |
| Global sources    | Shared messages and hand-authored terms live together in `src/content/global/en.toml` and `ko.toml`; `global/import.toml` records source provenance |
| Composition       | Registration includes global messages and terms; it does not automatically run a global replacement list                                            |
| Ownership         | Encounter keys starting with `global.` are reserved in every table. Global messages and terms cannot export the same key                            |
| References        | Report missing and circular references, including unused terms and message alternatives                                                             |
| Message selection | `messageKey`, `speechKey` and `outputMessages` remain exact message IDs                                                                             |
| Message arrays    | First alternative is used; all alternatives retain the English first alternative's required parameters                                              |
| Fallback          | Alert lookup uses the requested language and then English. Both absent gives an explicit missing result                                             |
| Parameters        | Named `{{player}}` values, including parameters introduced by terms/static nested messages, participate in the resolver and generated-type contract |
| Nested messages   | Use i18next nesting. Explicit nested options support `lng` and translation `ns`; dynamic keys need bounded author fixtures                          |
| Korean particles  | `{{target, josa-이/가}}`, e.g. 용 → 용이 and 마녀 → 마녀가                                                                                          |
| Runtime values    | Never reinterpret player values as replacement syntax, references, or another interpolation template                                                |

Terms/rule references resolve in their catalog language before applying the replacement.
Term references use the simple `$t(terms.key)`/`$t(global.key)` form; locale/namespace options belong to nested alert messages.
Alert references retain their exact-lookup behavior and never run timeline/names rules.
A missing dynamic nested message returns a missing reference result identified by its root message ID, without exposing the interpolated key value.
Changing label translation does not change cue dispatch, alert updates/retractions or audio delivery.
Use `content.term(catalog, "dummyTarget")` for a literal term such as a combatant-query name; do not read an executable regex from `[names]` as a game-world identity. The Summerford fixture shares its target term with its names rule through an explicit reference.

## Input name boundaries

Names keys transform authored pattern source, not the received actor name.
Translated regex syntax is preserved and the final result is compiled with `i`, without `g`, for whole-field matching.
Validate the raw regex before adding grouping/end boundaries; a trailing newline must not become a false full-field match.
Use noncapturing groups for translation fragments. Captures/backreferences in compound patterns require explicit tests.

| Path                                 | Language/matching policy                                                                          |
| ------------------------------------ | ------------------------------------------------------------------------------------------------- |
| Compiled KDL/TypeScript conditions   | Preserve the existing English/Korean alternative policy, independently of UI/content/log settings |
| Partially available name translation | Report the missing catalog; do not silently borrow display fallback                               |
| Undeclared condition                 | Preserve the original literal or regex condition                                                  |
| Name fields                          | Translate source, target, name, ability and effect; never IDs, coordinates or protocol structure  |
| Compound trigger conditions          | Preserve AND between common/handler pattern groups and OR within each group                       |
| Identity                             | Do not reverse-map localized names into unique English identities or merge actor IDs              |

KDL expansion emits case-insensitive regex conditions for translated names.
Other authored regex fields keep their existing case policy. Host GameLog filters must not silently drop an unsupported regex option.
GameLog `[logText]` and proximity `targetNames` retain their separate contracts.

## Acceptance and diagnostics

| Check                           | Coverage                                                                                                     |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| `verifyContent.inspect`         | Alert/speech message-key coverage, plus timeline collision rejection                                         |
| `verifyContent.inspectTimeline` | Visible event IDs with no matching timeline rule, per language, across all authored paths                    |
| `content.inspectParameters`     | Every alert alternative, including parameters from terms/static nested references                            |
| `content.inspectRules`          | Pre/post-replacement order conflicts on authored inputs and intermediate states, identified by rule keys     |
| Name compilation                | Missing catalog rules, malformed final patterns, literal punctuation and regex alternatives                  |
| `bun run check:content`         | Types, formatting, generated types, registered content, replacement/reference tests and timeline regressions |

Collision checks use actual `gi` replacement behavior after resolving references, and include array alternatives.
Reject differing results from swapping a rule pair; accept independent partial replacements.
Use lookarounds to disambiguate overlapping rules rather than hiding the problem through reordering.
Diagnostics identify language/catalog, dictionary, authored input identity/index, rule keys and alternative indices; they exclude raw logs and interpolation values.

These checks cover registered inputs and explicit fixtures, not every string accepted by arbitrary regexes.
Dynamic author inputs, Windows/ACT and actual game-language compatibility require separate evidence.
