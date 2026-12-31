open EncounterTimelineScenario
let registration = registration("dt-ultimate-futures-rewritten")
let futures = registration
let oracle: Input.actor = {id: "40000001", name: "Oracle of Darkness"}
let frost: Input.actor = {id: "40000002", name: "Usurper of Frost"}
type partyMember = {...Input.actor, job: float}
let members: array<partyMember> = [
  {id: "10000001", name: "Tower Tank", job: 19.0},
  {id: "10000002", name: "Tower Healer", job: 24.0},
  {id: "10000003", name: "Tower Melee", job: 34.0},
  {id: "10000004", name: "Tower Ranged", job: 23.0},
  {id: "10000005", name: "Bait Tank", job: 21.0},
  {id: "10000006", name: "Bait Healer", job: 28.0},
  {id: "10000007", name: "Bait Melee", job: 20.0},
  {id: "10000008", name: "Bait Ranged", job: 25.0},
]
let enter = (~me=EncounterScenario.at(members, 0), ~options=dict{}, ()) => {
  let run = createDriver(futures, "fru-duo", Some("en"), Some(options))
  run.next(Driver.wire(Input.zone(1.0, 0.0, "4D6")))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": me.id,
      "playerName": me.name,
      "job": me.job,
    }),
  )->ignore
  run
}
let observeParty = (run: Driver.driver) => {
  run.next(
    Driver.wire({
      "kind": "overlayEvent",
      "elapsedMs": 20.0,
      "payload": Driver.json({
        "type": "PartyChanged",
        "partyInfo": {
          "allianceFlags": 0.0,
          "currentPartyFlags": 0.0,
          "memberCount": 8.0,
          "partyId": 0.0,
          "partyId_2": 0.0,
          "partyLeaderIndex": 0.0,
        },
        "party": members->Array.map(member =>
          {
            "id": member.id,
            "name": member.name,
            "job": member.job,
            "worldId": 1.0,
            "level": 100.0,
            "inParty": true,
            "contentId": 0.0,
            "flags": 1.0,
            "objectId": Float.parseInt(member.id, ~radix=16),
            "territoryType": 1238.0,
            "partyType": "Party",
          }
        ),
      }),
    }),
  )->ignore
}
let tether = (id, a: Input.actor, b: Input.actor) =>
  `Tether 23:${Driver.text(a.id)}:${Driver.text(a.name)}:${Driver.text(b.id)}:${Driver.text(
      b.name,
    )}:0000:0000:${id}:00000000:0000:0000`
let chain = (first, second) => tether("006E", first, second)
let hourly = (id, x, y) =>
  `AddCombatant 03:${id}:Hourglass:00:64:0000:00::0:17837:1:1:0:0:0:0:${Driver.text(
      x,
    )}:${Driver.text(y)}:0:0`
let purple = id => tether("0085", {id, name: "Hourglass"}, oracle)
let gain = (id, target: Input.actor, ~seconds=30.0, ()) =>
  Input.gain(id, oracle, target, Some("00"), Some(seconds))
check(
  "futures-rewritten-duo",
  "recovers Darklit from its impact and keeps the original Akh Rhai, Spirit Taker and Wings offsets",
  () => {
    let run = enter()
    run.log(100.0, Input.action("9D6D", oracle, None))->ignore
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p4/fight/darklit-dragonsong-7149", "remainingMs": 0.0},
    )
    run.log(200.0, gain("8E1", (EncounterScenario.at(members, 0) :> Input.actor), ()))->ignore
    equal(run.tick(4899.0).alerts, [])
    partial(run.tick(4900.0).alerts, [{"messageKey": "moveAway", "dueMs": 4900.0}])
    run.log(10000.0, Input.cast("9D60", oracle, None, None))->ignore
    run.log(10100.0, Input.cast("9D24", frost, None, None))->ignore
    partial(
      run.tick(10500.0).alerts,
      [{"messageKey": "global.spread", "durationMs": 2000.0, "severity": "alert"}],
    )
    partial(
      run.tick(11100.0).alerts,
      [{"messageKey": "darklitWingStacks", "values": {"dir": "W"}, "dueMs": 11100.0}],
    )
  },
)

checkAsync(
  "futures-rewritten-duo",
  "waits for four distinct edges and names the tower partner in the box or hourglass route",
  async () => {
    let run = enter()
    observeParty(run)->ignore
    run.log(100.0, Input.cast("9D36", frost, None, None))->ignore
    let tank = EncounterScenario.at(members, 0)
    let healer = EncounterScenario.at(members, 1)
    let melee = EncounterScenario.at(members, 2)
    let ranged = EncounterScenario.at(members, 3)
    run.log(200.0, chain((tank :> Input.actor), (healer :> Input.actor)))->ignore
    run.log(210.0, chain((healer :> Input.actor), (melee :> Input.actor)))->ignore
    run.log(220.0, chain((melee :> Input.actor), (ranged :> Input.actor)))->ignore
    equal(run.log(230.0, chain((healer :> Input.actor), (tank :> Input.actor))).alerts, [])
    let alert = EncounterScenario.at(
      run.log(240.0, chain((ranged :> Input.actor), (tank :> Input.actor))).alerts,
      0,
    )
    partial(
      alert,
      {
        "messageKey": "darklitTowerSwap",
        "durationMs": 9000.0,
        "dueMs": 240.0,
        "values": {"partner": "Tower Ranged"},
      },
    )
    let ko = await ContentRuntime.createI18n("ko", futures.catalogs)
    equal(
      translatedMessage(ko, "darklitTowerSwap", Some({values: ?renderValues(alert)})),
      Some("탑 (Tower Ranged와 교대)"),
    )
  },
)

check(
  "futures-rewritten-duo",
  "recognizes the bowtie as no swap and preserves generic guidance for the basic strategy",
  () => {
    let tank = EncounterScenario.at(members, 0)
    let healer = EncounterScenario.at(members, 1)
    let melee = EncounterScenario.at(members, 2)
    let ranged = EncounterScenario.at(members, 3)
    let runs = [
      enter(),
      enter(~me=tank, ~options=dict{"dt-ultimate-futures-rewritten.darklit": "none"}, ()),
    ]
    let results = runs->Array.map(run => {
      observeParty(run)->ignore
      run.log(100.0, Input.cast("9D36", frost, None, None))->ignore
      run.log(200.0, chain((tank :> Input.actor), (melee :> Input.actor)))->ignore
      run.log(210.0, chain((melee :> Input.actor), (healer :> Input.actor)))->ignore
      run.log(220.0, chain((healer :> Input.actor), (ranged :> Input.actor)))->ignore
      run.log(230.0, chain((ranged :> Input.actor), (tank :> Input.actor))).alerts
    })
    partial(
      results,
      [
        [{"messageKey": "darklitTowerNoSwap", "severity": "info"}],
        [{"messageKey": "darklitTower", "severity": "alert"}],
      ],
    )
  },
)

let darklitBait = (~lateWater=false, ()) => {
  let run = enter(~me=EncounterScenario.at(members, 6), ())
  observeParty(run)->ignore
  run.log(100.0, Input.cast("9D36", frost, None, None))->ignore
  let tank = EncounterScenario.at(members, 0)
  let healer = EncounterScenario.at(members, 1)
  let melee = EncounterScenario.at(members, 2)
  let ranged = EncounterScenario.at(members, 3)
  let water = time => {
    run.log(time, gain("99D", (melee :> Input.actor), ()))->ignore
    run.log(
      time +. 10.0,
      gain("99D", (EncounterScenario.at(members, 6) :> Input.actor), ()),
    )->ignore
  }
  if !lateWater {
    water(150.0)
  }
  run.log(200.0, chain((tank :> Input.actor), (melee :> Input.actor)))->ignore
  run.log(210.0, chain((melee :> Input.actor), (healer :> Input.actor)))->ignore
  run.log(220.0, chain((healer :> Input.actor), (ranged :> Input.actor)))->ignore
  partial(
    run.log(230.0, chain((ranged :> Input.actor), (tank :> Input.actor))).alerts,
    [{"messageKey": "darklitBaitPartner", "values": {"partner": "Bait Ranged"}}],
  )
  if lateWater {
    water(250.0)
  }
  run
}

check(
  "futures-rewritten-duo",
  "pairs the DPS baiters and warns about their stack swap exactly two seconds later",
  () => {
    let run = darklitBait()
    equal(run.tick(2229.0).alerts, [])
    partial(
      run.tick(2230.0).alerts,
      [
        {
          "messageKey": "darklitStackYouSwap",
          "values": {"swapRole": "support"},
          "durationMs": 7000.0,
        },
      ],
    )
  },
)

check("futures-rewritten-duo", "reads late water once at the original fourth link deadline", () => {
  let run = darklitBait(~lateWater=true, ())
  let tank = EncounterScenario.at(members, 0)
  let ranged = EncounterScenario.at(members, 3)
  let duplicate = chain((tank :> Input.actor), (ranged :> Input.actor))
  equal(run.log(300.0, duplicate).alerts, [])
  equal(run.tick(2229.0).alerts, [])
  partial(run.tick(2230.0).alerts, [{"messageKey": "darklitStackYouSwap"}])
  equal(run.log(2400.0, duplicate).alerts, [])
  equal(run.tick(4400.0).alerts, [])
})

check("futures-rewritten-duo", "drops the stack call after leaving Darklit", () => {
  let run = darklitBait()
  run.log(500.0, Input.action("9D6A", oracle, None))->ignore
  equal(run.tick(2230.0).alerts, [])
})

check(
  "futures-rewritten-duo",
  "retains positive tower evidence with no roster and leaves a bait assignment unresolved",
  () => {
    let tank = EncounterScenario.at(members, 0)
    let healer = EncounterScenario.at(members, 1)
    let melee = EncounterScenario.at(members, 2)
    let ranged = EncounterScenario.at(members, 3)
    let results = [enter(), enter(~me=EncounterScenario.at(members, 6), ())]->Array.map(run => {
      run.log(100.0, Input.cast("9D36", frost, None, None))->ignore
      run.log(200.0, chain((tank :> Input.actor), (melee :> Input.actor)))->ignore
      run.log(210.0, chain((melee :> Input.actor), (healer :> Input.actor)))->ignore
      run.log(220.0, chain((healer :> Input.actor), (ranged :> Input.actor)))->ignore
      run.log(230.0, chain((ranged :> Input.actor), (tank :> Input.actor))).alerts
    })
    equal(results, [someArray([someObject({"messageKey": "darklitTower"})]), Replay.raw([])])
  },
)

checkAsync(
  "futures-rewritten-duo",
  "recovers Crystallize Time, combines blue and ice, and uses the northern purple hourglass",
  async () => {
    let run = enter()
    run.log(100.0, Input.action("9D6A", oracle, None))->ignore
    partial(
      EncounterScenario.at(run.upcoming(), 0),
      {"id": "p4/fight/crystallize-time-7763", "remainingMs": 0.0},
    )
    run.log(200.0, gain("99E", (EncounterScenario.at(members, 0) :> Input.actor), ()))->ignore
    run.log(250.0, gain("CC0", (EncounterScenario.at(members, 0) :> Input.actor), ()))->ignore
    run.log(300.0, hourly("40000011", 85.0, 115.0))->ignore
    equal(run.log(350.0, purple("40000011")).alerts, [])
    equal(run.log(360.0, purple("40000012")).alerts, [])
    partial(
      run.log(370.0, hourly("40000012", 115.0, 85.0)).alerts,
      [
        {
          "messageKey": "ctBlueStart",
          "durationMs": 9000.0,
          "values": {"direction": "SW", "movement": "stack"},
        },
      ],
    )
    let alert = EncounterScenario.at(run.tick(600.0).alerts, 0)
    partial(alert, {"messageKey": "ctDebuff", "values": {"role": "blueIce"}})
    let en = await ContentRuntime.createI18n("en", futures.catalogs)
    equal(
      translatedMessage(en, "ctDebuff", Some({values: ?renderValues(alert)})),
      Some("Blue Ice on YOU"),
    )
    run.log(1500.0, Input.action("9D55", oracle, None))->ignore
    partial(
      run.tick(3500.0).alerts,
      [{"messageKey": "ctCleanseSpot", "durationMs": 8000.0, "values": {"direction": "SW"}}],
    )
  },
)

[
  (
    (EncounterScenario.at(members, 0) :> Input.actor),
    "ctRedIceStart",
    Replay.raw({"direction": "E", "followup": "north"}),
  ),
  ((EncounterScenario.at(members, 3) :> Input.actor), "ctRedIceBoth", Replay.raw({"stack": "SW"})),
]->Array.forEach(((partner, key, values)) =>
  check("futures-rewritten-duo", `uses role evidence for red ice with ${partner.name}`, () => {
    let local = EncounterScenario.at(members, 2)
    let run = enter(~me=local, ())
    observeParty(run)->ignore
    run.log(100.0, Input.action("9D6A", oracle, None))->ignore
    run.log(200.0, gain("CBF", (local :> Input.actor), ()))->ignore
    run.log(220.0, gain("99E", (local :> Input.actor), ()))->ignore
    run.log(230.0, gain("99E", partner, ()))->ignore
    run.log(240.0, gain("CBF", partner, ()))->ignore
    partial(
      run.tick(600.0).alerts,
      [{"messageKey": "ctDebuffPartner", "values": {"role": "redIce", "partner": partner.name}}],
    )
    run.log(700.0, hourly("40000012", 115.0, 85.0))->ignore
    partial(run.log(750.0, purple("40000012")).alerts, [{"messageKey": key, "values": values}])
  })
)

check(
  "futures-rewritten-duo",
  "reads two distinct Tidal Light origins and warns eight seconds before Return",
  () => {
    let run = enter()
    run.log(100.0, Input.action("9D6A", oracle, None))->ignore
    run.log(
      200.0,
      gain("1070", (EncounterScenario.at(members, 0) :> Input.actor), ~seconds=15.0, ()),
    )->ignore
    let tidal = (x, y) =>
      Input.cast("9D3B", oracle, None, None)->String.replace(
        ":1.50:0:0:0:0",
        `:1.50:${Driver.text(x)}:${Driver.text(y)}:0:0`,
      )
    run.log(300.0, tidal(100.0, 85.0))->ignore
    run.log(310.0, tidal(100.0, 85.0))->ignore
    run.log(320.0, tidal(115.0, 100.0))->ignore
    equal(run.tick(7199.0).alerts, [])
    partial(
      run.tick(7200.0).alerts,
      [{"messageKey": "ctRewindDirection", "values": {"direction": "NE"}, "countdownMs": 8000.0}],
    )
    partial(
      run.log(15200.0, gain("994", (EncounterScenario.at(members, 0) :> Input.actor), ())).alerts,
      [{"messageKey": "ctSpreadAvoidCrystal"}],
    )
  },
)

check(
  "futures-rewritten-duo",
  "keeps generic cleanse guidance when the strategy is off and cancels pending advice on exit",
  () => {
    let run = enter(
      ~me=EncounterScenario.at(members, 0),
      ~options=dict{"dt-ultimate-futures-rewritten.ct": "none"},
      (),
    )
    run.log(100.0, Input.action("9D6A", oracle, None))->ignore
    run.log(200.0, gain("99D", (EncounterScenario.at(members, 0) :> Input.actor), ()))->ignore
    run.log(700.0, hourly("40000012", 115.0, 85.0))->ignore
    equal(run.log(750.0, purple("40000012")).alerts, [])
    run.log(1000.0, Input.action("9D55", oracle, None))->ignore
    partial(run.tick(3000.0).alerts, [{"messageKey": "ctCleanse"}])
    run.log(
      3500.0,
      gain("1070", (EncounterScenario.at(members, 0) :> Input.actor), ~seconds=15.0, ()),
    )->ignore
    run.log(4000.0, Input.action("9D28", frost, None))->ignore
    equal(run.tick(10500.0).alerts, [])
  },
)

check(
  "futures-rewritten-duo",
  "keeps the Rewind deadline when a single Tidal Light origin cannot establish the intersection",
  () => {
    let run = enter()
    run.log(100.0, Input.action("9D6A", oracle, None))->ignore
    run.log(
      200.0,
      gain("1070", (EncounterScenario.at(members, 0) :> Input.actor), ~seconds=15.0, ()),
    )->ignore
    run.log(
      300.0,
      Input.cast("9D3B", oracle, None, None)->String.replace(":1.50:0:0:0:0", ":1.50:100:85:0:0"),
    )->ignore
    partial(
      run.tick(7200.0).alerts,
      [{"messageKey": "ctRewind", "dueMs": 7200.0, "countdownMs": 8000.0}],
    )
  },
)

check("futures-rewritten-duo", "drops the rewind instruction when Return is removed", () => {
  let run = enter()
  run.log(100.0, Input.action("9D6A", oracle, None))->ignore
  run.log(
    200.0,
    gain("1070", (EncounterScenario.at(members, 0) :> Input.actor), ~seconds=15.0, ()),
  )->ignore
  run.log(
    300.0,
    "StatusRemove 1E:1070:Effect:0.00:40000001:Oracle of Darkness:10000001:Tower Tank:00:50000:50000",
  )->ignore
  equal(run.tick(7200.0).alerts, [])
})
