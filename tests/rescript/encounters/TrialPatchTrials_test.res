open EncounterTimelineScenario
type galeCase<'expected> = {scenario: string, omitted: array<string>, expected: array<'expected>}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let boss = (name): Input.actor => {id: "40000001", name}
let marker = (id, ~actor=player, ()) =>
  `TargetIcon 1B:${Driver.text(actor.id)}:${Driver.text(actor.name)}:0000:0000:${id}:0000:0000:0000`
let mapEffect = (location, flags) => `257 101:800375A9:${flags}:${location}:00:0000`
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let enter = (name, zoneId, ~logLanguage="en", ()) => {
  let registration = registration(`ew-trial-${name}`)

  let driver = createDriver(registration, name, Some(logLanguage), None)
  driver.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": zoneId, "elapsedMs": 0.0}))->ignore
  driver.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  {driver, catalogs: registration.catalogs}
}
check(
  "patch-trials",
  "calls Knuckle Drum five seconds early and cancels Blow Away after leaving combat",
  () => {
    let {driver} = enter("barbariccia", "42F", ())
    driver.log(10.0, "260 104:0:0:0:0")->ignore
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    driver.log(219600.0, Input.action("75B2", boss("Barbariccia"), None))->ignore
    driver.tick(290799.0)->ignore
    equal(driver.alerts, [])
    partial(driver.tick(290800.0).alerts, [{"messageKey": "global.bigAoe", "dueMs": 290800.0}])
    driver.tick(331400.0)->ignore
    driver.log(340000.0, "260 104:0:0:0:0")->ignore
    driver.tick(346400.0)->ignore
    equal(driver.alerts->Array.some(({messageKey}) => messageKey == "getTogether"), false)
  },
)

check(
  "patch-trials",
  "withholds Trample's stack when a paired Bold Boulder targets the player",
  () => {
    let {driver} = enter("barbariccia", "42F", ())
    let source = boss("Barbariccia")
    driver.log(100.0, marker("0064", ~actor=other, ()))->ignore
    driver.log(200.0, Input.cast("75D6", source, Some(player), None))->ignore
    equal(driver.tick(600.0).alerts, [])
    driver.log(198400.0, marker("0064", ~actor=other, ()))->ignore
    partial(driver.tick(198900.0).alerts, [{"messageKey": "global.stackOnPlayer"}])
    equal(
      driver.alerts->Array.map(({messageKey}) => messageKey),
      ["flareOnYou", "global.stackOnPlayer"],
    )
  },
)

check(
  "patch-trials",
  "withholds Trample if the paired flare expires between marker receipt and the callout",
  () => {
    let {driver} = enter("barbariccia", "42F", ())
    driver.log(100.0, Input.cast("75D6", boss("Barbariccia"), Some(player), None))->ignore
    driver.log(1400.0, marker("0064", ~actor=other, ()))->ignore
    equal(driver.tick(1900.0).alerts, [])
  },
)

check("patch-trials", "warns for Barbariccia's Boulder Break cast", () => {
  let {driver} = enter("barbariccia", "42F", ())
  equal(driver.log(100.0, Input.cast("73CF", boss("Voidwalker"), None, None)).alerts, [])
  partial(
    driver.log(200.0, Input.cast("73CF", boss("Barbariccia"), None, None)).alerts,
    [{"messageKey": "tankbusters", "dueMs": 200.0}],
  )
})

[
  ("barbariccia", "42F", Input.action("75C6", boss("Barbariccia"), Some({target: player})), "info"),
  ("endsinger", "3E5", Input.action("6649", boss("The Endsinger"), None), "info"),
  ("rubicante", "447", Input.action("7CE8", boss("Rubicante Mirage"), None), "alert"),
  ("sephirot-un", "442", Input.cast("76AB", boss("Sephirot"), None, None), "alarm"),
  ("zurvan-un", "485", Input.cast("8566", boss("Zurvan"), None, None), "info"),
]->Array.forEach(((name, zone, line, severity)) =>
  check("patch-trials", `tells players to move away in ${name} at the authored severity`, () => {
    let {driver} = enter(name, zone, ())
    partial(
      driver.log(100.0, line).alerts,
      [{"messageKey": "global.moveAway", "severity": severity}],
    )
  })
)

checkAsync(
  "patch-trials",
  "uses the Rubicante line and rotation flags and clears them for the next cast",
  async () => {
    let {driver, catalogs} = enter("rubicante", "447", ())
    let source = boss("Rubicante")
    driver.log(100.0, mapEffect("0C", "00010004"))->ignore
    driver.log(200.0, Input.cast("7CC4", source, None, None))->ignore
    partial(driver.tick(400.0).alerts, [{"values": {"direction": "NW"}}])
    driver.log(600.0, Input.cast("7CC4", source, None, None))->ignore
    driver.log(700.0, mapEffect("0C", "00020004"))->ignore
    partial(driver.tick(800.0).alerts, [{"values": {"direction": "N"}}])
    driver.log(1000.0, mapEffect("05", "00010004"))->ignore
    driver.log(1100.0, mapEffect("02", "00020001"))->ignore
    driver.log(1200.0, Input.cast("80E8", source, None, None))->ignore
    partial(driver.tick(1400.0).alerts, [{"values": {"direction": "NW"}}])
    driver.log(2000.0, Input.cast("80E8", source, None, None))->ignore
    partial(driver.tick(2200.0).alerts, [{"values": {"direction": "unknown"}}])
    equal(driver.failures, [])
    let first = at(driver.alerts, 0)
    let i18n = await ContentRuntime.createI18n("en", catalogs)
    equal(
      translatedMessage(
        i18n,
        first.messageKey,
        Some({language: "en", values: ?renderValues(first)}),
      ),
      Some("Avoid cone (from Northwest)"),
    )
    equal(
      translatedMessage(
        i18n,
        first.speechKey->Option.getOr(""),
        Some({language: "ko", values: ?renderValues(first)}),
      ),
      Some("북서쪽의 삼각형 장판 피하기"),
    )
  },
)

[false, true]->Array.forEach(omitCast =>
  check(
    "patch-trials",
    `ends Rubicante's rotating Ordeal round on its effect with cast omitted = ${Driver.text(
        omitCast,
      )}`,
    () => {
      let {driver} = enter("rubicante", "447", ())
      let source = boss("Rubicante")
      let cast = Input.cast("80E8", source, None, Some({castTimeSeconds: 8.0}))
      let impact = actionSequence =>
        Input.action("80E8", source, Some({actionSequence: actionSequence}))
      let sibling = Input.action(
        "80E8",
        source,
        Some({actionSequence: "000000a1", targetCount: 2.0, targetIndex: 1.0}),
      )
      driver.log(150000.0, mapEffect("05", "00010004"))->ignore
      driver.log(151000.0, mapEffect("02", "00020001"))->ignore
      if !omitCast {
        driver.log(155100.0, cast)->ignore
      }
      partial(
        driver.tick(155300.0).alerts,
        omitCast
          ? []
          : [{"messageKey": "avoidCone", "values": {"direction": "NW"}, "dueMs": 155300.0}],
      )
      equal(driver.log(163100.0, impact("A1")).alerts, [])
      driver.log(177000.0, mapEffect("02", "00200010"))->ignore
      driver.log(179500.0, cast)->ignore
      partial(
        driver.tick(179700.0).alerts,
        [{"messageKey": "avoidCone", "values": {"direction": "unknown"}}],
      )
      equal(driver.log(187500.0, impact("A2")).alerts, [])
      driver.log(195000.0, mapEffect("0C", "00010004"))->ignore
      driver.log(195100.0, mapEffect("02", "00020001"))->ignore
      equal(driver.log(195200.0, sibling).alerts, [])
      driver.log(196000.0, cast)->ignore
      partial(
        driver.tick(196200.0).alerts,
        [{"messageKey": "avoidCone", "values": {"direction": "W"}}],
      )
    },
  )
)

check(
  "patch-trials",
  "calls four distinct Gale Sphere shadows once and drops an incomplete prior set",
  () => {
    let {driver} = enter("golbez", "474", ~logLanguage="ko", ())
    let source = boss("골베자")
    let shadow: Input.actor = {id: "40000002", name: "골베자의 환영"}
    driver.log(100.0, Input.action("844D", source, None))->ignore
    driver.log(200.0, Input.action("8450", shadow, Some({actionSequence: "A1"})))->ignore
    driver.log(300.0, Input.action("844F", shadow, Some({actionSequence: "A2"})))->ignore
    driver.log(2000.0, Input.action("844D", source, None))->ignore
    driver.log(
      2100.0,
      Input.action("8452", shadow, Some({targetIndex: 1.0, targetCount: 3.0})),
    )->ignore
    driver.log(
      2200.0,
      Input.action("8452", shadow, Some({targetIndex: 2.0, targetCount: 3.0})),
    )->ignore
    driver.log(2300.0, Input.action("844F", shadow, None))->ignore
    driver.log(2400.0, Input.action("8451", shadow, None))->ignore
    equal(driver.alerts, [])
    driver.log(2500.0, Input.action("8450", shadow, None))->ignore
    driver.log(
      2600.0,
      Input.action("8450", shadow, Some({targetIndex: 2.0, targetCount: 3.0})),
    )->ignore
    equal(driver.failures, [])
    partial(
      driver.alerts,
      [
        {
          "messageKey": "galeSphere",
          "dueMs": 2500.0,
          "values": {"first": "S", "second": "N", "third": "W", "fourth": "E"},
        },
      ],
    )
  },
)

let firstGaleSphere = {
  "messageKey": "galeSphere",
  "dueMs": 206300.0,
  "values": {"first": "N", "second": "E", "third": "W", "fourth": "S"},
}
let secondGaleSphere = {
  "messageKey": "galeSphere",
  "dueMs": 299300.0,
  "values": {"first": "S", "second": "W", "third": "E", "fourth": "N"},
}
(
  [
    {scenario: "all observations", omitted: [], expected: [firstGaleSphere, secondGaleSphere]},
    {
      scenario: "missing the first wave's last shadow",
      omitted: ["first-wave-last-shadow"],
      expected: [secondGaleSphere],
    },
    {
      scenario: "missing the second wave's setup",
      omitted: ["second-wave-setup"],
      expected: [firstGaleSphere, secondGaleSphere],
    },
    {
      scenario: "missing the last shadow and the next setup",
      omitted: ["first-wave-last-shadow", "second-wave-setup"],
      expected: [secondGaleSphere],
    },
  ]: array<galeCase<_>>
)->Array.forEach(({scenario, omitted, expected}) =>
  check(
    "patch-trials",
    `keeps two Gale Sphere waves separate with ${Driver.text(scenario)}`,
    () => {
      let {driver} = enter("golbez", "474", ())
      let source = boss("Golbez")
      let shadow: Input.actor = {id: "40000002", name: "Golbez's Shadow"}
      let inputs = [
        (205600.0, Input.action("844D", source, Some({actionSequence: "A0"})), None),
        (206000.0, Input.action("844F", shadow, Some({actionSequence: "A1"})), None),
        (206100.0, Input.action("8450", shadow, Some({actionSequence: "A2"})), None),
        (206200.0, Input.action("8451", shadow, Some({actionSequence: "A3"})), None),
        (
          206300.0,
          Input.action(
            "8452",
            shadow,
            Some({actionSequence: "A4", targetIndex: 0.0, targetCount: 2.0}),
          ),
          Some("first-wave-last-shadow"),
        ),
        (
          206320.0,
          Input.action(
            "8452",
            shadow,
            Some({actionSequence: "A4", targetIndex: 1.0, targetCount: 2.0}),
          ),
          Some("first-wave-last-shadow"),
        ),
        (
          298500.0,
          Input.action("844D", source, Some({actionSequence: "B0"})),
          Some("second-wave-setup"),
        ),
        (299000.0, Input.action("8452", shadow, Some({actionSequence: "B1"})), None),
        (299100.0, Input.action("8451", shadow, Some({actionSequence: "B2"})), None),
        (299200.0, Input.action("8450", shadow, Some({actionSequence: "B3"})), None),
        (299300.0, Input.action("844F", shadow, Some({actionSequence: "B4"})), None),
      ]
      inputs->Array.forEach(
        ((atMs, line, observation)) => {
          if !(observation->Option.mapOr(false, value => omitted->Array.includes(value))) {
            driver.log(atMs, line)->ignore
          }
        },
      )
      equal(driver.failures, [])
      partial(driver.alerts, expected)
    },
  )
)

check(
  "patch-trials",
  "accepts both Zeromus action formats and cancels a pending self-only Acceleration Bomb",
  () => {
    let {driver} = enter("zeromus", "490", ())
    let source = boss("Zeromus")
    driver.log(
      100.0,
      Input.action("8AF7", source, Some({targetIndex: 1.0, targetCount: 8.0})),
    )->ignore
    driver.log(
      150.0,
      Input.action("8AF7", source, Some({targetIndex: 2.0, targetCount: 8.0})),
    )->ignore
    driver.log(1000.0, Input.gain("A61", source, other, Some("00"), Some(8.0)))->ignore
    driver.log(6000.0, Input.action("8AF7", source, None))->ignore
    driver.log(7000.0, Input.gain("A61", source, player, Some("00"), Some(8.0)))->ignore
    equal(driver.tick(11999.0).alerts, [])
    partial(
      driver.tick(12000.0).alerts,
      [{"messageKey": "global.stopEverything", "severity": "alarm"}],
    )
    driver.log(14000.0, Input.gain("A61", source, player, Some("00"), Some(8.0)))->ignore
    driver.log(15000.0, wipe)->ignore
    driver.tick(19000.0)->ignore
    equal(
      driver.alerts->Array.map(({messageKey, dueMs}) => (messageKey, dueMs)),
      [("healToFull", 100.0), ("healToFull", 6000.0), ("global.stopEverything", 12000.0)],
    )
  },
)

check("patch-trials", "moves the bomb deadline on refresh and skips a removed bomb", () => {
  let {driver} = enter("zeromus", "490", ())
  let bomb = Input.gain("A61", boss("Zeromus"), player, Some("00"), Some(10.0))
  driver.log(1000.0, bomb)->ignore
  driver.log(4000.0, bomb)->ignore
  equal(driver.tick(8000.0).alerts, [])
  partial(driver.tick(11000.0).alerts, [{"messageKey": "global.stopEverything", "dueMs": 11000.0}])
  driver.log(15000.0, bomb)->ignore
  driver.log(
    16000.0,
    "StatusRemove 1E:A61:Effect:0.00:40000001:Zeromus:10000001:Player:00:50000:50000",
  )->ignore
  equal(driver.tick(22000.0).alerts, [])
})

check("patch-trials", "drops a late fixed Asura reminder when a tick crosses the rotation", () => {
  let {driver} = enter("asura", "470", ())
  let source = boss("Asura")
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(100.0, "260 104:0:1:0:1")->ignore
  // A late opening effect schedules its reminder exactly at the 238.5 s rotation.
  let queued = driver.log(236500.0, Input.action("8C81", source, None))
  equal(queued.logRuleTasks->Array.some(task => task.dueMs == 238500.0), true)
  equal(driver.tick(239000.0).alerts, [])
  partial(
    driver.log(240000.0, Input.cast("8C83", source, None, None)).alerts,
    [{"messageKey": "jump.in"}],
  )
})

["observed", "timed"]->Array.forEach(entry =>
  check(
    "patch-trials",
    `uses North in Asura's opening and the identified image after a ${entry} rotation entry`,
    () => {
      let {driver} = enter("asura", "470", ())
      let source = boss("Asura")
      let image: Input.actor = {id: "40000002", name: "Asura Image"}
      driver.log(10.0, "260 104:0:0:0:0")->ignore
      driver.log(100.0, "260 104:0:1:0:1")->ignore
      driver.log(91000.0, Input.cast("8C81", source, None, None))->ignore
      driver.log(97300.0, Input.action("8C81", source, None))->ignore
      partial(
        driver.tick(99300.0).alerts,
        [{"messageKey": "iconDirection", "values": {"direction": "S", "icon": "out"}}],
      )
      if entry == "observed" {
        driver.log(238500.0, Input.action("8C7F", source, None))->ignore
      }
      driver.log(238600.0, Input.action("8C80", image, None))->ignore
      partial(
        driver.log(240000.0, Input.cast("8C83", source, None, None)).alerts,
        [{"messageKey": "jump.in", "speechKey": "jump.inSpeech"}],
      )
      equal(driver.log(254100.0, "271 10F:40000003:0:00:00:120:100:0").alerts, [])
      partial(
        driver.log(254400.0, "271 10F:40000002:0:00:00:120:100:0").alerts,
        [{"messageKey": "iconDirection", "values": {"direction": "E", "icon": "in"}}],
      )
      equal(driver.log(254500.0, "271 10F:40000002:0:00:00:120:100:0").alerts, [])
    },
  )
)

check(
  "patch-trials",
  "uses the Khadga marker position only while the matching cast is pending",
  () => {
    let {driver} = enter("asura", "470", ())
    let source = boss("Asura")
    let clone: Input.actor = {id: "40000002", name: "Phantom Asura"}
    equal(driver.log(100.0, marker("01C7", ~actor=clone, ())).positionRequests, [])
    driver.log(1000.0, Input.cast("8C88", source, None, None))->ignore
    let request = driver.request(Some(driver.log(4500.0, marker("01C7", ~actor=clone, ()))))
    driver.reply(
      4600.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: clone.id, x: 90.0, y: 100.0, sampledAtMs: 4550.0}],
      }),
    )->ignore
    partial(
      driver.tick(5500.0).alerts,
      [
        {
          "messageKey": "khadga",
          "durationMs": 19500.0,
          "values": {"first": "SE", "second": "SW", "third": "E", "fourth": "W"},
        },
      ],
    )
    driver.log(10000.0, Input.cast("8C88", source, None, None))->ignore
    equal(driver.tick(14500.0).alerts, [])
  },
)

check(
  "patch-trials",
  "changes Asura's Iconography wording after three distinct opening releases",
  () => {
    let {driver} = enter("asura", "470", ())
    let source = boss("Asura")
    driver.log(10.0, "260 104:0:0:0:0")->ignore
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    driver.log(104400.0, Input.action("8CB1", source, Some({actionSequence: "A1"})))->ignore
    driver.log(
      104420.0,
      Input.action(
        "8CB1",
        source,
        Some({actionSequence: "A1", targetIndex: 1.0, targetCount: 2.0}),
      ),
    )->ignore
    driver.log(121600.0, Input.action("8CB1", source, Some({actionSequence: "A2"})))->ignore
    partial(
      driver.log(125000.0, Input.cast("8C85", source, None, None)).alerts,
      [{"messageKey": "icon.sides"}],
    )
    driver.log(139100.0, Input.action("8CB1", source, Some({actionSequence: "A3"})))->ignore
    partial(
      driver.log(242000.0, Input.cast("8C81", source, None, None)).alerts,
      [{"messageKey": "jump.out", "speechKey": "jump.outSpeech"}],
    )
  },
)

["00C5", "0178"]->Array.forEach(id =>
  check("patch-trials", `calls Zeromus spread marker ${id} only for the player`, () => {
    let {driver} = enter("zeromus", "490", ())
    equal(driver.log(100.0, marker(id, ~actor=other, ())).alerts, [])
    partial(
      driver.log(200.0, marker(id, ())).alerts,
      [{"messageKey": "global.spread", "dueMs": 200.0}],
    )
  })
)

check("patch-trials", "tracks bomb deadlines independently for different sources", () => {
  let {driver} = enter("zeromus", "490", ())
  let source = boss("Zeromus")
  let second: Input.actor = {id: "40000002", name: "Zeromus"}
  driver.log(1000.0, Input.gain("A61", source, player, Some("00"), Some(10.0)))->ignore
  driver.log(2000.0, Input.gain("A61", second, player, Some("00"), Some(10.0)))->ignore
  partial(driver.tick(8000.0).alerts, [{"messageKey": "global.stopEverything", "dueMs": 8000.0}])
  partial(driver.tick(9000.0).alerts, [{"messageKey": "global.stopEverything", "dueMs": 9000.0}])
})

check("patch-trials", "keeps Gale Sphere directions through a late target of the setup", () => {
  let {driver} = enter("golbez", "474", ())
  let source = boss("Golbez")
  let shadow: Input.actor = {id: "40000002", name: "Golbez's Shadow"}
  let setup = index =>
    Input.action("844D", source, Some({actionSequence: "A0", targetIndex: index, targetCount: 2.0}))
  driver.log(100.0, setup(0.0))->ignore
  driver.log(200.0, Input.action("844F", shadow, None))->ignore
  driver.log(1200.0, setup(1.0))->ignore
  driver.log(1300.0, Input.action("8450", shadow, None))->ignore
  driver.log(1400.0, Input.action("8451", shadow, None))->ignore
  driver.log(1500.0, Input.action("8452", shadow, None))->ignore
  partial(
    driver.alerts,
    [
      {
        "messageKey": "galeSphere",
        "values": {"first": "N", "second": "E", "third": "W", "fourth": "S"},
      },
    ],
  )
})

check("patch-trials", "schedules one fixed Asura reminder across late target rows", () => {
  let {driver} = enter("asura", "470", ())
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(100.0, "260 104:0:1:0:1")->ignore
  let release = index =>
    Input.action(
      "8C81",
      boss("Asura"),
      Some({actionSequence: "A1", targetIndex: index, targetCount: 2.0}),
    )
  driver.log(97300.0, release(1.0))->ignore
  driver.log(99000.0, release(0.0))->ignore
  partial(driver.tick(99300.0).alerts, [{"messageKey": "iconDirection"}])
  equal(driver.tick(101000.0).alerts, [])
})
