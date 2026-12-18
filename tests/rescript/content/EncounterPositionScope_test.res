open EncounterScenario
module F = LightHeavyweightFixture

@get external positionKind: ActorPositions.result => string = "kind"
@send external same: (Vitest.matcher, 'expected) => unit = "toBe"
type resolution = {world: WorldState.queries}
external resolving: (resolution => dict<string>) => unknown = "%identity"
// The rest of this definition uses the compiler's checked authoring contract.
external withResolve: 'fixture => EncounterCompiler.trigger = "%identity"
let positionValues = ({world}: resolution) =>
  dict{
    "encounter": world.actorPosition("40000001", {maxAgeMs: 1000.0})->positionKind,
    "territory": world.actorPosition(
      "40000001",
      {maxAgeMs: 1000.0, scope: Territory},
    )->positionKind,
  }
let cast = (sequence, id) =>
  F.log(sequence, 10.0, Input.cast("ABCD", {id, name: "Boss"}, None, None))
let chat = (sequence, text) => F.log(sequence, 10.0, "ChatLog 00:0038::" ++ text)
let position = sequence => F.log(sequence, 10.0, "271 10F:40000001:0:00:00:100:80:0")
let zone = F.zone(1.0, "123")
let opening = [zone, position(2.0), chat(3.0, "start")]

let catalogs: ContentCatalog.sources = {
  en: "[messages]\nposition=\"{{encounter}}/{{territory}}\"",
  ko: "[messages]\nposition=\"{{encounter}}/{{territory}}\"",
}
let probe = (eventKind, matchFields) =>
  withResolve({
    "id": "probe",
    "eventKind": eventKind,
    "match": matchFields,
    "alert": {"messageKey": "position"},
    "resolve": resolving(positionValues),
  })
let definition: EncounterCompiler.definition = {
  id: "position-scope",
  zoneId: One("123"),
  resetOn: [
    {eventKind: "gameLog", match: dict{"code": Replay.raw("0038"), "text": Replay.raw("wipe")}},
  ],
  triggers: [probe("gameLog", {"code": "0038", "text": "probe"})],
}
let timeline = "timeline 2 \"Scope\" { start GameLog code=\"0038\" line=\"start\"; wipe GameLog code=\"0038\" line=\"end\"; }"
let registration = EncounterCompiler.compileEncounter(definition, Some(timeline), catalogs)
let replay = (registration: EncounterCompiler.registration, inputs) =>
  Driver.runEncounter(EncounterCompiler.unknown(registration.encounter), inputs, None, None)
let firstValues = (frame: SessionFrame.t) => frame.alerts->Array.get(0)->alertValues
let available = Some({"encounter": "available", "territory": "available"})
let invalidated = Some({"encounter": "invalidated", "territory": "available"})

Vitest.verify("keeps pre-pull evidence through the first timeline start", () => {
  let run = replay(registration, opening->Array.concat([chat(4.0, "probe")]))
  equal(firstValues(run.session), available)
})

Vitest.verify("preserves new observations between a wipe and the next pull", () => {
  let run = replay(
    registration,
    opening->Array.concat([
      chat(4.0, "wipe"),
      position(5.0),
      chat(6.0, "start"),
      chat(7.0, "probe"),
    ]),
  )
  equal(firstValues(run.session), available)
})

@get external rawKind: unknown => string = "kind"
@get external sourceId: unknown => string = "sourceId"
Vitest.verify("invalidates positions when the encounter root is replaced", () => {
  let root = event => rawKind(event) == "StartsUsing" ? Some(sourceId(event)) : None
  let scoped = EncounterCompiler.compileEncounter(
    {
      ...definition,
      rootActor: Replay.raw(root),
      triggers: [probe("StartsUsing", {"abilityId": "ABCD"})],
    },
    None,
    catalogs,
  )
  let run = replay(scoped, [zone, position(2.0), cast(3.0, "40000001"), cast(4.0, "40000002")])
  equal(at(run.frames, 2)->firstValues, available)
  equal(at(run.frames, 3)->firstValues, invalidated)
})

Vitest.verify(
  "invalidates the encounter view on player replacement without clearing territory positions",
  () => {
    let run = replay(
      registration,
      opening->Array.concat([
        F.log(4.0, 10.0, "ChangePrimaryPlayer 02:10000001:First"),
        F.log(5.0, 10.0, "ChangePrimaryPlayer 02:10000002:Second"),
        chat(6.0, "probe"),
      ]),
    )
    equal(firstValues(run.session), invalidated)
  },
)

[
  chat(4.0, "wipe"),
  chat(4.0, "end"),
  Driver.wire({"kind": "reset", "sequence": 4.0, "elapsedMs": 10.0}),
]->Array.forEach(boundary =>
  Vitest.verify(
    `invalidates old positions by sequence at an encounter boundary: ${Driver.json(boundary)}`,
    () => {
      let run = replay(
        registration,
        opening->Array.concat([boundary, chat(5.0, "probe"), position(6.0), chat(7.0, "probe")]),
      )
      equal(at(run.frames, 4)->firstValues, invalidated)
      equal(firstValues(run.session), available)
      equal(run.session.contentFailures, [])
    },
  )
)

Vitest.verify(
  "keeps encounter floors independent while the router shares territory evidence",
  () => {
    let other = EncounterCompiler.compileEncounter(
      {...definition, id: "other", resetOn: []},
      None,
      catalogs,
    )
    let first = EncounterCompiler.compileEncounter(definition, None, catalogs)
    let entries = [first, other]->Array.map((entry): EncounterRouter.route => {
      {id: entry.id, encounter: EncounterCompiler.unknown(entry.encounter), zoneIds: entry.zoneIds}
    })
    let inputs =
      [zone, position(2.0), chat(3.0, "probe"), chat(4.0, "wipe"), chat(5.0, "probe")]->Array.map(
        routedInput("scope", _),
      )
    let current = Replay.runRouted(entries, "scope", inputs, None).current
    equal(
      current.session.alerts->Array.map(alert => {
        {"contentId": alert.SessionFrame.contentId, "values": renderValues(alert)}
      }),
      [
        {
          "contentId": "position-scope",
          "values": {"encounter": "invalidated", "territory": "available"},
        },
        {"contentId": "other", "values": {"encounter": "available", "territory": "available"}},
      ],
    )
    Vitest.expect(at(current.sessions, 0).session.world)->same(
      at(current.sessions, 1).session.world,
    )
  },
)
