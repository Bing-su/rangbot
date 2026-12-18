open EncounterTimelineScenario
let boss: Input.actor = {id: "40000001", name: "Pandæmonium"}
let me: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let registration = () => {
  let entry = registration("ew-raid-p10s")

  entry
}
let pull = () => {
  let run = createDriver(registration(), "p10s", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "47E", "elapsedMs": 0.0}))->ignore
  run.log(1.0, `ChangePrimaryPlayer 02:${Driver.text(me.id)}:${Driver.text(me.name)}`)->ignore
  run
}
let marker = (id, ~target=me, ()) => {
  `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(
      target.name,
    )}:0000:0000:${id}:0000:0000:0000`
}
check(
  "p10s",
  "sets the Bonds deadline independently for each round and consumes the follow-up once",
  () => {
    let run = pull()
    run.log(114800.0, Input.cast("82A1", boss, None, None))->ignore
    run.log(125800.0, Input.gain("DDE", boss, me, Some("00"), Some(20.0)))->ignore
    partial(
      run.log(125810.0, Input.gain("DDF", boss, other, Some("00"), Some(23.0))).alerts,
      [{"messageKey": "spreadThenPartnersPreview", "severity": "info", "durationMs": 7000.0}],
    )
    equal(run.tick(132799.0).alerts, [])
    partial(
      run.tick(132800.0).alerts,
      [{"messageKey": "spreadThenPartners", "severity": "alert", "durationMs": 10000.0}],
    )
    partial(
      run.log(
        145800.0,
        Input.action("82A2", boss, Some({targetIndex: 2.0, targetCount: 8.0})),
      ).alerts,
      [{"messageKey": "partners", "severity": "info"}],
    )
    equal(run.log(148800.0, Input.action("82A3", boss, None)).alerts, [])
    run.log(177000.0, Input.cast("82A1", boss, None, None))->ignore
    run.log(203900.0, Input.gain("DDE", boss, me, Some("00"), Some(23.0)))->ignore
    run.log(203900.0, Input.gain("DDF", boss, other, Some("00"), Some(20.0)))->ignore
    equal(run.tick(218899.0).alerts, [])
    partial(run.tick(218900.0).alerts, [{"messageKey": "partnersThenSpread", "durationMs": 3000.0}])
    partial(
      run.log(223900.0, Input.action("82A3", boss, None)).alerts,
      [{"messageKey": "global.spread", "severity": "info"}],
    )
  },
)

check("p10s", "a later target of the previous spread cannot consume the next Bonds plan", () => {
  let run = pull()
  let hit = index =>
    Input.action("82A2", boss, Some({actionSequence: "0042", targetIndex: index, targetCount: 8.0}))
  run.log(114800.0, Input.cast("82A1", boss, None, None))->ignore
  run.log(145800.0, hit(0.0))->ignore
  run.log(177000.0, Input.cast("82A1", boss, None, None))->ignore
  run.log(203900.0, Input.gain("DDE", boss, me, Some("00"), Some(23.0)))->ignore
  run.log(203900.0, Input.gain("DDF", boss, other, Some("00"), Some(20.0)))->ignore
  run.log(204000.0, hit(1.0))->ignore
  partial(run.tick(218900.0).alerts, [{"messageKey": "partnersThenSpread"}])
})

check("p10s", "skips a resolved follow-up if the first Bonds impact row is absent", () => {
  let run = pull()
  run.log(114800.0, Input.cast("82A1", boss, None, None))->ignore
  run.log(125800.0, Input.gain("DDE", boss, me, Some("00"), Some(20.0)))->ignore
  run.log(125800.0, Input.gain("E70", boss, other, Some("00"), Some(23.0)))->ignore
  partial(
    run.log(125800.0, Input.gain("E70", boss, me, Some("00"), Some(23.0))).alerts,
    [
      {
        "messageKey": "spreadThenRoleStackPreview",
        "values": {"player1": other.name, "player2": me.name},
      },
    ],
  )
  partial(run.tick(132800.0).alerts, [{"messageKey": "spreadThenRoleStack"}])
  equal(run.log(148800.0, Input.action("87AE", boss, None)).alerts, [])
})

[
  {
    "spreadSeconds": 20.0,
    "stackSeconds": 23.0,
    "first": "spreadThenRoleStackGeneric",
    "impact": "82A2",
    "followup": "roleStackGeneric",
  },
  {
    "spreadSeconds": 23.0,
    "stackSeconds": 20.0,
    "first": "roleStackThenSpreadGeneric",
    "impact": "87AE",
    "followup": "global.spread",
  },
]->Array.forEach(sample =>
  check(
    "p10s",
    `keeps the ${Driver.text(sample["first"])} order without one role stack recipient`,
    () => {
      let run = pull()
      run.log(114800.0, Input.cast("82A1", boss, None, None))->ignore
      run.log(
        125800.0,
        Input.gain("DDE", boss, me, Some("00"), Some(sample["spreadSeconds"])),
      )->ignore
      equal(
        run.log(
          125800.0,
          Input.gain("E70", boss, other, Some("00"), Some(sample["stackSeconds"])),
        ).alerts,
        [],
      )
      equal(run.tick(132799.0).alerts, [])
      partial(run.tick(132800.0).alerts, [{"messageKey": sample["first"]}])
      partial(
        run.log(
          145800.0,
          Input.action(sample["impact"], boss, Some({targetIndex: 2.0, targetCount: 8.0})),
        ).alerts,
        [{"messageKey": sample["followup"], "severity": "info"}],
      )
      equal(run.failures, [])
    },
  )
)

[
  ("spreadThenRoleStackGeneric", "Spread => Role Stack", "산개 => 직업군별 쉐어"),
  ("roleStackThenSpreadGeneric", "Role Stack => Spread", "직업군별 쉐어 => 산개"),
  ("roleStackGeneric", "Role Stack", "직업군별 쉐어"),
]->Array.forEach(((key, en, ko)) =>
  checkAsync("p10s", `renders ${key} without target names in both languages`, async () => {
    let i18n = await ContentRuntime.createI18n("en", registration().catalogs)
    equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
    equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
  })
)

check(
  "p10s",
  "checks the personal web assignment at the delayed stack deadline and clears it next cast",
  () => {
    let run = pull()
    run.log(20000.0, marker("01F3", ~target=other, ()))->ignore
    run.log(27500.0, Input.cast("8297", boss, None, None))->ignore
    equal(run.log(28700.0, marker("01CC", ~target=other, ())).alerts, [])
    partial(
      run.log(28900.0, marker("01CE", ~target=me, ())).alerts,
      [{"messageKey": "overlapWebs"}],
    )
    equal(run.tick(29200.0).alerts, [])
    run.log(330000.0, Input.cast("8297", boss, None, None))->ignore
    equal(run.log(332000.0, marker("01CC", ~target=other, ())).alerts, [])
    equal(run.tick(332499.0).alerts, [])
    partial(run.tick(332500.0).alerts, [{"messageKey": "stack", "severity": "info"}])
  },
)

[("DDF", "partnersThenSpread"), ("E70", "roleStackThenSpread")]->Array.forEach(((effect, key)) =>
  check("p10s", `plans ${key} when spread arrives last`, () => {
    let run = pull()
    run.log(100.0, Input.cast("82A1", boss, None, None))->ignore
    run.log(1000.0, Input.gain(effect, boss, other, Some("00"), Some(20.0)))->ignore
    run.log(1010.0, Input.gain(effect, boss, me, Some("00"), Some(20.0)))->ignore
    let spread = Input.gain("DDE", boss, me, Some("00"), Some(23.0))
    partial(run.log(1020.0, spread).alerts, [{"messageKey": key ++ "Preview"}])
    equal(run.log(1030.0, spread).alerts, [])
    partial(run.tick(8000.0).alerts, [{"messageKey": key, "dueMs": 8000.0}])
    equal(run.tick(11000.0).alerts, [])
  })
)

check("p10s", "ignores duplicate Bonds rows after impact until a new round starts", () => {
  let run = pull()
  run.log(100.0, Input.cast("82A1", boss, None, None))->ignore
  let spread = Input.gain("DDE", boss, me, Some("00"), Some(20.0))
  run.log(1000.0, spread)->ignore
  run.log(1010.0, Input.gain("DDF", boss, other, Some("00"), Some(23.0)))->ignore
  run.tick(8000.0)->ignore
  run.log(21000.0, Input.action("82A2", boss, None))->ignore
  equal(run.log(21010.0, spread).alerts, [])
  equal(run.tick(28010.0).alerts, [])
})
