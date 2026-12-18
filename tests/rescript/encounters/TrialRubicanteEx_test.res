open EncounterTimelineScenario
type ordealCase = {omittedCast: option<int>, firstRow: string, omitFirstImpact: bool}
@module("$project/src/content/encounters/06-ew/trials/rubicante-ex/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "Rubicante"}
let innerRing: Input.actor = {id: "40000006", name: "Inner ring"}
let middleRing: Input.actor = {id: "40000007", name: "Middle ring"}
let you: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let document = readDocument(authored)
let enter = () => {
  let run = createDriver(registration("ew-trial-rubicante-ex"), "rubicante-ex", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "448", "elapsedMs": 0.0}))->ignore
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run
}
check(
  "rubicante-ex",
  "resumes the same Blazing Rapture clock from a cast or surviving impact",
  () => {
    let waiting = createTimeline(document)
    let frame = TimelineReplay.advance(
      waiting,
      320000.0,
      Some("StartsUsing"),
      Some(dict{"source": boss.name, "id": "7D06"}),
    )
    let recovered = TimelineReplay.advance(
      waiting,
      324000.0,
      Some("Ability"),
      Some(dict{"source": boss.name, "id": "7D06"}),
    )
    equal(frame.TimelineState.phaseId, Some("fight/final"))
    equal(recovered.TimelineState.phaseId, Some("fight/final"))
    let window: TimelineUpcoming.options = {horizonMs: 20000.0, maxRows: 10.0}
    equal(
      TimelineRuntime.project(TimelineReplay.advance(frame, 324000.0, None, None), window).rows,
      TimelineRuntime.project(recovered, window).rows,
    )
  },
)

check(
  "rubicante-ex",
  "counts the first surviving Claw target row once and reminds the matching player",
  () => {
    let run = enter()
    run.log(
      900.0,
      `TargetIcon 1B:${Driver.text(other.id)}:${Driver.text(
          other.name,
        )}:0000:0000:0156:0000:0000:0000`,
    )->ignore
    partial(
      run.log(
        1000.0,
        `TargetIcon 1B:${Driver.text(you.id)}:${Driver.text(
            you.name,
          )}:0000:0000:004F:0000:0000:0000`,
      ).alerts,
      [{"messageKey": "clawOrder", "values": {"number": 1.0}, "durationMs": 8300.0}],
    )
    let row = Input.action(
      "7D29",
      boss,
      Some({target: other, targetIndex: 1.0, targetCount: 2.0, actionSequence: "1"}),
    )
    partial(run.log(9200.0, row).alerts, [{"messageKey": "clawCounter", "values": {"number": 1.0}}])
    equal(run.log(9201.0, row).alerts, [])
    partial(
      run.log(9202.0, Input.action("7E73", boss, Some({target: you}))).alerts,
      [{"messageKey": "getTether"}],
    )
  },
)

check("rubicante-ex", "counts Claw executions once when their target batches interleave", () => {
  let run = enter()
  run.log(
    900.0,
    `TargetIcon 1B:${Driver.text(other.id)}:${Driver.text(
        other.name,
      )}:0000:0000:0156:0000:0000:0000`,
  )->ignore
  run.log(
    1000.0,
    `TargetIcon 1B:${Driver.text(you.id)}:${Driver.text(you.name)}:0000:0000:0050:0000:0000:0000`,
  )->ignore
  let first = Input.action("7D29", boss, Some({actionSequence: "A1"}))
  let second = Input.action("7D29", boss, Some({actionSequence: "A2"}))
  let trailing = Input.action(
    "7D29",
    boss,
    Some({actionSequence: "0000a1", target: other, targetIndex: 1.0, targetCount: 2.0}),
  )
  partial(run.log(9200.0, first).alerts, [{"messageKey": "clawCounter", "values": {"number": 1.0}}])
  partial(
    run.log(11600.0, second).alerts,
    [{"messageKey": "clawCounter", "values": {"number": 2.0}}],
  )
  equal(run.log(11601.0, trailing).alerts, [])
  partial(
    run.log(11602.0, Input.action("7E73", boss, Some({target: you}))).alerts,
    [{"messageKey": "getTether"}],
  )
})

let spin = location => `257 101:800375A9:00020001:${location}:00:0000`
let ordealCast = Input.cast("80E9", boss, None, Some({castTimeSeconds: 8.0}))
let ordealImpact = (actionSequence, ~trailing=false, ()) =>
  Input.action(
    "80E9",
    boss,
    Some(
      trailing
        ? {actionSequence, targetCount: 2.0, targetIndex: 1.0}
        : {actionSequence: actionSequence},
    ),
  )
let resolveOrdeal = (run: Driver.driver, atMs, ring: Input.actor) => {
  let request = run.request(Some(run.log(atMs, ordealCast)))
  partial(request, {"actorIds": [ring.id]})
  let response = run.reply(
    atMs +. 1.0,
    request,
    PositionQuery.Positions({
      positions: [
        {actorId: ring.id, x: 100.0, y: 100.0, heading: CompassGeometry.pi, sampledAtMs: atMs},
      ],
    }),
  )
  response.alerts
}
(
  [
    {omittedCast: None, firstRow: "21", omitFirstImpact: false},
    {omittedCast: Some(1), firstRow: "21", omitFirstImpact: false},
    {omittedCast: Some(1), firstRow: "22", omitFirstImpact: false},
    {omittedCast: Some(2), firstRow: "22", omitFirstImpact: true},
  ]: array<ordealCase>
)->Array.forEach(({omittedCast, firstRow, omitFirstImpact}) =>
  check(
    "rubicante-ex",
    `keeps Ordeal directions with omitted cast ${Driver.text(omittedCast)}, first row ${Driver.text(
        firstRow,
      )}, and first impact omitted = ${Driver.text(omitFirstImpact)}`,
    () => {
      let run = enter()
      run.log(26000.0, Input.gain("808", boss, innerRing, Some("21E"), None))->ignore
      run.log(26001.0, Input.gain("808", boss, middleRing, Some("221"), None))->ignore
      run.log(40000.0, spin("01"))->ignore
      run.log(40001.0, spin("03"))->ignore
      if omittedCast != Some(1) {
        run.log(41000.0, ordealCast)->ignore
      }
      if !omitFirstImpact {
        run.log(49000.0, ordealImpact("A1", ~trailing=firstRow == "22", ()))->ignore
        run.log(49001.0, ordealImpact("0000a1", ~trailing=firstRow == "21", ()))->ignore
      }
      partial(
        run.alerts,
        omittedCast == Some(1)
          ? []
          : [{"messageKey": "maxMelee", "values": {"dir": "N"}, "dueMs": 41000.0}],
      )
      let second = omittedCast == Some(2) ? [] : resolveOrdeal(run, 67800.0, innerRing)
      partial(
        second,
        omittedCast == Some(2) ? [] : [{"messageKey": "global.dirSW", "dueMs": 67801.0}],
      )
      equal(run.log(75800.0, ordealImpact("A2", ~trailing=true, ())).alerts, [])
      equal(run.log(75801.0, ordealImpact("0000a2", ())).alerts, [])
      partial(
        resolveOrdeal(run, 182300.0, innerRing),
        [{"messageKey": "maxMeleeShort", "values": {"dir": "NNE"}, "dueMs": 182301.0}],
      )
      equal(run.log(190300.0, ordealImpact("A3", ())).alerts, [])
      run.log(207000.0, spin("02"))->ignore
      equal(run.log(207001.0, ordealImpact("A2", ())).alerts, [])
      partial(
        resolveOrdeal(run, 209200.0, middleRing),
        [{"messageKey": "global.dirWSW", "dueMs": 209201.0}],
      )
    },
  )
)

let tether = (id, target: Input.actor) =>
  `Tether 23:40000001:Rubicante:${target.id}:${target.name}:0000:0000:${id}:0:0:0`

check("rubicante-ex", "only the player tethered by Ghastly Wind gets a facing warning", () => {
  let run = enter()
  equal(run.log(100.0, tether("00C0", other)).alerts, [])
  partial(run.log(200.0, tether("00C0", you)).alerts, [{"messageKey": "faceOut", "dueMs": 200.0}])
})

check("rubicante-ex", "Shattering Heat shares its cooldown across tether targets", () => {
  let run = enter()
  partial(
    run.log(100.0, tether("0054", other)).alerts,
    [{"messageKey": "tankTethers", "dueMs": 100.0}],
  )
  equal(run.log(15099.0, tether("0054", you)).alerts, [])
  partial(
    run.log(15100.0, tether("0054", you)).alerts,
    [{"messageKey": "tankTethers", "dueMs": 15100.0}],
  )
})
