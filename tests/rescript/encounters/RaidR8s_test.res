open EncounterTimelineScenario
let registration = registration("dt-raid-r8s")
let entry = registration
let player: Input.actor = {id: "10FF0001", name: "Player"}
let driver = (~job=24.0, ()) => {
  let run = createDriver(entry, "r8s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "4EF"}))->ignore
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": job,
    }),
  )->ignore
  run
}
let boss: Input.actor = {id: "40000001", name: "Howling Blade"}
let position = (id, x, y) => `271 10F:${id}:0:00:00:${Driver.text(x)}:${Driver.text(y)}:0`
let moonlightPair = (run: Driver.driver, atMs, ~duplicate=false, ()) => {
  run.log(atMs, position("40000010", 100.0, 85.0))->ignore
  run.log(atMs, position("40000011", 115.0, 100.0))->ignore
  let first = Input.action("A3E0", {id: "40000010", name: "Moonlit Shadow"}, None)
  run.log(atMs +. 10.0, first)->ignore
  if duplicate {
    run.log(atMs +. 11.0, first)->ignore
  }
  run.log(
    atMs +. 20.0,
    Input.action("A3E0", {id: "40000011", name: "Moonlit Shadow"}, None),
  )->ignore
  run.tick(atMs +. 120.0)
}
["unknown", "snapshot", "pull", "cast"]->Array.forEach(start =>
  check("r8s", `requires established Moonlight order: ${start}`, () => {
    let run = driver()
    if start == "pull" {
      run.log(0.0, "260 104:1:0:1:1")->ignore
    }
    if start == "pull" || start == "snapshot" {
      run.log(10.0, "260 104:1:1:1:1")->ignore
    }
    if start == "cast" {
      run.log(50.0, Input.cast("A3C1", boss, None, None))->ignore
    }
    let known = start == "pull" || start == "cast"
    partial(
      moonlightPair(run, 100.0, ()).alerts,
      known
        ? [
            {
              "messageKey": "direction",
              "dueMs": 220.0,
              "durationMs": 10000.0,
              "values": {"dir": "SE"},
            },
          ]
        : [],
    )
    [1000.0, 1100.0, 1200.0, 1300.0]->Array.forEach(
      atMs => {
        run.log(
          atMs,
          Input.cast("A3C2", {id: "40000010", name: "Moonlit Shadow"}, None, None),
        )->ignore
      },
    )
    partial(run.tick(3800.0).alerts, known ? [{"messageKey": "cardinals", "dueMs": 3800.0}] : [])
    run.log(4000.0, "Director 21:80034E6C:4000000F:4EF:00:00:00")->ignore
    equal(moonlightPair(run, 4100.0, ()).alerts, [])
    equal(run.frames->Array.flatMap(frame => frame.positionRequests), [])
  })
)

check("r8s", "calls the second safe quadrant at the end of the second Moonlight dash", () => {
  let run = driver()
  run.log(50.0, Input.cast("A3C1", boss, None, None))->ignore
  moonlightPair(run, 100.0, ())->ignore
  let north: Input.actor = {id: "40000012", name: "Moonlit Shadow"}
  let east: Input.actor = {id: "40000013", name: "Moonlit Shadow"}
  run.log(240.0, Input.action("A3E1", north, None))->ignore
  run.log(250.0, Input.action("A3E1", east, None))->ignore
  let third = run.request(Some(run.tick(340.0)))
  let fourth = run.request(Some(run.tick(350.0)))
  equal(
    run.reply(
      360.0,
      fourth,
      PositionQuery.Positions({
        positions: [{actorId: east.id, sampledAtMs: 355.0, x: 115.0, y: 100.0}],
      }),
    ).alerts,
    [],
  )
  partial(
    run.reply(
      370.0,
      third,
      PositionQuery.Positions({
        positions: [{actorId: north.id, sampledAtMs: 365.0, x: 100.0, y: 85.0}],
      }),
    ).alerts,
    [{"messageKey": "quadrants", "values": {"first": "SE", "second": "NW"}}],
  )
  partial(run.session.sharedState, {"cleaves": {"3": "E", "4": "S"}})
  run.log(500.0, Input.cast("A3C2", north, None, None))->ignore
  run.log(510.0, Input.cast("A3C3", east, None, None))->ignore
  equal(run.tick(2009.0).alerts, [])
  partial(
    run.tick(2010.0).alerts,
    [{"messageKey": "direction", "dueMs": 2010.0, "values": {"dir": "NW"}}],
  )
})

check("r8s", "starts a fresh Moonlight sequence after unknown clone observations", () => {
  let run = driver()
  run.log(100.0, Input.action("A3E0", {id: "40000010", name: "Moonlit Shadow"}, None))->ignore
  run.log(200.0, Input.cast("A3C2", {id: "40000010", name: "Moonlit Shadow"}, None, None))->ignore
  equal(run.tick(300.0).positionRequests, [])
  run.log(1000.0, Input.cast("A3C1", boss, None, None))->ignore
  partial(
    moonlightPair(run, 1100.0, ~duplicate=true, ()).alerts,
    [{"messageKey": "direction", "dueMs": 1220.0, "values": {"dir": "SE"}}],
  )
})

check("r8s", "cancels pending Moonlight acquisition at the phase-two transition", () => {
  let run = driver()
  run.log(100.0, Input.cast("A3C1", boss, None, None))->ignore
  run.log(200.0, Input.action("A3E0", {id: "40000010", name: "Moonlit Shadow"}, None))->ignore
  run.tick(300.0)->ignore
  let request = run.request(None)
  run.log(350.0, Input.action("A82D", boss, None))->ignore
  equal(
    run.reply(
      400.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: "40000010", sampledAtMs: 390.0, x: 100.0, y: 85.0}],
      }),
    ).alerts,
    [],
  )
  equal(
    run.session.sharedState->Option.flatMap(state => state->Dict.get("cleaves")),
    Some(Dict.make()),
  )
  equal(run.session.logRuleTasks, [])
})

let crossing = () => {
  let run = driver()
  run.log(100.0, "263 107:40000030:A3C5:93:100:0:-0.785398")->ignore
  run.log(110.0, "261 105:Add:40000010:PosX:100:PosY:92:PosZ:0")->ignore
  run.log(120.0, "261 105:Add:40000011:PosX:100:PosY:108:PosZ:0")->ignore
  run.log(200.0, "273 111:40000010:0197:11D1:0:0:0")->ignore
  run
}
[true, false]->Array.forEach(complete =>
  check(
    "r8s",
    `requires fang headings despite cached coordinates: ${Driver.text(complete)}`,
    () => {
      let run = crossing()
      let view = WorldState.queries(run.session.world, 200.0, None)
      partial(
        view.actorPosition("40000010", {maxAgeMs: 2000.0}),
        {"kind": "available", "observation": {"event": {"x": 100.0, "y": 92.0}}},
      )
      partial(
        view.actorPosition("40000011", {maxAgeMs: 2000.0}),
        {"kind": "available", "observation": {"event": {"x": 100.0, "y": 108.0}}},
      )
      let pending = run.log(300.0, "273 111:40000011:0197:11D1:0:0:0")
      equal(pending.alerts, [])
      let request = run.request(Some(pending))
      partial(request, {"actorIds": ["40000010", "40000011"], "required": ["heading"]})
      partial(
        run.reply(
          500.0,
          request,
          PositionQuery.Positions({
            positions: [
              {
                actorId: "40000010",
                sampledAtMs: 490.0,
                x: 100.0,
                y: 92.0,
                heading: ?(complete ? Some(Math.Constants.pi /. 4.0) : None),
              },
              {
                actorId: "40000011",
                sampledAtMs: 490.0,
                x: 100.0,
                y: 108.0,
                heading: ?(complete ? Some(0.0) : None),
              },
            ],
          }),
        ).alerts,
        complete ? [{"messageKey": "direction", "dueMs": 500.0, "values": {"dir": "NW"}}] : [],
      )
    },
  )
)

check("r8s", "keeps immediate Crossing guidance when complete headings are cached", () => {
  let run = crossing()
  run.log(210.0, "271 10F:40000010:0.785398:00:00:100:92:0")->ignore
  run.log(220.0, "271 10F:40000011:0:00:00:100:108:0")->ignore
  let frame = run.log(300.0, "273 111:40000011:0197:11D1:0:0:0")
  equal(frame.positionRequests, [])
  partial(frame.alerts, [{"messageKey": "direction", "dueMs": 300.0, "values": {"dir": "NW"}}])
})

[
  Input.cast("A3C8", boss, None, None),
  "261 105:Add:40000010:Name:Gleaming Fang",
  "Director 21:80034E6C:4000000F:4EF:00:00:00",
]->Array.forEach(boundary =>
  check("r8s", `rejects an obsolete Crossing answer after ${boundary}`, () => {
    let run = crossing()
    run.log(300.0, "273 111:40000011:0197:11D1:0:0:0")->ignore
    let request = run.request(None)
    run.log(400.0, boundary)->ignore
    equal(
      run.reply(
        500.0,
        request,
        PositionQuery.Positions({
          positions: [
            {
              actorId: "40000010",
              sampledAtMs: 490.0,
              x: 100.0,
              y: 92.0,
              heading: Math.Constants.pi /. 4.0,
            },
            {actorId: "40000011", sampledAtMs: 490.0, x: 100.0, y: 108.0, heading: 0.0},
          ],
        }),
      ).alerts,
      [],
    )
  })
)

check("r8s", "recovers from the map log and preserves subsequent cast guidance", () => {
  let run = driver()
  run.log(1000.0, "257 101:800375A9:00080004:01:F3:0000")->ignore
  equal(remaining(run, "/ravenous-saber-1-3568"), Some(13000.0))
  equal(run.session.alerts, [])
  partial(
    run.log(1100.0, Input.cast("A749", boss, None, None)).alerts,
    [
      {
        "messageKey": "global.bigAoe",
        "speechKey": "global.bigAoe",
        "severity": "info",
        "dueMs": 1100.0,
        "durationMs": 7000.0,
      },
    ],
  )
})

[("A3DA", 3000.0), ("A3B2", 3000.0), ("A749", 7000.0)]->Array.forEach(((ability, durationMs)) =>
  check("r8s", `preserves the source duration for heavy raidwide ${ability}`, () => {
    let run = driver()
    partial(
      run.log(100.0, Input.cast(ability, boss, None, None)).alerts,
      [
        {
          "messageKey": "global.bigAoe",
          "speechKey": "global.bigAoe",
          "severity": "info",
          "dueMs": 100.0,
          "durationMs": durationMs,
        },
      ],
    )
  })
)

check("r8s", "ignores other map changes and does not rewind phase two", () => {
  let run = driver()
  run.log(100.0, "257 101:800375A9:00080004:02:F3:0000")->ignore
  run.log(200.0, "257 101:800375A9:00020001:01:F3:0000")->ignore
  equal(run.upcoming(), [])
  run.log(1000.0, Input.action("A82D", boss, None))->ignore
  run.tick(1100.0)->ignore
  let before = run.upcoming()
  run.log(1100.0, "257 101:800375A9:00080004:01:F3:0000")->ignore
  equal(run.upcoming(), before)
  partial(run.session.sharedState, {"phase": "two"})
})

[
  ("unstarted fight", 0.0, 0.0, Dict.make()),
  ("active fight", 1000.0, 1.0, dict{"1": "W"}),
]->Array.forEach(((label, startAt, shadowCount, cleaves)) =>
  check("r8s", `isolates Moonlight work according to an ${Driver.text(label)}`, () => {
    let run = driver()
    run.log(startAt, Input.cast("A3C1", boss, None, None))->ignore
    run.log(1050.0, position("40000010", 100.0, 85.0))->ignore
    run.log(1100.0, Input.action("A3E0", {id: "40000010", name: "Moonlit Shadow"}, None))->ignore
    run.log(1150.0, Input.cast("A3C1", boss, None, None))->ignore
    equal(run.tick(1200.0).positionRequests, [])
    partial(run.session.sharedState, {"shadowCount": shadowCount, "cleaves": cleaves})
    equal(
      run.session.sharedState->Option.flatMap(state => state->Dict.get("cleaves")),
      Some(cleaves),
    )
    equal(run.session.logRuleTasks, [])
    equal(run.alerts, [])
    equal(run.failures, [])
  })
)

check("r8s", "starts platform cues from the observed phase-two transition", () => {
  let run = driver()
  run.log(100.0, Input.action("A82D", boss, None))->ignore
  equal(run.tick(49399.0).alerts, [])
  partial(run.tick(49400.0).alerts, [{"messageKey": "platform", "dueMs": 49400.0}])
  partial(run.tick(60400.0).alerts, [{"messageKey": "uvPositions", "dueMs": 60400.0}])
})

let fangs = ["40000010", "40000011", "40000012", "40000013", "40000014"]
[
  ("fresh position", 300.0, false, Some(75.0), ["global.goLeft"]),
  ("last usable position", 1100.0, false, None, ["global.goRight"]),
  ("stale position", 1101.0, false, None, []),
  ("wiped evidence", 300.0, true, None, []),
  ("fresh after wipe", 300.0, true, Some(75.0), ["global.goLeft"]),
]->Array.forEach(((name, atMs, wipe, newX, keys)) =>
  check("r8s", `uses actual platform guidance for ${Driver.text(name)}`, () => {
    let run = driver()
    run.log(0.0, Input.action("A82D", boss, None))->ignore
    run.log(100.0, position(player.id, 100.0, 117.0))->ignore
    if wipe {
      run.log(200.0, "Director 21:80034E6C:4000000F:4EF:00:00:00")->ignore
      run.log(200.0, Input.action("A82D", boss, None))->ignore
    }
    newX->Option.forEach(x => run.log(250.0, position(player.id, x, 117.0))->ignore)
    fangs->Array.forEachWithIndex(
      (id, ordinal) => {
        let index = Int.toFloat(ordinal)
        run.log(
          atMs,
          position(id, index == 0.0 ? 96.0 : 76.0, index == 0.0 ? 126.5 : 112.0),
        )->ignore
      },
    )
    fangs->Array.forEach(
      id => {
        run.log(atMs, `273 111:${Driver.text(id)}:0197:11D3:0:0:0`)->ignore
      },
    )
    equal(run.alerts->Array.map(({messageKey}) => messageKey), keys)
    equal(run.failures, [])
  })
)

[(false, "global.goRight"), (true, "global.goLeft")]->Array.forEach(((
  newerPlayerPosition,
  messageKey,
)) =>
  check(
    "r8s",
    `refreshes the platform snapshot and selects the newest position (${Driver.text(messageKey)})`,
    () => {
      let run = driver()
      run.log(100.0, Input.action("A82D", boss, None))->ignore
      run.log(200.0, position(player.id, 100.0, 117.0))->ignore
      fangs->Array.forEachWithIndex(
        (id, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(1100.0 +. index, `273 111:${Driver.text(id)}:0197:11D3:0:0:0`)->ignore
        },
      )
      let request = run.request(None)
      partial(request, {"actorIds": [player.id]->Array.concat(fangs)})
      let points = [
        (EncounterScenario.at(fangs, 0), 96.0, 126.5),
        (EncounterScenario.at(fangs, 1), 76.0, 112.0),
        (EncounterScenario.at(fangs, 2), 82.0, 80.0),
        (EncounterScenario.at(fangs, 3), 118.0, 80.0),
        (EncounterScenario.at(fangs, 4), 124.0, 112.0),
      ]
      if newerPlayerPosition {
        run.log(1297.0, position(player.id, 75.0, 110.0))->ignore
      }
      let result = run.reply(
        1300.0,
        request,
        PositionQuery.Positions({
          positions: [
            (
              {
                actorId: player.id,
                sampledAtMs: 1295.0,
                x: 100.0,
                y: 117.0,
              }: PositionQueryFields.sample
            ),
          ]->Array.concat(
            points->Array.map(
              ((actorId, x, y)): PositionQueryFields.sample => {actorId, sampledAtMs: 1295.0, x, y},
            ),
          ),
        }),
      )
      partial(result.alerts, [{"messageKey": messageKey}])
    },
  )
)

check("r8s", "announces the Twofold tether direction with only the target's position", () => {
  let run = driver()
  run.log(100.0, Input.action("A82D", boss, None))->ignore
  run.log(200.0, Input.cast("A471", boss, None, None))->ignore
  let target = "10FF0002"
  run.log(
    300.0,
    `Tether 23:${Driver.text(boss.id)}:${Driver.text(
        boss.name,
      )}:${target}:Other:0000:0000:0054:0000:0000:0000`,
  )->ignore
  let request = run.request(None)
  partial(request, {"actorIds": [target]})
  let result = run.reply(
    400.0,
    request,
    PositionQuery.Positions({positions: [{actorId: target, sampledAtMs: 350.0, x: 96.0, y: 90.0}]}),
  )
  partial(result.alerts, [{"messageKey": "tetherDirection", "values": {"dir": "SW"}}])
})

check(
  "r8s",
  "ignores Circuit's shared signal and resolves both subsequent Ultraviolent Ray waves",
  () => {
    let run = driver()
    run.log(100.0, Input.action("A82D", boss, None))->ignore
    run.log(200.0, Input.cast("A477", boss, None, None))->ignore
    fangs->Array.forEachWithIndex((id, ordinal) => {
      let index = Int.toFloat(ordinal)
      let frame = run.log(300.0 +. index, `273 111:${Driver.text(id)}:0197:11D3:0:0:0`)
      equal(frame.positionRequests, [])
    })
    run.log(1000.0, Input.action("A45A", boss, None))->ignore
    [(2000.0, 96.0, "global.goRight"), (4000.0, 104.0, "global.goLeft")]->Array.forEach(((
      time,
      x,
      messageKey,
    )) => {
      run.log(time, position(player.id, 100.0, 117.0))->ignore
      fangs->Array.forEachWithIndex(
        (id, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(time +. index +. 1.0, position(id, index == 0.0 ? x : 80.0, 126.5))->ignore
        },
      )
      fangs->Array.forEachWithIndex(
        (id, ordinal) => {
          let index = Int.toFloat(ordinal)
          let frame = run.log(time +. 10.0 +. index, `273 111:${Driver.text(id)}:0197:11D3:0:0:0`)
          equal(frame.positionRequests, [])
          partial(frame.alerts, index == 4.0 ? [{"messageKey": messageKey}] : [])
        },
      )
    })
  },
)

check(
  "r8s",
  "announces the observed Circuit rotation and orders the local platform's mechanics",
  () => {
    let run = driver()
    run.log(100.0, Input.cast("A477", boss, None, None))->ignore
    run.log(200.0, "TargetIcon 1B:40000001:Howling Blade:0000:0000:01F5:0000:0000:0000")->ignore
    run.log(300.0, position(player.id, 100.0, 117.5))->ignore
    run.log(400.0, "263 107:40000010:A47A:100:117.5:0:0")->ignore
    partial(
      run.tick(500.0).alerts,
      [
        {
          "messageKey": "circuit",
          "values": {
            "clock": "CW",
            "m1": "Donut",
            "m2": "In",
            "m3": "Out",
            "m4": "In",
            "m5": "Sides",
          },
        },
      ],
    )
  },
)

check("r8s", "only the fifth distinct Circuit fang requests positions", () => {
  let run = driver()
  run.log(100.0, Input.cast("A477", boss, None, None))->ignore
  let fang = (at, index) =>
    run.log(
      at,
      Input.cast(
        "A476",
        {id: EncounterScenario.at(fangs, index), name: "Gleaming Fang"},
        None,
        None,
      ),
    )
  [0, 1, 1, 2, 3]->Array.forEachWithIndex((index, ordinal) => {
    let frame = fang(2000.0 +. Int.toFloat(ordinal), index)
    equal(frame.positionRequests, [])
    partial(frame.sharedState, {"barrage": fangs->Array.slice(~start=0, ~end=index + 1)})
  })
  equal(fang(2005.0, 4).positionRequests->Array.length, 1)
  equal(fang(2006.0, 4).positionRequests, [])
  partial(run.session.sharedState, {"barrage": fangs})
})

["none", "end", "restart", "wipe"]->Array.forEach(boundary =>
  check("r8s", `keeps a pending Circuit barrage within its mechanic: ${boundary}`, () => {
    let run = driver()
    run.log(100.0, Input.cast("A477", boss, None, None))->ignore
    run.log(200.0, "TargetIcon 1B:40000001:Howling Blade:0000:0000:01F5:0000:0000:0000")->ignore
    run.log(300.0, position(player.id, 100.0, 117.5))->ignore
    run.log(400.0, "263 107:40000010:A47A:100:117.5:0:0")->ignore
    run.tick(500.0)->ignore
    fangs->Array.forEachWithIndex(
      (id, ordinal) => {
        let index = Int.toFloat(ordinal)
        run.log(
          2000.0 +. index,
          Input.cast("A476", {id, name: "Gleaming Fang"}, None, None),
        )->ignore
      },
    )
    let request = run.request(None)
    if boundary == "end" {
      run.log(2100.0, Input.action("A45A", boss, None))->ignore
    } else if boundary == "restart" {
      run.log(2100.0, Input.cast("A477", boss, None, None))->ignore
    } else if boundary == "wipe" {
      run.log(2100.0, "Director 21:80034E6C:4000000F:4EF:00:00:00")->ignore
    }
    let resolved = run.reply(
      2200.0,
      request,
      PositionQuery.Positions({
        positions: [
          (
            {
              actorId: player.id,
              sampledAtMs: 2190.0,
              x: 100.0,
              y: 117.5,
            }: PositionQueryFields.sample
          ),
        ]->Array.concat(
          fangs->Array.mapWithIndex(
            (actorId, index): PositionQueryFields.sample => {
              actorId,
              sampledAtMs: 2190.0,
              x: index == 0 ? 96.0 : 80.0,
              y: 126.5,
            },
          ),
        ),
      }),
    )
    partial(
      resolved.alerts,
      boundary == "none"
        ? [
            {
              "messageKey": "circuitStep",
              "dueMs": 2200.0,
              "values": {"side": "Right", "mechanic": "Donut"},
            },
          ]
        : [],
    )
    equal(run.failures, [])
  })
)

check("r8s", "cancels the previous Circuit order timer and accepts a new order", () => {
  let run = driver()
  run.log(100.0, Input.cast("A477", boss, None, None))->ignore
  run.log(200.0, "TargetIcon 1B:40000001:Howling Blade:0000:0000:01F5:0000:0000:0000")->ignore
  run.log(1900.0, position(player.id, 100.0, 117.5))->ignore
  run.log(2000.0, "263 107:40000010:A47A:100:117.5:0:0")->ignore
  run.log(2050.0, Input.cast("A477", boss, None, None))->ignore
  partial(run.session.sharedState, {"barrage": [], "circuit": Null.null})
  equal(run.tick(2100.0).alerts, [])
  run.log(2200.0, "263 107:40000010:A47A:100:117.5:0:0")->ignore
  partial(
    run.tick(2300.0).alerts,
    [
      {
        "messageKey": "circuit",
        "dueMs": 2300.0,
        "values": {
          "clock": "CW",
          "m1": "Donut",
          "m2": "In",
          "m3": "Out",
          "m4": "In",
          "m5": "Sides",
        },
      },
    ],
  )
})

check("r8s", "does not collect Circuit barrage actors after Quake ends the mechanic", () => {
  let run = driver()
  run.log(100.0, Input.cast("A477", boss, None, None))->ignore
  run.log(
    200.0,
    Input.cast("A476", {id: EncounterScenario.at(fangs, 0), name: "Gleaming Fang"}, None, None),
  )->ignore
  run.log(300.0, Input.action("A45A", boss, None))->ignore
  fangs->Array.forEach(id => {
    let frame = run.log(400.0, Input.cast("A476", {id, name: "Gleaming Fang"}, None, None))
    equal(frame.positionRequests, [])
  })
  partial(run.session.sharedState, {"phase": "two", "barrage": [], "circuit": Null.null})
})

check("r8s", "includes the Fang instruction observed during the Hero's Blow delay", () => {
  let run = driver()
  run.log(100.0, Input.cast("A45F", boss, None, None))->ignore
  run.log(200.0, Input.cast("A463", {id: "40000010", name: "Gleaming Fang"}, None, None))->ignore
  run.log(300.0, position(boss.id, 100.0, 117.5))->ignore
  equal(run.tick(399.0).alerts, [])
  partial(run.tick(400.0).alerts, [{"messageKey": "hero", "values": {"move": "Out", "dir": "E"}}])
})

[(false, "E"), (true, "N")]->Array.forEach(((turn, dir)) =>
  check(
    "r8s",
    `warns at 300 ms with a near-cast direction, preferring a new turn: ${Driver.text(turn)}`,
    () => {
      let run = driver()
      run.log(100.0, position(boss.id, 100.0, 117.5))->ignore
      run.log(200.0, Input.cast("A45F", boss, None, None))->ignore
      if turn {
        run.log(300.0, `271 10F:${Driver.text(boss.id)}:1.570796:00:00:100:117.5:0`)->ignore
      }
      equal(run.tick(499.0).alerts, [])
      let frame = run.tick(500.0)
      equal(frame.positionRequests, [])
      partial(frame.alerts, [{"messageKey": "hero", "dueMs": 500.0, "values": {"dir": dir}}])
    },
  )
)

[
  (99.0, []),
  (520.0, [{"messageKey": "hero", "dueMs": 530.0, "values": {"dir": "N"}}]),
]->Array.forEach(((sampledAtMs, alerts)) =>
  check(
    "r8s",
    `queries instead of using the pre-cast heading at 101 ms and checks reply time ${Driver.text(
        sampledAtMs,
      )}`,
    () => {
      let run = driver()
      run.log(99.0, position(boss.id, 100.0, 117.5))->ignore
      run.log(200.0, Input.cast("A45F", boss, None, None))->ignore
      let pending = run.tick(500.0)
      equal(pending.alerts, [])
      let request = run.request(None)
      partial(request, {"actorIds": [boss.id], "notBeforeMs": 100.0, "required": ["heading"]})
      let resolved = run.reply(
        530.0,
        request,
        PositionQuery.Positions({
          positions: [
            {actorId: boss.id, sampledAtMs, x: 100.0, y: 117.5, heading: Math.Constants.pi /. 2.0},
          ],
        }),
      )
      partial(resolved.alerts, alerts)
    },
  )
)

check("r8s", "keeps Hero's Blow acquisition open after a pre-cast reply", () => {
  let run = driver()
  run.log(200.0, Input.cast("A45F", boss, None, None))->ignore
  run.tick(500.0)->ignore
  let request = run.request(None)
  let stale = run.reply(
    530.0,
    request,
    PositionQuery.Positions({
      positions: [{actorId: boss.id, sampledAtMs: 99.0, x: 100.0, y: 117.5, heading: 0.0}],
    }),
  )
  equal(stale.alerts, [])
  partial(stale.ruleTrace, [{"stage": "query", "reason": "stale"}])
  partial(
    run.reply(
      600.0,
      request,
      PositionQuery.Positions({
        positions: [
          {
            actorId: boss.id,
            sampledAtMs: 590.0,
            x: 100.0,
            y: 117.5,
            heading: Math.Constants.pi /. 2.0,
          },
        ],
      }),
    ).alerts,
    [{"messageKey": "hero", "dueMs": 600.0, "values": {"dir": "N"}}],
  )
  equal(run.failures, [])
})

[0.0, 50.0, 100.0]->Array.forEach(atMs =>
  check("r8s", `requests a valid heading window for a cast at ${Driver.text(atMs)} ms`, () => {
    let run = driver()
    run.log(atMs, Input.cast("A45F", boss, None, None))->ignore
    run.tick(atMs +. 300.0)->ignore
    partial(
      run.request(None),
      {
        "actorIds": [boss.id],
        "notBeforeMs": 0.0,
        "required": ["heading"],
        "expiresAtMs": atMs +. 1300.0,
      },
    )
    equal(run.failures, [])
  })
)

check("r8s", "counts Decay casts independently of their target rows", () => {
  let run = driver()
  let wolf: Input.actor = {id: "40000010", name: "Wolf of Wind"}
  let decay = Input.cast("A3B4", wolf, None, None)
  run.log(100.0, decay)->ignore
  [0.0, 1.0]->Array.forEach(targetIndex => {
    run.log(
      200.0,
      Input.action("A3B4", wolf, Some({targetIndex, targetCount: 2.0, actionSequence: "AA"})),
    )->ignore
  })
  partial(run.session.sharedState, {"decayCount": 1})
  partial(run.log(300.0, decay).sharedState, {"decayCount": 2})
})

check("r8s", "does not carry a late personal spread into the next Rage stack", () => {
  let run = driver()
  let stack = "TargetIcon 1B:10FF0002:Other:0000:0000:005D:0000:0000:0000"
  let spread = "TargetIcon 1B:10FF0001:Player:0000:0000:008B:0000:0000:0000"
  run.log(100.0, Input.cast("A3CB", boss, None, None))->ignore
  run.log(200.0, stack)->ignore
  run.log(300.0, spread)->ignore
  partial(run.tick(300.0).alerts, [{"messageKey": "spreadStack"}])
  run.log(301.0, spread)->ignore
  run.log(1200.0, stack)->ignore
  partial(run.tick(1300.0).alerts, [{"messageKey": "stackBehind", "values": {"player": "Other"}}])
})

check("r8s", "a replacement Moonlit Shadow cannot fill the original cleave slot", () => {
  let run = driver()
  let clone: Input.actor = {id: "40000010", name: "Moonlit Shadow"}
  let add = "261 105:Add:40000010"
  run.log(100.0, Input.cast("A3C1", boss, None, None))->ignore
  run.log(150.0, add)->ignore
  run.log(200.0, Input.action("A3E0", clone, None))->ignore
  let request = run.request(Some(run.tick(300.0)))
  run.log(350.0, "261 105:Remove:40000010")->ignore
  run.log(360.0, add)->ignore
  run.log(370.0, position(clone.id, 115.0, 100.0))->ignore
  run.reply(
    400.0,
    request,
    PositionQuery.Positions({
      positions: [{actorId: clone.id, sampledAtMs: 310.0, x: 100.0, y: 85.0}],
    }),
  )->ignore
  equal(
    run.session.sharedState->Option.flatMap(state => state->Dict.get("cleaves")),
    Some(Dict.make()),
  )
})

check("r8s", "rejects a new boss generation during Hero's Blow acquisition", () => {
  let run = driver()
  let add = "261 105:Add:40000001"
  run.log(100.0, add)->ignore
  run.log(200.0, Input.cast("A45F", boss, None, None))->ignore
  let request = run.request(Some(run.tick(500.0)))
  run.log(510.0, "261 105:Remove:40000001")->ignore
  run.log(520.0, add)->ignore
  let result = run.reply(
    530.0,
    request,
    PositionQuery.Positions({
      positions: [{actorId: boss.id, sampledAtMs: 505.0, x: 100.0, y: 117.5, heading: 0.0}],
    }),
  )
  equal(result.alerts, [])
  equal(run.session.logRuleTasks, [])
})

check("r8s", "a phase change abandons an open spread before Moonlight starts", () => {
  let run = driver()
  run.log(100.0, Input.cast("A3CB", boss, None, None))->ignore
  run.log(1100.0, "TargetIcon 1B:10FF0001:Player:0000:0000:008B:0000:0000:0000")->ignore
  run.log(1150.0, Input.cast("A3C1", boss, None, None))->ignore
  equal(run.tick(1200.0).alerts, [])
  run.log(2100.0, "TargetIcon 1B:10FF0002:Other:0000:0000:005D:0000:0000:0000")->ignore
  partial(run.tick(2200.0).alerts, [{"messageKey": "stackSpread", "values": {"player": "Other"}}])
})
