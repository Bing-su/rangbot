# cactbot translation replacement research

Studied local cactbot revision `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`.
This is evidence for the proposed translation contract, not an implementation or a claim about newer cactbot versions.

## Findings

| Question                                                          | Finding                                                                                                                                                       | Design implication                                                                        |
| ----------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| Does cactbot use partial replacement?                             | Yes. Each replacement runs against the evolving string, followed by common replacements. Display replacements use `i`; synchronization replacements use `gi`. | Whole-input first-match selection would change the existing semantics.                    |
| Is partial composition exceptional?                               | No. Suffixes, counts, and slash-separated ability names routinely need it.                                                                                    | Keep partial replacement if preserving this authoring convenience.                        |
| Are collisions simply rare because of game naming?                | That explanation is insufficient. cactbot explicitly tests pre- and post-translation collisions and asks authors to remove order dependence with lookarounds. | Validate authored content instead of building a more elaborate runtime conflict resolver. |
| Can translated values be regex syntax?                            | Yes, especially German actor-name inflections. Source fields can themselves contain regex syntax.                                                             | Preserve pattern source and validate the completed matching pattern.                      |
| Can existing display rules be changed from `i` to `gi` unchanged? | Not always: the R6S `Brûlée/Crowd Brûlée` label exposes an overlap.                                                                                           | The new collision checks must use the actual proposed `gi` behavior.                      |

## Actual implementation and validation

| Source                                                                                  | Evidence                                                                                                                                          |
| --------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| [translations.ts](/home/ks2515/workspace/cactbot/resources/translations.ts:220)         | Runs all encounter rules sequentially. Uses global replacement only for `replaceSync`. Common rules run afterward at line 238.                    |
| [regexes.ts](/home/ks2515/workspace/cactbot/resources/regexes.ts:778)                   | `parse` always adds `i`; `parseGlobal` adds `gi` at line 795.                                                                                     |
| [timeline_parser.ts](/home/ks2515/workspace/cactbot/ui/raidboss/timeline_parser.ts:554) | Translates parsed field parameters before building the final matching regex.                                                                      |
| [translations.ts](/home/ks2515/workspace/cactbot/resources/translations.ts:271)         | The raw-regex translation API also accepts `RegExp.source`.                                                                                       |
| [test_timeline.ts](/home/ks2515/workspace/cactbot/test/helper/test_timeline.ts:474)     | Tests both application orders for applicable rule pairs. Its stated goal is no ordering constraints, using lookaround assertions where necessary. |
| [test_timeline.ts](/home/ks2515/workspace/cactbot/test/helper/test_timeline.ts:505)     | Also tests collisions against already translated output, including rules that did not initially match.                                            |
| [test_timeline.ts](/home/ks2515/workspace/cactbot/test/helper/test_timeline.ts:375)     | Includes common replacements in collision checks.                                                                                                 |

These checks operate on the tested timeline inputs, not every possible string in a regex's language.
Passing them does not establish arbitrary regex commutativity or acceptable worst-case runtime.
The test source was inspected; the full upstream suite and commit/CI hook configuration were not executed or audited.

## Representative cases

| Case                           | Actual source                                                                                                                                                                                                                                     | Consequence                                                                                                                                                                                                           |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Ability plus suffix            | [R1S label](/home/ks2515/workspace/cactbot/ui/raidboss/data/07-dt/raid/r1s.txt:43): `One-two Paw (cast)`. [German rules](/home/ks2515/workspace/cactbot/ui/raidboss/data/07-dt/raid/r1s.ts:648) translate the suffix separately from the ability. | Partial rules compose into `Doppelklaue (wirken)`. Whole-input selection requires rewriting the dictionaries.                                                                                                         |
| Two independent abilities      | [O7S label](/home/ks2515/workspace/cactbot/ui/raidboss/data/04-sb/raid/o7s.txt:61): `Magnetism/Repel`. [German rules](/home/ks2515/workspace/cactbot/ui/raidboss/data/04-sb/raid/o7s.ts:391) translate each ability separately.                   | Multiple matches are legitimate; reject incompatible results, not every multi-rule match.                                                                                                                             |
| German inflection              | [Dohn Mheg](/home/ks2515/workspace/cactbot/ui/raidboss/data/05-shb/dungeon/dohn_mheg.ts:109): a complete English actor name becomes `Aenc Thon (?:der\|die\|das) Glupschäugig(?:e\|er\|es\|en)`.                                                  | Output must remain regex source. Inflection alone does not require partial rule selection.                                                                                                                            |
| Regex syntax in an input field | [A1S label](/home/ks2515/workspace/cactbot/ui/raidboss/data/03-hw/raid/a1s.txt:127) supplies an escaped dot in `Oppressor 0\.5`; [rules](/home/ks2515/workspace/cactbot/ui/raidboss/data/03-hw/raid/a1s.ts:164) distinguish it from `Oppressor`.  | Translation may operate on pattern source rather than a literal observed name.                                                                                                                                        |
| Protecting translated output   | [Rubicante rules](/home/ks2515/workspace/cactbot/ui/raidboss/data/06-ew/trial/rubicante-ex.ts:889): `Arch Inferno → Erzinferno`, followed by `(?<!(Arch \|Erz))Inferno(?! Devil) → Höllenfahrt`.                                                  | The `Erz` exclusion protects translated `Erzinferno`; exclusions are not limited to overlapping English names.                                                                                                        |
| `gi` migration overlap         | [R6S label](/home/ks2515/workspace/cactbot/ui/raidboss/data/07-dt/raid/r6s.txt:34): `Brûlée/Crowd Brûlée`. [Rules](/home/ks2515/workspace/cactbot/ui/raidboss/data/07-dt/raid/r6s.ts:880) put `Brûlée` before `Crowd Brûlée`.                     | With existing `i`, the first rule consumes only the first occurrence. With `gi`, it also consumes the second rule's phrase, leaving `Crowd Wärmeentladung`. Use a disambiguating pattern such as `(?<!Crowd )Brûlée`. |

Backslashes before pipes in this Markdown table escape table delimiters; the actual regex alternation character is `|`.

## Quantitative sample

A one-off TypeScript AST inspection enumerated 431 raidboss data TypeScript files and 2,557 literal locale blocks.
The German dictionaries contain 9,889 display rules and 2,543 synchronization rules; repeated rules in different encounters are counted separately.

For behavior measurements, the sample contains only German display-rule blocks with an adjacent same-stem `.txt` timeline: 310 files.
Each distinct decoded timeline label is counted once per file, producing 13,732 samples.
Rules use decoded TypeScript strings in their original order. The baseline applies encounter-local `replaceText` rules with cactbot's `i` behavior.
This measurement excludes common replacements, inline/dynamic timelines, aliases to differently named timeline files, synchronization inputs, and other locales.

| Measurement                                                          | Labels | Interpretation                                                                                                                                                            |
| -------------------------------------------------------------------- | -----: | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Changed by local display rules                                       | 11,841 | Not a complete translation-coverage measurement.                                                                                                                          |
| Differ between baseline and whole-input first-match replacement      |  4,774 | About 34.8% of all sampled labels; existing partial composition is common.                                                                                                |
| Changed by multiple local rules                                      |  1,286 | Independent composition is often intentional.                                                                                                                             |
| Later rules consume characters generated by an earlier changing rule |      0 | A narrow observation under the baseline, not proof that post-replacement collisions are impossible. Lookaround dependencies and other inputs remain outside this count.   |
| Different final output after reversing the whole local rule list     |      2 | Both occur in Occult Crescent South Horn, involving a combined-label rule versus independent component rules. Reversal is a diagnostic, not an exhaustive collision test. |
| Different output when local replacement changes from `i` to `gi`     |      5 | Four finish translating repeated phrases; one is the R6S overlap above.                                                                                                   |

The four repetition changes are `Wave: Black / Wave: Black` in Tower at Paradigm's Breach,
`Hydrobullet/Hydrobullet` in the two Another Aloalo Island difficulties,
and `Storage Violation x5 / Storage Violation x6` in The Omega Protocol.

The two reversed-order differences are `Vertical Crosshatch/Horizontal Crosshatch` and
`Twopenny Inflation / Onepenny Inflation / Fourpenny Inflation` in Occult Crescent South Horn.
The alternatives use different compact German phrasing; a different output alone does not establish an incorrect translation.

The temporary measurement program passed five assert-based checks covering single versus global replacement,
independent composition, generated-text rewriting, and capture substitution.

## Recommended Rangbot contract

| Area                   | Recommendation                                                                                                                                                                                                                                |
| ---------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Replacement            | Keep partial sequential replacement with `gi`; run the ordered list once. Do not add a runtime conflict resolver.                                                                                                                             |
| Final name matching    | Compile completed pattern source with `i`, retaining existing whole-field matching boundaries.                                                                                                                                                |
| Reuse                  | Keep file-local `terms` and explicitly referenced global terms. Global references are not an automatically executed replacement layer.                                                                                                        |
| Authoring validation   | Against registered English templates and name-pattern sources, check both application orders for relevant rule pairs and detect conflicts introduced by translated output. Use expanded references and the actual `gi` replacement semantics. |
| Valid composition      | Permit multiple independent rules when they give the same result in either order.                                                                                                                                                             |
| Conflicts              | Fail the content check with the locale, rule locations, and authored input identity. Prefer explicit lookarounds over merely reordering overlapping rules.                                                                                    |
| Dynamic inputs         | Supply a bounded set or explicit authoring fixtures. Static registered examples cannot cover undeclared runtime strings.                                                                                                                      |
| Parameters and regexes | Preserve interpolation checks; compile every final authored name pattern. These address different failures from collision checking.                                                                                                           |

The small number of observed order-sensitive outputs is consistent with deliberately guarded and tested dictionaries.
It should not be attributed solely to game naming or used to justify removing collision validation.

Not performed: Rangbot implementation, full cactbot tests, host/browser/game checks, or worst-case regex performance analysis.
