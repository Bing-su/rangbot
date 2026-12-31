open EncounterScenario

let registration = registration("dt-dungeon-alexandria")
let enter = language => start(registration, "alexandria", "4AF", language)
let verify = (title, run) => check("alexandria", title, run)
let verifyAsync = (title, run) => checkAsync("alexandria", title, run)

let player: Input.actor = {id: "10000001", name: "Player"}
let ally: Input.actor = {id: "10000002", name: "Ally"}
let marker = (id, target: Input.actor) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
let interferon = (actorId, npcNameId) =>
  `AddCombatant 03:${actorId}:Interferon:00:64:0000:00::${npcNameId}:1:100:100:0:0:0:0:0:0:0:0`
[
  ("1104", "antivirus", "immune-response-sides-10242", 9200.0),
  ("118F", "amalgam", "disassembly-20197", 4700.0),
  ("1193", "eliminator", "partition-30205", 5500.0),
]->Array.forEach(((seal, phase, rowId, remainingMs)) =>
  verify(`recovers arena ${seal} at the observed seal`, () => {
    let run = enter(None)
    let recovered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(recovered), Some(phase ++ "/arena"))
    equal(remaining(run, "/" ++ rowId), Some(remainingMs))
  })
)

[("en", "Eliminator", "21"), ("ko", "일리미네이터", "22")]->Array.forEach(((
  language,
  name,
  lineType,
)) =>
  verify(
    `recovers from Holo Ark and preserves its five-second warning delay in ${language}`,
    () => {
      let run = enter(Some(language))
      let hit = Input.action("8FB5", {id: "40000001", name}, None)
      let recovery = run.log(10000.0, hit->String.replaceRegExp(/^21\|/, lineType ++ "|"))
      equal(observedPhase(recovery), Some("eliminator/arena"))
      equal(remaining(run, "/holo-ark-31573"), Some(9900.0))
      run.log(10020.0, hit)->ignore
      equal(run.tick(14999.0).alerts, [])
      partial(run.tick(15000.0).alerts, [{"messageKey": "global.aoe", "dueMs": 15000.0}])
      equal(run.tick(15020.0).alerts, [])
      run.log(20000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
      equal(run.upcoming(), [])
    },
  )
)

[
  ("en", "In => Avoid => In => In => Avoid"),
  ("ko", "안으로 => 피하기 => 안으로 => 안으로 => 피하기"),
]->Array.forEach(((language, text)) =>
  verifyAsync(
    `calls the observed five distinct Interferons once at the source deadline in ${language}`,
    async () => {
      let run = enter(Some(language))
      let actor = "40000001"
      run.log(1000.0, interferon(actor, "12842"))->ignore
      run.log(1001.0, interferon(actor, "12842"))->ignore
      ["12843", "12842", "12842", "12843"]->Array.forEachWithIndex(
        (npcNameId, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(
            1002.0 +. index,
            interferon("4000000" ++ Float.toString(index +. 2.0), npcNameId),
          )->ignore
        },
      )
      equal(run.tick(1499.0).alerts, [])
      let {alerts} = run.tick(1500.0)
      partial(
        alerts,
        [
          {
            "messageKey": "interferonOrder",
            "values": {
              "first": "in",
              "second": "avoid",
              "third": "in",
              "fourth": "in",
              "fifth": "avoid",
            },
            "dueMs": 1500.0,
            "durationMs": 15000.0,
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, "interferonOrder", alertValues(alerts->Array.get(0))), Some(text))
      equal(run.tick(1600.0).alerts, [])
    },
  )
)

verify("discards incomplete Interferon waves at the first Purge hit", () => {
  let run = enter(None)
  [1.0, 2.0, 3.0, 4.0]->Array.forEach(suffix => {
    run.log(1000.0 +. suffix, interferon("4000000" ++ Float.toString(suffix), "12842"))->ignore
  })
  equal(run.tick(1600.0).alerts, [])
  run.log(2000.0, Input.action("8E1E", {id: "40000001", name: "Interferon R"}, None))->ignore
  run.log(2100.0, interferon("40000005", "12843"))->ignore
  equal(run.tick(2600.0).alerts, [])
})

verify("uses the 500 ms stack delay to see a reordered Disinfection marker", () => {
  let run = enter(None)
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 19.0,
    }),
  )->ignore
  run.log(1000.0, marker("003E", ally))->ignore
  partial(
    run.log(1100.0, marker("0158", player)).alerts,
    [{"messageKey": "avoidStackWithCleave", "dueMs": 1100.0}],
  )
  equal(run.tick(1500.0).alerts, [])
  run.log(1800.0, Input.action("8E21", {id: "40000001", name: "Antivirus X"}, None))->ignore
  run.log(2000.0, marker("003E", ally))->ignore
  equal(run.tick(2499.0).alerts, [])
  partial(
    run.tick(2500.0).alerts,
    [{"messageKey": "global.stackOnPlayer", "values": {"player": "Ally"}, "dueMs": 2500.0}],
  )
})

verify("uses the active arena to distinguish tankbuster and spread on marker 00DA", () => {
  let run = enter(None)
  run.next(
    Driver.wire({
      "kind": "playerSnapshot",
      "elapsedMs": 0.0,
      "playerId": player.id,
      "playerName": player.name,
      "job": 19.0,
    }),
  )->ignore
  let selfMarker = marker("00DA", player)
  equal(run.log(1000.0, selfMarker).alerts, [])
  run.log(2000.0, "SystemLogMessage 29:80000001:7DC:0:118F:F")->ignore
  partial(run.log(2100.0, selfMarker).alerts, [{"messageKey": "global.tankBusterOnYou"}])
  run.log(3000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
  run.log(4000.0, "SystemLogMessage 29:80000001:7DC:0:1193:F")->ignore
  partial(run.log(4100.0, selfMarker).alerts, [{"messageKey": "global.spread"}])
  equal(run.log(4200.0, marker("00DA", ally)).alerts, [])
})

[
  ("Amalgam", "8DF1", "global.tankBusterOnYou"),
  ("일리미네이터", "8F9D", "global.spread"),
]->Array.forEach(((name, ability, messageKey)) =>
  verify(`reads 00DA from the observed ${name} cast without a seal`, () => {
    let run = enter(None)
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": 19.0,
      }),
    )->ignore
    run.log(100.0, Input.cast(ability, {id: "40000001", name}, None, None))->ignore
    let warning = run.log(200.0, marker("00DA", player))
    equal(observedPhase(warning), None)
    partial(warning.alerts, [{"messageKey": messageKey, "dueMs": 200.0}])
    run.log(300.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.log(400.0, marker("00DA", player)).alerts, [])
  })
)

verify("a new opening cancels a queued Holo Ark but the seal confirmation preserves it", () => {
  let run = enter(None)
  let hit = () => Input.action("8FB5", {id: "40000001", name: "Eliminator"}, None)
  run.log(1000.0, hit())->ignore
  run.log(2000.0, "SystemLogMessage 29:80000001:7DC:0:1193:F")->ignore
  equal(run.tick(6000.0).alerts, [])
  run.log(16000.0, hit())->ignore
  run.log(17000.0, "SystemLogMessage 29:80000001:7DD:0:1193:0")->ignore
  partial(run.tick(21000.0).alerts, [{"messageKey": "global.aoe"}])
})

check(
  "alexandria",
  "eliminator-stack names only the primary target even when it arrives last",
  () => {
    let run = enter(None)
    let (primary, secondary) = Input.twoTargetRows(
      "8FAA",
      {id: "40000001", name: "Eliminator"},
      "1010",
    )
    equal(run.log(1000.0, secondary).alerts, [])
    partial(run.log(1100.0, primary).alerts, [{"messageKey": "global.stackOnPlayer"}])
  },
)

verify("a Purge hit retires pending Interferon checks before another wave starts", () => {
  let run = enter(None)
  run.log(1000.0, interferon("40000001", "12842"))->ignore
  run.log(1100.0, Input.action("8E1E", {id: "40000001", name: "Interferon R"}, None))->ignore
  [2.0, 3.0, 4.0, 5.0, 6.0]->Array.forEach(suffix => {
    run.log(1200.0, interferon("4000000" ++ Float.toString(suffix), "12843"))->ignore
  })
  equal(run.tick(1699.0).alerts, [])
  partial(run.tick(1700.0).alerts, [{"messageKey": "interferonOrder", "dueMs": 1700.0}])
})
