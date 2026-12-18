open TimelineScenario
module Example = TimelineAuthoringExample

let document = read(Example.source)
let target = eventId => {"kind": "timelineCue", "eventId": eventId}
let binding = (id, beforeMs, eventId) =>
  EncounterCompiler.unknown({
    "id": id,
    "beforeMs": beforeMs,
    "on": target(eventId),
  })
let using = (document, bindings) => TimelineRuntime.create(document, Some(bindings), None)
let scheduling =
  Example.bindings->Array.map(rule =>
    binding(rule.id, rule.on.beforeMs->Option.getOr(0.0), rule.on.eventId)
  )
let start = () => using(document, scheduling)->hit(0.0, "A000")
let boundIds = (frame: TimelineState.frame) => frame.cues->Array.map(cue => cue.bindingId)
let occurrence = (cue: TimelineState.cue) => cue.occurrenceId
let verify = Vitest.verify

verify("restores future rows after a backward correction without repeating their cues", () => {
  let source = read(`timeline 2 "Late correction" {
    start Ability id="START"
    sync 0 Ability id="SYNC" before=0 after=10
    event hit 1 name="Hit"
  }`)
  let elapsed = using(source, [binding("warn", 500.0, "hit")])->hit(0.0, "START")->tick(5000.0)
  let corrected = hit(elapsed, 5500.0, "SYNC")
  equal(boundIds(elapsed), [Some("warn"), None])
  partial(upcoming(corrected, 10), [{"eventId": "hit", "remainingMs": 1000}])
  equal(corrected.cues, [])
  equal(corrected->tick(6500.0)->cues, [])
})
verify("executes the published lead points with stable binding and occurrence ownership", () => {
  let warning = start()->tick(5000.0)
  let roar = hit(warning, 8000.0, "A001")
  partial(
    warning.cues,
    [
      {
        "atMs": 5000,
        "beforeMs": 3000,
        "bindingId": "opening-roar-warning",
        "dueMs": 5000,
        "eventDueMs": 8000,
        "eventId": "opening/main/opening-roar",
      },
    ],
  )
  equal(roar.cues->Array.length, 1)
  equal(firstCue(roar)->Option.map(occurrence), firstCue(warning)->Option.map(occurrence))
  equal(firstCue(roar)->Option.flatMap(cue => cue.bindingId), None)
})
verify("emits a hidden-event binding without displaying a row", () => {
  let frame = start()->tick(12_000.0)
  equal(cues(frame)->Array.filter(id => id == "opening/main/opening-anchor")->Array.length, 2)
  equal(upcoming(frame, 50)->remaining("opening/main/opening-anchor"), None)
})
verify("rearms bindings by loop occurrence and preserves root work across phase changes", () => {
  let loop = start()->hit(18_000.0, "B001")->hit(30_000.0, "C000")->tick(49_000.0)
  let pulses = loop.cues->Array.filter(cue => cue.bindingId == Some("pulse-warning"))
  equal(pulses->Array.map(cue => cue.dueMs), [36_000.0, 48_000.0])
  equal(
    pulses->Array.get(0)->Option.map(occurrence) != pulses->Array.get(1)->Option.map(occurrence),
    true,
  )
  equal(cues(loop)->Array.includes("fight-checkpoint"), true)
})
verify(
  "keeps corrections from repeating a warning and skips only crossed pending lead points",
  () => {
    let source = read(`timeline 2 "Corrections" {
    start "Ability" id="START"
    event "hit" 4 name="Hit" { sync 4 "Ability" id="SYNC" before=4 after=4; }
  }`)
    let jumped =
      using(source, [binding("warn", 1000.0, "hit")])->hit(0.0, "START")->hit(2000.0, "SYNC")
    let backward = hit(jumped, 3000.0, "SYNC")
    equal(boundIds(jumped), [None])
    equal(
      jumped.diagnostics->Array.filter(item => item.kind == TimelineState.SkippedCue)->Array.length,
      1,
    )
    equal(backward->tick(5000.0)->cues, [])
  },
)
verify("cancels bindings at phase closure before equal-time delivery", () => {
  let source = read(`timeline 2 "Cancellation" {
    start "Ability" id="START"
    phase one { step main {
      enter "Ability" id="START"
      event hit 4 name="Hit"
    }; }
    phase two { step main { enter "Ability" id="NEXT"; }; }
  }`)
  let frame =
    using(source, [binding("warn", 1000.0, "one/main/hit")])->hit(0.0, "START")->hit(3000.0, "NEXT")
  equal(frame.cues, [])
  equal(frame.cancelledScopes->Array.length, 1)
})
verify("checks inactive options and rejects unknown, duplicated and impossible bindings", () => {
  let right = "opening/main/cleave-order/right-first/right-cleave"
  let warn = binding("warning", 1000.0, right)
  rejects(() => using(document, [warn, warn]), Message("Duplicate"))
  rejects(() => using(document, [binding("warning", 1000.0, "missing")]), Message("Unknown"))
  rejects(() => using(document, [binding("warning", 4000.0, right)]), Message("precedes scope"))
  rejects(() => using(document, [binding("warning", 1000.0, [])]), Message("Invalid input"))
  rejects(
    () => using(document, [binding("warning", -1.0, right)]),
    Message("Too small: expected number to be >=0"),
  )
  let excess = EncounterCompiler.unknown({
    "id": "warning",
    "beforeMs": 1000,
    "on": target(right),
    "alert": dict{},
  })
  rejects(() => using(document, [excess]), Pattern(/Unrecognized key:.*alert/))
})
verify("preserves displayed duration without allowing presentation to advance execution", () => {
  let frame = start()->tick(8500.0)
  let before = json(frame)
  let roar = upcoming(frame, 10)->Array.find(row => row.eventId == "opening/main/opening-roar")
  partial(roar, {"active": true, "progress": 0.5, "remainingMs": 500})
  equal(json(frame), before)
  equal(upcoming(frame, 0), [])
  rejects(() => upcoming(frame, -1), Message("Too small: expected number to be >=0"))
})
verify("walks every definition including option-owned loops and later phases", () => {
  let source = read(`timeline 2 "Nested definitions" {
    phase one { step main {
      enter "Ability" id="START"
      branch branch open=0 close=1 {
        option left {
          when "Ability" id="LEFT"
          loop loop start=0 every=5 {
            until "Ability" id="EXIT" at=1
            event body 1 name="Body"
          }
        }
        option right {
          when "Ability" id="RIGHT"
          event alternative 1 name="Alternative"
        }
        merge {
          when "Ability" id="MERGE"
          event merge 1 name="Merge"
        }
      }
    }; }
    phase next { step main {
      enter "Ability" id="EXIT" from="one/main"
      event exit 1 name="Exit"
    }; }
  }`)
  equal(
    TimelinePlan.definitions(source)->Array.map(event => event.id),
    [
      "one/main/branch/left/loop/loop/body",
      "one/main/branch/right/alternative",
      "one/main/branch/merge/merge",
      "next/main/exit",
    ],
  )
})
