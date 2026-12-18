open EncounterTimelineScenario

let empty: ContentCatalog.sources = {en: "[messages]", ko: "[messages]"}
let compileCatalogs = sources =>
  ContentCompiler.compileContent(
    ContentCatalog.readCatalogs(sources),
    GlobalCatalogs.readGlobalCatalogs(),
    None,
  ).catalogs

@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"

[("en", "Knockback"), ("ko", "넉백")]->Array.forEach(((language, expected)) =>
  Vitest.verifyAsync(
    `shares global.knockback between alerts and timeline labels in ${language}`,
    async () => {
      let local = "[messages]\nwarning=\"$t(global.knockback)\"\n[timeline]\n\"--knockback--\"=\"$t(global.knockback)\""
      let catalogs = compileCatalogs({en: local, ko: local})
      let instance = await ContentRuntime.createI18n(language, catalogs)
      equal(translated(instance, "global.knockback", None), Some(expected))
      equal(translated(instance, "warning", None), Some(expected))
      equal(translatedTimeline(instance, "--knockback--", None), Some(expected))
    },
  )
)

Vitest.verify(
  "keeps every extracted global message bilingual with matching interpolation parameters",
  () => {
    let english = ContentCatalog.read(GlobalCatalogs.english)
    let korean = ContentCatalog.read(GlobalCatalogs.korean)
    equal(english.messages->Dict.keysToArray, korean.messages->Dict.keysToArray)
    equal(ContentMessages.inspectParameters(compileCatalogs(empty)), [])
  },
)

Vitest.verifyAsync(
  "automatically includes global messages while preserving encounter-local content",
  async () => {
    let local: ContentCatalog.sources = {
      en: "[messages]\nlocal = \"Local\"\n[names]\nBoss = \"Boss\"",
      ko: empty.ko,
    }
    let catalogs = compileCatalogs(local)
    let instance = await ContentRuntime.createI18n("en", catalogs)
    let globals = ContentCatalog.read(GlobalCatalogs.english)
    equal(
      catalogs.en.messages->Dict.keysToArray,
      ["local"]->Array.concat(
        globals.messages->Dict.keysToArray->Array.map(key => "global." ++ key),
      ),
    )
    partial(catalogs.en, {"messages": {"local": "Local"}, "names": {"Boss": "Boss"}})
    equal(ContentMessages.inspectParameters(catalogs), [])
    let options: ContentRuntime.messageOptions = {
      language: "ko",
      values: dict{"player": Text("Tester")},
    }
    equal(
      translatedMessage(instance, "global.tankBusterOnPlayer", Some(options)),
      Some("\"Tester\" 탱버"),
    )
    equal(local.en, "[messages]\nlocal = \"Local\"\n[names]\nBoss = \"Boss\"")
  },
)

["en", "ko"]->Array.forEach(language =>
  ["messages", "names", "logText", "terms", "timeline"]->Array.forEach(section =>
    ["global.aoe", "global.custom"]->Array.forEach(
      key =>
        Vitest.verify(
          `rejects reserved keys in ${language}/${section}: ${key}`,
          () => {
            let header = section == "messages" ? "" : `[${section}]\n`
            let source = `[messages]\n${header}${Driver.json(key)} = "Local"`
            let catalogs = language == "en" ? {...empty, en: source} : {...empty, ko: source}
            Vitest.expect(
              () =>
                EncounterCompiler.compileEncounter(
                  {id: "reserved-prefix", zoneId: One("123")},
                  None,
                  catalogs,
                ),
            )->errorMatches(`reserved global prefix: ${language}/${section}/${key}`)
          },
        ),
    )
  )
)

Vitest.verify("allows similar local prefixes and bare global keys in all dictionaries", () => {
  let source = "[messages]\nglobal = \"Local\"\nglobalized = \"Local\"\n[names]\nglobal = \"Boss\"\nglobalized = \"Boss\"\n[logText]\nglobal = \"Start\"\nglobalized = \"Start\""
  let catalog = compileCatalogs({en: source, ko: source}).en
  partial(catalog.messages, {"global": "Local", "globalized": "Local"})
  equal(catalog.names, {"global": "Boss", "globalized": "Boss"})
  equal(catalog.logText, {"global": "Start", "globalized": "Start"})
})

Vitest.verifyAsync(
  "compiles global keys through the ordinary encounter and catalog validation path",
  async () => {
    let entry = EncounterCompiler.compileEncounter(
      {
        id: "global-caller",
        zoneId: One("123"),
        triggers: [
          {
            id: "knockback",
            eventKind: "StartsUsing",
            match: dict{"abilityId": Replay.raw("1234")},
            alert: {messageKey: "global.knockback"},
          },
        ],
      },
      None,
      empty,
    )
    let encounter = EncounterCompiler.unknown(entry.encounter)
    equal(await VerifyContent.inspect(encounter, entry.catalogs), {"en": [], "ko": []})
    CombatSession.create(encounter, None)->ignore
    partial(entry.catalogs.ko.messages, {"global.knockback": "넉백"})
  },
)

Vitest.verify("rejects unknown static global references during compilation", () => {
  Vitest.expect(() =>
    EncounterCompiler.compileEncounter(
      {
        id: "missing-global",
        zoneId: One("123"),
        triggers: [
          {id: "missing", eventKind: "StartsUsing", alert: {messageKey: "global.missing"}},
        ],
      },
      None,
      empty,
    )
  )->errorMatches("Unknown alert message: missing-global/global.missing")
})

Vitest.verifyAsync(
  "shares terms across timeline and alert paths with independent numeric rules",
  async () => {
    let local = `[timeline]
'20'='$t(global.cast)'
'3'='$t(global.damage)'
[messages]
warning='$t(global.cast) {{player}}'
`
    let instance = await ContentRuntime.createI18n("ko", compileCatalogs({en: local, ko: local}))
    equal(translatedTimeline(instance, "20 / 3", None), Some("(시전) / (피해)"))
    equal(
      translated(instance, "warning", Some(dict{"player": ContentRuntime.Text("Tester")})),
      Some("(시전) Tester"),
    )
  },
)
