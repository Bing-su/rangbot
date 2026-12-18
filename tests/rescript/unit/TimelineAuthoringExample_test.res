open TimelineScenario
module Example = TimelineAuthoringExample

@get external messageKey: EncounterDefinition.authoredAlert => string = "messageKey"
let document = read(Example.source)
let scoped = TimelinePlan.scopeDocument(document)
let phases = TimelineScopes.phases(scoped)
let definitions = TimelinePlan.definitions(document)
let catalogs = ContentCatalog.readCatalogs(Example.sources)
let phase = id => phases->Array.find(item => item.id == id)->Option.getOrThrow
let opening = phase("opening/main")
let cycle = phase("cycle/main")
let recovery = phase("recovery/main")
let first = items => items->Array.get(0)->Option.getOrThrow
let values = (value: EncounterDefinition.abilities) =>
  switch value {
  | One(id) => [id]
  | Many(ids) => ids
  }
let isTranslated = (catalog, name) => CatalogRules.timelineText(catalog, name).matched
let warning = key => {
  let hasWarning = (catalog: ContentCatalog.catalog) =>
    catalog.messages
    ->Dict.get(key)
    ->Option.flatMap(ContentCatalog.first)
    ->Option.mapOr(false, text => text != "")
  equal(hasWarning(catalogs.en), true)
  equal(hasWarning(catalogs.ko), true)
}

Vitest.verify("keeps all event IDs and bilingual labels connected to the parsed document", () => {
  equal(definitions->Array.length, 14)
  equal(
    recovery.after->Array.map(item => (item.from, item.atMs, item.joinedChoiceId)),
    [("cycle/main", 32000.0, None)],
  )
  equal(
    cycle.enter->Array.map(signal => signal.from),
    [Some("opening/main"), Some("recovery/main")],
  )
  equal(matchValues(first(opening.syncs).signal, "id"), Some(["A004"]))
  definitions
  ->Array.filter(event => event.visible)
  ->Array.forEach(event => {
    equal(CatalogRules.timelineText(catalogs.en, event.name), {"matched": true, "text": event.name})
    equal(isTranslated(catalogs.ko, event.name), true)
  })
  equal(ContentMessages.inspectParameters(catalogs), [])
})

Vitest.verify(
  "links the real cue declarations to existing event IDs, including a hidden anchor",
  () => {
    Example.bindings->Array.forEach(binding => {
      values(binding.on.eventId)->Array.forEach(
        id => equal(definitions->Array.filter(event => event.id == id)->Array.length, 1),
      )
      warning(messageKey(binding.alert))
    })
    equal(
      definitions
      ->Array.find(event => event.id == "opening/main/opening-anchor")
      ->Option.map(event => event.visible),
      Some(false),
    )
    partial(
      Example.bindings->Array.get(1),
      {
        "on": {
          "beforeMs": 1000,
          "eventId": "cycle/main/loop/pulse-cycle/loop-pulse",
          "kind": "timelineCue",
        },
      },
    )
    let cleave = Example.bindings->Array.get(3)->Option.getOrThrow
    equal(
      cleave.on,
      {
        "eventId": [
          "opening/main/cleave-order/left-first/left-cleave",
          "opening/main/cleave-order/right-first/right-cleave",
        ],
        "beforeMs": 1000,
        "kind": "timelineCue",
      },
    )
  },
)

Vitest.verifyAsync(
  "prepares the published cues through the production compiler and verifier",
  async () => {
    let registration = Example.registration()
    let encounter = EncounterCompiler.unknown(registration.encounter)
    let result = await VerifyContent.inspect(encounter, registration.catalogs)
    equal(result, {"en": [], "ko": []})
    equal(VerifyContent.inspectTimeline(encounter, registration.catalogs), {"en": [], "ko": []})
  },
)
Vitest.verifyAsync(
  "renders explicit values in both languages and reports missing parameters",
  async () => {
    let i18n = await ContentRuntime.createI18n("en", catalogs)
    let values = dict{"player": ContentRuntime.Text("Example Player")}
    let render = language =>
      ContentRuntime.translate(i18n, "cleaveForPlayer", Some({language, values}))
    partial(render("en"), {"text": "Example Player: cleave soon"})
    partial(render("ko"), {"text": "Example Player: 곧 휩쓸기"})
    partial(ContentRuntime.translate(i18n, "cleaveForPlayer", None), {"kind": "missing"})
  },
)
Vitest.verify("retains distinct cast/execution anchors and parent-relative control windows", () => {
  let roar = first(opening.events)
  let loop = first(cycle.loops)
  let mergeSignal = (branch: TimelineScopes.branch) =>
    branch.merge->Option.map(merge => merge.conditions->first)->Option.getOrThrow
  equal(
    roar.syncs->Array.map(sync => (sync.kind, sync.atMs)),
    [("StartsUsing", Some(3000.0)), ("Ability", Some(8000.0))],
  )
  partial(
    first(TimelineScopes.fightEvents(scoped).events),
    {"atMs": 48_000, "id": "fight-checkpoint"},
  )
  partial(
    [mergeSignal(first(opening.branches)), mergeSignal(first(loop.branches))],
    [dict{"atMs": 26_000}, dict{"atMs": 9000}],
  )
  partial(first(cycle.enter), {"atMs": 30_000, "from": "opening/main"})
  partial(loop, {"everyMs": 12_000, "startMs": 5000})
  partial(
    first(recovery.enter),
    {"afterMs": 3000, "atMs": 29_000, "beforeMs": 2000, "from": "cycle/main"},
  )
  partial(first(recovery.events), {"atMs": 2000, "id": "recovery/main/cycle-recovery"})
  equal(
    TimelineDocument.unchecked->Array.includes(
      "Observation-dependent bounds, transitions, clocks and occurrence execution",
    ),
    true,
  )
})
Vitest.verify("anchors the flare schedule to the cast observation", () => {
  partial(
    first(opening.sequences),
    {
      "events": [{"atMs": 3000, "id": "opening/main/reaction/flare-cast/flare-impact"}],
      "id": "opening/main/reaction/flare-cast",
      "on": [{"fields": {"id": {"values": ["A003"]}}, "kind": "StartsUsing"}],
    },
  )
})
