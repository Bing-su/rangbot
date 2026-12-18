open TimelineScenario
let at = EncounterScenario.at
let catalog = ContentCatalog.read
let resolve = TimelineTranslations.resolveTimelineTranslations
let localized = (source, catalogs) => TimelineDocument.read(Compiled(resolve(source, catalogs)))
let catalogs = [
  catalog("[names]\nBoss=\"Boss\""),
  catalog("[names]\nBoss=[\"보스\", \"별칭\"]"),
]
let read = source => localized(source, catalogs)
let firstEvent = document => document->TimelinePlan.definitions->Array.get(0)->Option.getOrThrow
let startSignal = document =>
  document
  ->TimelinePlan.lifecycle
  ->Dict.get("start")
  ->Option.getOrThrow
  ->Array.get(0)
  ->Option.getOrThrow
let firstSync = (event: TimelineScopes.event) => at(event.syncs, 0)
let fields = (signal: TimelineScopes.signal, key) => signal.fields->Dict.get(key)->Option.getOrThrow
let values = (signal, key) =>
  switch fields(signal, key) {
  | TimelineScopes.Literal({values}) | Regex({values}) => values
  }
let sourceMatches = (frame: TimelineState.frame, source) =>
  input(frame, 0.0, [{kind: "Ability", fields: dict{"source": source}}]).running
let zone = Replay.raw({"kind": "zoneSnapshot", "sequence": 1, "elapsedMs": 0.0, "zoneId": "123"})
let cast = (entry: EncounterCompiler.registration, name) =>
  Replay.run(
    EncounterCompiler.unknown(entry.encounter),
    Replay.raw([
      zone,
      Replay.raw({
        "kind": "log",
        "sequence": 2,
        "elapsedMs": 1.0,
        "line": `[12:00:00.000] StartsCasting 14:40000001:${name}:ABCD:Action:E0000000::1:0:0:0:0`,
      }),
    ]),
    None,
  ).current.alerts

["sync GameLog", "sync 2 GameLog"]->Array.forEach(sync =>
  Vitest.verify("resolves localized chat references in " ++ sync, () => {
    let source = `timeline 2 Example { event hit 2 name=Hit { ${sync} code="0038" { field line "@logText:anchor"; }; };}`
    let document = localized(
      source,
      [catalog("[logText]\nanchor=\"anchor\""), catalog("[logText]\nanchor=\"기준점\"")],
    )
    equal(values(firstSync(firstEvent(document)), "line"), ["anchor", "기준점"])
  })
)

type patterns = {patterns: array<array<string>>}
type resetMatch = {source: patterns, abilityId: string}
type reset = {match: resetMatch}
type compiledReset = {resetOn: array<reset>}

Vitest.verify(
  "resolves authored reaction and reset name keys without inventing canonical aliases",
  () => {
    let definition: EncounterCompiler.definition = {
      id: "localized-rules",
      zoneId: One("123"),
      resetOn: [
        {
          eventKind: "StartsUsing",
          match: dict{"source": Replay.raw("Boss"), "abilityId": Replay.raw("BEEF")},
        },
      ],
      triggers: [
        {
          id: "cast",
          eventKind: "StartsUsing",
          match: dict{"source": Replay.raw("Boss"), "abilityId": Replay.raw("ABCD")},
          alert: {messageKey: "global.aoe"},
        },
      ],
    }
    let localCatalogs: ContentCatalog.sources = {
      en: "[messages]\n[names]\nBoss=\"English alias\"",
      ko: "[messages]\n[names]\nBoss=[\"변경\", \"별칭\"]",
    }
    let entry = EncounterCompiler.compileEncounter(definition, None, localCatalogs)
    ["English alias", "ENGLISH ALIAS", "변경", "별칭"]->Array.forEach(source =>
      partial(cast(entry, source), [{"messageKey": "global.aoe"}])
    )
    equal(cast(entry, "Boss"), [])
    rejects(
      () =>
        EncounterCompiler.compileEncounter(
          definition,
          None,
          {...localCatalogs, ko: "[messages]\n[names]"},
        ),
      Message("Missing timeline name: Boss"),
    )
    let pattern: ZodSchema.t<patterns> = ZodSchema.object({
      "patterns": ZodSchema.array(ZodSchema.array(ZodSchema.text())),
    })
    let field: ZodSchema.t<resetMatch> = ZodSchema.object({
      "source": pattern,
      "abilityId": ZodSchema.text(),
    })
    let reset: ZodSchema.t<reset> = ZodSchema.object({"match": field})
    let schema: ZodSchema.t<compiledReset> = ZodSchema.object({"resetOn": ZodSchema.array(reset)})
    let parsed = ZodSchema.parse(schema, entry.encounter)
    equal(
      at(parsed.resetOn, 0).match,
      {
        "source": {"patterns": [["English alias", "(?:(?:변경)|(?:별칭))"]]},
        "abilityId": "BEEF",
      },
    )
  },
)

Vitest.verify(
  "translates literal and regex name conditions without translating IDs or display names",
  () => {
    let document = read(`timeline 2 "Example" {
    start "Ability" id="Boss" source="Boss"
    event "hit" 1 name="Boss" {
      sync 1 "Ability" {
        field "target" "Boss" "Other"
        regex "source" "Boss.*"
      }
    }
  }`)
    let start = startSignal(document)
    let event = firstEvent(document)
    let sync = firstSync(event)
    equal(
      fields(start, "source"),
      {"kind": "regex", "values": ["Boss", "(?:(?:보스)|(?:별칭))"], "ignoreCase": true},
    )
    equal(values(start, "id"), ["Boss"])
    equal(event.name, "Boss")
    equal(values(sync, "target"), ["Boss", "(?:(?:보스)|(?:별칭))", "Other"])
    equal(
      fields(sync, "source"),
      {"kind": "regex", "values": ["Boss.*", "(?:(?:보스)|(?:별칭)).*"], "ignoreCase": true},
    )
  },
)

Vitest.verify(
  "keeps undeclared literal names literal and rejects partially declared translations",
  () => {
    let document = read("timeline 2 \"Example\" { start \"Ability\" source=\"Unknown\";}")
    equal(values(startSignal(document), "source"), ["Unknown"])
    rejects(
      () =>
        resolve(
          "timeline 2 \"Example\" { start \"Ability\" source=\"Boss\";}",
          [catalog("[names]\nBoss=\"Boss\""), catalog("")],
        ),
      Message("Missing timeline name: Boss"),
    )
  },
)

[
  "source=\"Boss\" source=\"Boss\"",
  "source=\"Boss\" { field \"source\" \"Boss\"; }",
]->Array.forEach(fields =>
  Vitest.verify("preserves duplicate condition validation: " ++ fields, () =>
    rejects(() => read(`timeline 2 "Example" { start "Ability" ${fields};}`), Message("Duplicate"))
  )
)

Vitest.verify("rejects name replacements that change the result depending on rule order", () =>
  rejects(
    () =>
      resolve(
        "timeline 2 \"Example\" { start \"Ability\" source=\"A\";}",
        [catalog("[names]\nA=\"B\"\nB=\"C\"")],
      ),
    Message("Conflicting name translations"),
  )
)

Vitest.verify(
  "uses catalog edits for actual synchronization and does not invent English identity aliases",
  () => {
    let source = "timeline 2 \"Example\" { start \"Ability\" source=\"Boss\";}"
    let compile = korean =>
      EncounterCompiler.compileEncounter(
        {id: "localized", zoneId: One("123")},
        Some(source),
        {
          en: "[messages]\n[names]\nBoss = \"English alias\"",
          ko: `[messages]
[names]
Boss = "${korean}"`,
        },
      )
    let document = read(source)
    let updated = compile("Changed")
    // Read the compiled document supplied to the registered encounter.
    let timeline = updated.encounter.timeline->Option.getOrThrow
    equal(TimelineDocument.isCompiled(Replay.raw(timeline)), true)
    let frame = initial(TimelineDocument.read(Compiled(timeline)))
    equal(sourceMatches(frame, "Changed"), true)
    equal(sourceMatches(frame, "English alias"), true)
    equal(sourceMatches(frame, "Boss"), false)
    equal(sourceMatches(frame, "보스"), false)
    equal(
      values(at(TimelinePlan.signals(document), 0), "source")->Array.includes(
        "(?:(?:보스)|(?:별칭))",
      ),
      true,
    )
  },
)

type group = {
  id: string,
  eventGroup: string,
  match: TriggerMatch.t,
  events: dict<EncounterCompiler.handlers>,
}
external grouped: group => EncounterCompiler.trigger = "%identity"
external groupedHandler: 'fixture => EncounterCompiler.handlers = "%identity"
["Other", "Beta"]->Array.forEach(handlerName =>
  Vitest.verify("intersects translated names with handler condition " ++ handlerName, () => {
    let texts = "[names]\nBoss=\"(?:Alpha|Beta)\"\nOther=\"Beta\""
    let entry = EncounterCompiler.compileEncounter(
      {
        id: "intersecting-names",
        zoneId: One("123"),
        triggers: [
          grouped({
            id: "cast",
            eventGroup: "cast",
            match: dict{"source": Replay.raw("Boss")},
            events: dict{
              "StartsUsing": groupedHandler({
                "match": {"source": handlerName, "abilityId": "ABCD"},
                "alert": {"messageKey": "global.aoe"},
              }),
            },
          }),
        ],
      },
      None,
      {en: texts, ko: texts},
    )
    partial(cast(entry, "beta"), [{"messageKey": "global.aoe"}])
    equal(cast(entry, "Alpha"), [])
  })
)

@send external safeParse: (RuleMatcher.schema<'value>, 'wire) => {"success": bool} = "safeParse"
[
  Replay.raw({"source": {"patterns": [["["]]}}),
  Replay.raw({"source": {"patterns": [[]]}}),
  Replay.raw({"source": {"patterns": [[123]]}}),
  Replay.raw({"abilityId": {"patterns": [["ABCD"]]}}),
]->Array.forEach(fields =>
  Vitest.verify(
    "rejects invalid external name conditions at the matcher boundary: " ++
    EncounterDriver.json(fields),
    () =>
      equal(
        safeParse(
          RuleMatcher.matcherSchema,
          {"eventKind": "StartsUsing", "match": fields},
        )["success"],
        false,
      ),
  )
)

Vitest.verify("preserves literal punctuation while translating explicit source regexes", () => {
  let local = [catalog("[names]\nBoss=\"Boss\""), catalog("[names]\nBoss=\"메인\"")]
  let document = localized(
    `timeline 2 "Names" {
    start "Ability" source="Boss.A"
    event "hit" 1 name="hit" {
      sync 1 "Ability" { regex "source" "Boss.*"; }
    }
  }`,
    local,
  )
  let frame = initial(document)
  equal(sourceMatches(frame, "메인.A"), true)
  equal(sourceMatches(frame, "메인XA"), false)
  equal(values(firstSync(firstEvent(document)), "source")->Array.includes("메인.*"), true)
})
