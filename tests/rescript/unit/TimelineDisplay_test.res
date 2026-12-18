open TimelineScenario

let document = read(`timeline 2 "Display" {
    start "Ability" id="START"
    phase internal_phase {
        step main {
            enter "Ability" id="START"
            event common 20 name="Shared"
            branch internal_branch open=1 close=3 {
                option internal_left {
                    when "Ability" id="LEFT"
                    event left 1 name="Spread" icon="mechanic.spread"
                }
                option internal_right {
                    when "Ability" id="RIGHT"
                    event right 2 name="Stack" icon="mechanic.stack"
                    event hidden 3 name="Hidden" visible=#false
                }
                merge {
                    when "Ability" id="MERGE" at=5 before=1 after=2
                    event merged 1 name="Merged"
                }
            }
        }
    }
    phase internal_loop {
        step main {
            enter "Ability" id="LOOP"
            loop cycle start=0 every=5 count=3 {
                event pulse 1 name="Pulse" icon="mechanic.raidwide"
            }
        }
    }
}
`)

@get external id: TimelineDisplay.displayRow => string = "id"
let display = TimelineDisplay.timelineDisplay
let start = () => begin(document)
let loops = frame => display(frame)->Array.filter(row => TimelineDisplay.kind(row) == "loop")
let completed = frame =>
  TimelineStatus.projectStatus(frame, true)->Option.map(status => status.completed)
let eventIds = frame =>
  events(frame)->Array.filterMap(row =>
    switch row {
    | TimelineDisplay.EventRow({eventId}) => Some(eventId)
    | _ => None
    }
  )
let includes = (frame, eventId, name, remainingMs) =>
  equal(
    display(frame)->Array.some(row =>
      switch row {
      | TimelineDisplay.EventRow(event) =>
        event.eventId == eventId && event.name == name && event.remainingMs == remainingMs
      | _ => false
      }
    ),
    true,
  )
let common = "internal_phase/main/common"
let left = "internal_phase/main/internal_branch/internal_left/left"
let right = "internal_phase/main/internal_branch/internal_right/right"
let merged = "internal_phase/main/internal_branch/merge/merged"
let verify = Vitest.verify

verify("keeps scheduled repeats distinct from previous runs of the same step", () => {
  let repeated = read(`timeline 2 "Repeats" {
    start Ability id=START
    phase fight { step cycle {
      enter Ability id=START
      after 10 from="fight/cycle"
      loop cycle start=0 every=3 count=2 { event hit 1 name=Hit; }
    }; }
  }`)
  let last = begin(repeated)->tick(3500.0)
  let markers = loops(last)
  partial(markers->Array.get(0), {"iteration": 2, "totalIterations": 2, "loopPreview": false})
  partial(markers->Array.get(1), {"iteration": 1, "totalIterations": 2, "loopPreview": true})
  equal(markers->Array.get(1)->Option.map(id) != markers->Array.get(2)->Option.map(id), true)
  let next = last->tick(7000.0)->display
  equal(next->Array.get(0), markers->Array.get(1))
  partial(next->Array.get(1), {"kind": "event", "remainingMs": 4000})
})
verify("preserves only finished, delivered mechanics at the phase deadline", () => {
  let document = read(`timeline 2 "Phases" {
    start Ability id=START
    phase fight {
      step first {
        enter Ability id=START
        event hit 1 duration=1 name=Hit
        event interrupted 1 duration=2 name=Interrupted
        event cancelled 2 name=Cancelled
      }
      step second { after 2 from="fight/first"; event next 5 name=Next; }
    }
  }`)
  let closed = begin(document)->tick(2001.0)
  partial(completed(closed), [{"name": "Hit", "age": 1}])
  partial(closed->tick(3999.0)->completed, [{"age": 1999}])
  equal(closed->tick(4000.0)->completed, Some([]))
  equal(closed->reset(2050.0)->hit(2100.0, "START")->completed, Some([]))
})
verify(
  "reuses document definitions without sharing labels between documents or freezing frame times",
  () => {
    let frame = start()
    includes(frame, common, "Shared", 20000.0)
    let other = read(`timeline 2 "Other" {
    start "Ability" id="START"
    phase other { step main {
      enter "Ability" id="START"
      event common 5 name="Different"
    }; }
  }`)
    includes(begin(other), "other/main/common", "Different", 5000.0)
    includes(tick(frame, 1000.0), common, "Shared", 19000.0)
  },
)
verify("projects alternatives and merge offsets without executing or mutating them", () => {
  let frame = start()
  let before = json(frame)
  let rows = display(frame)
  let choice = rows->Array.findMap(row =>
    switch row {
    | TimelineDisplay.ChoiceRow({options}) => Some(options->Array.map(item => item.actions))
    | _ => None
    }
  )
  partial(
    choice,
    [
      [
        EncounterCompiler.unknown({
          "eventId": left,
          "relative": true,
          "remainingMs": 1000,
          "icon": "mechanic.spread",
        }),
      ],
      [EncounterCompiler.unknown({"eventId": right, "relative": true, "remainingMs": 2000})],
    ],
  )
  partial(
    events(frame),
    [
      {"eventId": merged, "relative": true, "remainingMs": 1000},
      {"eventId": common, "relative": false, "remainingMs": 20000},
    ],
  )
  equal(
    rows->Array.map(TimelineDisplay.kind)->Array.filter(kind => kind != "event"),
    ["choice", "merge"],
  )
  equal(upcoming(frame, 20)->Array.map(row => row.eventId), [common])
  equal(json(frame), before)
})
verify("hides discarded alternatives and replaces merge offsets with observed countdowns", () => {
  let selected = start()->hit(1000.0, "LEFT")
  let executed = hit(selected, 5000.0, "MERGE")
  equal(choices(selected), [])
  equal(eventIds(selected), [left, merged, common])
  partial(
    display(executed),
    [
      EncounterCompiler.unknown({"kind": "merge", "relative": false}),
      EncounterCompiler.unknown({
        "kind": "event",
        "eventId": merged,
        "relative": false,
        "remainingMs": 1000,
      }),
      EncounterCompiler.unknown({"kind": "event", "eventId": common}),
    ],
  )
})
verify("shows only the current iteration number and retains runtime occurrence identities", () => {
  let second = start()->hit(1000.0, "LOOP")->tick(6500.0)
  partial(loops(second), [{"iteration": 2}])
  equal(events(second)->Array.map(id), upcoming(second, 20)->Array.map(row => row.occurrenceId))
  equal(document->initial->display, [])
})
let branchStatus = (frame: TimelineState.frame) =>
  frame.branches->Array.get(0)->Option.map(branch => branch.status)
verify("does not offer choices after their selection window has closed", () => {
  let closed = start()->tick(3000.0)
  equal(branchStatus(closed), Some(BranchWindow.Unresolved))
  equal(choices(closed), [])
  equal(eventIds(closed), [merged, common])
})
verify("hides an expired merge preview without changing branch execution history", () => {
  let closed = start()->tick(7000.0)
  let before = json(closed)
  equal(eventIds(closed), [common])
  equal(json(closed), before)
  equal(branchStatus(closed), Some(BranchWindow.Unresolved))
})
verify("keeps the loop iteration visible when the loop body contains only a branch", () => {
  let document = read(`timeline 2 "Branch loop" {
    start "Ability" id="START"
    phase phase { step main {
      enter "Ability" id="START"
      loop cycle start=0 every=5 count=3 {
        branch route open=0 close=2 {
          option left {
            when "Ability" id="LEFT"
            event left 1 name="Left"
          }
          option right {
            when "Ability" id="RIGHT"
            event right 1 name="Right"
          }
        }
      }
    }; }
  }`)
  let first = begin(document)
  let second = tick(first, 5000.0)
  partial(loops(first), [{"iteration": 1}])
  partial(loops(second), [{"iteration": 2}])
})
