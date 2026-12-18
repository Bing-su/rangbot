module Source = TimelineSourceParity
type span = {id: string, first: float, last: float}
type eventIdentity = {name: string, durationMs: float, signal: option<Source.sourceSignal>}
@module("$project/tests/fixtures/cactbot/dancing_mad.txt?raw")
external source: string = "default"
@module("#src/content/encounters/07-dt/ultimates/dancing-mad/timeline.kdl?raw")
external authored: string = "default"
@val @scope("Object")
external copyFields: (dict<unit>, dict<array<string>>) => dict<array<string>> = "assign"

let phases = Source.phases(authored)
let {Source.rows: rows, diagnostics} = Source.parseEvents("dancing_mad.txt", source)
let nativeEntryTimes = Set.fromArray([
  0.0,
  197500.0,
  297400.0,
  297600.0,
  480100.0,
  483200.0,
  633200.0,
  941800.0,
  1087700.0,
  1213200.0,
])
let visibleEntryTimes = Set.fromArray([486200.0, 1215300.0])
let spans: array<span> = [
  {id: "p1/fight", first: 0.0, last: 297400.0},
  {id: "p2/fight", first: 297400.0, last: 597000.0},
  {id: "p3/interlude", first: 597000.0, last: 633200.0},
  {id: "p3/fight", first: 633200.0, last: 1087700.0},
  {id: "p4/fight", first: 1087700.0, last: 1355600.0},
  {id: "p5/fight", first: 1355600.0, last: 10000000.0},
  {id: "enrage/kefka", first: 10000000.0, last: 11000000.0},
  {id: "p2/enrage", first: 11000000.0, last: 12000000.0},
  {id: "p3/both-enrage", first: 12000000.0, last: 13000000.0},
  {id: "p3/exdeath-enrage", first: 13000000.0, last: 14000000.0},
  {id: "p3/chaos-enrage", first: 14000000.0, last: 15000000.0},
]

let corrected = (row: Source.sourceRow) =>
  if visibleEntryTimes->Set.has(row.atMs) {
    {...row, signal: None}
  } else {
    switch row.signal {
    | Some(signal)
      if row.name->String.startsWith("Fell Forces ") &&
      signal.kind == "Ability" &&
      signal.fields->Dict.get("id")->Option.mapOr("", Array.join(_, ",")) == "C654,C653,C654" =>
      // The source repeats the healer ID in place of the documented DPS hit.
      let fields = copyFields(Dict.make(), signal.fields)
      fields->Dict.set("id", ["C653", "C654", "C655"])
      {...row, signal: Some({...signal, fields})}
    | _ => row
    }
  }

spans->Array.forEach(({id, first, last}) =>
  Vitest.verify("preserves " ++ id ++ " event timing, duration and clock corrections", () => {
    Vitest.expect(diagnostics)->Vitest.equal([])
    let phase = phases->Array.find(phase => phase.TimelineScopes.id == id)->Option.getOrThrow
    let expected =
      rows
      ->Array.filter(
        row =>
          row.Source.atMs >= first &&
          row.atMs < last &&
          (row.visible || !(nativeEntryTimes->Set.has(row.atMs))),
      )
      ->Array.map(corrected)
    Source.scheduleMatches(expected, Source.phaseBody(phase), first)
  })
)
Vitest.verify(
  "represents the redundant phase-four enrage label with the same reachable Kefka step",
  () => {
    let shared = rows->Array.find(row => row.Source.atMs == 10005000.0)->Option.getOrThrow
    let duplicate = rows->Array.find(row => row.Source.atMs == 15005000.0)->Option.getOrThrow
    let expected: eventIdentity = {
      name: shared.name,
      durationMs: shared.durationMs,
      signal: shared.signal,
    }
    Vitest.expect(duplicate)->Vitest.matches(expected)
    let kefka =
      phases->Array.find(phase => phase.TimelineScopes.id == "enrage/kefka")->Option.getOrThrow
    kefka.enter
    ->Array.map(signal => signal.TimelineScopes.from)
    ->Vitest.expect
    ->Vitest.equal([Some("p1/fight"), Some("p4/fight"), None])
  },
)
