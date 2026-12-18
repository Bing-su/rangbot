open TimelineScenario

let source = `start "Ability" id="START"
wipe "Ability" id="WIPE"
finish "Ability" id="FINISH"
boss-complete "Ability" id="DONE"
event "root" 10 name="Root"
phase one {
    step main {
        enter "Ability" id="START"
        event zero 0 name="Zero"
        event first 2 name="First" visible=#false {
            sync 2 "Ability" id="SYNC" before=1 after=2
        }
        event skipped 3 name="Skipped"
        event second 4 name="Second" {
            sync 4 "Ability" id="FORWARD" before=2 after=2
        }
    }
}
phase two {
    step main {
        enter "Ability" id="NEXT" from="one/main" at=4 before=0 after=1
        event next 0 name="Next"
    }
}
`

@val external clone: 'value => 'value = "structuredClone"
@val @scope("Object") external frozen: 'value => bool = "isFrozen"
@send external strictEqual: (Vitest.matcher, 'expected) => unit = "toStrictEqual"
module Check = LogTest.Check

let model = body =>
  read(
    `timeline 2 "Test" {
${body}
}`,
  )
let idle = () => source->model->initial
let start = () => idle()->hit(0.0, "START")
let origin = (frame: TimelineState.frame) =>
  frame.clocks->Array.get(0)->Option.map(clock => clock.originMs)
let verify = Vitest.verify

verify("requires start, emits zero-offset events, and preserves immutable frames", () => {
  let idle = idle()
  let unchanged = hit(idle, 0.0, "NEXT")
  let started = hit(unchanged, 100.0, "START")
  equal(unchanged.running, false)
  equal(cues(started), ["one/main/zero"])
  equal(idle.scopes, [])
  equal(frozen(started), true)
  equal(started->tick(100.0)->cues, [])
})
verify("synchronizes hidden events without repeating processed occurrences", () => {
  let synchronized = start()->hit(3000.0, "SYNC")
  let backward = hit(synchronized, 3500.0, "SYNC")
  equal(cues(synchronized), ["one/main/first"])
  equal(backward.cues, [])
  equal(backward->tick(4500.0)->cues, ["one/main/skipped"])
})
verify("records forward-crossed occurrences as skipped and emits the destination once", () => {
  let jumped = start()->hit(2000.0, "FORWARD")
  equal(cues(jumped), ["one/main/second"])
  equal(
    jumped.diagnostics->Array.filter(item => item.kind == TimelineState.SkippedCue)->Array.length,
    2,
  )
  equal(jumped->tick(4000.0)->cues, [])
})
verify("cancels equal-time phase work before delivery and keeps the fight clock", () => {
  let next = start()->hit(4000.0, "NEXT")
  let complete = hit(next, 5000.0, "DONE")
  equal(next.phaseId, Some("two/main"))
  equal(cues(next), ["one/main/first", "one/main/skipped", "two/main/next"])
  equal(next.cancelledScopes->Array.length, 1)
  equal(complete.running, true)
  equal(complete.phaseId, None)
  equal(complete->tick(10_000.0)->cues, ["root"])
})
["WIPE", "FINISH"]->Array.forEach(id =>
  verify("clears all work on " ++ id ++ " and gives a new pull new identities", () => {
    let started = start()
    let stopped = hit(started, 2000.0, id)
    let restarted = hit(stopped, 3000.0, "START")
    equal(stopped.running, false)
    equal(stopped.cues, [])
    equal(stopped.occurrences, [])
    equal(
      firstCue(restarted)->Option.map(cue => cue.occurrenceId) !=
        firstCue(started)->Option.map(cue => cue.occurrenceId),
      true,
    )
  })
)
verify("delivers each deadline once regardless of tick spacing, including equal-time ticks", () => {
  let document = model(`start "Ability" id="START"
event "one" 1 name="One"
event "two" 2 name="Two"
event "three" 3 name="Three"
`)
  let property = Check.twoArguments(
    Check.integer({"min": 0.0, "max": 60_000.0}),
    Check.array(Check.integer({"min": 0.0, "max": 4000.0}), {"maxLength": 16}),
    (startMs, intervals) => {
      let started = initial(document)->hit(startMs, "START")
      let original = clone(started)
      let delivered = []
      intervals
      ->Array.concat([3000.0])
      ->Array.reduce(
        started,
        (frame, interval) => {
          let next = tick(frame, frame.atMs +. interval)
          next.cues->Array.forEach(cue => delivered->Array.push(cue)->ignore)
          next
        },
      )
      ->ignore
      equal(
        delivered->Array.map(cue => (cue.eventId, cue.dueMs)),
        [("one", startMs +. 1000.0), ("two", startMs +. 2000.0), ("three", startMs +. 3000.0)],
      )
      equal(delivered->Array.map(cue => cue.occurrenceId)->Set.fromArray->Set.size, 3)
      started->Vitest.expect->strictEqual(original)
    },
  )
  Check.verify(
    property,
    {"numRuns": 100, "examples": [(0.0, [0.0, 1000.0, 0.0, 1000.0, 1000.0, 0.0])]},
  )
})
verify("cancels pending deadlines through their exact due time and rearms a new pull", () => {
  let document = model(`start "Ability" id="START"
event "hit" 10 name="Hit"
`)
  let property = Check.twoArguments(
    Check.constants(["reset", "sourceLost"]),
    Check.integer({"min": 0.0, "max": 10_000.0}),
    (kind, atMs) => {
      let started = begin(document)
      let stopped = TimelineRuntime.step(
        started,
        EncounterCompiler.unknown({"atMs": atMs, "kind": kind}),
        None,
      )
      let idle = tick(stopped, 20_000.0)
      let due = idle->hit(20_000.0, "START")->tick(30_000.0)
      equal(stopped.scopes, [])
      equal(stopped.cues, [])
      equal(idle.cues, [])
      equal(cues(due), ["hit"])
      equal(
        firstCue(due)->Option.map(cue => cue.occurrenceId) !=
          started.occurrences->Array.get(0)->Option.map(item => item.id),
        true,
      )
    },
  )
  Check.verify(
    property,
    {"numRuns": 100, "examples": [("reset", 0.0), ("reset", 10_000.0), ("sourceLost", 10_000.0)]},
  )
})
verify("rejects ambiguous phase transitions rather than choosing source order", () => {
  let document = model(`start "Ability" id="START"
phase one { step main { enter "Ability" id="START"; }; }
phase two { step main { enter "Ability" id="START"; }; }`)
  let frame = begin(document)
  equal(frame.phaseId, None)
  equal(
    frame.diagnostics,
    [({id: "phase", kind: TimelineState.Ambiguous}: TimelineState.diagnostic)],
  )
})
verify("applies lifecycle priority and never reuses a control signal for event sync", () => {
  let document = model(`start "Ability" id="START"
wipe "Ability" id="START"
event "event" 2 name="Event" { sync 2 "Ability" id="START"; }`)
  let frame = begin(document)
  equal(frame.running, false)
  equal(frame.cues, [])
})
verify("compares precise relative times without rounding and deduplicates identical syncs", () => {
  let document = model(`start "Ability" id="START"
event "one" 2 name="One" { sync 2 "Ability" id="SYNC" before=1 after=1; }
event "two" 2 name="Two" { sync 2 "Ability" id="SYNC" before=1 after=1; }`)
  let outside = initial(document)->hit(10.25, "START")->hit(1009.25, "SYNC")
  let edge = hit(outside, 1010.25, "SYNC")
  equal(outside.cues, [])
  equal(edge.diagnostics, [])
  equal(edge.cues->Array.map(cue => cue.dueMs), [1010.25, 1010.25])
})
[(999.75, 0.0), (1000.0, -1000.0), (2999.75, 999.75), (3000.0, 0.0)]->Array.forEach(((
  atMs,
  originMs,
)) =>
  verify("uses exact half-open sync bounds at " ++ Float.toString(atMs), () => {
    let document = model(`start "Ability" id="START"
event "hit" 2 name="Hit" { sync 2 "Ability" id="SYNC" before=1 after=1; }`)
    equal(begin(document)->hit(atMs, "SYNC")->origin, Some(originMs))
  })
)
verify("selects the earliest ending sync window when one clock has multiple destinations", () => {
  let document = model(`start "Ability" id="START"
event "one" 2 name="One" { sync 2 "Ability" id="SYNC"; }
event "two" 3 name="Two" { sync 3 "Ability" id="SYNC"; }`)
  let frame = begin(document)->hit(1000.0, "SYNC")
  equal(origin(frame), Some(-1000.0))
  equal(frame.diagnostics, [])
})
[
  (
    `event "one" 2 name="One" { sync 2 "Ability" id="SYNC" before=2 after=2; }
event "two" 3 name="Two" { sync 3 "Ability" id="SYNC" before=3 after=0.1; }`,
    2500.0,
    -500.0,
  ),
  (
    `event "two" 3 name="Two" { sync 3 "Ability" id="SYNC" before=3 after=1; }
event "one" 2 name="One" { sync 2 "Ability" id="SYNC" before=2 after=2; }`,
    2200.0,
    -800.0,
  ),
  (
    `event "one" 2 name="One" { sync 2 "Ability" id="SYNC" before=2 after=1.1; }
event "two" 3 name="Two" { sync 3 "Ability" id="SYNC" before=3 after=2; }`,
    2800.0,
    800.0,
  ),
]->Array.forEach(((body, atMs, originMs)) =>
  verify(
    "uses window end and declaration order rather than nearest event: " ++ Float.toString(atMs),
    () => {
      let document = model(
        `start "Ability" id="START"
${body}`,
      )
      let corrected = begin(document)->hit(atMs, "SYNC")
      equal(origin(corrected), Some(originMs))
      equal(corrected.diagnostics, [])
    },
  )
)
verify(
  "requires exact literal fields and whole-field regex matches without inherited values",
  () => {
    let document = model(`start "Ability" {
    regex "id" "A[0-9]+"
    field "source" "Boss"
}`)
    let initial = initial(document)
    let send = fields => input(initial, 0.0, [{fields, kind: "Ability"}])
    equal(send(dict{"id": "A12", "source": "Boss"}).running, true)
    equal(send(dict{"id": "A12X", "source": "Boss"}).running, false)
    equal(send(dict{"id": "A12"}).running, false)
    equal(send(dict{"id": "A12", "source": "boss"}).running, false)
  },
)
verify("validates external observations and rejects regressing time without changing state", () => {
  let frame = idle()->hit(100.0, "START")
  rejects(() => tick(frame, 99.0), Message("regress"))
  rejects(
    () => tick(frame, Float.Constants.nan),
    Message("Invalid input: expected number, received NaN"),
  )
  let malformed = EncounterCompiler.unknown({"atMs": 200, "kind": "advance", "signals": [dict{}]})
  rejects(
    () => TimelineRuntime.step(frame, malformed, None),
    Message("Invalid input: expected record, received undefined"),
  )
  equal(frame.atMs, 100.0)
})
verify("ignores repeated start and active-phase enter signals", () => {
  let started = start()
  let repeated = hit(started, 1000.0, "START")
  equal(repeated.generation, started.generation)
  equal(repeated.clocks, started.clocks)
  equal(repeated.cues, [])
})
verify("delivers overdue deadlines in time order before later control", () => {
  let late = start()->hit(11_000.0, "FINISH")
  equal(cues(late), ["one/main/first", "one/main/skipped", "one/main/second", "root"])
  equal(late.running, false)
})
verify("combines boss completion and phase entry using the previous phase's window", () => {
  let document = model(`start "Ability" id="START"
boss-complete "Ability" id="NEXT"
phase one { step main { enter "Ability" id="START"; }; }
phase two { step main {
  enter "Ability" id="NEXT" from="one/main" at=2 before=0 after=0.1
  event next 0 name="Next"
}; }`)
  let next = begin(document)->hit(2000.0, "NEXT")
  equal(next.phaseId, Some("two/main"))
  equal(cues(next), ["two/main/next"])
})
verify("keeps root cancellation ownership distinct when wipe and restart share one batch", () => {
  let document = model(`start "Ability" id="START"
wipe "Ability" id="WIPE"
event "root-zero" 0 name="Root zero"
`)
  let started = begin(document)
  let restarted = hits(started, 1000.0, ["WIPE", "START"])
  let old = firstCue(started)->Option.getOrThrow
  let current = firstCue(restarted)->Option.getOrThrow
  equal(current.scopeId != old.scopeId, true)
  let owners = restarted.cancelledScopes->Array.map(owner => owner.id)
  equal(owners->Array.includes(old.scopeId), true)
  equal(owners->Array.includes(current.scopeId), false)
  equal(restarted.cancelledScopes->Array.map(owner => owner.atMs), [1000.0])
  equal(restarted.cleared, true)
})
verify("rejects unsafe predicted time arithmetic without changing the previous frame", () => {
  let frame = idle()
  rejects(() => hit(frame, TimelineRuntime.safeMaximum -. 5000.0, "START"), Message("safe"))
  equal(frame.running, false)
})
verify("uses the strongest declaration of a repeated clock correction and traces it once", () => {
  let document = model(`start "Ability" id="START"
event wide 2 name="Wide" { sync 2 "Ability" id="MATCH" before=2 after=3; }
event other 3 name="Other" { sync 3 "Ability" id="MATCH" before=3 after=1; }
event narrow 2 name="Narrow" { sync 2 "Ability" id="MATCH" before=1 after=1; }`)
  let started = TimelineRuntime.create(document, Some([]), Some({trace: true}))->hit(0.0, "START")
  let corrected = hit(started, 2500.25, "MATCH")
  partial(
    corrected.trace->Array.filter(entry => entry.kind == TimelineState.Sync),
    [{"id": "narrow", "originMs": 500.25}],
  )
  equal(corrected.diagnostics, [])
  equal(origin(started), Some(0.0))
})
