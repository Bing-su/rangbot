module Parser = TimelineParser
module Check = TimelineFixture

@module("#src/content/encounters/07-dt/eureka/occult-crescent-south-horn/timeline.kdl?raw")
external authored: string = "default"
@module("$project/tests/fixtures/cactbot/occult_crescent_south_horn.txt?raw")
external source: string = "default"

let phases = TimelineSourceParity.phases(authored)
let sections =
  source
  ->String.splitByRegExp(/^### /m)
  ->Array.filterMap(section => section)
  ->Array.slice(~start=1)
  ->Array.map(section => {
    let titleEnd = section->String.indexOf("\n")
    (section->String.slice(~start=0, ~end=titleEnd), section->String.slice(~start=titleEnd + 1))
  })
  ->Dict.fromArray
let fieldEncounters = [
  ("Calamity Bound", "calamity-bound", Some("oc-calamity-bound-")),
  ("Company of Stone", "company-of-stone", None),
  ("Crawling Death", "crawling-death", None),
  ("Cursed Concern", "cursed-concern", None),
  ("Eternal Watch", "eternal-watch", Some("oc-eternal-watch-")),
  ("Flame Of Dusk", "flame-of-dusk", Some("oc-flame-of-dusk-")),
  ("From Times Bygone", "from-times-bygone", Some("oc-from-times-bygone-")),
  ("Noise Complaint", "noise-complaint", Some("oc-noise-complaint-")),
  ("On The Hunt", "on-the-hunt", None),
  ("Scourge Of The Mind", "scourge-of-the-mind", None),
  ("Shark Attack", "shark-attack", None),
  ("The Black Regiment", "the-black-regiment", None),
  ("The Unbridled", "the-unbridled", None),
  ("Trial By Claw", "trial-by-claw", None),
  ("With Extreme Prejudice", "with-extreme-prejudice", Some("oc-extreme-prejudice-")),
]
let readSource = title => {
  let source =
    sections
    ->Dict.get(title)
    ->Option.getOrThrow(~message="Missing South Horn source section " ++ title)
  Parser.parseTimeline({path: title, source: "hideall \"--sync--\"\n" ++ source})
}
let step = (id, step) =>
  phases
  ->Array.find(phase => phase.id == id ++ "/" ++ step)
  ->Option.getOrThrow(~message="Missing step " ++ id ++ "/" ++ step)
let events = rows =>
  rows->Array.filterMap(row =>
    switch row {
    | Parser.Event(_) => Some(Parser.event(row))
    | _ => None
    }
  )
let fieldValues = (fields, key) =>
  fields
  ->Dict.get(key)
  ->Option.map(condition =>
    switch condition {
    | TimelineScopes.Literal({values}) | Regex({values}) => values
    }
  )

fieldEncounters->Array.forEach(((title, id, _)) =>
  Vitest.verify("keeps the CE and opening syncs in " ++ title, () => {
    let parsed = readSource(title)
    Check.equal(parsed.diagnostics, [])
    let original = events(parsed.rows)
    let activation = original->Array.get(0)->Option.flatMap(row => row.signal)->Option.getOrThrow
    let pull = original->Array.get(1)->Option.getOrThrow
    let first = original->Array.get(2)->Option.getOrThrow
    let firstSignal = first.signal->Option.getOrThrow
    let waiting = step(id, "waiting")
    let director = waiting.enter->Array.get(0)->Option.getOrThrow
    let preparation =
      activation.fields->Dict.get("data0")->Option.flatMap(Array.get(_, 0))->Option.getOrThrow
    director
    ->Vitest.expect
    ->Vitest.matches({
      "kind": "ActorControl",
      "fields": {"command": {"values": ["80000014"]}, "data0": {"values": ["0*" ++ preparation]}},
    })
    Check.equal(waiting.events, [])
    let opening = step(id, "opening")
    let inCombat = opening.enter->Array.get(0)->Option.getOrThrow
    Check.equal(fieldValues(inCombat.fields, "isGameEntering"), Some(["1"]))
    let recovery = opening.enter->Array.get(1)->Option.getOrThrow
    recovery
    ->Vitest.expect
    ->Vitest.matches({
      "kind": firstSignal.kind,
      "resumeAtMs": first.atMs -. pull.atMs,
    })
    Check.equal(
      fieldValues(recovery.fields, "id")->Option.orElse(fieldValues(recovery.fields, "name")),
      firstSignal.fields->Dict.get("id")->Option.orElse(firstSignal.fields->Dict.get("name")),
    )
    let firstMarker = parsed.rows->Array.findMap(
      row =>
        switch row {
        | Parser.Marker(label) => Some(label.atMs)
        | _ => None
        },
    )
    let expected =
      original
      ->Array.slice(~start=3)
      ->Array.filter(row => row.visible && firstMarker->Option.mapOr(true, atMs => row.atMs < atMs))
      ->Array.map(row => (row.name, row.atMs -. pull.atMs, row.durationMs))
    Check.equal(
      opening.events->Array.map(event => (event.name, event.atMs, event.durationMs)),
      expected,
    )
  })
)

let specialSteps = dict{
  "oc-noise-compliant-crossingl-end": "crossing1-end",
  "stoneswell": "stone-swell",
  "loop": "rotation",
}
let localStep = (label, prefix) => {
  let local = label->String.replace(prefix, "")
  specialSteps->Dict.get(label)->Option.orElse(specialSteps->Dict.get(local))->Option.getOr(local)
}
fieldEncounters->Array.forEach(((title, id, prefix)) =>
  prefix->Option.forEach(prefix =>
    Vitest.verify(
      "keeps every source branch signal and window in " ++ title,
      () => {
        let parsed = readSource(title)
        let opening = events(parsed.rows)->Array.get(1)->Option.getOrThrow
        let from = ref("opening")
        let origin = ref(opening.atMs)
        let missing = parsed.rows->Array.filterMap(
          row =>
            switch row {
            | Parser.Marker(label) =>
              from := localStep(label.name, prefix)
              origin := label.atMs
              None
            | Parser.Event({
                jump: Some(jump),
                signal: Some(source),
                beforeMs,
                afterMs,
                atMs,
                original,
              }) =>
              let label = switch jump.target {
              | Parser.Label(label) => label
              | Time(time) => Float.toString(time)
              }
              let destination = step(id, localStep(label, prefix))
              let present =
                destination.enter->Array.some(
                  signal =>
                    signal.from == Some(id ++ "/" ++ from.contents) &&
                    signal.kind == source.kind &&
                    signal.beforeMs == beforeMs &&
                    signal.afterMs == Some(afterMs) &&
                    signal.atMs == Some(atMs -. origin.contents) &&
                    fieldValues(signal.fields, "id") == source.fields->Dict.get("id"),
                )
              present ? None : Some(original)
            | _ => None
            },
        )
        Check.equal(missing, [])
      },
    )
  )
)

[
  ("Demon Tablet", "demon-tablet"),
  ("Dead Stars", "dead-stars"),
  ("Pronged Passage (Bridges)", "pronged-passage"),
  ("Marble Dragon", "marble-dragon"),
  ("Magitaur", "magitaur"),
]->Array.forEach(((title, id)) =>
  Vitest.verify("keeps the source room seal and the first display time in " ++ title, () => {
    let parsed = readSource(title)
    Check.equal(parsed.diagnostics, [])
    let rows = events(parsed.rows)
    let seal = rows->Array.get(0)->Option.getOrThrow
    let first = rows->Array.find(row => row.visible)->Option.getOrThrow
    let signal = seal.signal->Option.getOrThrow
    let opening = step(id, "opening")
    opening.enter
    ->Array.get(0)
    ->Option.getOrThrow
    ->Vitest.expect
    ->Vitest.matches({
      "kind": signal.kind,
      "fields": {
        "id": {"values": ["7DC"]},
        "param1": {"values": signal.fields->Dict.get("param1")},
      },
    })
    opening.events
    ->Array.get(0)
    ->Option.getOrThrow
    ->Vitest.expect
    ->Vitest.matches({
      "name": first.name,
      "atMs": first.atMs -. seal.atMs,
      "durationMs": first.durationMs,
    })
  })
)
