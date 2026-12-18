module Runtime = ContentRuntime
module Catalog = ContentCatalog
module Input = CombatInputFixture
let equal = LogTest.equal
let partial = EncounterScenario.partial
let test = Vitest.verify
let testAsync = Vitest.verifyAsync
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
@get external rejects: Vitest.matcher => Vitest.matcher = "rejects"
@send external rejectsWith: (Vitest.matcher, string) => promise<unit> = "toThrow"
let catalogs = (en, ko) => Catalog.readCatalogs({en, ko})
let create = (language, en, ko) => Runtime.createI18n(language, catalogs(en, ko))
let values = (key, value) => Dict.fromArray([(key, Runtime.Text(value))])
let rendered = (language, text): Runtime.translation => Translated({language, text})
let text = (translation: Runtime.translation) =>
  switch translation {
  | Translated({text}) => Some(text)
  | Missing(_) => None
  }

testAsync(
  "keeps timeline replacement separate from exact alert IDs and interpolated runtime values",
  async () => {
    let i18n = await create(
      "en",
      "[messages]\n\"Meteor.*\" = \"Alert {{player}}\"",
      `[terms]
meteor = '메테오'
'global.cast' = '(시전)'
[timeline]
'Meteor' = '$t(terms.meteor)'
'\\(cast\\)' = '$t(global.cast)'
[messages]
'Meteor.*' = '$t(terms.meteor): {{player}}'
`,
    )
    equal(
      Runtime.translateTimeline(i18n, "Meteor / METEOR (cast)", Some({language: "ko"})),
      rendered("ko", "메테오 / 메테오 (시전)"),
    )
    partial(
      Runtime.translate(
        i18n,
        "Meteor.*",
        Some({
          language: "ko",
          values: values("player", "$1 $t(terms.meteor)"),
        }),
      ),
      {"text": "메테오: $1 $t(terms.meteor)"},
    )
    equal(Runtime.translate(i18n, "Meteor (cast)", Some({language: "ko"}))->text, None)
    partial(
      Runtime.translateTimeline(i18n, "Untranslated", Some({language: "ko"})),
      {
        "text": "Untranslated",
        "language": "en",
      },
    )
  },
)

test("preserves regex output and alternatives for compiled name conditions", () => {
  let catalog = Catalog.read(
    "[terms]\ncat='felin(?:e|er|es|en) Nachahmung'\n[names]\n'Copy Cat'=['$t(terms.cat)', '카피 캣']",
  )
  let source = CatalogRules.namePattern(catalog, "Copy Cat")
  equal(source->Option.isSome, true)
  let pattern = TranslationRules.wholePattern(source->Option.getOr(""))
  ["feline Nachahmung", "FELINER NACHahmung", "카피 캣"]->Array.forEach(candidate =>
    equal(pattern->RegExp.test(candidate), true)
  )
  equal(pattern->RegExp.test("Copy Cat"), false)
  equal(pattern->RegExp.test("카피 캣\n"), false)
})

test("checks parameters introduced by terms in every alert alternative", () => {
  let source = catalogs(
    "[terms]\nwarning='Move {{player}}'\n[messages]\nwarning='$t(terms.warning)'",
    "[terms]\nwarning='{{player}} 이동'\n[messages]\nwarning=['$t(terms.warning)', '이동']",
  )
  equal(
    ContentMessages.inspectParameters(source),
    [{"actual": [], "alternative": 1, "expected": ["player"], "key": "warning", "locale": "ko"}],
  )
})

testAsync("accepts numeric rules without relying on declaration order", async () => {
  let i18n = await create("ko", "", "timeline = { '20'='스물', '3'='셋' }")
  equal(Runtime.translateTimeline(i18n, "20 / 3", None)->text, Some("스물 / 셋"))
  let conflicting = Catalog.read("timeline = { '20'='3', '3'='끝' }")
  equal(CatalogRules.inspectRules(conflicting, Timeline, ["20"])->Array.length > 0, true)
})

["messages", "timeline"]->Array.forEach(section =>
  testAsync(section ++ " rendering keeps locale and values specific to each call", async () => {
    let instance = await create(
      "ko",
      "[" ++ section ++ "]\nCleave=\"Cleave {{player}}\"",
      "[" ++ section ++ "]\nCleave=\"{{player}}: 휩쓸기\"",
    )
    let render = section == "messages" ? Runtime.translate : Runtime.translateTimeline
    let translate = (language, player) =>
      render(instance, "Cleave", Some({language, values: values("player", player)}))
    partial(translate("ko", "$1 $t(other)"), rendered("ko", "$1 $t(other): 휩쓸기"))
    partial(translate("ko", "Alice"), rendered("ko", "Alice: 휩쓸기"))
    partial(translate("en", "Bob"), rendered("en", "Cleave Bob"))
    partial(
      render(instance, "Cleave", Some({language: "ko"})),
      {
        "kind": "missing",
        "reason": "parameters",
        "parameters": ["player"],
      },
    )
    partial(translate("ko", "Carol"), rendered("ko", "Carol: 휩쓸기"))
  })
)

testAsync(
  "rejects missing and circular static messages, including unused alternatives",
  async () => {
    await Vitest.expect(create("en", "[messages]\na=[\"Valid\", \"$t(missing)\"]", ""))
    ->rejects
    ->rejectsWith("Missing message reference: en/missing")
    await Vitest.expect(create("en", "[messages]\na=\"$t(b)\"\nb=\"$t(c)\"\nc=\"$t(a)\"", ""))
    ->rejects
    ->rejectsWith("Circular message reference")
  },
)

testAsync(
  "reports missing dynamic nested keys without exposing interpolated key values",
  async () => {
    let instance = await create(
      "en",
      "[messages]\nwarning=\"$t(choice.{{choice}})\"\n\"choice.valid\"=\"Valid choice\"",
      "",
    )
    equal(
      Runtime.translate(instance, "warning", Some({values: values("choice", "private-value")})),
      Runtime.Missing({
        key: "warning",
        language: "en",
        namespace: "translation",
        reason: Reference,
      }),
    )
  },
)

test("keeps shared message analysis isolated from returned arrays and later catalog edits", () => {
  let catalogs = catalogs(
    "[messages]\na=\"$t(choice.{{choice}})\"\nb=\"$t(choice.{{choice}})\"\n\"choice.one\"=\"{{player}}\"",
    "",
  )
  let contract = ContentMessages.messageContract(catalogs)
  let a = contract->Dict.get("a")->Option.getOrThrow
  equal(a, ["choice", "player"])
  a->Array.push("callerOnly")->ignore
  equal(contract->Dict.get("b"), Some(["choice", "player"]))
  catalogs.en.messages->Dict.set("choice.two", Text("{{direction}}"))
  equal(
    ContentMessages.messageContract(catalogs)->Dict.get("a"),
    Some(["choice", "direction", "player"]),
  )
})

test("validates unused alternatives and cycles after reusing a completed template", () => {
  let catalogs = catalogs(
    "[messages]\nwarm=\"$t(inner)\"\nwarning=\"$t(broken)\"\ninner=\"Valid\"\nbroken=[\"Valid\", \"$t(missing)\"]",
    "",
  )
  let analyse = () => ContentMessages.messageContract(catalogs)
  Vitest.expect(analyse)->throws("Missing message reference: en/missing")
  catalogs.en.messages->Dict.set("broken", Alternatives(["Valid", "$t(broken)"]))
  Vitest.expect(analyse)->throws("Circular message reference")
})

test("rejects a missing Korean reference during compilation even in an unused alternative", () => {
  let catalogs = catalogs(
    "[messages]\nwarning=\"Valid\"",
    "[messages]\nwarning=[\"경고\", \"$t(missing)\"]",
  )
  Vitest.expect(() => ContentMessages.messageContract(catalogs))->throws(
    "Missing message reference: ko/missing",
  )
})

[
  ("[terms]\nunused=\"$t(terms.missing)\"", /Missing term reference/, "Missing term reference"),
  ("[timeline]\n\"[\"=\"unused\"", /Invalid regular expression/, "Invalid regular expression"),
]->Array.forEach(((source, error, description)) =>
  test("validates unused catalog rules during compilation (" ++ description ++ ")", () => {
    let catalog = catalogs("[messages]\nwarning=\"Valid\"", source)
    Vitest.expect(() => ContentMessages.messageContract(catalog))->throwsPattern(error)
  })
)

test("rejects dynamic references without any catalog candidate", () => {
  let catalog = catalogs("[messages]\nwarning=\"$t(misspelled.{{direction}})\"", "")
  Vitest.expect(() => ContentMessages.messageContract(catalog))->throws(
    "Missing message reference: en/misspelled.{{direction}}",
  )
})

test("keeps identical reference templates separate for each resolved locale", () => {
  let catalog = catalogs(
    `[messages]
      first='$t(inner, {"lng":"en"})'
      second='$t(inner, {"lng":"ko"})'
      inner="{{player}}"
    `,
    "[messages]\ninner=\"{{direction}}\"",
  )
  partial(ContentMessages.messageContract(catalog), {"first": ["player"], "second": ["direction"]})
})

type resolver = {...EncounterCompiler.trigger, resolve: unit => {"player": string}}
external trigger: resolver => EncounterCompiler.trigger = "%identity"
test(
  "passes parameters introduced by reusable terms through the actual alert resolver contract",
  () => {
    let sources: Catalog.sources = {
      en: "[terms]\nwarning=\"Move {{player}}\"\n[messages]\nwarning=\"$t(terms.warning)\"",
      ko: "[terms]\nwarning=\"{{player}} 이동\"\n[messages]\nwarning=\"$t(terms.warning)\"",
    }
    let registration = EncounterCompiler.compileEncounter(
      {
        id: "term-arguments",
        zoneId: One("123"),
        triggers: [
          trigger({
            id: "cast",
            eventKind: "StartsUsing",
            match: dict{"abilityId": Replay.raw("ABCD")},
            alert: {messageKey: "warning"},
            resolve: () => {"player": "Alice"},
          }),
        ],
      },
      None,
      sources,
    )
    let current = Replay.run(
      Replay.raw(registration.encounter),
      Replay.raw([
        Replay.raw(Input.zone(1.0, 0.0, "123")),
        Replay.raw(
          Input.log(2.0, 1.0, "StartsCasting 14:40000001:Boss:ABCD:Action:E0000000::1:0:0:0:0"),
        ),
      ]),
      None,
    ).current
    partial(current.alerts, [{"messageKey": "warning", "values": {"player": "Alice"}}])
    equal(current.contentFailures, [])
  },
)

testAsync(
  "tracks nested message locale when deriving parameters rather than treating same-key reuse as a cycle",
  async () => {
    let catalog = catalogs(
      "[messages]\nwarning='$t(warning, {\"lng\":\"ko\"})'",
      "[messages]\nwarning=\"{{player}} 경고\"",
    )
    let instance = await Runtime.createI18n("en", catalog)
    equal(ContentMessages.messageParameters(catalog, "warning"), ["player"])
    equal(ContentMessages.inspectParameters(catalog), [])
    equal(
      Runtime.translate(instance, "warning", Some({values: values("player", "Alice")}))->text,
      Some("Alice 경고"),
    )
  },
)

testAsync(
  "uses the runtime nesting syntax for argument derivation and validates nested alternatives",
  async () => {
    let catalog = catalogs(
      "[messages]\nwarning = \"$t(inner, {'lng':'ko'})\"",
      "[messages]\ninner = \"{{player}} 경고\"",
    )
    let instance = await Runtime.createI18n("en", catalog)
    equal(ContentMessages.messageParameters(catalog, "warning"), ["player"])
    equal(
      Runtime.translate(instance, "warning", Some({values: values("player", "Alice")}))->text,
      Some("Alice 경고"),
    )
    let invalid = catalogs(
      "[messages]\nwarning=\"$t(inner)\"\ninner=[\"Valid\", \"$t(missing)\"]",
      "",
    )
    Vitest.expect(() => ContentMessages.messageParameters(invalid, "warning"))->throws(
      "Missing message reference: en/missing",
    )
  },
)
