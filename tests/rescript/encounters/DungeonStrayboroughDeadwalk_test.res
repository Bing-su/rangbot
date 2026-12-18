open EncounterScenario

let registration = registration("dt-dungeon-strayborough-deadwalk")
let enter = language => start(registration, "strayborough-deadwalk", "4B4", language)
let verify = (title, run) => check("strayborough-deadwalk", title, run)
let verifyAsync = (title, run) => checkAsync("strayborough-deadwalk", title, run)

let player: Input.actor = {id: "10000001", name: "Player"}
let ally: Input.actor = {id: "10000002", name: "Ally"}
[
  ("13F2", "leonogg", "falling-nightmare-cast-10182", 3200.0),
  ("13F3", "jack", "tea-awhirl-20221", 7100.0),
  ("13F4", "traumerei", "bitter-regret-sides-30221", 7100.0),
]->Array.forEach(((seal, phase, row, remainingMs)) =>
  verify(`recovers ${seal} on seal and stops on unseal`, () => {
    let run = enter(None)
    let recovered = run.log(16000.0, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`)
    equal(observedPhase(recovered), Some(phase ++ "/opening"))
    equal(remaining(run, "/" ++ row), Some(remainingMs))
    run.log(17000.0, "SystemLogMessage 29:80000001:7DE:0:0:0")->ignore
    equal(run.upcoming(), [])
  })
)

verify("keeps a narrow first entry and corrects later repeats up to thirty seconds away", () => {
  let run = enter(None)
  run.log(1000.0, "SystemLogMessage 29:80000001:7DC:0:13F2:F")->ignore
  let leonogg: Input.actor = {id: "40000001", name: "His Royal Headness Leonogg I"}
  let teamSpirit = () => Input.action("8EAF", leonogg, None)
  equal(observedPhase(run.log(95000.0, teamSpirit())), Some("leonogg/opening"))
  equal(observedPhase(run.log(103000.0, teamSpirit())), Some("leonogg/rotation"))
  let charge = () => remaining(run, "/spirited-charge-11085")
  equal(charge(), 5100.0)
  run.log(172300.0, teamSpirit())->ignore
  equal(charge(), 5100.0)
  run.tick(251600.0)->ignore
  equal(charge(), 5100.0)
  run.log(261600.0, teamSpirit())->ignore
  equal(charge(), 5100.0)
})

[
  ("en", "Träumerei", "Stay a ghost"),
  ("ko", "트로이메라이", "유령 상태 유지"),
]->Array.forEach(((language, source, text)) =>
  verifyAsync(`uses only the player's ghost status for ${language} warnings`, async () => {
    let run = enter(Some(language))
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": 19.0,
      }),
    )->ignore
    let boss: Input.actor = {id: "40000001", name: source}
    let flesh = Input.cast("911C", boss, None, None)
    let ghost = Input.cast("9119", boss, None, None)
    run.log(1000.0, Input.gain("F6D", boss, ally, None, None))->ignore
    partial(run.log(1100.0, flesh).alerts, [{"messageKey": "becomeGhost", "severity": "alert"}])
    run.log(2000.0, Input.gain("F6D", boss, player, None, None))->ignore
    partial(run.log(2100.0, flesh).alerts, [{"messageKey": "stayGhost", "severity": "info"}])
    partial(run.log(2200.0, ghost).alerts, [{"messageKey": "clearGhost", "severity": "alert"}])
    run.log(
      3000.0,
      `StatusRemove 1E:F6D:Ghostly Guise:0.00:${boss.id}:${boss.name}:${player.id}:${player.name}:00:50000:50000`,
    )->ignore
    partial(run.log(3100.0, ghost).alerts, [{"messageKey": "avoidGhostTiles", "severity": "info"}])
    let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
    equal(translated(i18n, "stayGhost", None), Some(text))
  })
)

let lines = x =>
  `StartsCasting 14:40000002:Stray Phantagenitrix:91DC:Action:E0000000::2.00:${x}:100:0:0`
verify("switches line patterns on observed hits and uses the casting add's side", () => {
  let run = enter(None)
  let boss: Input.actor = {id: "40000001", name: "Träumerei"}
  partial(run.log(1000.0, lines("154")).alerts, [{"messageKey": "dodgeLines", "dueMs": 1000.0}])
  equal(run.log(2000.0, lines("154")).alerts, [])
  let (first, late) = Input.twoTargetRows("910D", boss, "0013")
  run.log(3000.0, first)->ignore
  partial(run.log(3100.0, lines("154")).alerts, [{"messageKey": "global.goLeft", "dueMs": 3100.0}])
  equal(run.log(3200.0, lines("142")).alerts, [])
  partial(run.log(4100.0, lines("142")).alerts, [{"messageKey": "global.goRight", "dueMs": 4100.0}])
  run.log(11000.0, Input.action("911C", boss, None))->ignore
  run.log(11050.0, late)->ignore
  partial(run.log(11100.0, lines("154")).alerts, [{"messageKey": "dodgeLines", "dueMs": 11100.0}])
})

verify("waits for a line cast with a coordinate before choosing a side", () => {
  let run = enter(None)
  run.log(1000.0, Input.action("910D", {id: "40000001", name: "Träumerei"}, None))->ignore
  let incomplete = run.log(1100.0, lines(""))
  equal(incomplete.alerts, [])
  partial(run.log(1101.0, lines("154")).alerts, [{"messageKey": "global.goLeft"}])
})

verify("a new Träumerei opening forgets the previous solid lines even without an unseal", () => {
  let run = enter(None)
  run.log(1000.0, Input.action("910D", {id: "40000001", name: "Träumerei"}, None))->ignore
  run.log(2000.0, "SystemLogMessage 29:80000001:7DC:0:13F4:F")->ignore
  partial(run.log(4000.0, lines("154")).alerts, [{"messageKey": "dodgeLines"}])
})

check(
  "strayborough-deadwalk",
  "ghostcrusher names only the primary target even when it arrives last",
  () => {
    let run = enter(None)
    let (primary, secondary) = Input.twoTargetRows(
      "9118",
      {id: "40000001", name: "Träumerei"},
      "1010",
    )
    equal(run.log(1000.0, secondary).alerts, [])
    partial(run.log(1100.0, primary).alerts, [{"messageKey": "global.stackOnPlayer"}])
  },
)
