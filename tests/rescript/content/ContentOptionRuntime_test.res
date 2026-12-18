module Settings = EncounterSettings
module Options = ContentOptions
module Router = EncounterRouter
module Input = CombatInputFixture
module Compiler = EncounterCompiler
type preferences = {strategy: string, enabled: bool}
type options = {options: preferences}
type castSnapshot = {castTimeMs: float}
type capture = {castEndMs: float}
type admitted = {nowMs: float, event: castSnapshot}
type resumed = {nowMs: float, capture: capture, context: options}
type decision = {alerts: array<Callouts.alert>}
type castHandler = {
  match: TriggerMatch.t,
  capture: admitted => capture,
  delayMs: resumed => float,
  postRun: resumed => decision,
}
type strategy = {
  id: string,
  eventGroup: string,
  condition: {"context": options} => bool,
  events: {"StartsUsing": castHandler},
}
external grouped: strategy => Compiler.trigger = "%identity"
external resolvedOptions: RuleTask.triggerContext => options = "%identity"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let schema = ContentOptionSchema.contentSettingsSchema
let select = Settings.Select({
  id: "strategy",
  labelKey: "strategy",
  descriptionKey: "longDescription",
  defaultValue: "south",
  choices: [{value: "north", labelKey: "north"}, {value: "south", labelKey: "south"}],
})
let toggle = Settings.Toggle({id: "enabled", labelKey: "enabled", defaultValue: true})
let definition: Settings.definition = {titleKey: "title", options: [select, toggle]}
let catalog: ContentCatalog.sources = {
  en: "[settings]\ntitle=\"Example\"\nstrategy=\"Strategy\"\nlongDescription=\"A longer strategy explanation that belongs to content rather than the application renderer.\"\nnorth=\"North\"\nsouth=\"South\"\nenabled=\"Enabled\"",
  ko: "[settings]\ntitle=\"예시\"\nstrategy=\"공략\"\nlongDescription=\"공용 렌더러가 아닌 콘텐츠에 속하는 긴 공략 설명입니다.\"\nnorth=\"북\"\nsouth=\"남\"\nenabled=\"사용\"",
}
let compile = (id, zone, ~triggers=?, sources) =>
  Compiler.compileEncounter(
    {
      id,
      zoneId: One(zone),
      settings: Replay.raw(definition),
      ?triggers,
    },
    None,
    sources,
  )
let active = (id, settings, values) => Options.resolveContentOptions(id, Some(settings), values)

Vitest.verify("reads declared option IDs even when their names belong to Object.prototype", () => {
  let settings = ZodSchema.parse(
    schema,
    {
      "titleKey": "title",
      "options": [
        {"id": "__proto__", "kind": "boolean", "labelKey": "enabled", "defaultValue": true},
      ],
    },
  )
  equal(active("example", settings, dict{})->Dict.toArray, [("__proto__", true)])
})

Vitest.verify(
  "compiles ungrouped content with non-none defaults and isolates identical option IDs",
  () => {
    let first = compile("first", "123", catalog)
    let second = compile("second", "124", catalog)
    equal(first.settings->Option.map(settings => settings.groups), Some([]))
    let initial = CombatSession.create(Replay.raw(first.encounter), None)
    equal(resolvedOptions(initial.triggerContext).options, {strategy: "south", enabled: true})
    let context: ReplayRecording.context = {
      logLanguage: "ko",
      options: dict{"first.strategy": "north"},
    }
    let secondSession = CombatSession.create(Replay.raw(second.encounter), Some(context))
    equal(secondSession.context, context)
    equal(
      secondSession.triggerContext,
      {"logLanguage": "ko", "options": {"strategy": "south", "enabled": true}},
    )
    equal(LogTest.frozen(resolvedOptions(secondSession.triggerContext).options), true)
  },
)

Vitest.verify(
  "rejects malformed defaults, duplicates, missing groups, missing translations and long storage keys",
  () => {
    let choices = [
      {Settings.value: "north", labelKey: "north"},
      {value: "south", labelKey: "south"},
    ]
    let variant = (~defaultValue="south", ~groupId=?, ~choices=choices, ()) => Settings.Select({
      id: "strategy",
      labelKey: "strategy",
      defaultValue,
      ?groupId,
      choices,
    })
    let invalid = options =>
      ZodSchema.safeParse(schema, {...definition, options}).data->Option.isNone
    equal(invalid([variant(~defaultValue="missing", ())]), true)
    equal(invalid([select, select]), true)
    equal(invalid([variant(~groupId="missing", ())]), true)
    equal(invalid([variant(~choices=[at(choices, 0), at(choices, 0)], ())]), true)
    Vitest.expect(() => compile("example", "123", {en: "", ko: ""}))->throws(
      "Missing content settings text",
    )
    Vitest.expect(() => Options.optionStorageKey("a"->String.repeat(60), "strategy"))->throws(
      "Too big",
    )
  },
)

Vitest.verify(
  "keeps absent values distinct from malformed values and serializes boolean values exactly",
  () => {
    let settings = ZodSchema.parse(schema, definition)
    equal(
      active("example", settings, dict{"other.value": "keep"}),
      {"strategy": "south", "enabled": true},
    )
    Vitest.expect(() => active("example", settings, dict{"example.strategy": "missing"}))->throws(
      "Invalid content option",
    )
    Vitest.expect(() => active("example", settings, dict{"example.enabled": "1"}))->throws(
      "Invalid content option",
    )
    let boolean =
      settings.options
      ->Array.find(option =>
        switch option {
        | Settings.Toggle(_) => true
        | Select(_) => false
        }
      )
      ->Option.getOrThrow
    equal(Options.optionValue(boolean, Some("false")), "false")
  },
)

Vitest.verify(
  "uses the original capture and updated options when routed group handlers resume",
  () => {
    let trigger = grouped({
      id: "strategy-callout",
      eventGroup: "strategy",
      condition: context => context["context"].options.enabled,
      events: {
        "StartsUsing": {
          match: dict{"abilityId": Replay.raw("1234")},
          capture: ({nowMs, event}) => {castEndMs: nowMs +. event.castTimeMs},
          delayMs: ({capture, nowMs}) => capture.castEndMs -. nowMs -. 500.0,
          postRun: ({context}) => {
            let key = context.options.strategy == "north" ? "global.spread" : "global.getTowers"
            {alerts: [Callouts.callout(key, None)]}
          },
        },
      },
    })
    let routes = ["first", "second"]->Array.map((id): Router.route => {
      let entry = compile(id, "123", ~triggers=[trigger], catalog)
      {id: entry.id, encounter: Replay.raw(entry.encounter)}
    })
    let initial = Router.create(routes, "test", None)
    let entered = Router.router.step(
      initial,
      Replay.raw({
        "kind": "zoneSnapshot",
        "sourceId": "test",
        "sequence": 1,
        "elapsedMs": 0,
        "zoneId": "123",
      }),
    ).state
    let line = Input.log(
      2.0,
      100.0,
      Input.cast("1234", {id: "40000001", name: "Test"}, None, None),
    ).line
    let scheduled = Router.router.step(
      entered,
      Replay.raw({
        "kind": "log",
        "sourceId": "test",
        "sequence": 2,
        "elapsedMs": 100,
        "imported": false,
        "line": line,
      }),
    ).state
    let updated = Router.router.setContext(
      scheduled,
      {logLanguage: "ko", options: dict{"first.strategy": "north"}},
    )
    equal(
      updated.sessions->Array.map(entry =>
        resolvedOptions(entry.session.triggerContext).options.strategy
      ),
      ["north", "south"],
    )
    let finished = Router.router.step(
      updated,
      Replay.raw({
        "kind": "tick",
        "sourceId": "test",
        "sequence": 3,
        "elapsedMs": 1100,
      }),
    ).state
    partial(
      finished.session.alerts,
      [
        {"contentId": "first", "messageKey": "global.spread", "dueMs": 1100},
        {"contentId": "second", "messageKey": "global.getTowers", "dueMs": 1100},
      ],
    )
    Vitest.expect(() =>
      Router.router.setContext(
        entered,
        {
          logLanguage: "ko",
          options: dict{"second.enabled": "1"},
        },
      )
    )->throws("Invalid content option")
  },
)
