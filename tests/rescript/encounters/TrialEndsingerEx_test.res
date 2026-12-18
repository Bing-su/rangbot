open EncounterTimelineScenario
type diairesisCase = {id: string, messageKey: string, dir: string}
let boss: Input.actor = {id: "40000001", name: "The Endsinger"}
let you: Input.actor = {id: "10000001", name: "Player"}
let enter = () => {
  let run = createDriver(registration("ew-trial-endsinger-ex"), "endsinger-ex", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "3E6", "elapsedMs": 0.0}))->ignore
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run
}
check("endsinger-ex", "preserves the cast ordinal tower and group pairings", () => {
  let run = enter()
  partial(
    run.log(1000.0, Input.cast("7022", boss, None, None)).alerts,
    [{"messageKey": "sidesTower", "durationMs": 5000.0}],
  )
  partial(run.log(10000.0, Input.cast("7020", boss, None, None)).alerts, [{"messageKey": "middle"}])
  partial(
    run.log(20000.0, Input.cast("7022", boss, None, None)).alerts,
    [{"messageKey": "sidesGroups"}],
  )
  equal(run.log(20500.0, Input.cast("702F", boss, None, None)).alerts, [])
})

check("endsinger-ex", "replays the observed personal Echoes by rewind count", () => {
  let run = enter()
  run.log(1000.0, Input.gain("BB0", boss, you, None, None))->ignore
  run.log(10000.0, Input.gain("BAF", boss, you, None, None))->ignore
  partial(
    run.log(20000.0, Input.gain("95D", boss, you, Some("17D"), None)).alerts,
    [{"messageKey": "flare"}],
  )
  partial(
    run.log(21000.0, Input.gain("95D", boss, you, Some("17E"), None)).alerts,
    [{"messageKey": "global.stackOnYou"}],
  )
  equal(run.log(22000.0, Input.gain("95D", boss, you, Some("17C"), None)).alerts, [])
})

check(
  "endsinger-ex",
  "keeps the six-head rotation when an earlier five-head target row arrives late",
  () => {
    let run = enter()
    run.log(1000.0, Input.action("7007", boss, Some({actionSequence: "A1"})))->ignore
    run.log(51000.0, Input.action("72B1", boss, Some({actionSequence: "A2"})))->ignore
    let trailing = Input.action(
      "7007",
      boss,
      Some({actionSequence: "0000a1", targetIndex: 1.0, targetCount: 2.0}),
    )
    partial(
      run.log(53000.0, trailing).sharedState,
      {"headPhase": {"count": 6.0, "endsAt": 101000.0}},
    )
  },
)

(
  [
    {id: "6FFA", messageKey: "aoeLean", dir: "SW"},
    {id: "6FFB", messageKey: "knockbackLean", dir: "NE"},
  ]: array<diairesisCase>
)->Array.forEach(({id, messageKey, dir}) =>
  check(
    "endsinger-ex",
    `leans east against a southwest-facing Diairesis for star ${Driver.text(id)}`,
    () => {
      let run = enter()
      let head: Input.actor = {id: "40000002", name: "Diairesis"}
      let star: Input.actor = {id: "40000003", name: "Star"}
      run.log(1000.0, Input.gain("891", boss, head, Some("187"), None))->ignore
      let cast = `StartsCasting 14:${Driver.text(star.id)}:${Driver.text(star.name)}:${Driver.text(
          id,
        )}:Action:E0000000::1.50:114:86:0:0`
      let request = run.request(Some(run.log(7000.0, cast)))
      partial(request, {"actorIds": [head.id]})
      let positions: array<PositionQueryFields.sample> = [
        {
          actorId: head.id,
          x: 100.0,
          y: 100.0,
          heading: -.CompassGeometry.pi /. 4.0,
          sampledAtMs: 7000.0,
        },
      ]
      partial(
        run.reply(7001.0, request, PositionQuery.Positions({positions: positions})).alerts,
        [{"messageKey": messageKey, "values": {"dir": dir, "lean": "E"}, "durationMs": 6000.0}],
      )
    },
  )
)
