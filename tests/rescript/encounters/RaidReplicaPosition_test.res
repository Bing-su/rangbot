open EncounterTimelineScenario

external positionView: WorldState.queries => PositionEvidence.world = "%identity"

let observe = (world, text, elapsedMs, sequence) =>
  WorldState.observeActor(
    world,
    LogInput.read(`[12:00:00.000] ${text}`).parsed->LogInput.observation->Option.getOrThrow,
    {elapsedMs, sequence},
  )
let views = (world, atMs) => WorldState.queries(world, atMs, None)->positionView
let observed = observe(WorldState.empty, "271 10F:40000010:0:00:00:100:145:0", 100.0, 1.0)
let view = views(observed, 200.0)
let replica: PositionEvidence.reference = {
  id: "40000010",
  generation: view.actor(Some("40000010")).generation->Null.fromOption,
}
let query = (sampledAtMs, ~heading=?, ()) => Some(
  PositionQuery.outcome(
    PositionQuery.Positions({
      positions: [{actorId: replica.id, sampledAtMs, x: 120.0, y: 165.0, ?heading}],
    }),
  ),
)
let request = (replicas, view, required) =>
  ReplicaPosition.replicaRequest(replicas->Array.map(Null.make), view, required)
let point = ReplicaPosition.replicaPoint

[
  "261 105:Remove:40000010",
  "RemoveCombatant 04:40000010:Actor:0:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0",
]->Array.forEach(line =>
  check(
    "replica-position",
    `rejects a late query after an unknown-generation replica leaves via ${line}`,
    () => {
      let removed = observe(observed, line, 150.0, 2.0)->views(200.0)
      equal(replica.generation, Null.null)
      equal(request([replica], removed, None), None)
      equal(point(replica, removed, query(190.0, ~heading=1.0, ()), Some("heading")), None)
    },
  )
)

check("replica-position", "requests only missing replicas and rejects reused identities", () => {
  let missing: PositionEvidence.reference = {id: "40000011", generation: Null.null}
  equal(request([replica], view, None), None)
  equal(request([replica], view, Some("heading")), None)
  equal(
    request([replica, missing, missing], view, None),
    Some({"actorIds": [missing.id], "maxAgeMs": 1000.0, "timeoutMs": 1000.0}),
  )
  let reused = {
    ...replica,
    generation: Null.make(replica.generation->Null.toOption->Option.getOr(0.0) +. 1.0),
  }
  equal(request([missing, reused], view, None), None)
  equal(point(reused, view, query(150.0, ~heading=1.0, ()), None), None)
})

check(
  "replica-position",
  "requests missing facing without imposing it on coordinate-only consumers",
  () => {
    let current =
      observe(observed, "261 105:Change:40000010:PosX:100:PosY:145:PosZ:0", 150.0, 2.0)->views(
        200.0,
      )
    equal(request([replica], current, None), None)
    equal(
      request([replica], current, Some("heading")),
      Some({
        "actorIds": [replica.id],
        "maxAgeMs": 1000.0,
        "timeoutMs": 1000.0,
        "required": ["heading"],
      }),
    )
    equal(point(replica, current, None, Some("heading")), None)
    partial(
      point(replica, current, query(190.0, ~heading=1.0, ()), Some("heading")),
      {"x": 120.0, "heading": 1.0},
    )
  },
)

[(29999.0, true), (30000.0, true), (30001.0, false)]->Array.forEach(((ageMs, available)) =>
  check(
    "replica-position",
    `at age ${Driver.text(ageMs)} ms, observed position availability is ${Driver.text(available)}`,
    () => {
      let current = views(observed, 100.0 +. ageMs)
      equal(request([replica], current, None)->Option.isNone, available)
      equal(point(replica, current, None, None)->Option.isSome, available)
    },
  )
)

check(
  "replica-position",
  "selects the newest usable sample and keeps observations on a timestamp tie",
  () => {
    partial(point(replica, view, query(99.0, ~heading=1.0, ()), None), {"x": 100.0, "heading": 0.0})
    partial(
      point(replica, view, query(100.0, ~heading=1.0, ()), None),
      {"x": 100.0, "heading": 0.0},
    )
    partial(
      point(replica, view, query(150.0, ~heading=1.0, ()), None),
      {"x": 120.0, "heading": 1.0},
    )
  },
)

check(
  "replica-position",
  "uses older observed heading only when the caller requires heading",
  () => {
    partial(point(replica, view, query(150.0, ()), None), {"x": 120.0, "heading": None})
    partial(point(replica, view, query(150.0, ()), Some("heading")), {"x": 100.0, "heading": 0.0})
    let empty = views(WorldState.empty, 200.0)
    let unobserved = {...replica, generation: Null.null}
    equal(point(unobserved, empty, None, None), None)
    partial(point(unobserved, empty, query(150.0, ()), None), {"x": 120.0})
  },
)
