open TimelineScenario

let model = (entry, ~sync=`sync 5 "Ability" id="ANCHOR"`) =>
  read(
    `timeline 2 "Phase sync" {
    start "Ability" id="START"
    wipe "Ability" id="WIPE"
    phase first { step main { enter "Ability" id="START"; }; }
    phase second { step main { enter "Ability" id="SECOND" from="first/main"; }; }
    phase next { step main {
      ${entry}
      ${sync}
      event hit 10 name="Hit"
    }; }
  }`,
  )
let entry = `enter "Ability" id="NEXT" { from "first/main" "second/main"; }`
let start = () => begin(model(entry))
let next = Some("next/main")
let delay = frame => upcoming(frame, 10)->fromFirst
let invalidList = Pattern(
  /Too small|Duplicate phase|Unknown phase|Only enter supports a from list|Specify one from property or list/,
)

[
  "from",
  `from "first/main" "first/main"`,
  `from "missing/main"`,
  `from "first/main" { field "id" "X"; }`,
  `from "first/main"; from "second/main"`,
]->Array.forEach(list =>
  Vitest.verify("rejects invalid entry lists: " ++ list, () =>
    rejects(() => model(`enter "Ability" id="NEXT" { ${list}; }`), invalidList)
  )
)
Vitest.verify("rejects a from property combined with a from list", () =>
  rejects(
    () => model(`enter "Ability" id="NEXT" from="first/main" { from "first/main"; }`),
    Message("Specify one from property or list"),
  )
)
Vitest.verify("applies a guarded checkpoint offset only from the listed step", () => {
  let initial = initial(model(`enter "Ability" id="NEXT" resume-at=7 { from "first/main"; }`))
  equal(hit(initial, 0.0, "NEXT").running, false)
  let starting = hit(initial, 1000.0, "START")
  let other = starting->hit(1500.0, "SECOND")->hit(2000.0, "NEXT")
  equal(other.phaseId, Some("second/main"))
  let resumed = hit(starting, 2000.0, "NEXT")
  equal(resumed.phaseId, next)
  equal(upcoming(resumed, 10)->remaining("next/main/hit"), Some(3000.0))
})
[false, true]->Array.forEach(second =>
  Vitest.verify("enters from either listed phase (second=" ++ Bool.toString(second) ++ ")", () => {
    let frame = second ? start()->hit(1000.0, "SECOND") : start()
    let entered = hit(frame, 2000.0, "NEXT")
    equal(entered.phaseId, next)
    equal(entered.diagnostics, [])
    equal(hit(entered, 3000.0, "NEXT").clocks, entered.clocks)
  })
)
Vitest.verify("collects direct sync subscriptions without event definitions or cue targets", () => {
  let document = model(entry)
  equal(TimelinePlan.definitions(document)->Array.map(event => event.id), ["next/main/hit"])
  let signals = TimelinePlan.signals(document)
  equal(
    signals->Array.some(signal =>
      matchValues(signal, "id")->Option.flatMap(Array.get(_, 0)) == Some("ANCHOR")
    ),
    true,
  )
  let binding = EncounterCompiler.unknown({
    "id": "invalid",
    "beforeMs": 0,
    "on": {"kind": "timelineCue", "eventId": "ANCHOR"},
  })
  rejects(() => TimelinePlan.readBindings(document, [binding]), Message("Unknown timeline event"))
})
Vitest.verify("keeps listening within the window, corrects the phase, and clears on wipe", () => {
  let corrected = start()->hit(1000.0, "NEXT")->hit(6500.0, "ANCHOR")
  let repeated = hit(corrected, 6700.0, "ANCHOR")
  equal(delay(corrected), Some(5000.0))
  equal(delay(repeated), Some(5000.0))
  equal(repeated.cues, [])
  equal(repeated->tick(11700.0)->cues, ["next/main/hit"])
  let wiped = hit(repeated, 7000.0, "WIPE")
  equal(wiped.scopes, [])
  equal(hit(wiped, 7100.0, "ANCHOR").running, false)
})
[false, true]->Array.forEach(phaseFirst =>
  Vitest.verify(
    "uses declaration order for mixed sync ties (phase first=" ++ Bool.toString(phaseFirst) ++ ")",
    () => {
      let direct = `sync 5 "Ability" id="ANCHOR" before=3 after=2`
      let before = phaseFirst ? direct : ""
      let after = phaseFirst ? "" : direct
      let document = read(
        `timeline 2 "Tie" {
      start "Ability" id="START"
      phase first { step main {
        enter "Ability" id="START"
        ${before}
        event event-first 10 name="Hit" {
          sync 4 "Ability" id="ANCHOR" before=2 after=3
        }
        ${after}
      }; }
    }`,
      )
      let frame = begin(document)->hit(5000.0, "ANCHOR")
      equal(delay(frame), Some(phaseFirst ? 5000.0 : 6000.0))
      equal(frame.diagnostics, [])
    },
  )
)
Vitest.verify("ignores a direct sync outside its window", () => {
  let frame = start()->hit(1000.0, "NEXT")->hit(9000.0, "ANCHOR")
  equal(delay(frame), Some(2000.0))
})
[(2499.0, 7501.0), (2500.0, 5000.0), (7499.0, 5000.0), (7500.0, 2500.0)]->Array.forEach(((
  atMs,
  remainingMs,
)) =>
  Vitest.verify(
    "uses a closed lower and open upper sync window at " ++ Float.toString(atMs),
    () => {
      let frame = start()->hit(0.0, "NEXT")->hit(atMs, "ANCHOR")
      equal(delay(frame), Some(remainingMs))
    },
  )
)
Vitest.verify("removes phase anchors on a transition", () => {
  let document = read(`timeline 2 "Closure" {
    start "Ability" id="START"
    phase first { step main {
      enter "Ability" id="START"
      sync 5 "Ability" id="ANCHOR"
    }; }
    phase next { step main {
      enter "Ability" id="NEXT" from="first/main"
      event hit 10 name="Hit"
    }; }
  }`)
  let entered = begin(document)->hit(1000.0, "NEXT")
  let observed = hit(entered, 5500.0, "ANCHOR")
  equal(observed.clocks, entered.clocks)
  equal(observed.diagnostics, [])
  equal(delay(observed), Some(5500.0))
})
