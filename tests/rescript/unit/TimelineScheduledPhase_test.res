open TimelineScenario

let source = `timeline 2 "Scheduled phase fallback" {
    start "Ability" id="START"
    wipe "Ability" id="WIPE"
    phase one {
        step main {
            enter "Ability" id="START"
            event one-before 1 name="Before"
            event one-deadline 2 name="Cancelled at transition"
            event one-sync 3 name="Clock" visible=#false {
                sync 3 "Ability" id="SYNC" before=10 after=10
            }
        }
    }
    phase two {
        step main {
            enter "Ability" id="NEXT" from="one/main"
            after 2 from="one/main"
            event two-zero 0 name="Transition"
            event two-next 1 name="Next"
            event two-deadline 2 name="Last attack"
            event two-after 2.1 name="After transition"
        }
    }
    phase three {
        step main {
            after 2 from="two/main"
            event three-zero 0 name="Third"
        }
    }
}
`

let started = () => source->read->begin
let timedSource =
  source->String.replace(
    `id="NEXT" from="one/main"`,
    `id="NEXT" from="one/main" at=2 before=1 after=1`,
  )
let timedStart = () => timedSource->read->begin
let next = "two/main/two-next"
let zero = "two/main/two-zero"
let third = Some("three/main")
let second = Some("two/main")
let nextDelay = frame => upcoming(frame, 10)->remaining(next)
let nextDue = frame => cue(frame, next)->Option.map(cue => cue.dueMs)

Vitest.verify(
  "transitions at logical deadlines on sparse ticks and cancels equal-time old work",
  () => {
    let frame = started()->tick(5000.0)
    equal(frame.phaseId, third)
    equal(
      due(frame),
      [
        ("one/main/one-before", 1000.0),
        (zero, 2000.0),
        (next, 3000.0),
        ("three/main/three-zero", 4000.0),
      ],
    )
    equal(frame.diagnostics, [])
  },
)
[1500.0, 2000.0]->Array.forEach(atMs =>
  Vitest.verify(
    "lets an observed transition at " ++
    Float.toString(atMs) ++ " ms win over its timer without entering twice",
    () => {
      let frame = started()->hit(atMs, "NEXT")
      equal(frame.phaseId, second)
      equal(cues(frame)->Array.filter(id => id == zero)->Array.length, 1)
      equal(tick(frame, atMs +. 2000.0).phaseId, third)
      equal(frame.diagnostics, [])
    },
  )
)
Vitest.verify(
  "uses a corrected phase clock and skips crossed work when a sync passes the deadline",
  () => {
    let frame = started()->hit(500.0, "SYNC")
    equal(frame.phaseId, second)
    equal(cues(frame)->Array.includes(next), true)
    equal(cues(frame)->Array.includes(zero), false)
    equal(clockOrigin(frame), Some(-500.0))
  },
)
Vitest.verify("cancels scheduled transitions on wipe and rearms only on a new start", () => {
  let wiped = started()->hit(2000.0, "WIPE")
  equal(tick(wiped, 5000.0).phaseId, None)
  let restarted = wiped->hit(6000.0, "START")->tick(8000.0)
  equal(restarted.phaseId, second)
})
Vitest.verify(
  "previews boundary rows in current and scheduled steps without executing them",
  () => {
    let frame = started()
    equal(
      upcoming(frame, 10)->projection,
      [
        ("one/main/one-before", 1000.0),
        ("one/main/one-deadline", 2000.0),
        (zero, 2000.0),
        (next, 3000.0),
        ("two/main/two-deadline", 4000.0),
        ("three/main/three-zero", 4000.0),
      ],
    )
    equal(events(frame)->Array.length, 6)
    equal(frame.phaseId, Some("one/main"))
    equal(frame.cues, [])
  },
)
Vitest.verify(
  "accepts one late transition observation within the inherited window without replaying cues",
  () => {
    let corrected = timedStart()->tick(2000.0)->hit(2500.0, "NEXT")
    equal(corrected.phaseId, second)
    equal(corrected.cues, [])
    equal(nextDelay(corrected), Some(1000.0))
    equal(corrected->hit(2700.0, "NEXT")->nextDelay, Some(800.0))
  },
)
[3000.0, 3100.0]->Array.forEach(atMs =>
  Vitest.verify(
    "ignores late observations at or beyond the inherited window end " ++ Float.toString(atMs),
    () => {
      let frame = timedStart()->hit(atMs, "NEXT")
      equal(cues(frame)->Array.includes(next), true)
      equal(tick(frame, 4000.0).phaseId, third)
    },
  )
)
[(2200.0, 3500.0), (2300.0, 3100.0)]->Array.forEach(((alignAt, dueMs)) =>
  Vitest.verify(
    "preserves the late entry window only if a sync at " ++
    Float.toString(alignAt) ++ " leaves the origin unchanged",
    () => {
      let model =
        timedSource
        ->String.replace(
          "event two-next",
          "sync 0.2 Ability id=ALIGN before=0 after=0.2\n            event two-next",
        )
        ->read
      let output =
        begin(model)->hit(alignAt, "ALIGN")->hit(2500.0, "NEXT")->hit(2700.0, "NEXT")->tick(3600.0)
      equal(nextDue(output), Some(dueMs))
    },
  )
)
Vitest.verify(
  "preserves late correction when a same-signal ordinary sync wins without moving the clock",
  () => {
    let model =
      timedSource
      ->String.replace(
        "event two-next",
        "sync 0.3 Ability id=NEXT before=0 after=0.1\n            event two-next",
      )
      ->read
    let output = begin(model)->hit(2300.0, "NEXT")->hit(2500.0, "NEXT")->tick(3600.0)
    equal(nextDue(output), Some(3500.0))
  },
)
Vitest.verify("does not inherit a correction window after an observed early transition", () =>
  equal(timedStart()->hit(1500.0, "NEXT")->hit(2000.0, "NEXT")->nextDelay, Some(500.0))
)
[
  (`after 0 from="one/main"`, "Phase delay must be positive"),
  (`after 1 from="missing/main"`, "Unknown phase: missing"),
  (`after 0 from="next/main"`, "Phase delay must be positive"),
  (
    `after 1 from="one/main"
    after 2 from="one/main"`,
    "Duplicate timed transition from phase: one",
  ),
]->Array.forEach(((extra, reason)) =>
  Vitest.verify("rejects invalid scheduled transitions " ++ extra, () =>
    rejects(
      () =>
        read(
          `timeline 2 "Invalid" {
      phase one { step main { enter "Ability" id="START"; }; }
      phase next { step main {
        ${extra}
      }; }
    }`,
        ),
      Message(reason),
    )
  )
)
