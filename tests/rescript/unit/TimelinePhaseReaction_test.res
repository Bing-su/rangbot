open TimelineScenario

let author = body =>
  read(
    `timeline 2 "Sequence test" {
  start "Ability" id="START"
  wipe "Ability" id="WIPE"
  phase first { step main {
    enter "Ability" id="START"
    ${body}
  }; }
  phase second { step main {
    enter "Ability" id="NEXT" from="first/main"
    reaction reaction {
      on "Ability" id="NEXT"
      event second 0 name="Second"
    }
  }; }
}`,
  )
let body = `event "parent" 5 name="Parent" {
    sync 5 "Ability" id="PARENT" before=5 after=5
    sync 5 "Ability" id="BOTH" before=5 after=5
}
reaction "reaction" {
    on "Ability" id="GO"
    on "Ability" id="GO"
    on "Ability" id="TOGETHER"
    event "open" 0 name="Open" {
        sync 1 "Ability" id="GO"
    }
    event "hit" 3 name="Hit" {
        sync 2 "Ability" id="LOCAL"
        sync 2 "Ability" id="BOTH"
    }
}
reaction "sibling" {
    on "Ability" id="SIDE"
    on "Ability" id="TOGETHER"
    event "side" 5 name="Side"
}`
let start = () => body->author->begin
let rows = (frame, expected) => equal(lookup(frame, 10), expected)
let result = "first/main/reaction/reaction/hit"
[
  `reaction "x" { on "Ability"; }`,
  `reaction "x" { event "only" 1 name="Only"; }`,
  `reaction "x" { on "Ability" at=1; event "only" 1 name="Only"; }`,
  `reaction "reaction" { on "Ability"; event "duplicate" 1 name="Duplicate"; }`,
]->Array.forEach(invalid =>
  Vitest.verify("rejects invalid sequence: " ++ invalid, () =>
    rejects(
      () => author(body ++ "\n" ++ invalid),
      Pattern(/(Duplicate (event|sequence) ID|sequence (requires|on does not support))/),
    )
  )
)
Vitest.verify("includes sequence events, subscriptions and bindings in the authoring plan", () => {
  let document = author(body)
  equal(
    TimelinePlan.signals(document)->Array.some(signal =>
      matchValues(signal, "id")->Option.flatMap(Array.get(_, 0)) == Some("SIDE")
    ),
    true,
  )
  let binding = EncounterCompiler.unknown({
    "id": "warn",
    "beforeMs": 500,
    "on": {"kind": "timelineCue", "eventId": result},
  })
  equal(TimelinePlan.readBindings(document, [binding])->Array.length, 1)
  equal(TimelinePlan.definitions(document)->Array.some(event => event.id == result), true)
})
let openingAtFirst = dict{
  "first/main/reaction/reaction/hit": 3000.0,
  "first/main/reaction/reaction/open": 0.0,
  "first/main/parent": 4000.0,
  "first/main/reaction/sibling/side": 5000.0,
}
Vitest.verify(
  "restarts only the matched schedule and never reuses its starting signal for sync",
  () => {
    let first = start()->hits(1000.0, ["GO", "SIDE"])
    let restarted = hit(first, 2000.0, "GO")
    equal(cues(first), ["first/main/reaction/reaction/open"])
    rows(first, openingAtFirst)
    let firstCue = firstCue(first)->Option.getOrThrow
    equal(
      TimelineScenario.firstCue(restarted)->Option.map(cue => cue.occurrenceId) !=
        Some(firstCue.occurrenceId),
      true,
    )
    equal(restarted.cancelledScopes->Array.map(owner => owner.id), [firstCue.scopeId])
    rows(
      restarted,
      dict{
        "first/main/reaction/reaction/hit": 3000.0,
        "first/main/reaction/reaction/open": 0.0,
        "first/main/parent": 3000.0,
        "first/main/reaction/sibling/side": 4000.0,
      },
    )
  },
)
Vitest.verify("isolates clock corrections and arbitrates competing syncs before delivery", () => {
  let ambiguous = start()->hits(1000.0, ["GO", "SIDE"])->hit(2000.0, "BOTH")
  let local = hit(ambiguous, 2100.0, "LOCAL")
  let parent = hit(local, 2200.0, "PARENT")
  equal(
    ambiguous.diagnostics->Array.some(item =>
      item.id == "sync" && item.kind == TimelineState.Ambiguous
    ),
    true,
  )
  rows(
    ambiguous,
    dict{
      "first/main/reaction/reaction/hit": 2000.0,
      "first/main/parent": 3000.0,
      "first/main/reaction/sibling/side": 4000.0,
    },
  )
  rows(
    local,
    dict{
      "first/main/reaction/reaction/hit": 1000.0,
      "first/main/parent": 2900.0,
      "first/main/reaction/sibling/side": 3900.0,
    },
  )
  rows(
    parent,
    dict{
      "first/main/reaction/reaction/hit": 900.0,
      "first/main/parent": 0.0,
      "first/main/reaction/sibling/side": 3800.0,
    },
  )
})
Vitest.verify(
  "starts independent schedules from one observation and stops syncing completed ones",
  () => {
    let first = start()->hit(1000.0, "TOGETHER")
    let completed = tick(first, 4000.0)
    let parent = hit(completed, 4100.0, "BOTH")
    rows(first, openingAtFirst)
    equal(cues(completed), [result])
    equal(parent.diagnostics, [])
    equal(cues(parent), ["first/main/parent"])
    rows(parent, dict{"first/main/parent": 0.0, "first/main/reaction/sibling/side": 1900.0})
  },
)
Vitest.verify("cancels equal-time forecasts on phase exit and consumes entry signals", () => {
  let first = start()->hit(1000.0, "GO")
  let next = hit(first, 4000.0, "NEXT")
  let activated = hit(next, 4000.0, "NEXT")
  equal(next.phaseId, Some("second/main"))
  equal(next.cues, [])
  equal(cues(activated), ["second/main/reaction/reaction/second"])
  equal(first->hit(4000.0, "WIPE")->cues, [])
})
