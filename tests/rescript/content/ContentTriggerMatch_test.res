module Check = LogTest.Check

@module("fast-check")
external three: (
  Check.generator<'a>,
  Check.generator<'b>,
  Check.generator<'c>,
  ('a, 'b, 'c) => unit,
) => Check.property = "property"
@module("fast-check")
external four: (
  Check.generator<'a>,
  Check.generator<'b>,
  Check.generator<'c>,
  Check.generator<'d>,
  ('a, 'b, 'c, 'd) => unit,
) => Check.property = "property"
@module("fast-check") external text: 'limits => Check.generator<string> = "string"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"

let value = LogTest.raw
let equal = LogTest.equal
let combine = (common, specific) =>
  TriggerMatch.combine(common, specific, {eventKind: "StartsUsing", id: "example"})
let hexId = id => Check.hex(id)->String.toUpperCase
let phase = id => "phase-" ++ EncounterDriver.text(id)
let unique = (items, anchor) => items->Array.concat([anchor])->Set.fromArray->Set.toArray

Vitest.verify(
  "normalizes event fields and intersects phase selectors without changing authored input",
  () => {
    let ids = Check.unique(Check.integer({"min": 0.0, "max": 255.0}), {"maxLength": 7})
    let phases = Check.unique(Check.integer({"min": 0.0, "max": 3.0}), {"maxLength": 3})
    Check.verify(
      four(ids, ids, phases, phases, (commonIds, specificIds, commonPhases, specificPhases) => {
        // Shared anchors guarantee a valid intersection. Freeze the authored selectors before matching.
        let leftIds = unique(commonIds, 171.0)
        let rightIds = unique(specificIds, 171.0)
        let leftPhases = unique(commonPhases, 2.0)
        let rightPhases = unique(specificPhases, 2.0)
        let common = freeze(
          dict{
            "abilityId": value(
              freeze(leftIds->Array.map(id => Check.hex(id)->String.padStart(4, "0"))),
            ),
            "phase": value(freeze(leftPhases->Array.map(phase))),
          },
        )
        let specific = freeze(
          dict{
            "abilityId": value(freeze(rightIds->Array.map(hexId))),
            "phase": value(freeze(rightPhases->Array.map(phase))),
          },
        )
        let sharedIds = leftIds->Array.filter(id => rightIds->Array.includes(id))
        let sharedPhases = leftPhases->Array.filter(id => rightPhases->Array.includes(id))
        equal(
          combine(common, specific),
          {"abilityId": sharedIds->Array.map(hexId), "phase": sharedPhases->Array.map(phase)},
        )
      }),
      {
        "numRuns": 100,
        "examples": [([171.0, 205.0], [171.0], [1.0, 2.0], [2.0]), ([], [], [], [])],
      },
    )
  },
)

Vitest.verify(
  "rejects disjoint ability or phase selectors instead of weakening either constraint",
  () => {
    let selectors = Check.unique(
      Check.integer({"min": 0.0, "max": 127.0}),
      {"minLength": 1, "maxLength": 4},
    )
    let fields = Check.constants(["abilityId", "phase"])
    Check.verify(
      three(fields, selectors, selectors, (field, left, right) => {
        let selectors = (ids, prefix, offset) => {
          let fields = dict{"abilityId": value(["00AB"]), "phase": value(["shared"])}
          fields->Dict.set(
            field,
            value(
              ids->Array.map(
                id =>
                  field == "abilityId"
                    ? Check.hex(id +. offset)->String.padStart(4, "0")
                    : prefix ++ EncounterDriver.text(id),
              ),
            ),
          )
          fields
        }
        let common = selectors(left, "left-", 0.0)
        let specific = selectors(right, "right-", 128.0)
        Vitest.expect(() => combine(common, specific))->errorMatches(
          `Disjoint match field ${field} in trigger example`,
        )
      }),
      {"numRuns": 100, "examples": [("abilityId", [1.0], [1.0]), ("phase", [1.0], [1.0])]},
    )
  },
)

[("prefix", RuleMatcher.Prefix), ("suffix", RuleMatcher.Suffix)]->Array.forEach(((label, mode)) =>
  Vitest.verify(
    `keeps the stronger ${label} constraint in either authoring order and rejects disjoint text`,
    () => {
      Check.verify(
        Check.twoArguments(
          text({"minLength": 1, "maxLength": 16}),
          text({"maxLength": 16}),
          (term, extra) => {
            let prefix = mode == RuleMatcher.Prefix
            let stronger = prefix ? term ++ extra : extra ++ term
            let common = dict{"code": value("00ab"), "text": value(term)}
            let specific = dict{"code": value("00AB"), "text": value(stronger)}
            let options: TriggerMatch.options = {eventKind: "gameLog", id: "chat", textMode: mode}
            let left = prefix ? "a" ++ term : term ++ "a"
            let right = prefix ? "b" ++ term : term ++ "b"
            equal(
              TriggerMatch.combine(common, specific, options),
              {"code": ["00ab"], "text": [stronger]},
            )
            equal(
              TriggerMatch.combine(specific, common, options),
              {"code": ["00AB"], "text": [stronger]},
            )
            Vitest.expect(
              () =>
                TriggerMatch.combine(
                  dict{"text": value(left)},
                  dict{"text": value(right)},
                  options,
                ),
            )->errorMatches("Disjoint match field text")
          },
        ),
        {"numRuns": 100, "examples": [("rangbot", " start"), ("start", "rangbot "), ("A.B", "")]},
      )
    },
  )
)

Vitest.verify(
  "keeps translated pattern groups and escaped literal names as independent constraints",
  () => {
    let combined = TriggerMatch.combine(
      dict{"source": value({"patterns": [["Boss.*", "Enemy.*"]]})},
      dict{"source": value("A.B")},
      {eventKind: "StartsUsing", id: "translated"},
    )
    equal(combined, {"source": {"patterns": [["Boss.*", "Enemy.*"], ["A\\.B"]]}})
  },
)

Vitest.verify(
  "reports disjoint selectors and validates unsupported fields before intersection",
  () => {
    Vitest.expect(() =>
      TriggerMatch.combine(
        dict{"phase": value("first")},
        dict{"phase": value("second")},
        {eventKind: "StartsUsing", id: "phase-rule"},
      )
    )->errorMatches("Disjoint match field phase in trigger phase-rule")
    Vitest.expect(() =>
      TriggerMatch.combine(
        dict{"unsupported": value("value")},
        dict{},
        {eventKind: "StartsUsing", id: "invalid-rule"},
      )
    )->errorMatches("Invalid log match field or value")
  },
)
