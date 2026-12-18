open TimelineScenario
module Codec = TimelineRecordingCodec

@module("$project/tests/fixtures/timeline-contract/branch-join.kdl?raw")
external joinedSource: string = "default"
@module("$project/tests/fixtures/timeline-contract/flow-sequence.json")
external flow: Codec.recording = "default"
@module("$project/tests/fixtures/timeline-contract/flow-sequence.kdl?raw")
external source: string = "default"
@module("$project/tests/fixtures/timeline-contract/shared-body.kdl?raw")
external sharedSource: string = "default"

external raw: Codec.recording => Codec.input = "%identity"
let run = (document, recording) =>
  TimelineRecording.replayTimelineRecording(document, raw(recording), None)
let times = (result: TimelineRecording.replay) =>
  result.events->Array.map(event => (event.eventId, event.atMs))
let observed = [
  ("fight/opening/choice/left/left-hit", 6200.0),
  ("fight/continuation/joined", 9500.0),
  ("recovery/main/recovered", 11000.0),
]
let verify = Vitest.verify

verify("rejects duplicate from-phase properties before expanding the guard", () => rejects(() =>
    read(`timeline 2 "Duplicate group guard" {
      start Start
      phase first { step main { enter Start; } }
      phase second { step main { enter Move from="first/main"; } }
      phase target { step main {
        enter Recover from-phase=first from-phase=second resume-at=1
        event checkpoint 1 name=Checkpoint
      } }
    }`)
  , Message("Duplicate property")))

verify("scopes shared events to the selected option while preserving literal external IDs", () => {
  let document = read(sharedSource)
  equal(
    run(document, flow)->times,
    [("fight/opening/choice/shared/common", 5700.0)]->Array.concat(observed),
  )
  let right = phase(document, "fight/opening/choice/right")
  equal(
    right.events->Array.get(0)->Option.map(event => event.id),
    Some("fight/opening/choice/shared/common"),
  )
  rejects(
    () => sharedSource->String.replace("shared {", "shared unexpected=1 {")->read,
    Pattern(/Unrecognized/),
  )
  rejects(
    () => sharedSource->String.replace("event common", "on common")->read,
    Message("Unsupported shared child"),
  )
})
verify("keeps event identity and sync windows independent of section names and location", () => {
  let source = (name, start, atMs) =>
    read(
      `timeline 2 "Stable" {
    phase main { step main {
      enter "Pull"
      section "${name}" at=${start} {
        event stable ${atMs} name="Stable" { sync "Anchor"; }
      }
    }; }
  }`,
    )
  let select = document =>
    phases(document)->Array.flatMap(phase =>
      phase.events->Array.map(event => (event.id, event.atMs, event.name, event.syncs))
    )
  equal(select(source("new", "0", "7")), select(source("old", "5", "2")))
})
[
  `phase main { step main {
    enter "Pull"
    loop hits clock="phase" start=1 every=2 count=3 { event hit 0 name="Hit"; }
  }; }`,
  `phase main { step main {
    enter "Pull"
    section "scheduled" at=2 {
      loop hits clock="phase" start=1 every=2 count=3 { event hit 0 name="Hit"; }
    }
  }; }`,
  `phase "fight" { step main {
    enter "Pull"
    loop hits clock="phase" start=1 every=2 count=3 { event hit 0 name="Hit"; }
  }; }`,
]->Array.forEachWithIndex((phase, index) =>
  verify(
    "rejects the removed clock property throughout authoring expansion: " ++
    Int.toString(index + 1),
    () => rejects(() => read(`timeline 2 "Invalid" { ${phase}}`), Pattern(/Unrecognized/)),
  )
)
verify(
  "compiles observed choices, timed joins, late correction and recovery without generic duplicates",
  () => {
    let document = read(source)
    equal(phases(document)->Array.length, 5)
    let result = run(document, flow)
    equal(times(result), observed)
    let expanded = source->TimelineExpansion.expand->read
    equal(run(expanded, flow).events, result.events)
    let event =
      phases(document)
      ->Array.flatMap(phase => phase.events)
      ->Array.find(event => event.id == "fight/opening/choice/left/left-hit")
    equal(
      event->Option.map(event => event.sourceOffset),
      Some(source->String.indexOf("event left-hit")),
    )
  },
)
verify("keeps a nominal schedule and timed join when the choice is missing", () => {
  let nominal = {...flow, observations: flow.observations->Array.slice(~start=0, ~end=1)}
  equal(run(read(source), nominal)->times, [("fight/continuation/joined", 9000.0)])
})
verify("declares a branch join without broadening observed entry to the nominal path", () => {
  let joined = read(joinedSource)
  equal(run(joined, flow)->times, observed)
  let join: Codec.observation = {atMs: 7500.0, kind: "Join", fields: Dict.make()}
  let nominal = {
    ...flow,
    observations: flow.observations->Array.slice(~start=0, ~end=1)->Array.concat([join]),
  }
  equal(run(joined, nominal)->times, [("fight/continuation/joined", 9000.0)])
})
[
  source->String.replace("choice choice at=5", "choice choice at=5 ignored=1"),
  source->String.replace("when Left", `when Left from="fight/opening"`),
  source->String.replace("choice choice at=5 {", "choice choice at=5 { preview {};"),
]->Array.forEachWithIndex((invalid, index) =>
  verify("rejects invalid flow declaration " ++ Int.toString(index + 1), () =>
    rejects(() => read(invalid), Pattern(/Unrecognized|cannot specify|Unsupported/))
  )
)
verify("starts from a resume entry without a duplicate root start declaration", () => {
  let recovery = root =>
    `timeline 2 "Recovery" {
    ${root}
    phase fight { step main {
      enter Ability resume-at=10 source=Boss { field id A001 A002; }
      event past 5 name="Past"
      event checkpoint 10 name="Checkpoint"
      event future 12 name="Future"
    }; }
  }`
  let recoverySource = recovery("")
  let explicit = recovery("start Ability source=Boss { field id A001 A002; }")
  let ability = (atMs): Codec.observation => {
    atMs,
    kind: "Ability",
    fields: dict{"id": "A002", "source": "Boss"},
  }
  let recording: Codec.recording = {
    version: 1,
    endMs: 4000.0,
    observations: [ability(1000.0), ability(1001.0)],
  }
  let plan = TimelineDocument.readPlan(Text(recoverySource))
  equal(plan.lifecycle->Dict.get("start")->Option.getOr([]), [])
  let compiled = read(recoverySource)
  let explicit = read(explicit)
  equal(phase(compiled, "fight/main").enter, phase(explicit, "fight/main").enter)
  let result = run(compiled, recording)
  equal(times(result), [("fight/main/checkpoint", 1000.0), ("fight/main/future", 3000.0)])
  equal(result.events, run(explicit, recording).events)
  equal(result.frame.generation, 1)
  equal(result.events, run(recoverySource->TimelineExpansion.expand->read, recording).events)
  let event = phase(compiled, "fight/main").events->Array.get(0)->Option.getOrThrow
  equal(event.sourceOffset, recoverySource->String.indexOf("event past"))
})
verify("rejects the removed recover declaration", () => rejects(() =>
    read(`timeline 2 "Invalid" {
    phase fight { step main { recover Ability at=1 id=A001; }; }
  }`)
  , Message("Unsupported step child: recover")))
[None, Some(0)]->Array.forEach(resumeAt =>
  verify(
    "starts only explicitly resumable entries: " ++
    resumeAt->Option.mapOr("none", value => Int.toString(value)),
    () => {
      let at = resumeAt->Option.mapOr("", value => "resume-at=" ++ Int.toString(value))
      let document = read(
        `timeline 2 "Entry" {
      phase fight { step main {
        enter Ability id=A001 ${at}
        event hit 0 name="Hit"
      }; }
    }`,
      )
      let input: Codec.recording = {
        version: 1,
        endMs: 1000.0,
        observations: [{atMs: 1000.0, kind: "Ability", fields: dict{"id": "A001"}}],
      }
      let result = run(document, input)
      let resumable = resumeAt->Option.isSome
      equal(result.frame.running, resumable)
      equal(times(result), resumable ? [("fight/main/hit", 1000.0)] : [])
    },
  )
)
