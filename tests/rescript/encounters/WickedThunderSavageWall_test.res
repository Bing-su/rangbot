module F = LightHeavyweightFixture
module Raid = WickedThunderSavageFixture
open F

let verify = (title, run) => check(Raid.raid, title, run)
let run = events => Raid.report(events, ())
let cast = Raid.cast
let hitBoss = id => Raid.hit(id, Raid.boss, ())
let fromEnd = (result: Driver.driver, offset) =>
  alerts(result, result.frames->Array.length - offset)

verify("recovers wall-boss marker interpretation from Cross Tail damage", () => {
  let result = run([
    line(100.0, hitBoss("95F2")),
    line(200.0, "TargetIcon 1B:10000001:Player:0000:0000:013C:0000:0000:0000"),
  ])
  partial(result.session.alerts, [{"messageKey": "global.healerGroups"}])
})
verify("recovers Sunrise debuffs without replaying or regressing phase initialization", () => {
  let result = run([
    line(100.0, hitBoss("9622")),
    line(200.0, Input.gain("FA0", Raid.boss, Raid.player, Some("00"), Some(23.0))),
  ])
  partial(result.session.alerts, [{"messageKey": "sunriseDebuffyellowShort"}])
  result.log(300.0, hitBoss("9622"))->ignore
  result.log(400.0, cast("9622"))->ignore
  result.log(500.0, hitBoss("95F2"))->ignore
  result.log(600.0, cast("9623"))->ignore
  partial(
    result.session.sharedState,
    {
      "phase": "sunrise",
      "sabbathSequence": 1,
      "sunrise": {"debuff": {"color": "yellow", "long": false}},
    },
  )
  result.log(700.0, "Director 21:80034E6C:4000000F:4D0:00:00:00")->ignore
  result.log(800.0, hitBoss("95F2"))->ignore
  partial(result.session.sharedState, {"phase": "crosstail", "sabbathSequence": 1})
})
[
  ("9602", "fireLeft"),
  ("9603", "iceLeft"),
  ("9604", "fireRight"),
  ("9605", "iceRight"),
]->Array.forEach(((id, effect)) =>
  verify(`stores ${id} and recalls it at both tail thrusts`, () => {
    let result = run([
      line(100.0, cast(id)),
      line(200.0, cast("9606")),
      line(300.0, cast("9607")),
      line(400.0, cast(id)),
    ])
    equal(fromEnd(result, 4), [])
    partial(fromEnd(result, 3), [{"messageKey": "tail." ++ effect}])
    partial(fromEnd(result, 2), [{"messageKey": "tail." ++ effect}])
    partial(
      result.session.alerts,
      [{"messageKey": "aetherialStored", "values": {"effect": effect}}],
    )
  })
)
verify(
  "requires storage evidence before calling a tail conversion after a mid-combat start",
  () => {
    let frame = run([line(100.0, cast("9606"))]).session
    equal(frame.alerts, [])
    equal(frame.ruleTrace->Array.some(trace => trace.reason == "insufficientEvidence"), true)
  },
)
[
  (19, 3000.0, "tankLimitBreak"),
  (24, 1000.0, "global.bigAoe"),
  (23, 1000.0, "global.bigAoe"),
]->Array.forEach(((job, delay, key)) =>
  verify("uses the Cross Tail delay for job " ++ Int.toString(job), () => {
    let result = run([
      line(10.0, "261 105:Change:10000001:Job:" ++ Int.toString(job)),
      line(100.0, cast("95F2")),
      pause(99.0 +. delay),
      pause(100.0 +. delay),
    ])
    equal(fromEnd(result, 2), [])
    partial(result.session.alerts, [{"messageKey": key}])
  })
)
[
  ("95F9", "swordSidesBack"),
  ("95FA", "swordFrontBack"),
  ("95FB", "swordFrontSides"),
]->Array.forEach(((id, key)) =>
  verify(`calls the safe region for sword quiver ${id}`, () => {
    partial(run([line(100.0, hitBoss(id))]).session.alerts, [{"messageKey": key}])
  })
)

type mustardTarget = Tank | Receiver | Kindling
let party = Array.fromInitializer(~length=8, index => {
  let number = Int.toString(index + 1)
  actor("1000000" ++ number, "Member " ++ number)
})
let roster = Driver.wire({
  "kind": "overlayEvent",
  "sequence": 3,
  "elapsedMs": 0,
  "payload": Driver.json({
    "type": "PartyChanged",
    "party": party->Array.mapWithIndex((member, index) => {
      {
        "id": member.Input.id,
        "name": member.name,
        "worldId": 1,
        "job": 19,
        "level": 100,
        "inParty": true,
        "contentId": 0,
        "flags": 1,
        "objectId": 0x10000001 + index,
        "territoryType": 1232,
        "partyType": "Party",
      }
    }),
    "partyInfo": {
      "allianceFlags": 0,
      "currentPartyFlags": 0,
      "memberCount": 8,
      "partyId": 0,
      "partyId_2": 0,
      "partyLeaderIndex": 0,
    },
  }),
})
let mustard = (
  self,
  ~missing=false,
  ~hasRoster=true,
  ~incompletePacket=false,
  ~foreign=false,
  (),
) => {
  let tanks = self == Tank ? [0, 1] : [1, 2]
  let kindling = self == Kindling ? [0, 3, 4, 5] : [3, 4, 5, 6]
  let hits =
    tanks
    ->Array.map(index => ("961F", index))
    ->Array.concat(kindling->Array.map(index => ("9620", index)))
  if missing {
    hits->Array.pop->ignore
  }
  let inputs = hasRoster ? Raid.inputs([])->Array.concat([roster]) : Raid.inputs([])
  let result = withInputs(Raid.raid, inputs, ())
  hits->Array.forEach(((id, index)) => {
    let member = party->Array.get(index)->Option.getOrThrow(~message="Missing mustard target")
    let target = foreign && index == 6 ? actor("10000009", "Visitor") : member
    let line = if incompletePacket && index == 6 {
      Input.action(id, Raid.boss, Some({target, targetIndex: 0.0, targetCount: 2.0}))
    } else {
      Raid.hit(id, target, ())
    }
    result.log(100.0, line)->ignore
  })
  result.tick(300.0)
}
verify("names both unhit mustard receivers from the full party roster", () => {
  partial(
    mustard(Tank, ()).alerts,
    [{"messageKey": "mustardPass", "values": {"to": "Member 3, Member 8"}}],
  )
})
verify("calls the eligible receiver and leaves kindling victims quiet", () => {
  partial(mustard(Receiver, ()).alerts, [{"messageKey": "mustardGet"}])
  equal(mustard(Kindling, ()).alerts, [])
})
verify("requires complete hits and party evidence before nominating receivers", () => {
  equal(mustard(Receiver, ~missing=true, ()).alerts, [])
  equal(mustard(Tank, ~hasRoster=false, ()).alerts, [])
})

verify("late Kindling rows cannot supply a missing victim in a later Mustard group", () => {
  let result = withInputs(Raid.raid, Raid.inputs([])->Array.concat([roster]), ())
  let member = index => party->Array.get(index)->Option.getOrThrow(~message="Missing victim")
  let old = Raid.hit("9620", member(6), ())
  result.log(100.0, Raid.hit("961F", member(1), ()))->ignore
  result.log(120.0, old)->ignore
  equal(result.tick(300.0).alerts, [])
  result.log(3000.0, Raid.hit("961F", member(1), ()))->ignore
  result.log(3010.0, Raid.hit("961F", member(2), ()))->ignore
  [3, 4, 5]->Array.forEach(index => result.log(3020.0, Raid.hit("9620", member(index), ()))->ignore)
  result.log(3050.0, old)->ignore
  equal(result.tick(3200.0).alerts, [])
})

verify("six names do not prove Mustard eligibility if a packet is incomplete", () => {
  equal(mustard(Receiver, ~incompletePacket=true, ()).alerts, [])
})
verify("an outsider cannot replace a missing party victim in Mustard", () => {
  equal(mustard(Receiver, ~foreign=true, ()).alerts, [])
})

verify("a new Mustard cast cancels the old deadline and opens a fresh collection", () => {
  let result = withInputs(Raid.raid, Raid.inputs([])->Array.concat([roster]), ())
  result.log(100.0, Raid.hit("961F", Raid.player, ()))->ignore
  result.log(150.0, cast("961E"))->ignore
  [1, 2, 3, 4, 5, 6]->Array.forEach(index => {
    let member = party->Array.get(index)->Option.getOrThrow(~message="Missing victim")
    result.log(200.0, Raid.hit(index < 3 ? "961F" : "9620", member, ()))->ignore
  })
  equal(result.tick(300.0).alerts, [])
  partial(result.tick(400.0).alerts, [{"messageKey": "mustardGet"}])
})

verify("calls Sword Quiver safe spots once for a multi-target execution", () => {
  let (first, late) = Input.twoTargetRows("95F9", Raid.boss, "2211")
  let result = run([line(100.0, late)])
  partial(result.session.alerts, [{"messageKey": "swordSidesBack"}])
  equal(result.log(110.0, first).alerts, [])
})
