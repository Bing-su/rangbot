open EncounterTimelineScenario
type anchorCase = {observedAt: option<float>, expectedEquinox: float}
@module("$project/src/content/encounters/06-ew/trials/hydaelyn-ex/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "Hydaelyn"}
let combat = dict{"inGameCombat": "1", "isGameEntering": "1"}
let document = readDocument(authored)
let ability = id => dict{"id": id, "source": boss.name}
check(
  "hydaelyn-ex",
  "follows observed mantles and clears the previous choice on entering crystals",
  () => {
    let pull = TimelineReplay.advance(createTimeline(document), 0.0, Some("InCombat"), Some(combat))
    let holy = TimelineReplay.advance(pull, 44800.0, Some("Ability"), Some(ability("6598")))
    equal(holy.TimelineState.phaseId, Some("opening/pull/first-mantle/highest-holy"))
    let beforeJoin = TimelineReplay.advance(holy, 105000.0, None, None)
    equal(beforeJoin.TimelineState.phaseId, holy.TimelineState.phaseId)
    let joined = TimelineReplay.advance(holy, 107300.0, Some("Ability"), Some(ability("6F11")))
    equal(joined.TimelineState.phaseId, Some("opening/third-crystallize"))
    let adds = TimelineReplay.advance(joined, 136400.0, Some("Ability"), Some(ability("65BC")))
    equal(adds.TimelineState.phaseId, Some("intermission/crystals"))
    let afterAdds = TimelineReplay.advance(adds, 212300.0, Some("Ability"), Some(ability("65BB")))
    let parhelic = TimelineReplay.advance(
      afterAdds,
      354000.0,
      Some("Ability"),
      Some(ability("6598")),
    )
    equal(parhelic.TimelineState.phaseId, Some("final/exodus/second-mantle/parhelic-circle"))
    let finish = TimelineReplay.advance(parhelic, 485600.0, Some("Ability"), Some(ability("6695")))
    equal(finish.TimelineState.phaseId, Some("final/lightwaves"))
  },
)

let anthelionFirst = () => {
  let pull = TimelineReplay.advance(createTimeline(document), 0.0, Some("InCombat"), Some(combat))
  TimelineReplay.advance(pull, 44800.0, Some("Ability"), Some(ability("6594")))
}
check(
  "hydaelyn-ex",
  "moves the third Crystallize clock when Aureole lands early on the Anthelion route",
  () => {
    let route = anthelionFirst()
    equal(route.TimelineState.phaseId, Some("opening/pull/first-mantle/anthelion"))
    equal(
      TimelineReplay.advance(
        route,
        106499.0,
        Some("Ability"),
        Some(ability("6C91")),
      ).TimelineState.phaseId,
      route.TimelineState.phaseId,
    )
    equal(
      TimelineReplay.advance(
        route,
        106500.0,
        Some("Ability"),
        Some(ability("6C91")),
      ).TimelineState.phaseId,
      Some("opening/third-crystallize"),
    )
    let joined = TimelineReplay.advance(route, 107000.0, Some("Ability"), Some(ability("6C91")))
    equal(joined.TimelineState.phaseId, Some("opening/third-crystallize"))
    contains(
      TimelineRuntime.upcoming(joined, 10.0),
      someObject({"eventId": "opening/third-crystallize/crystallize-3164", "remainingMs": 9300.0}),
    )
    let repeatedAureole = TimelineReplay.advance(
      joined,
      109000.0,
      Some("Ability"),
      Some(ability("6C91")),
    )
    let crystallize = TimelineReplay.advance(
      repeatedAureole,
      115600.0,
      Some("Ability"),
      Some(ability("659E")),
    )
    contains(
      TimelineRuntime.upcoming(crystallize, 10.0),
      someObject({"eventId": "opening/third-crystallize/equinox-3256", "remainingMs": 9200.0}),
    )
  },
)

(
  [
    {observedAt: None, expectedEquinox: 127500.0},
    {observedAt: Some(109000.0), expectedEquinox: 127500.0},
    {observedAt: Some(111499.0), expectedEquinox: 129999.0},
    {observedAt: Some(111500.0), expectedEquinox: 127500.0},
  ]: array<anchorCase>
)->Array.forEach(({observedAt, expectedEquinox}) =>
  check(
    "hydaelyn-ex",
    `keeps the Anthelion timed fallback and late anchor at ${Driver.text(observedAt)}`,
    () => {
      let route = anthelionFirst()
      let joined = switch observedAt {
      | None => TimelineReplay.advance(route, 109000.0, None, None)
      | Some(at) => TimelineReplay.advance(route, at, Some("Ability"), Some(ability("6F13")))
      }
      equal(joined.TimelineState.phaseId, Some("opening/third-crystallize"))
      contains(
        TimelineRuntime.upcoming(joined, 10.0),
        someObject({
          "eventId": "opening/third-crystallize/equinox-3256",
          "remainingMs": expectedEquinox -. joined.atMs,
        }),
      )
    },
  )
)

check(
  "hydaelyn-ex",
  "warns on water at +5s only during Parhelion and consumes the assignment",
  () => {
    let entry = registration("ew-trial-hydaelyn-ex")
    let run = createDriver(entry, "hydaelyn-ex", None, None)
    run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "3E4"}))->ignore
    run.log(1000.0, Input.cast("65B0", boss, None, None))->ignore
    let water = Input.action(
      "659A",
      boss,
      Some({targetCount: 2.0, targetIndex: 1.0, actionSequence: "42"}),
    )
    partial(
      run.log(2000.0, water).alerts,
      [{"messageKey": "crystallize", "values": {"crystal": "groups"}}],
    )
    equal(run.log(2001.0, water).alerts, [])
    equal(run.tick(6999.0).alerts, [])
    partial(run.tick(7000.0).alerts, [{"messageKey": "global.healerGroups"}])
    partial(
      run.log(7100.0, Input.cast("68C8", boss, None, None)).alerts,
      [{"messageKey": "move.stack", "durationMs": 4000.0}],
    )
  },
)

check(
  "hydaelyn-ex",
  "keeps the latest Crystallize assignment across interleaved target batches",
  () => {
    let entry = registration("ew-trial-hydaelyn-ex")
    let run = createDriver(entry, "hydaelyn-ex", None, None)
    run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "3E4"}))->ignore
    run.log(1000.0, Input.action("659A", boss, Some({actionSequence: "A1"})))->ignore
    run.log(2000.0, Input.action("659C", boss, Some({actionSequence: "A2"})))->ignore
    let trailing = Input.action(
      "659A",
      boss,
      Some({targetCount: 2.0, targetIndex: 1.0, actionSequence: "0000a1"}),
    )
    equal(run.log(2001.0, trailing).alerts, [])
    partial(
      run.log(3000.0, Input.cast("68C8", boss, None, None)).alerts,
      [{"messageKey": "combo", "values": {"move": "stack", "crystal": "spread"}}],
    )
  },
)

check(
  "hydaelyn-ex",
  "previews Equinox without spending the crystal needed by the next cast",
  () => {
    let run = createDriver(registration("ew-trial-hydaelyn-ex"), "hydaelyn-ex", None, None)
    run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0.0, "zoneId": "3E4"}))->ignore
    run.log(11000.0, Input.cast("65C1", boss, None, None))->ignore
    run.log(44800.0, Input.action("6598", boss, None))->ignore
    run.log(107300.0, Input.action("6F11", boss, None))->ignore
    run.log(116600.0, Input.action("659E", boss, None))->ignore
    run.tick(122299.0)->ignore
    partial(run.tick(122300.0).alerts, [{"messageKey": "equinox.stack"}])
    partial(
      run.log(123000.0, Input.cast("68C8", boss, None, None)).alerts,
      [{"messageKey": "combo", "values": {"crystal": "stack"}}],
    )
    partial(
      run.log(130000.0, Input.cast("68C8", boss, None, None)).alerts,
      [{"messageKey": "move.stack"}],
    )
  },
)
