module Rules = TranslationRules
module Check = LogTest.Check
let equal = LogTest.equal
let different = EncounterTimelineScenario.different
type token = {source: string, translated: string, matched: bool}
@module("fast-check") external text: 'limits => Check.generator<string> = "string"
@send external errorText: (Vitest.matcher, string) => unit = "toThrow"
@send external errorPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
let literal = value => ContentCatalog.Text(value)
let alternatives = values => ContentCatalog.Alternatives(values)
let timeline = values => Rules.prepare(values, Timeline, None)
let names = values => Rules.prepare(values, Names, None)

Vitest.verify(
  "composes independent replacements globally without repeatedly consuming its own output",
  () => {
    let rules = timeline([("Meteor", literal("메테오")), ("\\(cast\\)", literal("(시전)"))])
    let options: array<token> = [
      {source: "Meteor", translated: "메테오", matched: true},
      {source: "METEOR", translated: "메테오", matched: true},
      {source: "(cast)", translated: "(시전)", matched: true},
      {source: "한글", translated: "한글", matched: false},
    ]
    let tokens = Check.array(Check.constants(options), {"maxLength": 24})
    let property = Check.twoArguments(tokens, tokens, (first, second) =>
      // Alternate inputs and inspection to expose leaked RegExp.lastIndex state.
      [first, second, first]->Array.forEach(
        parts => {
          let source = parts->Array.map(part => part.source)->Array.join(" / ")
          equal(Rules.inspect([source], rules), [])
          equal(
            Rules.replace(source, rules),
            {
              "matched": parts->Array.some(part => part.matched),
              "text": parts->Array.map(part => part.translated)->Array.join(" / "),
            },
          )
        },
      )
    )
    Check.verify(property, {"numRuns": 100, "examples": [([], [])]})
    equal(Rules.replace("A", timeline([("A", literal("AA"))])).text, "AA")
  },
)

Vitest.verify(
  "escapes literal names and rejects extra characters at either whole-field boundary",
  () => {
    let generated = text({"unit": "grapheme", "maxLength": 40})
    Check.verify(
      Check.property(generated, value => {
        let pattern = Rules.wholePattern(Rules.escape(value))
        equal(pattern->RegExp.test(value), true)
        equal(pattern->RegExp.test("!" ++ value), false)
        equal(pattern->RegExp.test(value ++ "\n"), false)
      }),
      {"numRuns": 100, "examples": [[""], ["A.B[한](x)+$^|?\\"], ["line\nend"]]},
    )
  },
)

Vitest.verify(
  "checks original and translated overlap using the runtime global replacement semantics",
  () => {
    let overlap = timeline([
      ("Brûlée", literal("Wärmeentladung")),
      ("Crowd Brûlée", literal("Hitzeentladung")),
    ])
    let guarded = timeline([
      ("(?<!Crowd )Brûlée", literal("Wärmeentladung")),
      ("Crowd Brûlée", literal("Hitzeentladung")),
    ])
    different(Rules.inspect(["Brûlée/Crowd Brûlée"], overlap), [])
    equal(Rules.inspect(["Brûlée/Crowd Brûlée"], guarded), [])
    equal(Rules.replace("Brûlée/Crowd Brûlée", guarded).text, "Wärmeentladung/Hitzeentladung")
    let cascade = timeline([("Arch Inferno", literal("Erzinferno")), ("Inferno", literal("Fire"))])
    different(Rules.inspect(["Arch Inferno"], cascade), [])
  },
)

Vitest.verify("preserves scoped regex alternatives, captures and full-field boundaries", () => {
  let rules = names([("Charge (\\d+)", alternatives(["돌진 $1", "충전 $1"]))])
  let translated = Rules.replace("Big Charge 2", rules)
  let pattern = Rules.wholePattern(translated.text)
  equal(pattern->RegExp.test("BIG 돌진 2"), true)
  equal(pattern->RegExp.test("Big 충전 2"), true)
  equal(pattern->RegExp.test("충전 2"), false)
  equal(pattern->RegExp.test("Big 돌진 2\n"), false)
  equal(pattern->RegExp.flags, "i")
})

Vitest.verify(
  "keeps identity matches distinct from missing rules and validates every replacement alternative",
  () => {
    let identity = names([("Boss", literal("Boss"))])
    equal(Rules.replace("Boss", identity), {"matched": true, "text": "Boss"})
    equal(Rules.replace("Other", identity), {"matched": false, "text": "Other"})
    Vitest.expect(() => timeline([("Wave (\\d+)", alternatives(["$1", "$2"]))]))->errorText(
      "Unknown replacement capture $2",
    )
    let rules = timeline([("(?<wave>\\d+)", literal("$<wave> $$1"))])
    equal(Rules.replace("12", rules).text, "12 $1")
    Vitest.expect(() => timeline([("[", literal("bad"))]))->errorPattern(/regular expression/i)
  },
)

Vitest.verify("checks collisions against the actual combined alias pattern", () => {
  let rules = names([("A", alternatives(["x", "y"])), ("\\(\\?:", literal("broken"))])
  different(Rules.inspect(["A"], rules), [])
})
