open EncounterScenario
module Check = LogTest.Check
module Verify = VerifyContent

@module("$project/tests/fixtures/synthetic-example/en.toml?raw")
external english: string = "default"
@module("$project/tests/fixtures/synthetic-example/ko.toml?raw") external korean: string = "default"
@module("smol-toml") external toml: 'value => string = "stringify"
@module("fast-check") external boolean: unit => Check.generator<bool> = "boolean"
@module("fast-check") external record: 'generators => Check.generator<'value> = "record"
@module("fast-check")
external asyncProperty: (Check.generator<'value>, 'value => promise<unit>) => Check.property =
  "asyncProperty"
@module("fast-check") external assertAsync: (Check.property, 'options) => promise<unit> = "assert"
@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"

let check = (title, run) => Vitest.verify("content verification " ++ title, run)
let checkAsync = (title, run) => Vitest.verifyAsync("content verification " ++ title, run)
let read = ContentCatalog.readCatalogs
let inspect = (input, catalogs) => Verify.inspect(Replay.raw(input), read(catalogs))
let inspectTimeline = (input, catalogs) => Verify.inspectTimeline(Replay.raw(input), read(catalogs))
let fails = ImporterTestIo.failsWith

check("checks replacement collisions in phase names without a matching event", () => {
  let encounter = {
    "zoneId": "123",
    "timeline": `timeline 2 "Example" {
      start GameLog code="0038" line="start"
      phase fight name="Crowd Brûlée" {
        step main { enter GameLog code="0038" line="start"; event hit 1 name=Hit; }
      }
    }`,
  }
  let catalogs: ContentCatalog.sources = {
    en: "",
    ko: "[timeline]\n\"Brûlée\"=\"First\"\n\"Crowd Brûlée\"=\"Second\"",
  }
  Vitest.expect(() => inspectTimeline(encounter, catalogs))->errorMatches(
    "Conflicting timeline translations in ko",
  )
})
checkAsync(
  "rejects order-dependent timeline replacements while keeping alert keys separate",
  async () => {
    let encounter = {
      "zoneId": "123",
      "timeline": "timeline 2 \"Collision\" { event \"different-id\" 1 name=\"Brûlée/Crowd Brûlée\";}",
    }
    let catalogs: ContentCatalog.sources = {
      en: "",
      ko: "[timeline]\n\"Brûlée\"=\"Wärmeentladung\"\n\"Crowd Brûlée\"=\"Hitzeentladung\"",
    }
    await fails(inspect(encounter, catalogs), "Conflicting timeline translations in ko")
    let guarded = {
      ...catalogs,
      ko: "[timeline]\n\"(?<!Crowd )Brûlée\"=\"Wärmeentladung\"\n\"Crowd Brûlée\"=\"Hitzeentladung\"",
    }
    equal(await inspect(encounter, guarded), {"en": [], "ko": []})
    equal(inspectTimeline(encounter, guarded), {"en": ["different-id"], "ko": []})
  },
)

type selection = {key: string, en: bool, ko: bool}
checkAsync(
  "reports each referenced key once per language regardless of fallback or repeated references",
  async () => {
    let keys = Check.constants(["move", "warning", "speak", "resolve", "stack", "spread"])
    let selection: Check.generator<selection> = record({
      "key": keys,
      "en": boolean(),
      "ko": boolean(),
    })
    let generator = Check.unique(
      selection,
      {"selector": (message: selection) => message.key, "maxLength": 6},
    )
    let property = asyncProperty(generator, async entries => {
      let encounter = {
        "zoneId": "123",
        "messageContract": entries->Array.map(entry => (entry.key, []))->Dict.fromArray,
        "encounterLogRules": entries->Array.map(
          ({key}) => {
            {
              "id": key,
              "scope": "encounter",
              "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": key}},
              "alert": {"messageKey": key, "speechKey": key},
            }
          },
        ),
      }
      let catalog = (language, hasText) =>
        toml({
          "messages": entries
          ->Array.filter(hasText)
          ->Array.map(entry => (entry.key, language ++ " " ++ entry.key))
          ->Dict.fromArray,
        })
      let result = await inspect(
        encounter,
        {en: catalog("en", entry => entry.en), ko: catalog("ko", entry => entry.ko)},
      )
      equal(
        result,
        {
          "en": entries->Array.filter(entry => !entry.en)->Array.map(entry => entry.key),
          "ko": entries->Array.filter(entry => !entry.ko)->Array.map(entry => entry.key),
        },
      )
    })
    await assertAsync(
      property,
      {
        "numRuns": 50,
        "examples": [
          [],
          [{key: "move", en: true, ko: false}],
          [{key: "move", en: false, ko: true}],
        ]->Array.map(example => [example]),
      },
    )
  },
)

[
  (({en: english, ko: "[messages]"}: ContentCatalog.sources), []),
  ({ContentCatalog.en: "[messages]", ko: korean}, ["move"]),
]->Array.forEach(((catalogs, missing)) =>
  checkAsync(
    "verifies English coverage independently of Korean fallback: " ++ Driver.text(missing),
    async () => {
      partial(await inspect(WireEncounterFixture.example, catalogs), {"en": missing})
    },
  )
)

checkAsync("rejects invalid encounter definitions and catalogs", async () => {
  await fails(
    inspect(dict{}, {en: english, ko: korean}),
    "Invalid input: expected string, received undefined",
  )
  Vitest.expect(() => read({en: "[messages]\nmove = 1", ko: korean}))->errorMatches("Invalid input")
})

checkAsync("checks every declared resolver message key", async () => {
  partial(
    await inspect(
      DynamicInstructionFixture.dynamic,
      {
        en: "[messages]\ndirectionUnknown = \"Unknown\"\nmoveLeft = \"Left\"",
        ko: "[messages]",
      },
    ),
    {"en": ["moveRight"]},
  )
})

checkAsync("reports missing speech text independently of visible alert text", async () => {
  let example = WireEncounterFixture.example
  let movement = WireEncounterFixture.movement
  let rule = {
    "id": movement.id,
    "on": movement.on,
    "scope": movement.scope,
    "delayMs": movement.delayMs,
    "alert": {
      "messageKey": movement.alert.messageKey,
      "instruction": movement.alert.instruction,
      "speechKey": "missingSpeech",
    },
  }
  let encounter = {
    "timeline": example.timeline,
    "zoneId": example.zoneId,
    "encounterLogRules": [rule],
  }
  equal(
    await inspect(encounter, {en: english, ko: korean}),
    {"en": ["missingSpeech"], "ko": ["missingSpeech"]},
  )
})

checkAsync("requires the alert text but not the label of a hidden timeline entry", async () => {
  let encounter = {
    "timeline": "timeline 2 \"Hidden\" { event \"hidden\" 1 name=\"Hidden\" visible=#false;}",
    "timelineTriggers": [{"beforeMs": 0.0, "entryId": "hidden", "messageKey": "warning"}],
    "zoneId": "86",
  }
  equal(
    await inspect(encounter, {en: "[messages]\nwarning = \"Warning\"", ko: "[messages]"}),
    {"en": [], "ko": ["warning"]},
  )
  equal(
    await inspect(encounter, {en: "[messages]", ko: "[messages]"}),
    {"en": ["warning"], "ko": ["warning"]},
  )
})
