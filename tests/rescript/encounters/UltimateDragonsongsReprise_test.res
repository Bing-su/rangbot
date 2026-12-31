open EncounterTimelineScenario
let registration = registration("ew-ultimate-dragonsongs-reprise")
let thordan: Input.actor = {id: "40000010", name: "King Thordan"}
let nidhogg: Input.actor = {id: "40000020", name: "Nidhogg"}
let hraesvelgr: Input.actor = {id: "40000030", name: "Hraesvelgr"}
let dragonKing: Input.actor = {id: "40000040", name: "Dragon-king Thordan"}
let player: Input.actor = {id: "10000001", name: "Player One"}
let other: Input.actor = {id: "10000002", name: "Party Two"}
let enter = () => {
  let run = createDriver(registration, "dsr", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3C8", "elapsedMs": 0.0}))->ignore
  run.log(
    0.0,
    `02|2021-04-26T14:19:48.0400000-04:00|${Driver.text(player.id)}|${Driver.text(
        player.name,
      )}|00000000000000000000000000000000`,
  )->ignore
  run
}
let marker = (id, ~target=player, ()) => {
  `27|2021-04-26T14:17:31.6980000-04:00|${Driver.text(target.id)}|${Driver.text(
      target.name,
    )}|0000|0000|${id}|0000|0000|0000|4fb326d8899ffbd4cbfeb29bbc3080f8`
}
let diveJump = (id, x) => {
  let target = id == player.id ? player : {id, name: `Player ${id}`}
  let fields = Input.action("670E", nidhogg, Some({target: target}))->String.split("|")
  fields->Array.setUnsafe(LogLineDefinitions.fieldIndex("21", "targetX"), Driver.text(x))
  fields->Array.join("|")
}
check(
  "dragonsongs-reprise",
  "uses the move-away warning at each opening mechanic's original severity",
  () => {
    let run = enter()
    let charibert: Input.actor = {id: "40000011", name: "Ser Charibert"}
    contains(
      run.log(100.0, Input.action("6319", charibert, Some({target: player}))).alerts,
      someObject({"messageKey": "global.moveAway", "severity": "alert"}),
    )
    run.log(1000.0, Input.gain("A65", charibert, player, Some("00"), Some(3.0)))->ignore
    partial(run.tick(4000.0).alerts, [{"messageKey": "global.moveAway", "severity": "info"}])
    run.log(7000.0, Input.cast("63C8", thordan, None, None))->ignore
    partial(run.tick(8500.0).alerts, [{"messageKey": "global.moveAway", "severity": "info"}])
  },
)

check(
  "dragonsongs-reprise",
  "preserves the per-instance head marker offset across Phases 1 through 3",
  () => {
    let run = enter()
    partial(run.log(100.0, marker("00FA", ())).alerts, [{"messageKey": "slash.slashOnYou"}])
    run.log(1000.0, Input.cast("63C8", thordan, None, None))->ignore
    partial(run.log(1100.0, marker("015A", ())).alerts, [{"messageKey": "leap.leapOnYou"}])
    run.log(2000.0, Input.cast("6708", nidhogg, None, None))->ignore
    partial(
      run.log(3000.0, marker("0150", ())).alerts,
      [{"messageKey": "diveNumber.stackNorthNum", "values": {"num": 2.0}}],
    )
    run.log(3500.0, Input.gain("AC3", nidhogg, player, Some("00"), Some(19.0)))->ignore
    equal(
      run.tick(3999.0).alerts
      ->Array.map(({messageKey}) => messageKey)
      ->Array.includes("diveDir.circleAllCircles"),
      false,
    )
    partial(
      run.tick(4000.0).alerts,
      [{"messageKey": "diveDir.circleAllCircles", "values": {"num": 2.0}}],
    )
  },
)

[
  ("6319", "brightwing", 3.0),
  ("6714", "eyeOfTyrant", 2.0),
  ("670E", "diveWave", 2.0),
  ("68C4", "eyeDive", 3.0),
]->Array.forEach(((id, counter, expected)) =>
  check(
    "dragonsongs-reprise",
    `ignores a previously counted ${Driver.text(id)} batch after a newer wave`,
    () => {
      let run = enter()
      let caster: Input.actor = id == "6319" ? {id: "40000011", name: "Ser Charibert"} : nidhogg
      if id != "6319" {
        run.log(100.0, Input.cast("6708", nidhogg, None, None))->ignore
      }
      run.log(1000.0, Input.action(id, caster, Some({actionSequence: "A1"})))->ignore
      run.tick(1200.0)->ignore
      run.log(3000.0, Input.action(id, caster, Some({actionSequence: "A2"})))->ignore
      partial(run.tick(3200.0).sharedState, Dict.fromArray([(counter, expected)]))
      let trailing = Input.action(
        id,
        caster,
        Some({actionSequence: "0000a1", target: other, targetIndex: 1.0, targetCount: 2.0}),
      )
      run.log(5000.0, trailing)->ignore
      partial(run.tick(5200.0).sharedState, Dict.fromArray([(counter, expected)]))
    },
  )
)

check(
  "dragonsongs-reprise",
  "ignores an earlier Nidhogg target row after entering the rescue phase",
  () => {
    let run = enter()
    let grinnaux: Input.actor = {id: "40000012", name: "Ser Grinnaux"}
    run.log(1000.0, Input.action("6708", nidhogg, Some({actionSequence: "A1"})))->ignore
    partial(run.log(3000.0, Input.action("62E1", grinnaux, None)).sharedState, {"phase": "rescue"})
    let trailing = Input.action(
      "6708",
      nidhogg,
      Some({actionSequence: "0000a1", target: other, targetIndex: 1.0, targetCount: 2.0}),
    )
    partial(run.log(5000.0, trailing).sharedState, {"phase": "rescue"})
  },
)

check(
  "dragonsongs-reprise",
  "keeps the latest wheel direction after a delayed target row from the previous wheel",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("6708", nidhogg, None, None))->ignore
    partial(
      run.log(1000.0, Input.action("6715", nidhogg, Some({actionSequence: "A1"}))).alerts,
      [{"messageKey": "global.getIn"}],
    )
    partial(
      run.log(9000.0, Input.action("6716", nidhogg, Some({actionSequence: "A2"}))).alerts,
      [{"messageKey": "global.getOut"}],
    )
    let trailing = Input.action(
      "6715",
      nidhogg,
      Some({actionSequence: "0000a1", target: other, targetIndex: 1.0, targetCount: 2.0}),
    )
    let frame = run.log(16000.0, trailing)
    equal(frame.alerts, [])
    partial(frame.sharedState, {"inOut": "out"})
  },
)

check(
  "dragonsongs-reprise",
  "combines the personal wheel followup even when the first Eye hit row comes later",
  () => {
    let run = enter()
    run.log(200.0, marker("00EA", ~target=other, ()))->ignore
    run.log(1000.0, Input.cast("6708", nidhogg, None, None))->ignore
    run.log(2000.0, marker("0140", ()))->ignore
    run.log(3000.0, Input.gain("AC4", nidhogg, player, Some("00"), Some(19.0)))->ignore
    run.tick(3500.0)->ignore
    partial(
      run.log(5000.0, Input.cast("6712", nidhogg, None, None)).alerts,
      [{"messageKey": "gnashLash.stackInOut", "values": {"inout": "out"}}],
    )
    let wheel = Input.action(
      "6715",
      nidhogg,
      Some({actionSequence: "80000041", target: other, targetIndex: 1.0, targetCount: 2.0}),
    )
    partial(
      run.log(7000.0, wheel).alerts,
      [
        {
          "messageKey": "gnashLashFollow.upArrowDive2",
          "severity": "alert",
          "values": {"inout": "in"},
        },
      ],
    )
    run.log(
      7001.0,
      Input.action(
        "6714",
        nidhogg,
        Some({actionSequence: "80000042", target: other, targetIndex: 1.0, targetCount: 2.0}),
      ),
    )->ignore
    equal(run.log(7002.0, wheel).alerts, [])
  },
)

[false, true]->Array.forEach(missingJump =>
  check(
    "dragonsongs-reprise",
    `gives number three no tower call after the second Eye (jump missing: ${Driver.text(
        missingJump,
      )})`,
    () => {
      let run = enter()
      run.log(200.0, marker("00EA", ~target=other, ()))->ignore
      run.log(100000.0, Input.cast("6708", nidhogg, None, None))->ignore
      run.log(119000.0, marker("0141", ()))->ignore
      run.log(120000.0, Input.gain("AC3", nidhogg, player, Some("00"), Some(28.0)))->ignore
      run.log(126000.0, Input.cast("6712", nidhogg, None, None))->ignore
      run.log(130400.0, diveJump("10000002", 95.0))->ignore
      run.log(130410.0, diveJump("10000003", 100.0))->ignore
      run.log(130420.0, diveJump("10000004", 105.0))->ignore
      run.log(130500.0, Input.action("6714", nidhogg, None))->ignore
      run.log(140300.0, diveJump("10000005", 95.0))->ignore
      run.log(140310.0, diveJump("10000006", 105.0))->ignore
      run.log(147000.0, Input.cast("6713", nidhogg, None, None))->ignore
      run.log(151300.0, diveJump("10000007", 95.0))->ignore
      run.log(151310.0, diveJump(player.id, 100.0))->ignore
      if !missingJump {
        run.log(151320.0, diveJump("10000008", 105.0))->ignore
      }
      run.log(151700.0, Input.action("6716", nidhogg, None))->ignore
      equal(run.log(152000.0, Input.action("6714", nidhogg, None)).alerts, [])
    },
  )
)

check(
  "dragonsongs-reprise",
  "uses the second wheel cycle to identify the second Eye when the first hit is missing",
  () => {
    let run = enter()
    run.log(200.0, marker("00EA", ~target=other, ()))->ignore
    run.log(100000.0, Input.cast("6708", nidhogg, None, None))->ignore
    run.log(119000.0, marker("0141", ()))->ignore
    run.log(120000.0, Input.gain("AC3", nidhogg, player, Some("00"), Some(28.0)))->ignore
    run.log(126000.0, Input.cast("6712", nidhogg, None, None))->ignore
    run.log(130200.0, Input.action("6715", nidhogg, None))->ignore
    partial(
      run.log(147000.0, Input.cast("6713", nidhogg, None, None)).alerts,
      [{"messageKey": "gnashLash.circlesDive3", "dueMs": 147000.0}],
    )
    partial(
      run.log(151700.0, Input.action("6716", nidhogg, None)).alerts,
      [{"messageKey": "global.getOut", "dueMs": 151700.0}],
    )
    equal(run.log(152000.0, Input.action("6714", nidhogg, None)).alerts, [])
  },
)

check(
  "dragonsongs-reprise",
  "uses the shared move-away warning for Geirskogul after baiting",
  () => {
    let run = enter()
    run.log(100000.0, Input.cast("6708", nidhogg, None, None))->ignore
    run.log(137000.0, Input.action("6711", nidhogg, Some({target: player})))->ignore
    partial(
      run.log(141400.0, Input.cast("670A", nidhogg, None, None)).alerts,
      [{"messageKey": "global.moveAway", "severity": "info", "dueMs": 141400.0}],
    )
  },
)

check(
  "dragonsongs-reprise",
  "keeps the stack and dodge call for a second-wave Geirskogul baiter",
  () => {
    let run = enter()
    run.log(200.0, marker("00EA", ~target=other, ()))->ignore
    run.log(100000.0, Input.cast("6708", nidhogg, None, None))->ignore
    run.log(119000.0, marker("0140", ()))->ignore
    run.log(126000.0, Input.cast("6712", nidhogg, None, None))->ignore
    run.log(130400.0, diveJump("10000002", 95.0))->ignore
    run.log(130410.0, diveJump("10000003", 100.0))->ignore
    run.log(130420.0, diveJump("10000004", 105.0))->ignore
    run.log(130500.0, Input.action("6714", nidhogg, None))->ignore
    run.log(140300.0, diveJump(player.id, 95.0))->ignore
    run.log(140310.0, diveJump("10000006", 105.0))->ignore
    run.log(146900.0, Input.action("6711", nidhogg, Some({target: player})))->ignore
    run.log(147000.0, Input.cast("6713", nidhogg, None, None))->ignore
    run.log(151700.0, Input.action("6716", nidhogg, None))->ignore
    partial(
      run.log(152100.0, Input.cast("670A", nidhogg, None, None)).alerts,
      [{"messageKey": "geirskogul.stackInOut", "severity": "info", "values": {"inout": "out"}}],
    )
  },
)

check(
  "dragonsongs-reprise",
  "only combines Hallowed Wings with the first observed Nidhogg's position",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("6667", thordan, None))->ignore
    run.log(
      1100.0,
      `03|2021-06-16T20:46:38.5450000-07:00|${Driver.text(nidhogg.id)}|${Driver.text(
          nidhogg.name,
        )}|00|46|0000|28||3458|12612|30460|30460|10000|10000|0|0|89|134|0|-3.141593|c0e6f1c201e7285884fb6bf107c533ee`,
    )->ignore
    let request = run.request(Some(run.log(2000.0, Input.cast("6D23", hraesvelgr, None, None))))
    partial(request, {"actorIds": [nidhogg.id]})
    partial(
      run.reply(
        2001.0,
        request,
        PositionQuery.Positions({
          positions: [{actorId: nidhogg.id, x: 89.0, y: 134.0, sampledAtMs: 2000.0}],
        }),
      ).alerts,
      [
        {
          "messageKey": "wings.wingsDiveHead",
          "values": {"wings": "left", "head": "partyFar", "dive": "forward"},
        },
      ],
    )
    partial(
      run.log(11000.0, Input.cast("6D27", hraesvelgr, None, None)).alerts,
      [{"messageKey": "wings.wingsHead", "values": {"wings": "right", "head": "partyNear"}}],
    )
  },
)

check(
  "dragonsongs-reprise",
  "keeps Mortal Vow on the corrected timeline and reads each current holder",
  () => {
    let run = enter()
    run.log(100.0, "260 104:0:0:1:1")->ignore
    run.log(200.0, "260 104:1:1:1:1")->ignore
    run.log(1000.0, Input.action("6667", thordan, None))->ignore
    partial(
      run.tick(40300.0).alerts,
      [{"messageKey": "mortalVow", "values": {"variant": "vowSoon"}, "durationMs": 3700.0}],
    )
    run.log(44000.0, Input.action("6D30", nidhogg, None))->ignore
    run.log(44100.0, Input.gain("B50", nidhogg, other, None, None))->ignore
    run.log(69400.0, Input.action("6D23", hraesvelgr, None))->ignore
    equal(run.tick(74300.0).alerts, [])
    equal(run.tick(75299.0).alerts, [])
    partial(
      run.tick(75300.0).alerts,
      [
        {
          "messageKey": "mortalVow",
          "values": {"variant": "vowOn", "player": other.name},
          "durationMs": 3700.0,
        },
      ],
    )
    run.log(79000.0, Input.action("6D31", nidhogg, None))->ignore
    run.log(79100.0, Input.gain("B50", nidhogg, player, None, None))->ignore
    partial(
      run.tick(109400.0).alerts,
      [{"messageKey": "mortalVow", "values": {"variant": "vowOnYou"}, "durationMs": 3700.0}],
    )
    equal(run.failures, [])
  },
)

let gigaCast = (id, x, y, heading) => {
  let original = Input.cast(id, dragonKing, None, None)->String.split(":")
  let fields = original->Array.slice(~start=0, ~end=-4)
  fields->Array.concat([x, y, 0.0, heading]->Array.map(Driver.text))->Array.join(":")
}
check(
  "dragonsongs-reprise",
  "solves both Gigaflare rotations and consumes the positions between casts",
  () => {
    let run = enter()
    run.log(100.0, Input.action("71E4", nidhogg, None))->ignore
    run.log(1000.0, gigaCast("6D99", 100.0, 100.0, Math.Constants.pi))->ignore
    run.log(1100.0, gigaCast("6D9A", 100.0, 90.0, 0.0))->ignore
    partial(
      run.log(1200.0, gigaCast("6DD2", 110.0, 100.0, 0.0)).alerts,
      [
        {
          "messageKey": "gigaflare.directions",
          "values": {"start": "front", "rotation": "clockwise"},
        },
      ],
    )
    run.log(13000.0, gigaCast("6D99", 100.0, 100.0, -.Math.Constants.pi))->ignore
    equal(run.log(13200.0, gigaCast("6DD2", 90.0, 100.0, 0.0)).alerts, [])
    partial(
      run.log(13201.0, gigaCast("6D9A", 100.0, 90.0, 0.0)).alerts,
      [
        {
          "messageKey": "gigaflare.directions",
          "values": {"start": "front", "rotation": "counterclock"},
        },
      ],
    )
  },
)

let grinnaux: Input.actor = {id: "40000052", name: "Ser Grinnaux"}
let haurchefant: Input.actor = {id: "40000053", name: "Haurchefant"}
let darkscale: Input.actor = {id: "40000054", name: "Darkscale"}

let enterRescue = () => {
  let run = enter()
  run.log(100.0, Input.cast("6708", nidhogg, None, None))->ignore
  run.log(1000.0, Input.action("62E1", grinnaux, None))->ignore
  run
}

check(
  "dragonsongs-reprise",
  "keeps Rescue on a distinct late Nidhogg hit but accepts the failed rescue branch",
  () => {
    let run = enterRescue()
    partial(run.log(2000.0, Input.action("6708", nidhogg, None)).sharedState, {"phase": "rescue"})
    partial(run.log(2100.0, Input.action("63C8", thordan, None)).sharedState, {"phase": "rescue"})
    partial(
      run.log(56900.0, Input.cast("63C8", thordan, None, None)).sharedState,
      {"phase": "thordan"},
    )
  },
)

check(
  "dragonsongs-reprise",
  "enters Thordan Return on the rescue impact before the first cast",
  () => {
    let run = enterRescue()
    partial(
      run.log(43000.0, Input.action("6317", haurchefant, None)).sharedState,
      {"phase": "thordan-return"},
    )
  },
)

check("dragonsongs-reprise", "retires Wrath lightning on the transition to the dragons", () => {
  let run = enter()
  run.log(100.0, Input.cast("6B86", thordan, None, None))->ignore
  run.log(1000.0, Input.action("6B8F", darkscale, Some({target: player})))->ignore
  run.log(1500.0, Input.action("6667", thordan, None))->ignore
  equal(run.tick(3500.0).alerts, [])
})

check(
  "dragonsongs-reprise",
  "does not return to the dragons on a late hit during Dragon-king",
  () => {
    let run = enter()
    run.log(100.0, Input.action("71E4", nidhogg, None))->ignore
    partial(
      run.log(2000.0, Input.action("6667", thordan, None)).sharedState,
      {"phase": "dragon-king"},
    )
  },
)

["active", "removed", "dragon-king"]->Array.forEach(boundary =>
  check("dragonsongs-reprise", `checks Boiling before each warning when ${boundary}`, () => {
    let run = enter()
    run.log(100.0, Input.action("6667", thordan, None))->ignore
    run.log(1000.0, Input.gain("B52", nidhogg, player, Some("00"), Some(10.0)))->ignore
    if boundary == "dragon-king" {
      run.log(2000.0, Input.action("71E4", nidhogg, None))->ignore
      equal(run.tick(5000.0).alerts, [])
    } else {
      partial(run.tick(5000.0).alerts, [{"messageKey": "wyrmsbreath.hraesvelgr"}])
    }
    if boundary == "removed" {
      run.log(
        6000.0,
        "StatusRemove 1E:B52:Effect:0.00:40000020:Nidhogg:10000001:Player One:00:50000:50000",
      )->ignore
    }
    let alerts = run.tick(10000.0).alerts
    if boundary == "active" {
      partial(alerts, [{"messageKey": "pyretic.text"}])
    } else {
      equal(alerts, [])
    }
  })
)

check(
  "dragonsongs-reprise",
  "a repeated Incarnation hit preserves both Wrath thunder targets",
  () => {
    let run = enter()
    run.log(100.0, Input.cast("6B86", thordan, None, None))->ignore
    run.log(1000.0, Input.action("6B8F", darkscale, Some({target: player})))->ignore
    run.log(1100.0, Input.action("6B86", thordan, None))->ignore
    run.log(1200.0, Input.action("6B8F", darkscale, Some({target: other})))->ignore
    partial(run.tick(3500.0).alerts, [{"messageKey": "thunder.text"}])
    partial(
      run.tick(3800.0).alerts,
      [
        {
          "messageKey": "thunderTargets.text",
          "values": {"name1": "Party Two", "name2": "Player One"},
        },
      ],
    )
  },
)

check(
  "dragonsongs-reprise",
  "replaces a repeated sword and consumes the pair in marker order",
  () => {
    let run = enter()
    run.log(100.0, marker("00EA", ~target=other, ()))->ignore
    run.log(1000.0, Input.cast("63C8", thordan, None, None))->ignore
    let third: Input.actor = {id: "10000003", name: "Party Three"}
    equal(run.log(1100.0, marker("0033", ~target=third, ())).alerts, [])
    equal(run.log(1200.0, marker("0033", ~target=other, ())).alerts, [])
    partial(
      run.log(1300.0, marker("0032", ())).alerts,
      [
        someObject({"messageKey": "sword.sword1"}),
        someObject({
          "messageKey": "swordNames.text",
          "values": {"name1": "Player One", "name2": "Party Two"},
        }),
      ],
    )
    equal(run.log(1400.0, marker("0033", ~target=other, ())).alerts, [])
  },
)
