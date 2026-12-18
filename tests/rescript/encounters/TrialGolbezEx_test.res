open EncounterTimelineScenario
type shadowRound = {frame: TimelineState.frame, shadowMs: float, attacks: array<(string, float)>}
@module("$project/src/content/encounters/06-ew/trials/golbez-ex/timeline.kdl?raw")
external authored: string = "default"
let boss: Input.actor = {id: "40000001", name: "Golbez"}
let marker = (id, actor, name) => `TargetIcon 1B:${actor}:${name}:0000:0000:${id}:0000:0000:0000`
let document = readDocument(authored)
let registration = registration("ew-trial-golbez-ex")
let opening = () =>
  TimelineReplay.advance(
    createTimeline(document),
    0.0,
    Some("InCombat"),
    Some(dict{"inGameCombat": "1", "isGameEntering": "1"}),
  )
let enter = () => {
  let run = createDriver(registration, "golbez-ex", None, None)
  run.next(Driver.wire({"kind": "zoneSnapshot", "zoneId": "475", "elapsedMs": 0.0}))->ignore
  run.log(0.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
  run
}
let pull = () => {
  let run = enter()
  run.log(0.0, "260 104:0:0:0:0")->ignore
  run.log(0.0, "260 104:0:1:0:1")->ignore
  run
}
[("8478", "out"), ("8479", "in")]->Array.forEach(((id, lane)) =>
  check("golbez-ex", `follows ${id} and converges at Dragon's Descent`, () => {
    let branch = TimelineReplay.advance(
      opening(),
      159500.0,
      Some("Ability"),
      Some(dict{"id": id, "source": boss.name}),
    )
    equal(branch.TimelineState.phaseId, Some(`fight/opening/shadow/${lane}`))
    equal(
      TimelineReplay.advance(branch, 188199.0, None, None).TimelineState.phaseId,
      branch.TimelineState.phaseId,
    )
    let next = TimelineReplay.advance(branch, 188200.0, None, None)
    equal(next.TimelineState.phaseId, Some("fight/first-descent"))
    contains(
      TimelineRuntime.project(next, {horizonMs: 15000.0, maxRows: 10.0}).rows,
      someObject({"eventId": "fight/first-descent/dragon-s-descent-4104", "remainingMs": 10400.0}),
    )
  })
)

check("golbez-ex", "recovers each unresolved shadow choice at its scoped common successor", () => {
  let approach = TimelineReplay.advance(
    opening(),
    172900.0,
    Some("Ability"),
    Some(dict{"id": "84B8", "source": boss.name}),
  )
  equal(approach.TimelineState.phaseId, Some("fight/opening"))
  let descent = TimelineReplay.advance(
    approach,
    188200.0,
    Some("Ability"),
    Some(dict{"id": "84B8", "source": boss.name}),
  )
  equal(descent.TimelineState.phaseId, Some("fight/first-descent"))
  contains(
    TimelineRuntime.project(descent, {horizonMs: 12000.0, maxRows: 8.0}).rows,
    someObject({"eventId": "fight/first-descent/dragon-s-descent-4104", "remainingMs": 10400.0}),
  )
  let gale = TimelineReplay.advance(
    descent,
    302200.0,
    Some("Ability"),
    Some(dict{"id": "8496", "source": boss.name}),
  )
  equal(gale.TimelineState.phaseId, Some("fight/first-gale"))
  let secondDescent = TimelineReplay.advance(
    gale,
    459000.0,
    Some("Ability"),
    Some(dict{"id": "8494", "source": boss.name}),
  )
  equal(secondDescent.TimelineState.phaseId, Some("fight/second-descent"))
  let final = TimelineReplay.advance(
    secondDescent,
    590700.0,
    Some("Ability"),
    Some(dict{"id": "8496", "source": boss.name}),
  )
  equal(final.TimelineState.phaseId, Some("fight/final"))
  contains(
    TimelineRuntime.project(final, {horizonMs: 10000.0, maxRows: 8.0}).rows,
    someObject({"eventId": "fight/final/binding-cold-20093", "remainingMs": 9300.0}),
  )
})

check("golbez-ex", "keeps common attacks on the chosen or nominal Shadow clock", () => {
  let descent = TimelineReplay.advance(
    opening(),
    188200.0,
    Some("Ability"),
    Some(dict{"id": "84B8", "source": boss.name}),
  )
  let gale = TimelineReplay.advance(
    descent,
    302200.0,
    Some("Ability"),
    Some(dict{"id": "8496", "source": boss.name}),
  )
  let secondDescent = TimelineReplay.advance(
    gale,
    459000.0,
    Some("Ability"),
    Some(dict{"id": "8494", "source": boss.name}),
  )
  let rounds: array<shadowRound> = [
    {
      frame: descent,
      shadowMs: 225000.0,
      attacks: [("Void Stardust (preview)", 6500.0), ("Void Stardust", 12600.0)],
    },
    {
      frame: gale,
      shadowMs: 400400.0,
      attacks: [("Void Stardust (preview)", 6500.0), ("Void Stardust", 12600.0)],
    },
    {
      frame: secondDescent,
      shadowMs: 562600.0,
      attacks: [("Phases of the Shadow (front)", 8700.0), ("Phases of the Shadow (back)", 12200.0)],
    },
  ]
  rounds->Array.forEach(({frame, shadowMs, attacks}) => {
    let wanted = name => attacks->Array.some(((attack, _)) => name == attack)
    let selected = TimelineReplay.advance(
      frame,
      shadowMs +. 800.0,
      Some("Ability"),
      Some(dict{"id": "8479", "source": boss.name}),
    )
    [(800.0, selected), (0.0, frame)]->Array.forEach(
      ((offset, previous)) => {
        let current = TimelineReplay.advance(previous, shadowMs +. 12000.0, None, None)
        let rows = displayProjection(
          current,
          TimelineRuntime.project(current, {horizonMs: 15000.0, maxRows: 20.0}),
        )
        let events = rows->Array.filterMap(
          row =>
            switch row {
            | TimelineDisplay.EventRow({name, remainingMs}) if wanted(name) =>
              Some((name, remainingMs))
            | _ => None
            },
        )
        equal(events, attacks->Array.map(((name, remainingMs)) => (name, remainingMs +. offset)))
        let isBranchAction = ({name}: TimelineDisplay.eventRow) => wanted(name)
        equal(
          rows->Array.some(
            row =>
              switch row {
              | TimelineDisplay.ChoiceRow({options}) =>
                options->Array.some(({actions}) => actions->Array.some(isBranchAction))
              | _ => false
              },
          ),
          false,
        )
      },
    )
  })
})

check(
  "golbez-ex",
  "warns five seconds before the selected or nominal Flames of Eventide hit",
  () => {
    let observed = pull()
    observed.log(158500.0, Input.action("8479", boss, None))->ignore
    equal(observed.tick(158699.0).alerts, [])
    partial(observed.tick(158700.0).alerts, [{"messageKey": "global.tankCleaveCue"}])
    equal(observed.tick(159700.0).alerts, [])
    let nominal = pull()
    equal(nominal.tick(159699.0).alerts, [])
    partial(nominal.tick(159700.0).alerts, [{"messageKey": "global.tankCleaveCue"}])
    nominal.log(160000.0, Input.action("8478", boss, None))->ignore
    equal(nominal.tick(160200.0).alerts, [])
  },
)

check("golbez-ex", "consumes Azdaja's Shadow when advancing the front-back sequence", () => {
  let run = enter()
  run.log(1000.0, Input.cast("8479", boss, None, None))->ignore
  partial(
    run.log(5000.0, Input.cast("86E7", boss, None, None)).alerts,
    [{"messageKey": "backFrontSpread"}],
  )
  partial(
    run.log(10000.0, Input.action("86E7", boss, Some({actionSequence: "42"}))).alerts,
    [{"messageKey": "frontSpread"}],
  )
  equal(run.log(16000.0, Input.action("86E7", boss, Some({actionSequence: "42"}))).alerts, [])
  partial(
    run.log(20000.0, Input.cast("86E7", boss, None, None)).alerts,
    [{"messageKey": "backThenFront"}],
  )
})

[false, true]->Array.forEach(missedFlare =>
  check(
    "golbez-ex",
    `keeps subsequent Dragon's Descent targets independent when a previous flare was omitted (${Driver.text(
        missedFlare,
      )})`,
    () => {
      let run = enter()
      run.log(195000.0, marker("01DA", "10000002", "Two"))->ignore
      run.log(195010.0, marker("01D9", "10000003", "Three"))->ignore
      if !missedFlare {
        run.log(195020.0, marker("01D9", "10000004", "Four"))->ignore
      }
      equal(run.alerts->Array.map(({messageKey}) => messageKey), missedFlare ? [] : ["getTower"])
      let shadow: Input.actor = {id: "40000003", name: "Shadow Dragon"}
      let descent = missedFlare
        ? Input.action("8498", shadow, Some({targetIndex: 2.0, targetCount: 8.0}))
        : Input.action("8498", shadow, None)
      run.log(198600.0, descent)->ignore
      equal(run.log(466000.0, marker("01DA", "10000005", "Five")).alerts, [])
      partial(
        run.log(466010.0, marker("01D9", "10000001", "Player")).alerts,
        [{"messageKey": "flareOnYou"}],
      )
      equal(run.log(466020.0, marker("01D9", "10000004", "Four")).alerts, [])
    },
  )
)
