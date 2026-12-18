open TimelineScenario

let source = (~extra="", ~late="when Late at=20;", ~body="", ~tail="event tail 1 name=End;", ()) =>
  `timeline 2 "Choice timing" {
    start Pull
    wipe Wipe
    phase fight {
      step select {
        enter Pull
        enter Recover resume-at=5
        sync 8 Anchor
        ${body}
        choice next at=10 {
          option early { when Early at=6; event hit 4 name=Early; }
          option late { ${late} section tail at=2 { event hit 3 name=Late; }; }
          ${extra}
        }
      }
      step end { enter End; ${tail} }
    }
  }`
let start = text => text->read->initial->observe(0.0, "Pull")
let opening = () => source()->start
let forecast = (frame, ~horizonMs=30000.0) => project(frame, horizonMs, 100)
let display = TimelineDisplay.timelineDisplay
let join = `join "fight/end" after=13`
let lateAction = {
  "kind": "choice",
  "options": [{"actions": [{"name": "Late", "remainingMs": 14000}]}],
}
let verify = Vitest.verify
let hasJoin = (phase: TimelineScopes.phase, atMs) =>
  phase.after->Array.some(join =>
    join.atMs == atMs &&
    join.from == "fight/select" &&
    join.joinedChoiceId == Some("fight/select/next")
  )

verify(
  "groups different nominal times in one display choice and uses observed time after selection",
  () => {
    let frame = opening()
    let before = json(frame)
    equal(
      forecast(frame).alternatives->Array.map(option => (option.atMs, fromFirst(option.rows))),
      [(6000.0, Some(10000.0)), (20000.0, Some(25000.0))],
    )
    partial(
      choices(frame),
      [
        {
          "options": [
            {"id": "fight/select/next/early", "actions": [{"name": "Early", "remainingMs": 10000}]},
            {"id": "fight/select/next/late", "actions": [{"name": "Late", "remainingMs": 25000}]},
          ],
        },
      ],
    )
    equal(forecast(frame, ~horizonMs=12000.0).alternatives->Array.length, 1)
    equal(json(frame), before)
    let selected = observe(frame, 21000.0, "Late")->forecast
    equal(selected.alternatives, [])
    equal(fromFirst(selected.rows), Some(5000.0))
  },
)
verify(
  "keeps the surviving late option before the nominal join after the early action expires",
  () => {
    let frame = source(~extra=join, ())->start->tick(11000.0)
    partial(
      display(frame),
      [
        EncounterCompiler.unknown(lateAction),
        EncounterCompiler.unknown({"kind": "merge"}),
        EncounterCompiler.unknown({"kind": "event", "name": "End", "remainingMs": 13000}),
      ],
    )
  },
)
["", "event tail 4 name=End;"]->Array.forEach(tail =>
  verify("keeps consecutive choices in execution order across a join with " ++ tail, () => {
    let ending = `${tail}
      choice again at=0.5 {
        option a { when A; event aa 0 name=NextA; }
        option b { when B; event bb 0 name=NextB; }
      }`
    let rows = source(~extra=join, ~tail=ending, ())->start->tick(11000.0)->display
    partial(
      rows->Array.slice(~start=0, ~end=3),
      [
        EncounterCompiler.unknown(lateAction),
        EncounterCompiler.unknown({"kind": "merge"}),
        EncounterCompiler.unknown({
          "kind": "choice",
          "options": [
            {"actions": [{"name": "NextA", "remainingMs": 12500}]},
            {"actions": [{"name": "NextB", "remainingMs": 12500}]},
          ],
        }),
      ],
    )
    equal(rows->Array.filter(row => TimelineDisplay.kind(row) == "merge")->Array.length, 1)
  })
)
verify("anchors the merge to the first loop event of a scheduled successor", () => {
  let text = source(
    ~extra=join,
    ~tail="loop hits start=0 every=2 count=3 { event hit 0.5 name=Hit; }",
    (),
  )
  let rows = text->start->tick(11000.0)->display
  equal(
    rows->Array.map(TimelineDisplay.kind),
    ["choice", "merge", "loop", "event", "event", "event"],
  )
  partial(rows->Array.get(2), {"iteration": 1, "totalIterations": 3, "loopPreview": true})
  let status =
    text->start->observe(6000.0, "Early")->tick(19000.0)->TimelineStatus.projectStatus(false)
  partial(
    status->Option.map(item => item.signals),
    [
      EncounterCompiler.unknown({"kind": "merged"}),
      EncounterCompiler.unknown({"kind": "running", "count": 1}),
    ],
  )
})
verify("uses half-open option windows and moves predictions with parent sync and recovery", () => {
  let frame = opening()
  equal(observe(frame, 17499.0, "Late").phaseId, Some("fight/select"))
  equal(observe(frame, 17500.0, "Late").phaseId, Some("fight/select/next/late"))
  equal(observe(frame, 22500.0, "Late").phaseId, Some("fight/select"))
  let alternative = frame =>
    forecast(frame).alternatives->Array.get(1)->Option.map(option => option.atMs)
  equal(frame->observe(10000.0, "Anchor")->alternative, Some(22000.0))
  let recovered = source()->read->initial->observe(100000.0, "Recover")
  equal(alternative(recovered), Some(115000.0))
  let missing = tick(frame, 23000.0)
  equal(
    forecast(missing).alternatives->Array.every(option =>
      option.state == TimelineUpcoming.UnresolvedOption
    ),
    true,
  )
  equal(missing.cues, [])
  equal(forecast(observe(missing, 24000.0, "Wipe")).alternatives, [])
})
[
  ("shared { event common 4 name=Common; }", "Shared event precedes"),
  (`join "fight/end" after=6`, "Nominal join precedes"),
]->Array.forEach(((extra, message)) =>
  verify("rejects nominal work that precedes the late selection window: " ++ extra, () =>
    rejects(() => source(~extra, ())->read, Message(message))
  )
)
verify("accepts shared work and the nominal join at the rounded selection close", () => {
  let boundary = "0.099999999999"
  let document = source(
    ~extra=`shared { event common ${boundary} name=Common; }
      join "fight/end" after=${boundary}`,
    ~late=`when Late at=10 before=0.1 after=${boundary};`,
    (),
  )->read
  let select = phase(document, "fight/select")
  let ending = phase(document, "fight/end")
  equal(
    select.events->Array.some(event =>
      event.atMs == 10100.0 && event.selectionEndMs == Some(100.0)
    ),
    true,
  )
  equal(hasJoin(ending, 10100.0), true)
})
[
  ("100000000.1", "0.1", 100_000_000_200.0),
  ("10.000000006", "0.100000006", 10100.0),
]->Array.forEach(((nominal, offset, atMs)) =>
  verify("adds normalized choice time " ++ nominal ++ " and shared/join offset " ++ offset, () => {
    let document =
      source(
        ~extra=`shared { event common ${offset} name=Common; }
        join "fight/end" after=${offset} recover-nominal=#true { when Join; }`,
        ~late=`when Late before=0.1 after=${offset};`,
        (),
      )
      ->String.replace("choice next at=10", "choice next at=" ++ nominal)
      ->read
    let select = phase(document, "fight/select")
    let ending = phase(document, "fight/end")
    equal(select.events->Array.some(event => event.atMs == atMs), true)
    equal(hasJoin(ending, atMs), true)
    equal(
      ending.enter->Array.some(
        sync => sync.atMs == Some(atMs) && sync.from == Some("fight/select") && sync.kind == "Join",
      ),
      true,
    )
  })
)
verify("rejects conflicting nominal times within one option and early shared lead cues", () => {
  rejects(
    () => source(~late="when Late at=20; when Later at=30;", ())->read,
    Message("times must agree"),
  )
  let document = source(~extra="shared { event common 14 name=Common; }", ())->read
  let binding = EncounterCompiler.unknown({
    "id": "lead",
    "beforeMs": 10000,
    "on": {"kind": "timelineCue", "eventId": ["fight/select/next/shared/common"]},
  })
  rejects(
    () => TimelineRuntime.create(document, Some([binding]), None),
    Message("Shared cue precedes"),
  )
})
verify(
  "corrects the selected schedule with its own sync and supports explicit nominal join recovery",
  () => {
    let text = source(~late="when Late at=20; sync 2 Correct;", ())
    let corrected = text->start->observe(21000.0, "Late")->observe(24000.0, "Correct")->forecast
    equal(fromFirst(corrected.rows), Some(3000.0))
    let recovery = source(
      ~extra=`join "fight/end" after=15 recover-nominal=#true { when Join; }`,
      (),
    )
    let joined = recovery->start->observe(24000.0, "Join")
    equal(joined.phaseId, Some("fight/end"))
  },
)
["Late", "Later"]->Array.forEach(kind =>
  verify("delivers shared work once and joins from observed " ++ kind ++ " time", () => {
    let text = source(
      ~extra=`shared { event common 14 name=Common; }
join "fight/end" after=25 { when Join; }`,
      ~late="when Late at=20; when Later at=20;",
      (),
    )
    let (final, shared) = [
      (14000.0, None),
      (20000.0, Some(kind)),
      (24000.0, None),
      (34000.0, None),
      (45000.0, None),
    ]->Array.reduce(
      (start(text), 0),
      ((frame, count), (atMs, kind)) => {
        let next = switch kind {
        | Some(kind) => observe(frame, atMs, kind)
        | None => tick(frame, atMs)
        }
        let shared =
          cues(next)->Array.filter(id => id->String.endsWith("/shared/common"))->Array.length
        (next, count + shared)
      },
    )
    equal(shared, 1)
    equal(final.phaseId, Some("fight/end"))
    equal(tick(start(text), 35000.0).phaseId, Some("fight/end"))
  })
)
verify(
  "repeats a selected option with fresh occurrences and cancels parent loop and reaction work",
  () => {
    let text = source(
      ~body=`after 30 from="fight/select/next/early"
    after 30 from="fight/select/next/late"
    reaction pending { on Arm; event delayed 30 name=Delayed; }
    loop pulse start=0 every=5 count=20 { event beat 1 name=Beat; }`,
      (),
    )
    let armed = text->start->observe(1000.0, "Arm")
    let (_, occurrences) = [20000.0, 70000.0, 120000.0]->Array.reduce((armed, []), (
      (frame, occurrences),
      atMs,
    ) => {
      let selected = observe(frame, atMs, "Late")
      equal(selected.phaseId, Some("fight/select/next/late"))
      let occurrence = forecast(selected).rows->Array.get(0)->Option.map(row => row.occurrenceId)
      equal(selected.loops, [])
      equal(selected.scopes->Array.some(scope => scope.sequenceId->Option.isSome), false)
      let repeat = observe(selected, atMs +. 100.0, "Late")
      equal(repeat.serial, selected.serial)
      let withoutParent = tick(repeat, atMs +. 10000.0)
      equal(
        cues(withoutParent)->Array.some(
          id => id->String.endsWith("/delayed") || id->String.endsWith("/beat"),
        ),
        false,
      )
      let resumed = tick(withoutParent, atMs +. 30000.0)
      equal(forecast(resumed).alternatives->Array.length, 2)
      (resumed, occurrences->Array.concat([occurrence]))
    })
    equal(occurrences->Set.fromArray->Set.size, 3)
  },
)
