module World = WorldState
module Positions = ActorPositions
module Check = LogTest.Check
let equal = LogTest.equal
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
let views = (world, now) => World.queries(world, now, None)
let actor = (view: World.queries, id) => view.actor(Some(id))
let line = body => LogTest.parse("[12:00:00.000] " ++ body)->LogInput.observation->Option.getOrThrow
let receipt = (elapsedMs, sequence): WorldLog.receipt => {elapsedMs, sequence}
let observeActor = (world, body, elapsedMs, sequence) =>
  World.observeActor(world, line(body), receipt(elapsedMs, sequence))

@send external throws: (Vitest.matcher, 'expected) => unit = "toThrow"
@val external rangeError: unknown = "RangeError"
@module("fast-check")
external optional: (
  Check.generator<'value>,
  {"nil": option<'value>},
) => Check.generator<option<'value>> = "option"
@set external overwrite: (Actor.t, string) => unit = "position"

module Freshness = {
  let receipt: World.source = {kind: OverlayEvent, elapsedMs: 10.0, sequence: 1.0}
  let observed =
    World.observe(
      World.empty,
      receipt,
      OverlayInput.read("{\"type\":\"InCombat\",\"inACTCombat\":false,\"inGameCombat\":true}"),
    )->World.observeLocalJob(
      23,
      {elapsedMs: receipt.elapsedMs, sequence: receipt.sequence},
      PlayerStats,
    )

  Vitest.verify(
    "uses receipt age and the same inclusive freshness boundary for combat, job and capabilities",
    () => {
      let ages = Check.integer({"min": 0.0, "max": 1000000.0})
      Check.verify(
        Check.twoArguments(ages, optional(ages, {"nil": None}), (ageMs, maxAgeMs) => {
          let view = views(observed, receipt.elapsedMs +. ageMs)
          let available = maxAgeMs->Option.mapOr(true, maximum => ageMs <= maximum)
          let expected = available ? "available" : "stale"
          matches(view.combatState(maxAgeMs), {"kind": expected, "ageMs": ageMs})
          matches(view.player.job(maxAgeMs), {"kind": expected, "ageMs": ageMs})
          equal(view.player.hasCapability("cleanse", maxAgeMs), available)
        }),
        {
          "numRuns": 100,
          "examples": [(0.0, Some(0.0)), (10.0, Some(10.0)), (11.0, Some(10.0)), (990.0, None)],
        },
      )
    },
  )

  Vitest.verify("keeps missing evidence unobserved", () => {
    let view = views(World.empty, 0.0)
    equal(view.combatState(Some(0.0)), {"kind": "unobserved"})
    equal(view.player.job(Some(0.0)), {"kind": "unobserved"})
  })

  [-1.0, 0.5, Float.Constants.nan, Float.Constants.positiveInfinity]->Array.forEach(maximum => {
    Vitest.verify(
      "rejects invalid age " ++ Float.toString(maximum) ++ " even without evidence",
      () => {
        let view = views(World.empty, 0.0)
        (() => view.combatState(Some(maximum)))->Vitest.expect->throws(rangeError)
        (() => view.player.job(Some(maximum)))->Vitest.expect->throws(rangeError)
      },
    )
  })
}

module Combat = {
  @val @scope("JSON") external stringify: 'value => string = "stringify"
  let observe = (previous, sequence, active) => {
    let source: World.source = {kind: OverlayEvent, elapsedMs: sequence *. 100.0, sequence}
    let event = {"type": "InCombat", "inACTCombat": true, "inGameCombat": active}
    World.observe(previous, source, event->stringify->OverlayInput.read)
  }

  Vitest.verify(
    "retains the observed entry across refreshes without inventing one from an initial snapshot",
    () => {
      equal(views(observe(World.empty, 1.0, true), 100.0).combatStart(), None)
      let idle = observe(World.empty, 1.0, false)
      let entered = observe(idle, 2.0, true)
      let refreshed = observe(entered, 3.0, true)
      let start = Some(receipt(200.0, 2.0))
      equal(views(refreshed, 300.0).combatStart(), start)
      equal(World.queries(refreshed, 300.0, Some(3.0)).combatStart(), None)
      equal(World.queries(refreshed, 300.0, Some(2.0)).combatStart(), start)
      equal(views(observe(refreshed, 4.0, false), 400.0).combatStart(), None)
      equal(views(entered, 400.0).combatStart(), start)
    },
  )
}

module Identity = {
  let id = "400000AB"
  let memory = (change, fields) => "261 105:" ++ change ++ ":" ++ id ++ fields

  Vitest.verify("forks actor replacement and player changes from the same observations", () => {
    let gain = "StatusAdd 1A:D71:Effect:1.00:40000001:Boss:400000AB:Target:0A:50000:60000"
    let base =
      World.empty
      ->observeActor(memory("Add", ":Job:36"), 1.0, 1.0)
      ->observeActor(gain, 2.0, 2.0)
      ->observeActor("261 105:Add:400000AC:Job:23", 3.0, 3.0)
    let replaced = observeActor(base, memory("Add", ""), 4.0, 4.0)
    let switched = World.clearPlayer(base, LostOrReplaced)
    let row = (world, id) => ActorStore.read(World.actors(world).records, id)
    let latest = world => views(world, 4.0).latestStatusApplication(id, ["D71"])
    equal(latest(replaced), None)
    equal(latest(switched)->Option.isSome, true)
    equal(row(switched, id).job, None)
    equal(row(base, id).job->Option.isSome, true)
    equal(latest(base)->Option.isSome, true)
    equal(row(base, "400000AC") === row(replaced, "400000AC"), true)
  })

  Vitest.verify(
    "compares canonical identities without requiring a job or position observation",
    () => {
      let current = views(World.empty, 0.0)
      let actor = actor(current, "ab")
      equal(actor.id, Some("000000AB"))
      equal(actor.matches("000000aB"), true)
      equal(actor.matches("ac"), false)
      matches(actor.job(None), {"kind": "unobserved"})
      equal(actor.isJob("BLU", None), false)
      equal(actor.reference, {"id": "000000AB", "generation": Null.null})
      equal(actor.matchesReference(actor.reference), true)
    },
  )

  Vitest.verify("matches a job only while the observation is fresh", () => {
    let observed = observeActor(World.empty, memory("Add", ":Job:36"), 10.0, 1.0)
    let actor = actor(views(observed, 20.0), id)
    equal(actor.isJob("BLU", Some(10.0)), true)
    equal(actor.isJob("BLU", Some(9.0)), false)
    equal(actor.isJob("PLD", None), false)
  })

  [None, Some(""), Some("00000000"), Some("E0000000")]->Array.forEach(unavailable => {
    Vitest.verify(
      "keeps unavailable identity " ++
      unavailable->Option.getOr("undefined") ++ " distinct from another unavailable identity",
      () => {
        let current = views(World.empty, 0.0)
        let missing = current.actor(unavailable)
        equal(missing.id, None)
        equal(missing.reference, Null.null)
        equal(missing.matchesReference(Null.null), false)
        equal(missing.matchesOptional(unavailable), false)
        equal(current.player.matchesOptional(unavailable), false)
        equal(actor(current, "AB").matchesOptional(unavailable), false)
      },
    )
  })

  Vitest.verify("keeps captured references bound to their original actor generation", () => {
    let initial = observeActor(World.empty, memory("Add", ""), 1.0, 1.0)
    let before = actor(views(initial, 1.0), id)
    let removed = observeActor(initial, memory("Remove", ""), 2.0, 2.0)
    let replacement = observeActor(removed, memory("Add", ""), 3.0, 3.0)
    equal(actor(views(replacement, 3.0), "400000ab").matchesReference(before.reference), false)
    equal(before.matchesReference(before.reference), true)
    equal(LogTest.frozen(before.reference), true)
  })

  Vitest.verify("binds player comparison to the callback snapshot", () => {
    let before = views(World.empty, 0.0)
    let observed = World.observePlayer(
      World.empty,
      Some("ab"),
      {elapsedMs: 1.0, sequence: Some(1.0)},
    )
    let after = views(observed, 1.0)
    equal(before.player.matches("ab"), false)
    equal(after.player.matches("ab"), true)
    let changed = World.observePlayer(observed, Some("ac"), {elapsedMs: 2.0, sequence: Some(2.0)})
    equal(views(changed, 2.0).player.matches("ab"), false)
    equal(after.player.matches("ab"), true)
  })

  [
    "261 105:Remove:400000AB",
    "RemoveCombatant 04:400000AB:Actor:0:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0",
  ]->Array.forEach(removal => {
    Vitest.verify(`does not revive an unobserved reference after ${removal}`, () => {
      let before = actor(views(World.empty, 0.0), id)
      let initial = observeActor(World.empty, memory("Add", ""), 1.0, 1.0)
      [World.empty, initial]->Array.forEach(
        world => {
          let removed = observeActor(world, removal, 2.0, 2.0)
          let current = actor(views(removed, 2.0), id)
          equal(current.matchesReference(before.reference), false)
          equal(current.reference, Null.null)
          equal(current.generation, None)
          equal(current.job(None), {"kind": "unobserved"})
          let replacement = observeActor(removed, memory("Add", ""), 3.0, 3.0)
          equal(actor(views(replacement, 3.0), id).matchesReference(before.reference), false)
        },
      )
      equal(before.matchesReference(before.reference), true)
    })
  })

  Vitest.verify("does not erase actor identity when a job field is invalid", () => {
    let before = actor(views(World.empty, 0.0), id)
    let added = observeActor(World.empty, memory("Add", ""), 1.0, 1.0)
    let invalid = observeActor(added, memory("Change", ":Job:invalid"), 2.0, 2.0)
    equal(actor(views(invalid, 2.0), id).matchesReference(before.reference), false)
  })
}

module Coordinates = {
  let id = "10FF0001"
  type packet = {
    kind: string,
    lineType: string,
    messageType: string,
    time: string,
    id: string,
    x: float,
    y: float,
    z: float,
    heading: float,
  }
  external position: packet => WorldLog.event = "%identity"
  let first = {
    kind: "ActorSetPos",
    lineType: "271",
    messageType: "271",
    time: "12:00:00.000",
    id,
    x: 100.0,
    y: 117.0,
    z: 0.0,
    heading: 0.0,
  }
  let observed = Positions.observe(Positions.empty, position(first), receipt(100.0, 1.0))
  let at = (elapsedMs, maxAgeMs): Positions.freshness => {elapsedMs, maxAgeMs}
  let available = {"kind": "available"}

  Vitest.verify("keeps the position collection immutable at runtime", () => {
    equal(LogTest.frozen(observed), true)
    equal(LogTest.frozen(observed.byId), true)
    let row = ActorStore.read(observed, id)
    equal(LogTest.frozen(row), true)
    (() => row->overwrite("bad"))->Vitest.expect->throws(/extensible|frozen|read only/)
    matches(Positions.lookup(observed, id, at(100.0, 0.0)), available)
  })

  Vitest.verify("finds an actor position through equivalent ID spellings", () => {
    let positions = Positions.observe(
      Positions.empty,
      position({...first, id: "0000002A"}),
      receipt(100.0, 1.0),
    )
    let now = at(100.0, 0.0)
    matches(Positions.lookup(positions, "2a", now), available)
    matches(Positions.lookup(positions, "00000002A", now), available)
    equal(Positions.lookup(positions, "2b", now), Positions.Unobserved({}))
  })

  Vitest.verify("accepts spawn coordinates without a heading and replaces the earlier pose", () => {
    let spawn = line(
      "AddCombatant 03:10FF0001:Player:24:46:0000:28:World:0:0:30460:30460:10000:10000:0:0:75:110:2:",
    )
    let positions = Positions.observe(observed, spawn, receipt(200.0, 2.0))
    let sample = Positions.lookup(positions, id, at(200.0, 0.0))
    matches(
      sample,
      {
        "kind": "available",
        "observation": {
          "event": {"x": 75, "y": 110, "z": 2, "heading": None},
          "sequence": 2,
        },
      },
    )
    switch sample {
    | Available({observation}) => equal(LogTest.frozen(observation.event), true)
    | _ => JsError.throwWithMessage("Expected spawn position")
    }
  })

  [
    ("PosX:-1.8E-09:PosY:0:PosZ:0:Heading:0", true),
    ("PosX:0:PosY:0:PosZ:0:Heading:0:PosX:0", false),
    ("PosX:0:PosY:0", false),
    ("PosX:1e999:PosY:0:PosZ:0:Heading:0", false),
  ]->Array.forEach(((fields, available)) => {
    Vitest.verify(
      `reads ACT memory numbers while requiring a complete unique sample: ${fields}`,
      () => {
        let event = line("261 105:Change:" ++ id ++ ":" ++ fields)
        let positions = Positions.observe(Positions.empty, event, receipt(200.0, 2.0))
        let result = Positions.lookup(positions, id, at(200.0, 1000.0))
        if available {
          matches(
            result,
            {
              "kind": "available",
              "observation": {
                "event": {"x": -1.8e-9, "y": 0, "z": 0, "heading": 0},
                "sequence": 2,
              },
            },
          )
        } else {
          matches(result, {"kind": "unobserved"})
        }
      },
    )
  })

  let sample = (event, elapsedMs, sequence) =>
    {"event": event, "elapsedMs": elapsedMs, "sequence": sequence}

  Vitest.verify(
    "returns the latest coordinates, heading and receipt without changing older observations",
    () => {
      let event = {...first, x: 75.0, y: 110.0, z: 2.0, heading: Math.Constants.pi}
      let positions = Positions.observe(observed, position(event), receipt(200.0, 2.0))
      equal(
        Positions.lookup(positions, "10ff0001", at(300.0, 1000.0)),
        {
          "kind": "available",
          "ageMs": 100,
          "observation": sample(event, 200, 2),
        },
      )
      equal(
        Positions.lookup(observed, id, at(300.0, 1000.0)),
        {
          "kind": "available",
          "ageMs": 200,
          "observation": sample(first, 100, 1),
        },
      )
    },
  )

  [(1100.0, "available", 1000), (1101.0, "stale", 1001)]->Array.forEach(((
    elapsed,
    kind,
    ageMs,
  )) => {
    Vitest.verify("returns " ++ kind ++ " evidence at " ++ Float.toString(elapsed) ++ " ms", () => {
      equal(
        Positions.lookup(observed, id, at(elapsed, 1000.0)),
        {
          "kind": kind,
          "ageMs": ageMs,
          "observation": sample(first, 100, 1),
        },
      )
    })
  })

  Vitest.verify(
    "invalidates pre-boundary evidence and accepts a new observation at the minimum sequence",
    () => {
      let options: Positions.freshness = {elapsedMs: 300.0, maxAgeMs: 1000.0, minimumSequence: 2.0}
      equal(Positions.lookup(observed, id, options), {"kind": "invalidated", "reason": "encounter"})
      let event = {...first, x: 75.0}
      let updated = Positions.observe(observed, position(event), receipt(250.0, 2.0))
      equal(
        Positions.lookup(updated, id, options),
        {
          "kind": "available",
          "ageMs": 50,
          "observation": sample(event, 250, 2),
        },
      )
    },
  )
}

Vitest.verify("actor shortcuts use the snapshot job even before local identity is known", () => {
  let check = (player: ActorView.t) => {
    equal(player.isTank, player.isRole("tank", None))
    equal(player.isHealer, player.isRole("healer", None))
    equal(player.isDps, player.isRole("dps", None))
    equal(player.isSupport, player.isTank || player.isHealer)
    equal(player.canInterrupt, player.hasCapability("silence", None))
    equal(player.canStun, player.hasCapability("stun", None))
    equal(player.canCleanse, player.hasCapability("cleanse", None))
    equal(player.canFeint, player.hasCapability("feint", None))
  }
  let unknown = views(World.empty, 0.0).player
  check(unknown)
  equal(unknown.isSupport, false)
  equal(ActorView.isKnownNonTank(unknown), false)
  for job in 1 to 50 {
    let observed = World.observeLocalJob(World.empty, job, receipt(10.0, 1.0), PlayerStats)
    let unbound = views(observed, 100.0).player
    check(unbound)
    equal(unbound.id, None)
    equal(unbound.role(Some(89.0)), None)
    equal(unbound.role(Some(90.0)), unbound.role(None))
    let identified = World.observePlayer(
      observed,
      Some("ab"),
      {elapsedMs: 11.0, sequence: Some(2.0)},
    )
    let current = views(identified, 100.0)
    check(current.player)
    check(actor(current, "AB"))
    equal(current.player.matches("000000AB"), true)
    equal(current.player.matchesOptional(Some("ab")), true)
    equal(current.player.matchesOptional(None), false)
    equal(unbound.matches("ab"), false)
  }
})
