open EncounterDefinition

@module("$project/tests/fixtures/timeline-authoring/timeline.kdl?raw")
external source: string = "default"
@module("$project/tests/fixtures/timeline-authoring/en.toml?raw")
external english: string = "default"
@module("$project/tests/fixtures/timeline-authoring/ko.toml?raw")
external korean: string = "default"

let opening = "opening/main/opening-roar"
let pulse = "cycle/main/loop/pulse-cycle/loop-pulse"
let hidden = "opening/main/opening-anchor"
let cleaves = [
  "opening/main/cleave-order/left-first/left-cleave",
  "opening/main/cleave-order/right-first/right-cleave",
]
let bindings: array<timelineRule<unit>> = [
  {
    id: "opening-roar-warning",
    on: {kind: TimelineCue, eventId: One(opening), beforeMs: 3000.0},
    alert: authoredAlert("raidwideSoon", ~options={severity: Alert}),
  },
  {
    id: "pulse-warning",
    on: {kind: TimelineCue, eventId: One(pulse), beforeMs: 1000.0},
    alert: authoredAlert("pulseSoon", ~options={severity: Info}),
  },
  {
    id: "hidden-checkpoint-warning",
    on: {kind: TimelineCue, eventId: One(hidden), beforeMs: 0.0},
    alert: authoredAlert("checkpointDue", ~options={severity: Info}),
  },
  {
    id: "cleave-warning",
    on: {kind: TimelineCue, eventId: Many(cleaves), beforeMs: 1000.0},
    alert: authoredAlert("cleaveSoon", ~options={severity: Alert}),
  },
]
let sources: ContentCatalog.sources = {en: english, ko: korean}
let registration = () =>
  EncounterCompiler.compileEncounter(
    compilerInput({
      id: "docs-timeline",
      zoneId: Zone("123"),
      triggers: bindings->Array.map(bindTimelineCue),
    }),
    Some(source),
    sources,
  )
