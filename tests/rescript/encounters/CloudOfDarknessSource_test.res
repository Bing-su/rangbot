module Source = TimelineSourceParity
module Timeline = TimelineScopes
type span = {id: string, origin: float, first: float, last: float}
type diamond = {id: string, flareAt: float, laterAt: float, destination: string}
type exit = {from: string, atMs: float}
@module("$project/tests/fixtures/cactbot/cloud_of_darkness_chaotic.txt?raw")
external source: string = "default"
@module("#src/content/encounters/07-dt/alliance/cloud-of-darkness-chaotic/timeline.kdl?raw")
external authored: string = "default"

let phases = Source.phases(authored)
let {Source.rows: rows, diagnostics} = Source.parseEvents("cloud_of_darkness_chaotic.txt", source)
let spans: array<span> = [
  {id: "diamond-one/opening", origin: 0.0, first: 1.0, last: 79000.0},
  {id: "diamond-one/opening/pattern/flare", origin: 100000.0, first: 100001.0, last: 205499.0},
  {id: "diamond-one/opening/pattern/death", origin: 300000.0, first: 300001.0, last: 306000.0},
  {id: "diamond-one/opening/pattern/aero", origin: 400000.0, first: 400001.0, last: 406000.0},
  {id: "diamond-one/death-aero", origin: 500000.0, first: 500001.0, last: 594699.0},
  {id: "tiles/arena", origin: 600000.0, first: 600001.0, last: 935200.0},
  {id: "diamond-two/opening", origin: 935200.0, first: 935201.0, last: 991400.0},
  {id: "diamond-two/opening/pattern/flare", origin: 1000000.0, first: 1000001.0, last: 1105499.0},
  {id: "diamond-two/opening/pattern/death", origin: 1200000.0, first: 1200001.0, last: 1206000.0},
  {id: "diamond-two/opening/pattern/aero", origin: 1300000.0, first: 1300001.0, last: 1306000.0},
  {id: "diamond-two/death-aero", origin: 1400000.0, first: 1400001.0, last: 1494699.0},
  {id: "enrage/finish", origin: 1600000.0, first: 1600001.0, last: 1612000.0},
]
let diamonds: array<diamond> = [
  {id: "diamond-one", flareAt: 71200.0, laterAt: 76200.0, destination: "tiles/arena"},
  {id: "diamond-two", flareAt: 48400.0, laterAt: 53400.0, destination: "enrage/finish"},
]
let phase = id => phases->Array.find(phase => phase.Timeline.id == id)->Option.getOrThrow
let jump = (row: Source.sourceRow) => row.jump->Option.map(jump => jump.kind)
spans->Array.forEach(({id, origin, first, last}) =>
  Vitest.verify("preserves the source schedule on " ++ id, () => {
    Vitest.expect(diagnostics)->Vitest.equal([])
    let expected = rows->Array.filterMap(
      row => {
        let jump = jump(row)
        if (
          row.Source.atMs < first ||
          row.atMs > last ||
          (id->String.endsWith("/opening") && jump == Some(TimelineParser.Jump))
        ) {
          None
        } else if jump == Some(TimelineParser.ForceJump) || row.atMs == 935200.0 {
          Some({...row, signal: None})
        } else {
          Some(row)
        }
      },
    )
    Source.scheduleMatches(expected, Source.phaseBody(phase(id)), origin)
  })
)

let firstAbility = (signal: Timeline.signal) =>
  signal.fields
  ->Dict.get("id")
  ->Option.flatMap(condition =>
    switch condition {
    | Literal({values}) | Regex({values}) => values->Array.get(0)
    }
  )
diamonds->Array.forEach(({id, flareAt, laterAt, destination}) =>
  Vitest.verify(
    "preserves source branch selection and its observed and timed exits in " ++ id,
    () => {
      let prefix = id ++ "/opening/pattern/"
      ["flare", "death", "aero"]
      ->Array.map(
        option => {
          let anchor = phase(prefix ++ option).enter->Array.get(0)->Option.getOrThrow
          (firstAbility(anchor), anchor.atMs, anchor.beforeMs, anchor.afterMs)
        },
      )
      ->Vitest.expect
      ->Vitest.equal([
        ("9E58", flareAt, 10000.0, 10000.0),
        ("9E43", laterAt, 10000.0, 10000.0),
        ("9E4C", laterAt, 10000.0, 10000.0),
      ])
      let before: array<exit> = [
        {from: prefix ++ "death", atMs: 6000.0},
        {from: prefix ++ "aero", atMs: 6000.0},
      ]
      let after: array<exit> = [
        {from: prefix ++ "flare", atMs: 105500.0},
        {from: id ++ "/death-aero", atMs: 94700.0},
      ]
      phase(id ++ "/death-aero").after->Vitest.expect->Vitest.equal(before)
      phase(destination).after->Vitest.expect->Vitest.equal(after)
    },
  )
)
