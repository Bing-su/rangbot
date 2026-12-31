open EncounterTimelineScenario
let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let action = abilityId => Input.action(abilityId, boss, None)
let uptime = (enabled): option<Driver.context> => Some({
  logLanguage: "unknown",
  options: dict{"dt-raid-r12s.uptimeKnockbackStrat": Driver.text(enabled)},
})
let beginning = [
  Driver.wire(Input.zone(1.0, 0.0, "52F")),
  Driver.wire(Input.log(2.0, 0.0, Input.cast("B4C6", boss, None, None))),
]
let marker = markerId =>
  `27|2026-10-30T12:00:00.0000000+09:00|10000001|Player|0|0|${markerId}|0|0|0|0123456789abcdef0123456789abcdef`
[
  ("B4CB", "global.rightThenLeft", "B4D1", "global.goLeft", 300.0, 4.0),
  ("B4CD", "global.leftThenRight", "B4D2", "global.goRight", 300.0, 4.0),
  ("B4CC", "slaughterKnockbackNWThenNE", "B4CF", "slaughterKnockbackNE", 1100.0, 5.0),
  ("B4CE", "slaughterKnockbackNEThenNW", "B4D0", "slaughterKnockbackNW", 1100.0, 5.0),
]->Array.forEach(((collect, sequence, followup, messageKey, due, deliveryFrame)) =>
  check("r12s-slaughtershed", `preserves ${collect} collection, sequence and cleanup`, () => {
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning->Array.concat([
        Driver.wire(Input.log(3.0, 100.0, action(collect))),
        Driver.wire(Input.log(4.0, 200.0, action("B4D4")->String.replace("21|", "22|"))),
        Driver.wire(Input.log(5.0, 300.0, action(followup))),
        Driver.wire(Input.tick(6.0, due)),
      ]),
      None,
      None,
    )
    partial(
      frames->Array.get(3)->Option.map(item => item.alerts),
      [{"messageKey": sequence, "durationMs": 5500.0}],
    )
    partial(
      frames->Array.get(Int.fromFloat(deliveryFrame))->Option.map(item => item.alerts),
      [{"messageKey": messageKey}],
    )
    partial(current.sharedState, {"slaughterDodge": Null.null})
    equal(current.contentFailures, [])
  })
)

[false, true]->Array.forEach(enabled =>
  check(
    "r12s-slaughtershed",
    `schedules the optional immunity timing only when enabled=${Driver.text(enabled)}`,
    () => {
      let {frames, session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        beginning->Array.concat([
          Driver.wire(Input.log(3.0, 100.0, action("B4CC"))),
          Driver.wire(Input.tick(4.0, 11599.0)),
          Driver.wire(Input.tick(5.0, 11600.0)),
        ]),
        Some("r12s"),
        uptime(enabled),
      )
      equal(frames->Array.get(3)->Option.map(item => item.alerts), [])
      equal(
        current.alerts->Array.map(
          (alert: SessionFrame.alert) =>
            {"messageKey": alert.messageKey, "durationMs": duration(alert), "dueMs": alert.dueMs},
        ),
        enabled ? [{"messageKey": "global.knockback", "durationMs": 1800.0, "dueMs": 11600.0}] : [],
      )
    },
  )
)

check(
  "r12s-slaughtershed",
  "keeps sequence suppression per ability and clears the plan before delayed followup delivery",
  () => {
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning->Array.concat([
        Driver.wire(Input.log(3.0, 100.0, action("B4CC"))),
        Driver.wire(Input.log(4.0, 200.0, action("B4D4"))),
        Driver.wire(Input.log(5.0, 400.0, action("B4D4"))),
        Driver.wire(Input.log(6.0, 500.0, action("B4D5"))),
        Driver.wire(Input.log(7.0, 600.0, action("B4CF"))),
        Driver.wire(Input.log(8.0, 1300.0, action("B4D5"))),
        Driver.wire(Input.tick(9.0, 1400.0)),
      ]),
      None,
      None,
    )
    partial(
      frames->Array.get(3)->Option.map(item => item.alerts),
      [{"messageKey": "slaughterKnockbackNWThenNE"}],
    )
    equal(frames->Array.get(4)->Option.map(item => item.alerts), [])
    partial(
      frames->Array.get(5)->Option.map(item => item.alerts),
      [{"messageKey": "slaughterKnockbackNWThenNE"}],
    )
    partial(
      frames->Array.get(6)->Option.map(item => item.sharedState),
      {"slaughterDodge": Null.null},
    )
    equal(frames->Array.get(7)->Option.map(item => item.alerts), [])
    partial(current.alerts, [{"messageKey": "slaughterKnockbackNE", "dueMs": 1400.0}])
  },
)

checkAsync(
  "r12s-slaughtershed",
  "combines self spread, observed spot and a late dodge without relying on declaration order",
  async () => {
    let {session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning->Array.concat([
        Driver.wire(Input.log(3.0, 1.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Driver.wire(Input.log(4.0, 2.0, "261 105:Add:40000010:BNpcID:1EBF29:PosX:113:PosY:88.5")),
        Driver.wire(Input.log(5.0, 3.0, "261 105:Add:40000011:BNpcID:1EBF29:PosX:110:PosY:87")),
        Driver.wire(Input.log(6.0, 4.0, "261 105:Add:40000012:BNpcID:1EBF29:PosX:89:PosY:96.5")),
        Driver.wire(Input.log(7.0, 100.0, marker("0177"))),
        Driver.wire(Input.log(8.0, 150.0, action("B4CC"))),
        Driver.wire(Input.tick(9.0, 200.0)),
      ]),
      None,
      None,
    )
    partial(
      current.alerts,
      [
        {
          "messageKey": "slaughterMarkerDirectionDodge",
          "values": {"action": "spread", "direction": "NE", "dodge": "knockbackNW"},
          "durationMs": 6000.0,
        },
      ],
    )
    let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
    equal(
      translatedMessage(
        i18n,
        "slaughterMarkerDirectionDodge",
        Some({values: ?alertValues(current.alerts->Array.get(0))}),
      ),
      Some("산개 북동 => 북서쪽에서 넉백"),
    )
    equal(current.contentFailures, [])
  },
)

check(
  "r12s-slaughtershed",
  "clears the used stack spot after delivering delayed marker output",
  () => {
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning->Array.concat([
        Driver.wire(Input.log(3.0, 1.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Driver.wire(Input.log(4.0, 2.0, "261 105:Add:40000010:BNpcID:1EBF29:PosX:113:PosY:88.5")),
        Driver.wire(Input.log(5.0, 3.0, "261 105:Add:40000011:BNpcID:1EBF29:PosX:110:PosY:87")),
        Driver.wire(Input.log(6.0, 4.0, "261 105:Add:40000012:BNpcID:1EBF29:PosX:89:PosY:96.5")),
        Driver.wire(Input.log(7.0, 100.0, marker("013D"))),
        Driver.wire(Input.tick(8.0, 200.0)),
        Driver.wire(Input.tick(9.0, 299.0)),
        Driver.wire(Input.tick(10.0, 300.0)),
      ]),
      None,
      None,
    )
    partial(
      frames->Array.get(7)->Option.map(item => item.alerts),
      [
        {
          "messageKey": "slaughterMarkerDirection",
          "dueMs": 200.0,
          "values": {"action": "stackSelf", "direction": "NW"},
        },
      ],
    )
    partial(
      frames->Array.get(8)->Option.map(item => item.sharedState),
      {"doorboss": {"stackCorner": "NW"}},
    )
    partial(current.sharedState, {"doorboss": {"stackCorner": Null.null}})
    equal(current.contentFailures, [])
  },
)

[true, false]->Array.forEach(otherFirst =>
  check(
    "r12s-slaughtershed",
    `keeps personal spread independent of other markers (other first=${Driver.text(otherFirst)})`,
    () => {
      let personal = marker("0177")
      let other = personal->String.replace("10000001|Player", "10000002|Other")
      let dueMs = otherFirst ? 210.0 : 200.0
      let {frames, session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        beginning->Array.concat([
          Driver.wire(Input.log(3.0, 1.0, "ChangePrimaryPlayer 02:10000001:Player")),
          Driver.wire(Input.log(4.0, 100.0, otherFirst ? other : personal)),
          Driver.wire(Input.log(5.0, 110.0, otherFirst ? personal : other)),
          Driver.wire(Input.log(6.0, 120.0, personal)),
          Driver.wire(Input.tick(7.0, dueMs -. 1.0)),
          Driver.wire(Input.tick(8.0, dueMs)),
        ]),
        None,
        None,
      )
      equal(frames->Array.slice(~start=2, ~end=-1)->Array.flatMap(frame => frame.alerts), [])
      partial(
        current.alerts,
        [
          {
            "messageKey": "slaughterMarker",
            "values": {"action": "spread"},
            "dueMs": dueMs,
            "durationMs": 6000.0,
          },
        ],
      )
      equal(current.alerts->Array.length, 1)
      equal(current.contentFailures, [])
    },
  )
)

[("13", "Tank"), ("18", "Party"), ("19", "Party")]->Array.forEach(((job, suffix)) =>
  check("r12s-slaughtershed", `keeps head baits and later spread distinct for job ${job}`, () => {
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
        Driver.wire(
          Input.log(
            3.0,
            1.0,
            `AddCombatant 03:10000001:Player:${job}:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0`,
          ),
        ),
        Driver.wire(Input.log(4.0, 100.0, "Director 21:80034E6C:8000000D:1E01:00:00:00")),
        Driver.wire(Input.log(5.0, 200.0, action("B4AB"))),
      ],
      None,
      None,
    )
    partial(
      frames->Array.get(3)->Option.map(item => item.alerts),
      [{"messageKey": `splitHeads${suffix}`, "severity": "info", "durationMs": 9000.0}],
    )
    partial(
      current.alerts,
      [{"messageKey": `venomHeads${suffix}`, "severity": "alert", "durationMs": 2400.0}],
    )
  })
)

check(
  "r12s-slaughtershed",
  "rearms the same immunity and sequence rules across three Slaughtershed occurrences",
  () => {
    let rounds = Array.fromInitializer(~length=3, ordinal => {
      let round = Int.toFloat(ordinal)

      let at = round *. 29000.0
      let sequence = round *. 5.0 +. 3.0
      [
        Driver.wire(
          Input.log(sequence, at, Input.cast(round == 0.0 ? "B4C6" : "B4C3", boss, None, None)),
        ),
        Driver.wire(Input.log(sequence +. 1.0, at +. 100.0, action("B4CC"))),
        Driver.wire(Input.log(sequence +. 2.0, at +. 7000.0, action("B4D5"))),
        Driver.wire(Input.log(sequence +. 3.0, at +. 11000.0, action("B4CF"))),
        Driver.wire(Input.tick(sequence +. 4.0, at +. 12000.0)),
      ]
    })->Array.flat
    let inputs =
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
      ]->Array.concat(rounds)
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      inputs,
      Some("r12s"),
      uptime(true),
    )
    let alerts = frames->Array.flatMap(frame => frame.alerts)
    equal(
      alerts
      ->Array.filter(alert => alert.messageKey == "global.knockback")
      ->Array.map(alert => alert.dueMs),
      [11600.0, 40600.0, 69600.0],
    )
    equal(
      alerts->Array.filter(alert => alert.messageKey == "slaughterKnockbackNWThenNE")->Array.length,
      3,
    )
    equal(
      alerts->Array.filter(alert => alert.messageKey == "slaughterKnockbackNE")->Array.length,
      3,
    )
    partial(current.sharedState, {"slaughterDodge": Null.null})
    equal(current.contentFailures, [])
  },
)

["cast", "action"]->Array.forEach(signal =>
  check("r12s-slaughtershed", `closes Slaughtershed advice at the next phase ${signal}`, () => {
    let transition = signal == "cast" ? Input.cast("B4DC", boss, None, None) : action("B4DC")
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning->Array.concat([
        Driver.wire(Input.log(3.0, 100.0, action("B4CC"))),
        Driver.wire(Input.log(4.0, 200.0, transition)),
        Driver.wire(Input.log(5.0, 300.0, action("B4D4"))),
        Driver.wire(Input.tick(6.0, 11600.0)),
      ]),
      Some("r12s"),
      uptime(true),
    )
    partial(
      frames->Array.get(3)->Option.map(item => item.sharedState),
      {"phase": "replication1", "slaughterDodge": Null.null},
    )
    equal(frames->Array.slice(~start=4)->Array.flatMap(frame => frame.alerts), [])
    equal(current.contentFailures, [])
  })
)

check(
  "r12s-slaughtershed",
  "discards a delayed Slaughtershed follow-up after phase recovery",
  () => {
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning->Array.concat([
        Driver.wire(Input.log(3.0, 100.0, action("B4CC"))),
        Driver.wire(Input.log(4.0, 200.0, action("B4CF"))),
        Driver.wire(Input.log(5.0, 300.0, action("B4DC"))),
        Driver.wire(Input.tick(6.0, 1000.0)),
      ]),
      None,
      None,
    )
    partial(
      frames->Array.get(3)->Option.map(item => item.sharedState),
      {"slaughterDodge": Null.null},
    )
    partial(current.sharedState, {"phase": "replication1"})
    equal(current.alerts, [])
    equal(current.contentFailures, [])
  },
)

["BEC0", "B4C6"]->Array.forEach(id =>
  check(
    "r12s-slaughtershed",
    `retains the active dodge across old or duplicate phase signal ${id}`,
    () => {
      let {session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        beginning->Array.concat([
          Driver.wire(Input.log(3.0, 100.0, action("B4CC"))),
          Driver.wire(Input.log(4.0, 200.0, action(id))),
          Driver.wire(Input.tick(5.0, 11600.0)),
        ]),
        Some("r12s"),
        uptime(true),
      )
      partial(current.sharedState, {"phase": "slaughtershed", "slaughterDodge": "knockbackNW"})
      partial(
        current.alerts,
        [{"messageKey": "global.knockback", "dueMs": 11600.0, "durationMs": 1800.0}],
      )
      equal(current.contentFailures, [])
    },
  )
)

check(
  "r12s-slaughtershed",
  "a late knockback target cannot restore a consumed plan or repeat immunity",
  () => {
    let (first, late) = Input.twoTargetRows("B4CC", boss, "0201")
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning,
      Some("r12s"),
      uptime(true),
    )
    run.log(100.0, first)->ignore
    run.log(300.0, action("B4CF"))->ignore
    run.log(1200.0, late)->ignore
    partial(run.session.sharedState, {"slaughterDodge": Null.null})
    equal(run.log(1300.0, action("B4D4")).alerts, [])
    partial(run.tick(11600.0).alerts, [{"messageKey": "global.knockback"}])
    equal(run.tick(12700.0).alerts, [])
  },
)
