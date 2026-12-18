open EncounterDefinition
let equal = LogTest.equal
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
external raw: 'value => unknown = "%identity"

type target = {targetId: string, target: string}
type generation = {targetGeneration?: float}
type reference = {actor: Null.t<ActorView.reference>}
type context<'capture> = {world: WorldState.queries, event: target, capture?: 'capture}
let recipient = (world: WorldState.queries, event: target) => world.actor(Some(event.targetId))
let selector: castMatch = {abilityId: One("934A")}
let compile = (id, rule, catalogs) => {
  let definition = compilerInput({id, zoneId: Zone("86"), triggers: [rule]})
  raw(EncounterCompiler.compileEncounter(definition, None, catalogs).encounter)
}

// Exercise actor capture through compilation, ordered receipt and delayed execution.
let reminder = bindPositionCast({
  id: "healer-reminder",
  eventKind: StartsUsing,
  match: selector,
  delayMs: Fixed(10.0),
  capture: ({world, event}: context<generation>): generation => {
    targetGeneration: ?recipient(world, event).generation,
  },
  guard: ({world, event, ?capture}: context<generation>) => {
    let current = recipient(world, event)
    current.generation->Option.isSome &&
    current.generation == (capture->Option.getOrThrow).targetGeneration &&
    current.isRole("tank", None) &&
    world.player.isRole("healer", None)
  },
  alert: authoredAlert("heal"),
  resolve: ({event}) => dict{"player": event.target},
})
let encounter = compile(
  "actor-job-reminder",
  reminder,
  {
    en: "[messages]\nheal = \"Prepare to heal {{player}}\"",
    ko: "[messages]\nheal = \"{{player, josa-을/를}} 회복할 준비\"",
  },
)

let referenceReminder = bindPositionCast({
  id: "reminder",
  eventKind: StartsUsing,
  match: selector,
  capture: ({world, event}: context<reference>): reference => {
    actor: recipient(world, event).reference,
  },
  guard: ({world, event, ?capture}: context<reference>) =>
    recipient(world, event).matchesReference((capture->Option.getOrThrow).actor),
  delayMs: Fixed(10.0),
  alert: authoredAlert("ready"),
})
let referenceEncounter = compile(
  "actor-reference-reminder",
  referenceReminder,
  {
    en: "[messages]\nready = \"Ready\"",
    ko: "[messages]\nready = \"준비\"",
  },
)
let sourceId = "actor-job-trigger"
let log = (line, sequence, elapsedMs) =>
  raw({
    "sourceId": sourceId,
    "kind": "log",
    "imported": false,
    "sequence": sequence,
    "elapsedMs": elapsedMs,
    "line": "[12:00:00.000] " ++ line,
  })
let stats = job =>
  "PlayerStats 0C:" ++
  Int.toString(
    job,
  ) ++ ":5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF"
let zone = raw({
  "sourceId": sourceId,
  "kind": "zoneSnapshot",
  "zoneId": "86",
  "elapsedMs": 0,
  "sequence": 1,
})
let cast = "StartsCasting 14:40000001:Black Cat:934A:Biscuit Maker:10000002:Tank:5.0:0:0:0:0"
let beginning = [
  zone,
  log(stats(24), 2, 1),
  log("261 105:Add:10000002:Job:19", 3, 2),
  log(cast, 4, 3),
]
let tick = sequence =>
  raw({"sourceId": sourceId, "kind": "tick", "elapsedMs": 13, "sequence": sequence})
let replay = (encounter, inputs) =>
  Replay.runOrdered(encounter, sourceId, inputs, None).current.session
let after = (initial, lines, first) =>
  initial
  ->Array.concat(lines->Array.mapWithIndex((line, index) => log(line, index + first, 5)))
  ->Array.concat([tick(lines->Array.length + first)])

[
  ("unchanged", [], true),
  ("removed", ["261 105:Remove:10000002"], false),
  ("added then removed", ["261 105:Add:10000002", "261 105:Remove:10000002"], false),
  (
    "added with invalid job",
    ["261 105:Add:10000002", "261 105:Change:10000002:Job:invalid"],
    false,
  ),
]->Array.forEach(((label, lines, expected)) => {
  Vitest.verify(
    `does not revive delayed work with an initially unobserved target (${label})`,
    () => {
      let session = replay(referenceEncounter, after([zone, log(cast, 2, 3)], lines, 3))
      equal(session.contentFailures, [])
      equal(session.alerts->Array.map(alert => alert.messageKey), expected ? ["ready"] : [])
    },
  )
})

[
  ("unchanged", [], true),
  ("changed tank job", ["261 105:Change:10000002:Job:21"], true),
  ("changed role", ["261 105:Change:10000002:Job:24"], false),
  ("replaced tank", ["261 105:Remove:10000002", "261 105:Add:10000002:Job:19"], false),
  ("changed player role", [stats(25)], false),
]->Array.forEach(((label, lines, expected)) => {
  Vitest.verify(`rechecks current roles and target generation at the deadline (${label})`, () => {
    let session = replay(encounter, after(beginning, lines, 5))
    equal(session.contentFailures, [])
    let output =
      session.alerts->Array.map(alert => {"messageKey": alert.messageKey, "values": alert.values})
    equal(output, expected ? [{"messageKey": "heal", "values": {"player": "Tank"}}] : [])
  })
})

Vitest.verify("does not let a later observation travel back across a crossed deadline", () => {
  let session = replay(encounter, beginning->Array.concat([log("261 105:Remove:10000002", 5, 20)]))
  matches(session.alerts, [{"messageKey": "heal", "dueMs": 13}])
})

Vitest.verify(
  "lets a removal at the deadline invalidate the target before the closing tick",
  () => {
    let session = replay(
      encounter,
      beginning->Array.concat([log("261 105:Remove:10000002", 5, 13), tick(6)]),
    )
    equal(session.alerts, [])
  },
)

Vitest.verify("uses the same actor observations through live adapter steps and replay", () => {
  let inputs = beginning->Array.concat([tick(5)])
  let recorded = replay(encounter, inputs)
  let live = (
    inputs->Array.reduce(InputAdapter.create(encounter, sourceId, None), (state, input) =>
      InputAdapter.step(state, input).state
    )
  ).session
  equal(live.alerts, recorded.alerts)
  equal(live.world, recorded.world)
})
