open FieldContentScenario
let routes =
  EncounterRegistry.registry
  ->Array.filter(entry => entry.EncounterCompiler.id->String.startsWith("ew-hunt-"))
  ->Array.map((entry): EncounterRouter.route => {
    id: entry.id,
    zoneIds: entry.zoneIds,
    encounter: Replay.raw(entry.encounter),
  })
let sourceId = "endwalker-hunts"
let player: Input.actor = {id: "10000001", name: "Player"}
let yilan: Input.actor = {id: "40000001", name: "Yilan"}
let daivadipa: Input.actor = {id: "40000002", name: "Daivadipa"}
let ker: Input.actor = {id: "40000003", name: "Ker"}
let log = (sequence, atMs, line) =>
  Replay.raw({
    "kind": "log",
    "elapsedMs": atMs,
    "sequence": sequence,
    "sourceId": sourceId,
    "imported": false,
    "line": Input.log(sequence, atMs, line).line,
  })
let zone = Replay.raw({
  "kind": "zoneSnapshot",
  "elapsedMs": 0.0,
  "sequence": 1.0,
  "sourceId": sourceId,
  "zoneId": "3BD",
})
let tick = (sequence, atMs) =>
  Replay.raw({"kind": "tick", "elapsedMs": atMs, "sequence": sequence, "sourceId": sourceId})
check(
  "hunt-routing",
  "routes the shared march effects to the caster's hunt and scopes combat evidence to the territory",
  () => {
    let {frames} = runRouted(
      routes,
      sourceId,
      [
        zone,
        log(2.0, 1.0, "ChangePrimaryPlayer 02:10000001:Player"),
        log(3.0, 100.0, Input.gain("7A6", yilan, player, Some("00"), Some(7.0))),
        log(4.0, 200.0, Input.gain("7A6", daivadipa, player, Some("00"), Some(7.0))),
        tick(5.0, 3099.0),
        tick(6.0, 3100.0),
        log(7.0, 3200.0, "260 104:0:1:0:1"),
        log(8.0, 3300.0, Input.cast("6BFB", ker, None, None)),
        log(9.0, 3400.0, "Territory 01:3BC:Labyrinthos"),
        log(10.0, 3500.0, Input.cast("6BFB", ker, None, None)),
        log(11.0, 3600.0, "260 104:0:1:0:1"),
        log(12.0, 3700.0, Input.cast("6BFB", ker, None, None)),
      ],
    )
    let alerts = frames->Array.flatMap(({state}) => state.session.alerts)
    partial(
      alerts,
      [
        someObject({
          "contentId": "ew-hunt-daivadipa",
          "messageKey": "forwardMarch",
          "severity": "info",
          "dueMs": 200.0,
        }),
        someObject({
          "contentId": "ew-hunt-yilan",
          "messageKey": "forwardMarch",
          "severity": "alert",
          "dueMs": 3100.0,
        }),
        someObject({"contentId": "ew-hunt-ker", "messageKey": "global.goLeft", "dueMs": 3300.0}),
        someObject({"contentId": "ew-hunt-ker", "messageKey": "global.goLeft", "dueMs": 3700.0}),
      ],
    )
    equal(frames->Array.flatMap(({state}) => state.session.contentFailures), [])
  },
)
