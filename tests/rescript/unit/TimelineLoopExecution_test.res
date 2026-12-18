open TimelineScenario

@module("$project/tests/fixtures/timeline-authoring/timeline.kdl?raw")
external example: string = "default"
@module("$project/tests/fixtures/timeline-contract/parent-sync-deadline.kdl?raw")
external parentSyncTimeline: string = "default"

let loop = `loop "cycle" start=2 every=5 {
  until "Ability" id="EXIT" at=12 before=10.1 after=2
  event "pulse" 1 name="Pulse" { sync 1 "Ability" id="PULSE" before=1 after=1; }
}`
let model = body =>
  read(
    `timeline 2 "Loops" {
  start "Ability" id="START"
  event "root" 10 name="Root"
  phase one { step main {
    enter "Ability" id="START"
    ${body}
  }; }
  phase two { step main {
    enter "Ability" id="NEXT"
    event next 0 name="Next"
  }; }
}`,
  )
let startWith = body => body->model->begin
let start = () => startWith(loop)
let pulse = "one/main/loop/cycle/pulse"
let upcomingPulse = frame => upcoming(frame, 10)->Array.find(row => row.eventId == pulse)
let occurrence = (cue: TimelineState.cue) => cue.occurrenceId
let state = (frame: TimelineState.frame) =>
  frame.loops->Array.get(0)->Option.map(loop => loop.status)
let index = (frame: TimelineState.frame) =>
  frame.loops->Array.get(0)->Option.map(loop => loop.iteration)
let errors = (frame: TimelineState.frame, kind) =>
  frame.diagnostics->Array.filter(item => item.kind == kind)->Array.length
let verify = Vitest.verify

verify("previews a waiting iteration without creating scopes or dispatching cues", () => {
  let frame = start()
  let serialized = json(frame)
  let preview = upcomingPulse(frame)
  let active = tick(frame, 2999.0)
  let due = tick(active, 3000.0)
  equal(preview->Option.map(row => row.remainingMs), Some(3000.0))
  equal(preview->Option.map(row => row.occurrenceId), cue(due, pulse)->Option.map(occurrence))
  equal(
    upcomingPulse(active)->Option.map(row => row.occurrenceId),
    preview->Option.map(row => row.occurrenceId),
  )
  equal(json(frame), serialized)
  equal(frame.occurrences->Array.some(item => item.definition.id == pulse), false)
})
verify("moves next-iteration previews with the running loop's corrected clock", () => {
  let corrected = start()->hit(2500.0, "PULSE")
  let preview =
    upcoming(corrected, 10)->Array.find(row => row.eventId == pulse && row.remainingMs > 0.0)
  let next = tick(corrected, 7500.0)
  equal(preview->Option.map(row => row.remainingMs), Some(5000.0))
  equal(preview->Option.map(row => row.occurrenceId), cue(next, pulse)->Option.map(occurrence))
})
verify("starts iterations on early opening syncs within the window and count", () => {
  let initial = startWith(`loop "cycle" start=2 every=5 count=2 {
    event "open" 0 name="Open" { sync "Ability" id="OPEN" before=1 after=1; }
  }`)
  let openingId = "one/main/loop/cycle/open"
  let tooEarly = hit(initial, 999.0, "OPEN")
  equal(cue(tooEarly, openingId), None)
  let first = hit(tooEarly, 1500.0, "OPEN")
  let second = hit(first, 6000.0, "OPEN")
  let beyondCount = hit(second, 10500.0, "OPEN")
  let firstCue = cue(first, openingId)->Option.getOrThrow
  let secondCue = cue(second, openingId)->Option.getOrThrow
  equal(firstCue.occurrenceId != secondCue.occurrenceId, true)
  equal(cue(beyondCount, openingId), None)
})
verify("does not preview unselected branch alternatives in future loop iterations", () => {
  let frame = startWith(`loop "cycle" start=2 every=5 {
    branch "route" open=0 close=1 {
      option "left" { when "Ability" id="LEFT"; event "left" 1 name="Left"; }
      option "right" { when "Ability" id="RIGHT"; event "right" 1 name="Right"; }
    }
  }`)
  let hasRoute = frame =>
    upcoming(frame, 20)->Array.some(row =>
      row.eventId == "one/main/loop/cycle/route/left/left" ||
        row.eventId == "one/main/loop/cycle/route/right/right"
    )
  equal(hasRoute(frame), false)
  equal(frame->tick(2500.0)->hasRoute, false)
})
verify("respects finite counts, visibility and parent cancellation in previews", () => {
  let finite = startWith(`loop "cycle" start=2 every=5 count=1 {
    event "pulse" 1 name="Pulse"
    event "hidden" 2 name="Hidden" visible=#false
  }`)
  let remaining = (frame, id) => upcoming(frame, 20)->remaining(id)
  equal(remaining(finite, "one/main/loop/cycle/hidden"), None)
  equal(finite->tick(4000.0)->remaining(pulse), None)
  equal(start()->hit(1000.0, "NEXT")->remaining(pulse), None)
  equal(start()->hit(1951.0, "EXIT")->remaining(pulse), None)
})
verify("executes the published synthetic example through branch, merge, loop and exit", () => {
  let opening = example->read->initial->hit(0.0, "A000")
  let selected = hit(opening, 18_000.0, "B001")
  let merged = hit(selected, 26_000.0, "B00F")
  let cycle = hit(merged, 30_000.0, "C000")
  let north = hit(cycle, 40_000.0, "C101")
  let stack = hit(north, 44_000.0, "C1FF")
  let next = tick(stack, 49_000.0)
  let exit = hit(next, 59_000.0, "C0FF")
  let recovery = tick(exit, 61_000.0)
  equal(
    [selected, merged, cycle, north, stack]->Array.map(cues),
    [
      ["opening/main/opening-roar", "opening/main/opening-anchor"],
      [
        "opening/main/cleave-order/left-first/left-cleave",
        "opening/main/cleave-order/left-first/left-stack",
      ],
      ["opening/main/cleave-order/merge/opening-convergence"],
      ["cycle/main/loop/pulse-cycle/loop-pulse"],
      ["cycle/main/loop/pulse-cycle/pulse-order/north/north-spread"],
    ],
  )
  equal(
    cues(next),
    [
      "cycle/main/loop/pulse-cycle/pulse-order/merge/cycle-stack",
      "fight-checkpoint",
      "cycle/main/loop/pulse-cycle/loop-pulse",
    ],
  )
  equal(
    next.cues->Array.get(next.cues->Array.length - 1)->Option.map(occurrence) !=
      firstCue(north)->Option.map(occurrence),
    true,
  )
  equal(exit.phaseId, Some("recovery/main"))
  equal(cues(recovery), ["recovery/main/cycle-recovery"])
})
verify("runs every crossed iteration in chronological order on a sparse tick", () => {
  let frame = start()->tick(14_000.0)
  equal(due(frame), [(pulse, 3000.0), (pulse, 8000.0), ("root", 10_000.0), (pulse, 13_000.0)])
  equal(frame.cues->Array.map(occurrence)->Set.fromArray->Set.size, 4)
  equal(frame.occurrences->Array.filter(item => item.definition.id == pulse)->Array.length, 1)
})
verify("exits before the body starts", () => {
  let early = start()->hit(1951.0, "EXIT")
  equal(state(early), Some(TimelineState.Exited))
  equal(early.occurrences->Array.some(item => item.definition.id == pulse), false)
  equal(early->tick(3000.0)->cues, [])
})
verify("gives phase transition priority over exit and cancels loop work with its parent", () => {
  let next = loop->String.replace(`id="EXIT"`, `id="NEXT"`)->startWith->hit(2000.0, "NEXT")
  let cancelled = start()->hit(2000.0, "EXIT")->hit(2500.0, "NEXT")
  equal(next.loops, [])
  equal(cues(next), ["two/main/next"])
  equal(cancelled->tick(3000.0)->cues, [])
})
verify("lets a parent sync move a due phase transition before opening another loop", () => {
  let corrected = parentSyncTimeline->read->initial->hit(0.0, "A1")->hit(2000.0, "A2")
  equal(corrected.phaseId, Some("one/opening"))
  equal(corrected.diagnostics, [])
  equal(tick(corrected, 2199.0).phaseId, Some("one/opening"))
  let next = tick(corrected, 2200.0)
  equal(next.phaseId, Some("one/next"))
  equal(due(next), [("one/next/next", 2200.0)])
  equal(next.diagnostics, [])
})
verify("corrects iteration and future origins without moving the phase or until window", () => {
  let corrected = start()->hit(2500.0, "PULSE")
  let next = tick(corrected, 7500.0)
  let exited = hit(next, 13_999.0, "EXIT")
  equal(cues(corrected), [pulse])
  equal(next.cues->Array.map(cue => cue.dueMs), [7500.0])
  equal(state(exited), Some(TimelineState.Exited))
  equal(
    exited.clocks->Array.find(item => item.id == "fight")->Option.map(clock => clock.originMs),
    Some(0.0),
  )
})
verify("reports a missed finite exit window once and continues prediction", () => {
  let missed = start()->tick(15_000.0)
  let stillRunning = hit(missed, 18_000.0, "EXIT")
  equal(errors(missed, TimelineState.Unresolved), 1)
  equal(state(stillRunning), Some(TimelineState.Running))
  equal(stillRunning.diagnostics, [])
  equal(cues(stillRunning), [pulse])
})
verify("does not shift running loop origins when its parent phase is corrected", () => {
  let body =
    loop ++ `
event "phase-anchor" 6 name="Phase anchor" { sync 6 "Ability" id="PHASE" before=3 after=0; }`
  let next = startWith(body)->hit(4000.0, "PHASE")->tick(8000.0)
  equal(next.cues->Array.filter(cue => cue.eventId == pulse)->Array.map(cue => cue.dueMs), [8000.0])
})
verify(
  "starts at the corrected iteration and skips missing predictions without guessing branch choices",
  () => {
    let body = `event "anchor" 12 name="Anchor" {
    sync 12 "Ability" id="JUMP" before=12 after=0
}
loop "cycle" start=2 every=5 {
    event "pulse" 0 name="Pulse"
    branch "order" open=1 close=2 {
        option "left" { when "Ability" id="LEFT"; }
        option "right" { when "Ability" id="RIGHT"; }
    }
}`
    let corrected = startWith(body)->hit(1000.0, "JUMP")
    equal(index(corrected), Some(2))
    equal(cues(corrected), ["one/main/anchor", pulse])
    equal(errors(corrected, TimelineState.SkippedCue), 2)
    equal(corrected.history->Array.map(item => item.optionId), [None, None])
  },
)
let ambiguousExit = [({id: "loop-exit", kind: TimelineState.Ambiguous}: TimelineState.diagnostic)]
verify("fails closed on simultaneous loop bodies and ambiguous exit watchers", () => {
  let body = `loop "one" start=2 every=5 { until "Ability" id="EXIT" at=1; }
loop "two" start=4 every=5 { until "Ability" id="EXIT" at=1; }`
  let ambiguous = startWith(body)->hit(1000.0, "EXIT")
  let conflict = startWith(body)->tick(4000.0)
  equal(ambiguous.diagnostics, ambiguousExit)
  equal(tick(ambiguous, 4000.0).loops, [])
  equal(conflict.loops, [])
  equal(conflict.timelineError->Option.map(error => error.kind), Some(TimelineState.StateViolation))
  equal(conflict.diagnostics->Array.map(item => item.kind), [TimelineState.Violation])
})
verify("cancels option-owned loops on merge", () => {
  let body = `branch "order" open=0 close=1 {
    option "left" { when "Ability" id="LEFT"; ${loop} }
    option "right" { when "Ability" id="RIGHT"; }
    merge { when "Ability" id="MERGE"; }
  }`
  let merged = startWith(body)->hit(0.0, "LEFT")->hit(3000.0, "MERGE")
  equal(merged.loops, [])
  equal(merged.cues, [])
  equal(merged->tick(8000.0)->cues, [])
})
verify("bounds replay work and rolls back an oversized advance", () => {
  let frame = startWith(`loop "fast" start=0 every=0.1 { event "pulse" 0 name="Pulse"; }`)
  rejects(() => tick(frame, 2_000_000.0), Message("10000 transitions"))
  equal(frame.atMs, 0.0)
  equal(index(frame), Some(0))
})
verify("does not choose between an exit and an unrelated branch control", () => {
  let body =
    loop ++ `
branch "order" open=1 close=4 {
    option "left" { when "Ability" id="EXIT"; }
    option "right" { when "Ability" id="RIGHT"; }
}`
  let frame = startWith(body)->hit(2500.0, "EXIT")
  equal(frame.loops, [])
  equal(frame.branches, [])
  equal(frame.diagnostics, ambiguousExit)
})
[(1049.0, 2049.0), (1051.0, 2051.0)]->Array.forEach(((atMs, nextAt)) =>
  verify(
    "starts an option's zero-offset loop at original precision " ++ Float.toString(atMs),
    () => {
      let body = `branch "order" open=0 close=3 {
      option "left" {
        when "Ability" id="LEFT"
        loop "zero" start=0 every=1 { event "pulse" 0 name="Pulse"; }
      }
      option "right" { when "Ability" id="RIGHT"; }
    }`
      let selected = startWith(body)->hit(atMs, "LEFT")
      let next = tick(selected, nextAt)
      let times = (frame: TimelineState.frame) =>
        frame.cues
        ->Array.filter(cue => cue.eventId == "one/main/order/left/loop/zero/pulse")
        ->Array.map(cue => cue.atMs)
      equal(times(selected), [atMs])
      equal(times(next), [nextAt])
      equal(selected.diagnostics, [])
    },
  )
)
verify("applies a same-timestamp parent sync before starting an option-owned zero loop", () => {
  let body = `event "anchor" 0 name="Anchor" {
    sync 0 "Ability" id="SYNC" before=0 after=3
}
branch "order" open=0 close=3 {
    option "left" {
        when "Ability" id="LEFT"
        event "zero" 0 name="Zero"
        loop "loop" start=0 every=1 { event "pulse" 0 name="Pulse"; }
    }
    option "right" { when "Ability" id="RIGHT"; }
}`
  let selected = startWith(body)->hits(1051.0, ["LEFT", "SYNC"])
  let next = tick(selected, 2151.0)
  equal(selected.cues, [])
  equal(cues(next), ["one/main/order/left/zero", "one/main/order/left/loop/loop/pulse"])
  equal(next.cues->Array.map(cue => cue.atMs), [2102.0, 2102.0])
})
