module Effects = StatusEffects
module Check = LogTest.Check
let equal = LogTest.equal
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
external raw: 'value => unknown = "%identity"
external status: LogEventTypes.statusApplication => WorldLog.event = "%identity"
@module("fast-check")
external pair: (Check.generator<'a>, Check.generator<'b>) => Check.generator<('a, 'b)> = "tuple"
@module("fast-check")
external fourArguments: (
  Check.generator<'a>,
  Check.generator<'b>,
  Check.generator<'c>,
  Check.generator<'d>,
  ('a, 'b, 'c, 'd) => unit,
) => Check.property = "property"
@module("fast-check")
external assertProperty: Check.property => unit = "assert"

let interval = (start, finish) => Check.integer({"min": start, "max": finish})
let step = (previous, line, sequence) =>
  CombatSession.step(previous, raw(CombatInputFixture.log(sequence, sequence, line)))
let initial = () => CombatSession.create(raw({"zoneId": "123"}), None)
let enter = sequence => step(initial(), "Territory 01:123:Example", sequence)
let world = (session: SessionFrame.t, at) => WorldState.queries(session.world, at, None)
let gain = "StatusAdd 1A:D71:Effect:1.00:40000001:Boss:10000001:Player:0A:50000:60000"
let loss = "StatusRemove 1E:D71:Effect:0.00:40000001:Boss:10000001:Player:0A:50000:60000"
let identity: Effects.identity = {effectId: "D71", sourceId: "40000001", targetId: "10000001"}
let kind = (result, expected) => matches(result, {"kind": expected})

let gained = (
  {sourceId, targetId, effectId}: Effects.identity,
  seconds,
): LogEventTypes.statusApplication => GainsEffect({
  time: "12:00:00.000",
  count: "01",
  effect: "Effect",
  effectId,
  source: "Boss",
  sourceId,
  target: "Player",
  targetId,
  durationMs: seconds *. 1000.0,
  sourceMaxHp: Null.null,
  targetMaxHp: 60000.0,
})
let lost = (
  {sourceId, targetId, effectId}: Effects.identity,
): LogEventTypes.statusApplication => LosesEffect({
  time: "12:00:00.000",
  count: "01",
  effect: "Effect",
  effectId,
  source: "Boss",
  sourceId,
  target: "Player",
  targetId,
})

Vitest.verify(
  "isolates generated effect identities and expires each application at its deadline",
  () => {
    assertProperty(
      fourArguments(
        pair(interval(1073741825.0, 1207959551.0), interval(1207959552.0, 1342177279.0)),
        pair(interval(268435457.0, 402653183.0), interval(402653184.0, 536870911.0)),
        pair(interval(1.0, 32767.0), interval(32768.0, 65535.0)),
        interval(1.0, 3600.0),
        (
          (firstSource, secondSource),
          (firstTarget, secondTarget),
          (firstEffect, secondEffect),
          seconds,
        ) => {
          let identity: Effects.identity = {
            sourceId: Check.hex(firstSource),
            targetId: Check.hex(firstTarget),
            effectId: Check.hex(firstEffect),
          }
          let unrelated = [
            {...identity, sourceId: Check.hex(secondSource)},
            {...identity, targetId: Check.hex(secondTarget)},
            {...identity, effectId: Check.hex(secondEffect)},
          ]
          let observed =
            [identity]
            ->Array.concat(unrelated)
            ->Array.reduceWithIndex(
              Effects.empty,
              (state, ids, index) =>
                Effects.observe(
                  state,
                  status(gained(ids, seconds)),
                  {elapsedMs: 0.0, sequence: Int.toFloat(index + 1)},
                ),
            )
          let removed = Effects.observe(
            observed,
            status(lost(identity)),
            {elapsedMs: 1.0, sequence: 5.0},
          )
          let query: Effects.freshness = {elapsedMs: 1.0, applicationSequence: None}
          kind(Effects.lookup(removed, identity, query), "removed")
          unrelated->Array.forEach(ids => kind(Effects.lookup(removed, ids, query), "active"))
          kind(Effects.lookup(observed, identity, query), "active")
          kind(
            Effects.lookup(observed, identity, {...query, elapsedMs: seconds *. 1000.0 -. 1.0}),
            "active",
          )
          kind(
            Effects.lookup(observed, identity, {...query, elapsedMs: seconds *. 1000.0}),
            "estimatedExpired",
          )
          let alternate: Effects.identity = {
            sourceId: "00" ++ String.toUpperCase(identity.sourceId),
            targetId: "00" ++ String.toUpperCase(identity.targetId),
            effectId: "00" ++ String.toUpperCase(identity.effectId),
          }
          equal(
            Effects.lookup(observed, alternate, query),
            Effects.lookup(observed, identity, query),
          )
        },
      ),
    )
  },
)

Vitest.verify("tracks effect applications independently by target, effect and source", () => {
  let first = step(enter(1.0), gain, 2.0)
  let second = step(
    first,
    "StatusAdd 1A:D71:Effect:1.00:40000002:Boss:10000001:Player:0A:50000:60000",
    3.0,
  )
  let removed = step(second, loss, 4.0)
  let refreshed = step(removed, gain, 5.0)
  let departed = step(refreshed, "261 105:Remove:10000001", 6.0)
  let ids = {...identity, effectId: "0d71"}
  let query = world(removed, removed.elapsedMs)
  matches(
    query.statusEffect(ids, Some(2.0)),
    {
      "kind": "removed",
      "observation": {"applicationSequence": 2, "sequence": 4},
    },
  )
  kind(query.statusEffect({...ids, sourceId: "40000002"}, None), "active")
  matches(
    world(refreshed, 5.0).latestStatusApplication("0010000001", ["00d71"]),
    {
      "event": {"effectId": "D71", "sourceId": "40000001", "targetId": "10000001"},
      "sequence": 5,
    },
  )
  kind(world(first, 1002.0).statusEffect(ids, None), "estimatedExpired")
  matches(
    world(refreshed, 5.0).statusEffect(ids, None),
    {"kind": "active", "observation": {"sequence": 5}},
  )
  matches(
    world(refreshed, 5.0).statusEffect(ids, Some(2.0)),
    {
      "kind": "differentApplication",
      "observation": {"applicationSequence": 5},
    },
  )
  equal(world(departed, 6.0).statusEffect(ids, None), Effects.Unobserved({}))
})

["Add:10000001:Name:Replacement", "Remove:10000001"]->Array.forEach(boundary => {
  Vitest.verify(`keeps status snapshots separate and drops target evidence on ${boundary}`, () => {
    let observed = step(enter(1.0), gain, 2.0)
    let snapshot = step(observed, "StatusList3 2A:10000001:Player:0A0168:41F00000:E0000000", 3.0)
    let query = world(snapshot, 3.0)
    let departed = world(step(snapshot, "261 105:" ++ boundary, 4.0), 4.0)
    matches(
      query.statusSnapshot("0010000001", StatusList3),
      {
        "coverage": "unknown",
        "elapsedMs": 3,
        "event": {"statusWords": ["0A0168", "41F00000", "E0000000"]},
        "sequence": 3,
      },
    )
    equal(query.statusSnapshot("10000001", StatusEffect), None)
    kind(query.statusEffect(identity, None), "active")
    equal(departed.statusSnapshot("0010000001", StatusList3), None)
    equal(departed.statusEffect(identity, None), Effects.Unobserved({}))
  })
})

Vitest.verify("retains an observed loss when the recording missed its application", () => {
  let removed = step(enter(0.0), loss, 1.0)
  let query = world(removed, 1.0)
  matches(
    query.statusEffect(identity, Some(0.0)),
    {
      "kind": "unpairedRemoval",
      "observation": {"applicationSequence": None, "sequence": 1},
    },
  )
  equal(query.statusEffect(identity, None), query.statusEffect(identity, Some(0.0)))
})

Vitest.verify("the current personal effect respects identity, scope, removal and expiry", () => {
  let unknown = step(enter(1.0), gain, 2.0)
  let player = step(unknown, "ChangePrimaryPlayer 02:10000001:Player", 3.0)
  let observed = step(player, gain, 4.0)
  let ids = ["00d71"]
  equal(world(unknown, 2.0).currentPlayerEffect(ids), None)
  equal(world(player, 3.0).currentPlayerEffect(ids), None)
  equal(WorldState.queries(observed.world, 5.0, Some(4.0)).currentPlayerEffect(ids), Some(identity))
  let reset = WorldState.queries(observed.world, 5.0, Some(5.0))
  equal(reset.currentPlayerEffect(ids), None)
  matches(reset.latestStatusApplication(identity.targetId, ids), {"sequence": 4})
  equal(world(observed, 1003.0).currentPlayerEffect(ids), Some(identity))
  equal(world(observed, 1004.0).currentPlayerEffect(ids), None)
  equal(world(step(observed, loss, 5.0), 5.0).currentPlayerEffect(ids), None)
})
