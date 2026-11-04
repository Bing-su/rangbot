# Combat-content translation contract

Status: adopted contract, with implementation gaps listed below. This document supplements [content authoring](content-authoring.md); it does not claim full cactbot compatibility or additional supported game languages. Management UI catalogs keep their separate schema.

## Source evidence and decisions

The comparison uses the local `Bing-su/cactbot2` checkout at `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`. The following are observations of that revision, not assumptions about newer cactbot versions.

| cactbot source                                                                                                                                                                                                                                                            | Observed behavior                                                                                                                           | Rangbot decision                                                                                                                            |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| [`translations.ts`](https://github.com/Bing-su/cactbot2/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/resources/translations.ts#L205)                                                                                                                                     | `replaceSync` translates matching expressions; `replaceText` translates display text; encounter replacements run before common replacements | Separate literal input names from authored output messages; reuse common translations without copying the regex-replacement implementation  |
| [`timeline_parser.ts`](https://github.com/Bing-su/cactbot2/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/timeline_parser.ts#L690)                                                                                                                             | Timeline text uses timeline/display language; synchronization uses parser language                                                          | Display preferences must never change matching or timeline synchronization                                                                  |
| [`popup-text.ts`](https://github.com/Bing-su/cactbot2/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/popup-text.ts#L445)                                                                                                                                       | Output strings use display language with English fallback; missing substitution parameters are reported                                     | Preserve English output fallback and named parameters; report missing values rather than presenting unresolved placeholders as valid output |
| [`outputs.ts`](https://github.com/Bing-su/cactbot2/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/resources/outputs.ts) and [`common_replacement.ts`](https://github.com/Bing-su/cactbot2/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/raidboss/common_replacement.ts) | Common callouts and recurring timeline/log expressions are shared                                                                           | Adopt common TOML catalogs and encounter overrides, so translators translate a recurring term once                                          |
| [`netregexes.ts`](https://github.com/Bing-su/cactbot2/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/resources/netregexes.ts#L28)                                                                                                                                          | Translation applies to textual fields such as ability, name, source, target, and line                                                       | Translate only declared text fields; never translate IDs, timestamps, coordinates, sequence numbers, or protocol structure                  |

cactbot's string replacement values can contain regular-expression syntax. Our string arrays are literal aliases with different semantics; converting a regex such as `(?:A|B)` into aliases requires inspecting the source, not copying its syntax into TOML. Full chat patterns, captures, and protocol parsing remain separate from name translation.

## Catalog contents

| Dictionary   | Key                                 | Meaning                                                                                                                          |
| ------------ | ----------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `[names]`    | Canonical English name              | Actual localized game names used for input matching and, when appropriate, name display                                          |
| `[messages]` | Stable message or timeline-event ID | Authored timeline labels, alerts, speech, and Canvas text alternatives; may describe a response instead of repeating a game name |

Both dictionaries accept a nonempty string or a nonempty array of nonempty strings. Arrays cannot contain nested arrays or non-string values. Array order is authored and preserved: the first item is the representative display text; all items are accepted for literal name matching. Duplicate translated values across English keys are valid. There is no unique reverse map from a localized name to an English name.

```toml
# ko.toml: share names across mechanics while keeping response text independent.
[names]
"Charge" = ["돌진", "충전"]
"Heavy Strike" = "강타"
"Power Strike" = "강타"

[messages]
moveAway = "{{player}}: 멀어지세요"
chargeLabel = '$t(Charge, {"ns":"names", "lng":"ko"})'
```

The names above are illustrative, not evidence of a particular encounter's log formats. A timeline label can reuse the name translation through nesting, while a specific event can retain its own message ID and wording. Translators must not duplicate the name for every event. The corresponding English message must preserve the named parameter contract, for example `moveAway = "{{player}}: move away"`.

| Concern             | Rule                                                                                                                                              |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| Representative name | Display the string or first array item; never join aliases or choose one based on received packet spelling                                        |
| Input aliases       | Compare the actual parsed field against every item for the explicitly requested English key                                                       |
| Many-to-many names  | Several English keys may match the same localized value; retain all valid matches and apply each trigger's IDs and other conditions independently |
| Name identity       | Never globally rewrite a parsed actor/ability name into one English key or merge actor identities by translation                                  |
| Literal comparison  | No implicit regex, substring replacement, case folding, trimming, or Unicode normalization                                                        |
| Name interpolation  | Names are literal game-field values; named interpolation and nested messages belong in `[messages]`                                               |
| Empty output        | An empty string or array is invalid; use the existing hidden-entry or audio-only contract to suppress display                                     |

## Common catalogs and precedence

The adopted shared scope is `src/content/common/en.toml` and `ko.toml`, using the same dictionaries as encounter catalogs. These files and automatic inheritance are a target, not present runtime functionality. Do not add expansion-level, category-level, or user-override layers until needed.

| Resolution step             | Behavior                                                                                                                                      |
| --------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| 1. Resolve one locale       | Merge common dictionary entries, then encounter entries; an encounter entry replaces the complete common value at the same key                |
| 2. Resolve arrays           | An override replaces the entire array; do not concatenate aliases or sort them, because that would change display priority and matching scope |
| 3. Resolve display fallback | Look in the requested display locale's merged catalog, then the merged English catalog; report the actual language used                       |
| 4. Resolve input matching   | Look only in the selected log locale's merged `[names]`; output fallback must not supply missing parser rules                                 |

For example, a shared Korean `"Charge" = ["돌진", "충전"]` overridden locally by `"Charge" = "충전"` displays and matches only `충전` in that encounter. If a Korean common entry exists but the encounter has only an English override, keep using the Korean common entry for Korean display; do not fall back prematurely to the encounter's English text.

English is the source language, but the current implementation still needs declared `[names]` entries for English name matching. Implicit English identity entries are not part of the implemented API. Do not claim that the current runtime automatically derives aliases from dictionary keys.

## Language and failure boundaries

| Situation                       | Contract                                                                                                                                                                  |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| UI, log, and content languages  | Remain independent; changing content language must not change fired triggers, syncs, or stored game identities                                                            |
| Missing display translation     | Fall back to English; if English is also absent, return an explicit missing result rather than the untranslated key as successful text                                    |
| Missing known log-language rule | Do not match; do not borrow English aliases or display-language translations                                                                                              |
| Unsupported log language        | Do not match; report the unsupported requirement during authoring/coverage checks                                                                                         |
| `unknown` log language          | The current name helper checks all explicitly supplied catalogs without inferring a language. This is an experimental compatibility policy, not proof of regional support |
| GameLog messages and proximity  | Keep their existing explicit rules; the name helper does not automatically translate chat filters, full log lines, host combatant queries, or KDL synchronization fields  |
| ID-based trigger                | Continue matching IDs directly; a translation is not an extra requirement unless the author explicitly declares a name condition                                          |

Aliases from another locale must not be enabled by a display fallback. Unknown-language matching must not mutate `context.logLanguage`. Any future stricter unknown-language policy needs an explicit migration of the existing E3N behavior and its fixtures.

## Reuse, parameters, and diagnostics

Korean encounter messages can append a particle with
`{{target, josa-이/가}}`. For example, `용` becomes `용이` and
`마녀` becomes `마녀가`. Supply the same `target` argument as in a plain
`{{target}}` placeholder. The particle pair is part of the formatter name. Numeric arguments retain their plain interpolation.

| Concern                 | Required behavior                                                                                                                   |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| Common response text    | Reuse stable common message keys; use encounter overrides only for different meaning or wording                                     |
| Interpolation           | Retain named `{{parameter}}` values, not positional concatenation; allow translators to change word order                           |
| Alternative messages    | All alternatives for a message must preserve its required parameter names; an unused alias must not hide a broken translation       |
| Nested messages         | Use explicit locale and namespace when crossing dictionaries; nested names display their first item                                 |
| Dynamic nested keys     | Declare a bounded set and test every possible key, as in the Summerford job-label example                                           |
| Missing parameters      | Report the message key and missing parameter; do not invent a player name, direction, job, or destination                           |
| Translation diagnostics | Identify locale, namespace, key, and relevant alternative index; do not record raw player names, game logs, or interpolation values |

Source-language English messages define the required parameter names. Verification must inspect every alternative, not just the first. A translated alias may change its spelling and word order without requiring a new event ID. Message-parameter arrays passed by a trigger are a different concept from translation-alias arrays and remain outside the current scalar interpolation contract.

## Implementation and acceptance

| Capability                                          | Current evidence / remaining work                                                                                                   |
| --------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| String/array validation, first-item display         | Implemented in `src/engine/content.ts`; unit tests cover empty/invalid alternatives, interpolation, nesting, and English fallback   |
| Literal alias matching and independent log language | Implemented in `content.matchesName`; unit replay covers both Korean alternatives and rejects English input when Korean is selected |
| Many English keys sharing one localized name        | Covered by name-helper tests; no unique reverse index is constructed                                                                |
| Encounter integration                               | E3N's source-name condition reads its catalogs; its ability-ID conditions remain in force                                           |
| Common inheritance and whole-value overrides        | Not implemented; require the precedence tests above and a real shared callout migration before claiming support                     |
| Missing name-rule diagnostics                       | Runtime helper currently returns false; static reporting of required name keys/locales is not implemented                           |
| Parameter parity across all alternatives            | Implemented by content.inspectParameters; registration tests check every en/ko message alternative                                  |
| Missing substitution values                         | Implemented by content.translate: missing kind, parameter reason, locale/namespace/key and parameter names                          |
| Alias-aware chat, proximity, or KDL matching        | Not implemented; their existing contracts remain in effect                                                                          |
| Windows/game language coverage                      | Requires independent observed input for each declared environment; synthetic translations do not establish compatibility            |

Existing `verifyContent.inspect` reports missing message keys separately for English and Korean; missing name rules remain unreported, while content.inspectParameters separately reports parameter mismatches. Preserve that distinction in release and authoring reports. Required follow-up tests are shared-versus-local precedence, complete-array overrides, no input fallback, ambiguous names with distinct IDs, missing name rules.

## Implemented failure checks

The current content acceptance command now runs `content.inspectParameters` over all registered catalogs and checks every English/Korean message alternative against the first English alternative's parameter names. It returns locale/key/alternative and expected/actual parameter names without raw text or game values. Runtime `content.translate` also reports missing interpolation values as `kind: "missing"` with `reason: "parameters"`; its scoped i18next handler propagates through nested translations. Literal brace text supplied as a replacement value is not reinterpreted as a missing parameter. Common-catalog inheritance, missing-name-rule reports and alias-aware KDL matching remain separate unimplemented capabilities.
