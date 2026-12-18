module Source = TimelineSourceParity
type phase = {id: string, first: float, last: float}
@module("$project/tests/fixtures/cactbot/futures_rewritten.txt?raw")
external source: string = "default"
@module("#src/content/encounters/07-dt/ultimates/futures-rewritten/timeline.kdl?raw")
external authored: string = "default"
@val external infinity: float = "Infinity"

let phases = Source.phases(authored)
let (rows, diagnostics) = Source.parseEvents("futures_rewritten.txt", source)
// The source clock resets are authored as separate entry signals.
let entries = Set.fromArray([0.0, 200000.0, 488800.0, 686300.0, 956000.0, 1034800.0])
let spans: array<phase> = [
  {id: "p1", first: 0.0, last: 200000.0},
  {id: "p2", first: 200000.0, last: 392400.0},
  {id: "intermission", first: 392400.0, last: 488800.0},
  {id: "p3", first: 488800.0, last: 686300.0},
  {id: "p4", first: 686300.0, last: 956000.0},
  {id: "cutscene", first: 956000.0, last: 1034800.0},
  {id: "p5", first: 1034800.0, last: infinity},
]
spans->Array.forEach(({id, first, last}) =>
  Vitest.verify("preserves " ++ id ++ " events and within-phase synchronization", () => {
    Vitest.expect(diagnostics)->Vitest.equal([])
    let step =
      phases->Array.find(step => step.TimelineScopes.id == id ++ "/fight")->Option.getOrThrow
    let expected =
      rows->Array.filter(
        row =>
          row.Source.atMs >= first &&
          row.atMs < last &&
          (row.visible || !(entries->Set.has(row.atMs))),
      )
    Source.scheduleMatches(expected, Source.phaseBody(step), first)
  })
)
