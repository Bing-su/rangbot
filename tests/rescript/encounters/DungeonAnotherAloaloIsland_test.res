open EndwalkerDungeonScenario
type reloadCase = {
  name: string,
  omitted: option<int>,
  last: string,
  preview: string,
  chamber: float,
}
let normal = registration("ew-dungeon-another-aloalo-island")
let savage = registration("ew-dungeon-another-aloalo-island-savage")
let ketuduke: Input.actor = {id: "40000001", name: "Ketuduke"}
let lala: Input.actor = {id: "40000002", name: "Lala"}
let statice: Input.actor = {id: "40000003", name: "Statice"}
let self: Input.actor = {id: "10000001", name: "Player"}
let healer: Input.actor = {id: "10000002", name: "Healer"}
let melee: Input.actor = {id: "10000003", name: "Melee"}
let ranged: Input.actor = {id: "10000004", name: "Ranged"}
let createRun = hard => {
  let run = createDriver(hard ? savage : normal, "another-aloalo-test", None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, hard ? "49C" : "49B")))->ignore
  run.log(0.0, `ChangePrimaryPlayer 02:${Driver.text(self.id)}:${Driver.text(self.name)}`)->ignore
  run.log(1.0, "260 104:0:0:1:0")->ignore
  run
}
let marker = (actor: Input.actor, id) => {
  `TargetIcon 1B:${Driver.text(actor.id)}:${Driver.text(actor.name)}:0000:0000:${id}:0000:0000:0000`
}
let issuedPreviews = (changes: array<SessionFrame.alertChange>) =>
  changes->Array.filterMap(change =>
    switch change {
    | Upsert({alert}) => Some(alert)
    | Retract(_) => None
    }
  )

[
  (false, "8ACC", "8AE7", "8ABC", "out", "in"),
  (false, "8ACE", "8AE9", "8ABC", "in", "out"),
  (true, "8AE7", "8ACC", "8AE0", "out", "in"),
  (true, "8AE9", "8ACE", "8AE0", "in", "out"),
]->Array.forEach(((hard, cast, wrongMode, hit, first, second)) =>
  check(
    "another-aloalo-island",
    `calls Twintides ${Driver.text(cast)} and its follow-up in difficulty ${Bool.toString(hard)}`,
    () => {
      let run = createRun(hard)
      equal(run.log(1000.0, Input.cast(wrongMode, ketuduke, None, None)).alerts, [])
      partial(
        run.log(2000.0, Input.cast(cast, ketuduke, None, None)).alerts,
        [
          {
            "messageKey": "twintides",
            "dueMs": 2000.0,
            "values": {"first": first, "second": second},
          },
        ],
      )
      partial(
        run.log(6000.0, Input.action(hit, ketuduke, Some({actionSequence: "AA"}))).alerts,
        [{"messageKey": "twintidesFollowup", "dueMs": 6000.0, "values": {"range": second}}],
      )
      run.log(14000.0, Input.cast(cast, ketuduke, None, None))->ignore
      equal(run.log(14500.0, Input.action(hit, ketuduke, Some({actionSequence: "AA"}))).alerts, [])
      partial(
        run.log(18000.0, Input.action(hit, ketuduke, None)).alerts,
        [{"messageKey": "twintidesFollowup", "values": {"range": second}}],
      )
    },
  )
)

[false, true]->Array.forEach(hard =>
  check(
    "another-aloalo-island",
    `waits from the first incomplete Bubble Net status in difficulty ${Bool.toString(hard)}`,
    () => {
      let run = createRun(hard)
      let own = Input.gain("ECC", ketuduke, self, None, None)
      equal(run.log(1000.0, own).alerts, [])
      equal(run.log(1100.0, own).alerts, [])
      equal(run.log(1200.0, Input.gain("ECC", ketuduke, healer, None, None)).alerts, [])
      equal(run.log(1300.0, Input.gain("E9F", ketuduke, melee, None, None)).alerts, [])
      equal(run.tick(1499.0).alerts, [])
      partial(
        run.tick(1500.0).alerts,
        [{"messageKey": "bubbleWith", "dueMs": 1500.0, "values": {"player": "Healer"}}],
      )
      equal(run.tick(1800.0).alerts, [])
    },
  )
)

[(false, "8ABA"), (true, "8ADF")]->Array.forEach(((hard, followup)) =>
  check(
    "another-aloalo-island",
    `uses the fourth Bubble Net status and the next round's first effect in difficulty ${Bool.toString(
        hard,
      )}`,
    () => {
      let run = createRun(hard)
      run.log(1000.0, Input.gain("ECC", ketuduke, self, None, None))->ignore
      run.log(1010.0, Input.gain("ECC", ketuduke, healer, None, None))->ignore
      run.log(1020.0, Input.gain("E9F", ketuduke, melee, None, None))->ignore
      partial(
        run.log(1030.0, Input.gain("E9F", ketuduke, ranged, None, None)).alerts,
        [
          {
            "messageKey": "bubbleWith",
            "values": {"buff": "fetters", "player": "Healer"},
            "dueMs": 1030.0,
          },
        ],
      )
      equal(run.tick(1520.0).alerts, [])
      partial(
        run.log(3000.0, Input.cast("8AB8", ketuduke, None, None)).alerts,
        [
          someObject({
            "messageKey": "bubbleNetMechPartner",
            "values": {"buff": "fetters", "grouping": "spread", "player": "Healer"},
          }),
        ],
      )
      partial(
        run.log(13000.0, Input.cast("8AB8", ketuduke, None, None)).alerts,
        [{"messageKey": "global.spreadThenStack"}],
      )
      partial(
        run.log(
          20000.0,
          Input.action(followup, ketuduke, Some({targetIndex: 1.0, targetCount: 4.0})),
        ).alerts,
        [{"messageKey": "global.stackMarker"}],
      )
    },
  )
)

[(false, "8889", "888C", "8CDE"), (true, "8BE0", "8BE3", "8CE0")]->Array.forEach(((
  hard,
  turns,
  blight,
  laser,
)) =>
  check(
    "another-aloalo-island",
    `separates Lala's boss and personal rotation evidence in difficulty ${Bool.toString(hard)}`,
    () => {
      let run = createRun(hard)
      run.log(2000.0, marker(lala, "01E4"))->ignore
      run.log(2500.0, Input.action(turns, lala, Some({targetIndex: 1.0, targetCount: 2.0})))->ignore
      run.log(3000.0, Input.gain("E8E", lala, self, None, None))->ignore
      run.log(3100.0, Input.gain("ECE", lala, self, None, None))->ignore
      run.log(3200.0, marker(self, "01ED"))->ignore
      partial(
        run.log(5000.0, Input.cast(blight, lala, None, None)).alerts,
        [{"messageKey": "direction.left"}],
      )
      equal(run.log(6000.0, Input.cast(blight, lala, None, None)).alerts, [])
      partial(
        run.log(7000.0, Input.cast(laser, lala, None, None)).alerts,
        [{"messageKey": "faceLala.right"}],
      )
      equal(run.log(8000.0, Input.cast(laser, lala, None, None)).alerts, [])
    },
  )
)

[false, true]->Array.forEach(hard =>
  check(
    "another-aloalo-island",
    `uses padded counts for Lala's Planar Tactics in difficulty ${Bool.toString(hard)}`,
    () => {
      let run = createRun(hard)
      let plan = [(self, "02"), (healer, "01"), (melee, "02"), (ranged, "03")]
      equal(run.log(999.0, Input.gain("E8C", lala, self, Some("1A"), None)).alerts, [])
      plan->Array.forEachWithIndex(
        ((target, count), ordinal) => {
          let index = Int.toFloat(ordinal)
          equal(
            run.log(1000.0 +. index, Input.gain("E8C", lala, target, Some(count), None)).alerts,
            [],
          )
        },
      )
      equal(run.log(1003.0, Input.gain("E8C", lala, self, Some("02"), None)).alerts, [])
      equal(run.log(1004.0, Input.gain("E8B", lala, healer, None, None)).alerts, [])
      partial(
        run.log(1005.0, Input.gain("E8B", lala, melee, None, None)).alerts,
        [
          {
            "messageKey": "planarSmallTwo",
            "speechKey": "planarSmallTwo",
            "dueMs": 1005.0,
            "durationMs": 7000.0,
          },
        ],
      )
      equal(run.log(1006.0, Input.gain("E8B", lala, melee, None, None)).alerts, [])
    },
  )
)

[false, true]->Array.forEach(hard =>
  check(
    "another-aloalo-island",
    `uses padded counts for Lala's Spatial Tactics in difficulty ${Bool.toString(hard)}`,
    () => {
      let run = createRun(hard)
      equal(run.log(1000.0, Input.gain("E8D", lala, self, Some("1A"), None)).alerts, [])
      equal(run.log(1001.0, Input.gain("E8D", lala, healer, Some("01"), None)).alerts, [])
      partial(
        run.log(1002.0, Input.gain("E8D", lala, self, Some("02"), None)).alerts,
        [{"messageKey": "spatial.2", "speechKey": "spatial.2", "dueMs": 1002.0}],
      )
      equal(run.log(1003.0, Input.gain("E8D", lala, self, Some("04"), None)).alerts, [])
    },
  )
)

[false, true]->Array.forEach(hard =>
  check(
    "another-aloalo-island",
    `does not carry a prior Bubble Net assignment into an incomplete round in difficulty ${Bool.toString(
        hard,
      )}`,
    () => {
      let run = createRun(hard)
      run.log(20000.0, Input.cast("8AA8", ketuduke, None, None))->ignore
      run.log(27000.0, Input.cast("8AAD", ketuduke, None, None))->ignore
      run.log(27100.0, Input.gain("E9F", ketuduke, self, None, None))->ignore
      run.log(27110.0, Input.gain("E9F", ketuduke, healer, None, None))->ignore
      run.log(27120.0, Input.gain("ECC", ketuduke, melee, None, None))->ignore
      run.log(27130.0, Input.gain("ECC", ketuduke, ranged, None, None))->ignore
      partial(
        run.log(34000.0, Input.cast("8AB8", ketuduke, None, None)).alerts,
        [
          someObject({
            "messageKey": "bubbleNetMechPartner",
            "values": {"buff": "bubble", "grouping": "spread", "player": "Healer"},
          }),
          someObject({"messageKey": "bubbleAnything"}),
        ],
      )
      [67000.0, 106600.0, 136700.0, 192000.0]->Array.forEach(
        at => {
          run.log(at, Input.cast("8AB4", ketuduke, None, None))->ignore
        },
      )
      run.log(239700.0, Input.cast("8AA8", ketuduke, None, None))->ignore
      run.log(246700.0, Input.cast("8AAD", ketuduke, None, None))->ignore
      run.log(246810.0, Input.gain("ECC", ketuduke, healer, None, None))->ignore
      run.log(246820.0, Input.gain("E9F", ketuduke, melee, None, None))->ignore
      run.log(246830.0, Input.gain("E9F", ketuduke, ranged, None, None))->ignore
      equal(run.log(253700.0, Input.cast("8AB4", ketuduke, None, None)).alerts, [])
    },
  )
)

[(false, "894A", "894D", "894E", "894B"), (true, "8967", "8927", "896B", "8968")]->Array.forEach(((
  hard,
  reload,
  balloon,
  pop,
  trigger,
)) =>
  check(
    "another-aloalo-island",
    `consumes a reload chamber once through Balloon and Pop in difficulty ${Bool.toString(hard)}`,
    () => {
      let run = createRun(hard)
      run.log(100.0, Input.cast(reload, statice, None, None))->ignore
      let earlier = Input.action("8925", statice, None)
      let complete = Input.action(reload, statice, None)
      run.log(200.0, earlier)->ignore
      run.log(300.0, complete)->ignore
      run.log(1000.0, Input.cast(reload, statice, None, None))->ignore
      equal(run.log(1010.0, earlier).alertChanges, [])
      equal(run.log(1020.0, complete).alertChanges, [])
      partial(
        issuedPreviews(
          run.log(
            1100.0,
            Input.action(
              "8926",
              statice,
              Some({actionSequence: "002B", targetIndex: 1.0, targetCount: 2.0}),
            ),
          ).alertChanges,
        ),
        [{"messageKey": "global.stackThenSpread", "severity": "alert", "dueMs": 1100.0}],
      )
      equal(
        run.log(1101.0, Input.action("8926", statice, Some({actionSequence: "2B"}))).alertChanges,
        [],
      )
      run.log(1200.0, Input.action("8925", statice, None))->ignore
      partial(
        issuedPreviews(run.log(1300.0, Input.action("8926", statice, None)).alertChanges),
        [
          {
            "messageKey": "safeLater",
            "severity": "info",
            "dueMs": 1300.0,
            "values": {"number": 2.0},
          },
        ],
      )
      [1400.0, 1500.0, 1600.0, 1700.0]->Array.forEach(
        at => {
          run.log(at, Input.action("8925", statice, None))->ignore
        },
      )
      equal(run.log(1800.0, Input.action("8925", statice, None)).alertChanges, [])
      partial(
        run.log(3000.0, Input.cast(balloon, statice, None, None)).alerts,
        [{"messageKey": "safeSoon", "values": {"number": 2.0}}],
      )
      equal(run.log(3500.0, Input.cast(trigger, statice, None, None)).alerts, [])
      partial(
        run.log(4000.0, Input.cast(pop, statice, None, None)).alerts,
        [{"messageKey": "knockbackToNumber", "values": {"number": 2.0}}],
      )
    },
  )
)

check(
  "another-aloalo-island",
  "delivers the stateful Radiance cue four seconds early and clears on wipe",
  () => {
    let run = createRun(false)
    run.log(1000.0, "SystemLogMessage 29:00:7DC:00:1147:00")->ignore
    run.log(5000.0, Input.gain("E8F", lala, self, None, None))->ignore
    equal(run.tick(43899.0).alerts, [])
    partial(run.tick(43900.0).alerts, [{"messageKey": "radiance.back", "dueMs": 43900.0}])
    run.log(44000.0, "SystemLogMessage 29:00:7DE:0000:00:00")->ignore
    equal(run.tick(51100.0).alerts, [])
  },
)

check(
  "another-aloalo-island",
  "calls the first load and middle dud immediately and confirms both later assignments",
  () => {
    let run = createRun(false)
    run.log(1000.0, Input.cast("894A", statice, None, None))->ignore
    partial(
      issuedPreviews(run.log(2000.0, Input.action("8925", statice, None)).alertChanges),
      [
        {
          "messageKey": "global.spreadThenStack",
          "speechKey": "global.spreadThenStack",
          "severity": "alert",
          "dueMs": 2000.0,
        },
      ],
    )
    run.log(3300.0, Input.action("8925", statice, None))->ignore
    run.log(4600.0, Input.action("8925", statice, None))->ignore
    partial(
      issuedPreviews(run.log(5900.0, Input.action("8926", statice, None)).alertChanges),
      [
        {
          "messageKey": "safeLater",
          "speechKey": "safeLater",
          "severity": "info",
          "dueMs": 5900.0,
          "values": {"number": 3.0},
        },
      ],
    )
    [7200.0, 8500.0, 9800.0]->Array.forEach(atMs => {
      equal(run.log(atMs, Input.action("8925", statice, None)).alertChanges, [])
    })
    equal(run.log(11100.0, Input.action("8926", statice, None)).alertChanges, [])
    let reload = run.log(12000.0, Input.action("894A", statice, None))
    equal(reload.alertChanges, [])
    equal(reload.alerts, [])
    partial(
      run.log(23000.0, Input.cast("8D1A", statice, None, None)).alerts,
      [{"messageKey": "global.spread"}],
    )
    partial(
      run.log(33000.0, Input.cast("894B", statice, None, None)).alerts,
      [{"messageKey": "number", "values": {"number": 3.0}}],
    )
    partial(
      run.log(45000.0, Input.cast("8959", statice, None, None)).alerts,
      [{"messageKey": "global.stackMarker"}],
    )
  },
)

(
  [
    {
      name: "a missing first load",
      omitted: Some(0),
      last: "8925",
      preview: "global.spreadThenStack",
      chamber: 1.0,
    },
    {
      name: "a missing second load",
      omitted: Some(1),
      last: "8925",
      preview: "global.stackThenSpread",
      chamber: 1.0,
    },
    {
      name: "a missing eighth load",
      omitted: Some(7),
      last: "8925",
      preview: "global.stackThenSpread",
      chamber: 2.0,
    },
    {
      name: "a contradictory eighth load",
      omitted: None,
      last: "8926",
      preview: "global.stackThenSpread",
      chamber: 2.0,
    },
  ]: array<reloadCase>
)->Array.forEach(({name, omitted, last, preview, chamber}) =>
  check(
    "another-aloalo-island",
    `withdraws the previews at reload resolution with ${Driver.text(name)}`,
    () => {
      let run = createRun(false)
      run.log(1000.0, Input.cast("894A", statice, None, None))->ignore
      let bullets = ["8926", "8925", "8926", "8925", "8925", "8925", "8925", last]
      bullets->Array.forEachWithIndex(
        (id, ordinal) => {
          let index = Int.toFloat(ordinal)
          if Some(ordinal) != omitted {
            run.log(1200.0 +. index *. 100.0, Input.action(id, statice, None))->ignore
          }
        },
      )
      partial(
        issuedPreviews(run.changes),
        [
          someObject({"messageKey": preview}),
          someObject({"messageKey": "safeLater", "values": {"number": chamber}}),
        ],
      )
      let previewIds = run.changes->Array.filterMap(
        change =>
          switch change {
          | Upsert({id}) => Some(id)
          | Retract(_) => None
          },
      )
      let reloadEnd = Input.action("894A", statice, None)
      partial(
        run.log(2000.0, reloadEnd),
        {
          "alertChanges": previewIds->Array.map(id => {"id": id, "kind": "retract"}),
          "alerts": [{"messageKey": "checkReload"}],
        },
      )
      equal(run.log(2001.0, reloadEnd).alerts, [])
      equal(run.log(3000.0, Input.cast("8D1A", statice, None, None)).alerts, [])
      equal(run.log(4000.0, Input.cast("894D", statice, None, None)).alerts, [])
      partial(
        run.log(5000.0, Input.cast("894E", statice, None, None)).alerts,
        [{"messageKey": "global.knockback"}],
      )
      equal(run.log(6000.0, Input.cast("894B", statice, None, None)).alerts, [])
      run.log(10000.0, Input.cast("894A", statice, None, None))->ignore
      partial(
        issuedPreviews(run.log(10200.0, Input.action("8925", statice, None)).alertChanges),
        [{"messageKey": "global.spreadThenStack", "speechKey": "global.spreadThenStack"}],
      )
    },
  )
)

checkAsync(
  "another-aloalo-island",
  "voices the neutral Savage reload check in both content languages",
  async () => {
    let run = createRun(true)
    run.log(1000.0, Input.cast("8967", statice, None, None))->ignore
    run.log(1200.0, Input.action("8925", statice, None))->ignore
    let resolution = run.log(
      2300.0,
      Input.action("8967", statice, Some({targetIndex: 1.0, targetCount: 2.0})),
    )
    partial(resolution.alerts, [{"messageKey": "checkReload", "speechKey": "checkReload"}])
    let locale = await ContentRuntime.createI18n("en", savage.catalogs)
    equal(
      translatedMessage(locale, "checkReload", Some({language: "en"})),
      Some("Check stack/spread order and safe chamber"),
    )
    equal(
      translatedMessage(locale, "checkReload", Some({language: "ko"})),
      Some("쉐어·산개 순서와 안전한 탄창 확인"),
    )
  },
)

check(
  "another-aloalo-island",
  "requires a complete Dart group before classifying the local player as unmarked",
  () => {
    let run = createRun(false)
    run.log(1000.0, Input.gain("E9E", statice, healer, None, None))->ignore
    run.log(1050.0, Input.gain("E9E", statice, melee, None, None))->ignore
    equal(run.tick(1550.0).alerts, [])
    run.log(2000.0, Input.gain("E9E", statice, healer, None, None))->ignore
    run.log(2050.0, Input.gain("E9E", statice, melee, None, None))->ignore
    partial(
      run.log(2100.0, Input.gain("E9E", statice, ranged, None, None)).alerts,
      [{"messageKey": "noDartOnYou"}],
    )
    run.log(3000.0, Input.gain("E9E", statice, self, None, None))->ignore
    partial(run.tick(3500.0).alerts, [{"messageKey": "dartOnYou"}])
  },
)

[(false, "8ABA", "8AB7", "8AC1"), (true, "8ADF", "8ADE", "8AE1")]->Array.forEach(((
  hard,
  spread,
  stack,
  angrySeas,
)) =>
  check(
    "another-aloalo-island",
    `keeps Ketuduke's later Hydro rounds aligned after missing primary buffs in difficulty ${Bool.toString(
        hard,
      )}`,
    () => {
      let replay = (omitOpeningCast, omitFifthBuff) => {
        let run = createRun(hard)
        run.log(1000.0, "SystemLogMessage 29:00:7DC:00:1146:00")->ignore
        let primary = (at, id, ~observeCast=true, ()) => {
          let cast = observeCast
            ? Some(
                run.log(at -. 5000.0, Input.cast(id, ketuduke, None, Some({castTimeSeconds: 5.0}))),
              )
            : None
          let sequence = hex(at +. 1.0)
          run.log(at, Input.action(id, ketuduke, Some({actionSequence: sequence})))->ignore
          run.log(
            at +. 1.0,
            Input.action(
              id,
              ketuduke,
              Some({actionSequence: sequence, targetIndex: 1.0, targetCount: 2.0}),
            ),
          )->ignore
          cast->Option.map(frame => frame.SessionFrame.alerts)
        }
        let observeSixthRound = () => {
          run.log(212600.0, Input.action(spread, ketuduke, None))->ignore
          run.log(213200.0, Input.action(stack, ketuduke, None))->ignore
          run.log(217800.0, Input.action(spread, ketuduke, None))->ignore
          run.log(
            249700.0,
            Input.cast("8AAD", ketuduke, None, Some({castTimeSeconds: 5.0})),
          )->ignore
          run.log(254700.0, Input.action("8AAD", ketuduke, None))->ignore
          run.log(254710.0, Input.gain("E9F", ketuduke, self, None, None))->ignore
          run.tick(255210.0)->ignore
          let sixth = primary(261700.0, "8AB8", ())
          let afterSixth = run.log(286000.0, Input.action(spread, ketuduke, None)).alerts
          (sixth, afterSixth)
        }
        primary(42000.0, "8AB8", ~observeCast=!omitOpeningCast, ())->ignore
        run.log(66100.0, Input.action(spread, ketuduke, None))->ignore
        primary(75000.0, "8AB4", ())->ignore
        run.log(78100.0, Input.action("8C6D", ketuduke, None))->ignore
        run.log(97300.0, Input.action(stack, ketuduke, None))->ignore
        run.log(103500.0, Input.action(spread, ketuduke, None))->ignore
        primary(114600.0, "8AB4", ())->ignore
        run.log(135000.0, Input.action(stack, ketuduke, None))->ignore
        primary(144700.0, "8AB8", ())->ignore
        run.log(178000.0, Input.action(spread, ketuduke, None))->ignore
        if !omitFifthBuff {
          primary(200400.0, "8AB8", ())->ignore
        }
        run.log(203400.0, Input.action("8AB5", ketuduke, None))->ignore
        let angry = run.log(206400.0, Input.cast(angrySeas, ketuduke, None, None)).alerts
        let earlier = run.alerts->Array.find(alert => alert.dueMs == 195400.0)
        let (sixth, afterSixth) = observeSixthRound()
        (earlier, angry, sixth, afterSixth)
      }
      [(false, false), (true, false), (false, true)]->Array.forEach(
        ((omitOpeningCast, omitFifthBuff)) => {
          let (earlier, angry, sixth, afterSixth) = replay(omitOpeningCast, omitFifthBuff)
          if omitFifthBuff {
            equal(earlier, None)
          } else {
            partial(earlier->Option.getOrThrow, {"messageKey": "global.spreadThenStack"})
          }
          partial(angry, [{"messageKey": "angrySeas", "values": {"group": "spread"}}])
          switch sixth {
          | Some([mechanic, reminder]) =>
            partial(
              mechanic,
              {"messageKey": "bubbleNetMech", "values": {"buff": "bubble", "grouping": "spread"}},
            )
            partial(reminder, someObject({"messageKey": "bubbleAnything"}))
          | _ => JsError.throwWithMessage("Expected both sixth-round warnings")
          }
          equal(afterSixth, [])
        },
      )
    },
  )
)

[false, true]->Array.forEach(hard => {
  check(
    "another-aloalo-island",
    `uses Lala's turns only at the refreshed march deadline (savage ${Bool.toString(hard)})`,
    () => {
      let run = createRun(hard)
      let march = Input.gain("E83", lala, self, Some("00"), Some(12.0))
      run.log(100.0, Input.gain("E89", lala, self, None, None))->ignore
      run.log(200.0, marker(self, "01EE"))->ignore
      run.log(300.0, march)->ignore
      run.log(1300.0, march)->ignore
      equal(run.tick(4300.0).alerts, [])
      partial(run.tick(5300.0).alerts, [{"messageKey": "march.right", "dueMs": 5300.0}])
    },
  )
  check(
    "another-aloalo-island",
    `skips a removed Statice march and keeps the next direction (savage ${Bool.toString(hard)})`,
    () => {
      let run = createRun(hard)
      run.log(100.0, Input.gain("DD4", statice, self, Some("00"), Some(12.0)))->ignore
      run.log(
        500.0,
        "StatusRemove 1E:DD4:Effect:0.00:40000003:Statice:10000001:Player:00:50000:50000",
      )->ignore
      run.log(1100.0, Input.gain("DD5", statice, self, Some("00"), Some(12.0)))->ignore
      equal(run.tick(5100.0).alerts, [])
      partial(
        run.tick(6100.0).alerts,
        [{"messageKey": "faceToGrouping", "values": {"direction": "right"}}],
      )
    },
  )
})

check(
  "another-aloalo-island",
  "uses distinct missile targets even when two missiles tether the same player",
  () => {
    let run = createRun(false)
    let link = (source, target: Input.actor) =>
      `Tether 23:${source}:Surprising Missile:${target.id}:${target.name}:0000:0000:0011:0:0:0`
    run.log(100.0, link("40000010", self))->ignore
    equal(run.log(200.0, link("40000011", self)).alerts, [])
    partial(run.log(300.0, link("40000012", healer)).alerts, [{"messageKey": "missileSpread"}])
    equal(run.tick(700.0).alerts, [])
  },
)

check(
  "another-aloalo-island",
  "Saturate clears the first crystal layout before the second cast",
  () => {
    let run = createRun(false)
    let crystal = id =>
      `AddCombatant 03:${id}:Spring Crystal:00:64:0000:00::12607:16538:100:100:0:0:0:0:10:15:0:0`
    run.log(100.0, Input.cast("8AA8", ketuduke, None, None))->ignore
    run.log(200.0, crystal("40000010"))->ignore
    partial(run.session.sharedState, {"ketuduke": {"crystals": [{"id": "40000010"}]}})
    run.log(300.0, Input.cast("8AAB", ketuduke, None, None))->ignore
    run.log(400.0, Input.cast("8AA8", ketuduke, None, None))->ignore
    run.log(500.0, crystal("40000011"))->ignore
    partial(
      run.session.sharedState,
      {"ketuduke": {"crystalRound": 2, "crystals": [{"id": "40000011"}]}},
    )
  },
)

[(false, "8BB9", "8BCA"), (true, "8BCA", "8BB9")]->Array.forEach(((hard, id, other)) =>
  check("another-aloalo-island", `pairs Bubble Shower and Crab Dribble only for ${id}`, () => {
    let run = createRun(hard)
    let snipper: Input.actor = {id: "40000008", name: "Aloalo Snipper"}
    partial(
      run.log(100.0, Input.cast(id, snipper, None, None)).alerts,
      [{"messageKey": "backThenFront"}],
    )
    equal(run.log(200.0, Input.action(other, snipper, None)).alerts, [])
    partial(
      run.log(500.0, Input.action(id, snipper, None)).alerts,
      [{"messageKey": "global.goFront"}],
    )
    equal(run.failures, [])
  })
)
