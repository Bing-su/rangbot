open TimelineScenario

let source = `timeline 2 "Choice" {
    start Pull
    wipe Wipe
    phase fight {
        step opening {
            enter Pull
            choice dodge at=5 {
                shared {
                    event common 3 name=Common
                }
                option left {
                    when Left
                    event attack 4 name=Left
                }
                option right {
                    when Right
                    event attack 4 name=Right
                }
                join "fight/end" after=6 {
                    when Join
                }
            }
        }
        step end {
            event hit 1 name=End
        }
    }
}
`

@module("$project/tests/fixtures/timeline-contract/direct-syncs.kdl?raw")
external directSyncs: string = "default"

let begin = document => initial(document)->observe(0.0, "Pull")
let status = frame =>
  TimelineStatus.projectStatus(frame, false)->Option.map(status => status.signals)
let shared = "fight/opening/dodge/shared/common"
let verify = Vitest.verify

verify("keeps boundary candidates ahead of a simultaneous join", () => {
  let document =
    source->String.replaceAll("attack 4", "attack 6")->String.replace("hit 1", "hit 0")->read
  let rows = document->begin->TimelineDisplay.timelineDisplay
  equal(
    rows->Array.map(row =>
      switch row {
      | TimelineDisplay.EventRow({name}) => name
      | _ => TimelineDisplay.kind(row)
      }
    ),
    ["Common", "choice", "merge", "End"],
  )
})
verify("shares option and merge anchor corrections with the parent clock", () => {
  let frame =
    directSyncs->read->begin->observe(500.0, "Left")->observe(1800.0, "Adjust")->tick(2800.0)
  equal(cues(frame), ["fight/main/pick/left/hit"])
  let merged = frame->observe(4000.0, "Merge")->observe(5200.0, "MergeAdjust")->tick(6200.0)
  equal(cues(merged), ["fight/main/pick/merge/hit"])
})
verify("synchronizes the fight with a direct root anchor", () => {
  let document = read(`timeline 2 "Root" {
    start Pull
    sync 2 Anchor before=1 after=1
    event hit 4 name=Hit
  }`)
  let frame = begin(document)->observe(1500.0, "Anchor")
  equal(frame.clocks->Array.get(0)->Option.map(clock => clock.originMs), Some(-500.0))
  partial(
    project(frame, 3000.0, 1).rows->Array.get(0),
    {
      "eventId": "hit",
      "remainingMs": 2000,
      "originBasis": "observed",
    },
  )
})
verify("keeps shared identity on nominal and selected routes and rejects early shared cues", () => {
  let document = read(source)
  let frame = begin(document)
  equal(frame->tick(8000.0)->cues->Array.includes(shared), true)
  equal(frame->observe(5100.0, "Left")->tick(8100.0)->cues->Array.includes(shared), true)
  let binding = (id, beforeMs, eventId) =>
    EncounterCompiler.unknown({
      "id": id,
      "beforeMs": beforeMs,
      "on": {"kind": "timelineCue", "eventId": eventId},
    })
  rejects(
    () =>
      TimelineRuntime.create(
        document,
        Some([binding("preview", 0, "fight/opening/dodge/preview/attack")]),
        None,
      ),
    Message("Unknown timeline event"),
  )
  rejects(
    () => TimelineRuntime.create(document, Some([binding("early", 1000, shared)]), None),
    Message("Shared cue precedes"),
  )
})
verify("preserves the authored event line through choice expansion", () => {
  let document = read(source)
  let shared =
    phases(document)->Array.flatMap(phase => phase.events)->Array.filter(event => event.shared)
  equal(shared->Array.length, 3)
  equal(shared->Array.map(event => event.id)->Set.fromArray->Set.size, 1)
  let lines = source->String.split("\n")
  shared->Array.forEach(event =>
    equal(
      lines
      ->Array.get(event.sourceLine - 1)
      ->Option.mapOr(false, line => line->String.includes("event common")),
      true,
    )
  )
  let rows =
    TimelineInspection.inspect(Text(source)).rows->Array.filter(row =>
      row.id->String.endsWith("/shared/common")
    )
  equal(rows->Array.length, 3)
  equal(rows->Array.map(row => row.key)->Set.fromArray->Set.size, 3)
  equal(rows->Array.map(row => row.owner)->Set.fromArray->Set.size, 3)
})
verify("suspends only the timeline until reset after ambiguous control", () => {
  let document = read(`timeline 2 "Ambiguous" {
    start Pull
    wipe Wipe
    phase fight {
      step one { enter Pull; event first 1 name=First; }
      step two { enter Collision from="fight/one"; }
      step three { enter Collision from="fight/one"; }
    }
  }`)
  let stopped = begin(document)->observe(500.0, "Collision")
  equal(stopped.timelineError->Option.map(error => error.kind), Some(TimelineState.AmbiguousState))
  equal(stopped.scopes->Array.length, 1)
  equal(stopped.occurrences, [])
  equal(stopped->observe(1000.0, "Pull")->cues, [])
  let resumed = stopped->observe(1000.0, "Wipe")->observe(1500.0, "Pull")
  equal(resumed.timelineError, None)
})
verify("rejects v1 and phase bodies that still own clocks", () => {
  rejects(() => read(`timeline 1 "Old" {}`), Message("version 2"))
  rejects(
    () => read(`timeline 2 "Old" { phase fight { enter Pull; }; }`),
    Message("phase contains only steps"),
  )
})
verify("projects every finite loop iteration without advancing execution", () => {
  let document = read(`timeline 2 "Projection" {
    start Pull
    phase fight { step main {
      enter Pull
      loop hits start=0 every=2 count=3 { event hit 0.5 name=Hit; }
    }; }
  }`)
  let frame = begin(document)
  let before = json(frame)
  let projection = project(frame, 5000.0, 10)
  equal(projection.rows->Array.map(row => row.remainingMs), [500.0, 2500.0, 4500.0])
  equal(projection.truncated, false)
  equal(project(frame, 5000.0, 2).reason, Some(TimelineUpcoming.MaxRows))
  equal(project(frame, 5000.0, 0).rows, [])
  equal(json(frame), before)
  equal(
    frame->tick(5000.0)->cues,
    ["fight/main/loop/hits/hit", "fight/main/loop/hits/hit", "fight/main/loop/hits/hit"],
  )
})
verify("uses direct loop syncs to correct this and future iteration origins", () => {
  let loopSource = `timeline 2 "Loop" {
    start Pull
    phase fight { step main {
      enter Pull
      loop hits start=0 every=2 count=3 {
        sync 0.5 Anchor
        event hit 1.5 name=Hit
      }
    }; }
  }`
  let frame = loopSource->read->begin->observe(1000.0, "Anchor")
  equal(
    project(frame, 5500.0, 10).rows->Array.map(row => row.remainingMs),
    [1000.0, 3000.0, 5000.0],
  )
  rejects(
    () => loopSource->String.replace("sync 0.5", "sync 2")->read,
    Message("iteration boundary"),
  )
})
verify("traces timed transitions at their logical deadlines under sparse ticks", () => {
  let document = read(`timeline 2 "Trace" {
    start Pull
    phase fight {
      step first { enter Pull; }
      step second { after 2 from="fight/first"; event hit 1 name=Hit; }
    }
  }`)
  let frame = TimelineRuntime.create(document, Some([]), Some({trace: true}))->observe(0.0, "Pull")
  let input = TimelineExecution.Advance({atMs: 5000.0, sequence: Some(7.0), signals: []})
  let next = TimelineRuntime.step(frame, EncounterCompiler.unknown(input), None)
  equal(
    next.trace->Array.some(entry =>
      entry.kind == TimelineState.Transition &&
      entry.id == "fight/second" &&
      entry.atMs == 2000.0 &&
      entry.inputSequence == Some(7.0)
    ),
    true,
  )
  equal(frame.trace->Array.length, 1)
})
verify("reports the selected name and actual join without assuming every arrival is a join", () => {
  let initial =
    source
    ->String.replace("option left {", `option left name="West" {`)
    ->String.replace("step end {", "step end {\n enter Recover")
    ->read
    ->initial
  let start = observe(initial, 0.0, "Pull")
  let chosen = observe(start, 5000.0, "Left")
  partial(status(chosen), [{"kind": "selected", "name": "West", "number": 1}])
  let merged = [TimelineStatus.MergedChoice({id: "fight/opening/dodge"})]
  equal(chosen->tick(11000.0)->status, Some(merged))
  equal(start->tick(11000.0)->status, Some(merged))
  equal(chosen->observe(10000.0, "Join")->status, Some(merged))
  let direct = observations(initial, 0.0, ["Pull", "Recover"])
  equal(direct.phaseId, Some("fight/end"))
  equal(status(direct), Some([]))
})
verify("uses the latest option window even when a bounded forecast omits candidates", () => {
  let frame =
    source->String.replace("when Left", "when Left before=1 after=1")->read->begin->tick(6500.0)
  equal(project(frame, 10000.0, 0).truncated, true)
  equal(status(frame), Some([]))
  equal(
    frame->tick(7500.0)->status,
    Some([TimelineStatus.UnresolvedChoice({id: "fight/opening/dodge"})]),
  )
})
