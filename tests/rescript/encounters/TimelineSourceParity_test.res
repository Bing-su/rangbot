module Source = TimelineSourceParity
type rowSelection = KeepNoJump | KeepNonOpeningJump
type simple = {fixture: string, title: string, rows: rowSelection}
type arena = {id: string, origin: float, loopStart: float, loopEnd: float}
type segment = {id: string, origin: float, end: float}
type repeat = {title: string, bounds: Source.stepBounds}
type dungeon = {
  fixture: string,
  source?: string,
  arenas: array<arena>,
  segments?: array<segment>,
  repeats?: array<repeat>,
}
type loopWindow = {startMs: float, everyMs: float}

let fightSources: dict<string> = %raw(`
  import.meta.glob(
    "/src/content/encounters/06-ew/raids/{p5s,p6s,p7s,p9s,p11s}/timeline.kdl",
    {eager: true, query: "?raw", import: "default"},
  )
`)
let dungeonSources: dict<string> = %raw(`
  import.meta.glob(
    "/src/content/encounters/07-dt/dungeons/{alexandria,meso-terminal,mistwake,origenics,skydeep-cenote,the-underkeep,ihuykatumu,vanguard,worqor-zormor,yuweyawata,strayborough-deadwalk}/timeline.kdl",
    {eager: true, query: "?raw", import: "default"},
  )
`)
let cactbot: dict<string> = %raw(`
  import.meta.glob(
    "/tests/fixtures/cactbot/{p5s,p6s,p7s,p9s,p11s,alexandria,meso-terminal,mistwake,origenics,skydeep-cenote,the_underkeep,ihuykatumu,vanguard,worqor-zormor,yuweyawata,strayborough-deadwalk}.txt",
    {eager: true, query: "?raw", import: "default"},
  )
`)

let expected = name =>
  Source.parseEvents(
    name ++ ".txt",
    cactbot->Dict.get("/tests/fixtures/cactbot/" ++ name ++ ".txt")->Option.getOrThrow,
  )
let document = (sources, directory, name) =>
  sources->Dict.get(directory ++ name ++ "/timeline.kdl")->Option.getOrThrow->Source.phases

let fights: array<simple> = [
  {
    fixture: "p5s",
    title: "retains the source schedule and correction-only windows",
    rows: KeepNonOpeningJump,
  },
  {
    fixture: "p6s",
    title: "retains the source schedule and correction-only windows",
    rows: KeepNonOpeningJump,
  },
  {
    fixture: "p7s",
    title: "retains the source schedule and correction-only windows",
    rows: KeepNonOpeningJump,
  },
  {
    fixture: "p9s",
    title: "keeps the source timeline and synchronization windows on one clock",
    rows: KeepNoJump,
  },
  {
    fixture: "p11s",
    title: "retains the independent source rows and synchronization windows",
    rows: KeepNoJump,
  },
]

fights->Array.forEach(({fixture, title, rows: selection}) =>
  Vitest.verify(fixture ++ " " ++ title, () => {
    let {Source.rows: rows, diagnostics} = expected(fixture)
    Vitest.expect(diagnostics)->Vitest.equal([])
    let phase =
      document(fightSources, "/src/content/encounters/06-ew/raids/", fixture)
      ->Array.get(0)
      ->Option.getOrThrow
    let rows = rows->Array.filter(
      row =>
        switch selection {
        | KeepNoJump => row.Source.jump->Option.isNone
        | KeepNonOpeningJump => !Source.jumpsToStart(row)
        },
    )
    Source.scheduleMatches(rows, Source.phaseBody(phase), 0.0)
  })
)

let dungeons: array<dungeon> = [
  {
    fixture: "alexandria",
    arenas: [
      {id: "antivirus/arena", origin: 1000000.0, loopStart: 1081400.0, loopEnd: 1134600.0},
      {id: "amalgam/arena", origin: 2000000.0, loopStart: 2098400.0, loopEnd: 2171700.0},
      {id: "eliminator/arena", origin: 3000000.0, loopStart: 3168600.0, loopEnd: 3248700.0},
    ],
  },
  {
    fixture: "meso-terminal",
    arenas: [
      {id: "chirurgeon/arena", origin: 1000000.0, loopStart: 1072100.0, loopEnd: 1123600.0},
      {id: "executioners/arena", origin: 2000000.0, loopStart: 2081800.0, loopEnd: 2143000.0},
      {id: "remains/arena", origin: 3000000.0, loopStart: 3141800.0, loopEnd: 3234000.0},
    ],
  },
  {
    fixture: "mistwake",
    arenas: [
      {id: "catoblepas/arena", origin: 1000000.0, loopStart: 1124000.0, loopEnd: 1211600.0},
      {id: "amdusias/arena", origin: 2000000.0, loopStart: 2068800.0, loopEnd: 2154200.0},
      {id: "griffin/arena", origin: 3000000.0, loopStart: 3161900.0, loopEnd: 3250800.0},
    ],
  },
  {
    fixture: "origenics",
    arenas: [
      {id: "herpekaris/arena", origin: 1000000.0, loopStart: 1049200.0, loopEnd: 1149000.0},
      {id: "deceiver/arena", origin: 2000000.0, loopStart: 2120900.0, loopEnd: 2220100.0},
      {id: "ambrose/arena", origin: 3000000.0, loopStart: 3179900.0, loopEnd: 3264700.0},
    ],
  },
  {
    fixture: "skydeep-cenote",
    arenas: [
      {id: "feather-ray/arena", origin: 1000000.0, loopStart: 1073800.0, loopEnd: 1142400.0},
      {id: "firearms/arena", origin: 2000000.0, loopStart: 2081800.0, loopEnd: 2141400.0},
      {id: "maulskull/arena", origin: 3000000.0, loopStart: 3178300.0, loopEnd: 3262900.0},
    ],
  },
  {
    fixture: "the-underkeep",
    source: "the_underkeep",
    arenas: [
      {id: "gargant/arena", origin: 1000000.0, loopStart: 1183000.0, loopEnd: 1248900.0},
      {id: "soldier/arena", origin: 2000000.0, loopStart: 2088000.0, loopEnd: 2158900.0},
      {id: "valia/arena", origin: 3000000.0, loopStart: 3193300.0, loopEnd: 3270700.0},
    ],
  },
  {
    fixture: "ihuykatumu",
    arenas: [
      {id: "drowsie/arena", origin: 2000000.0, loopStart: 2149000.0, loopEnd: 2217900.0},
      {id: "apollyon/arena", origin: 3000000.0, loopStart: 3197700.0, loopEnd: 3286100.0},
    ],
    repeats: [
      {
        title: "keeps Song of the Punutiy's wider first entry window",
        bounds: {
          opening: "punutiy/arena",
          rotation: "punutiy/rotation",
          origin: 1000000.0,
          start: 1181500.0,
          end: 1260500.0,
        },
      },
    ],
  },
  {
    fixture: "vanguard",
    arenas: [
      {id: "commander/arena", origin: 1000000.0, loopStart: 1085000.0, loopEnd: 1158900.0},
      {id: "protector/arena", origin: 2000000.0, loopStart: 2138900.0, loopEnd: 2213300.0},
      {id: "zander/opening", origin: 3000000.0, loopStart: 3047600.0, loopEnd: 3104500.0},
    ],
    repeats: [
      {
        title: "preserves the transformed opening and its distinct repeat signal",
        bounds: {
          opening: "zander/transformed",
          rotation: "zander/transformed-rotation",
          origin: 3500000.0,
          start: 3546100.0,
          end: 3628300.0,
        },
      },
    ],
  },
  {
    fixture: "worqor-zormor",
    arenas: [
      {id: "ryoqor/arena", origin: 1000000.0, loopStart: 1110900.0, loopEnd: 1211000.0},
      {id: "kahderyor/arena", origin: 2000000.0, loopStart: 2130600.0, loopEnd: 2226200.0},
      {id: "gurfurlur/arena", origin: 3500000.0, loopStart: 3565400.0, loopEnd: 3683300.0},
    ],
    segments: [
      {id: "gurfurlur/opening", origin: 3000000.0, end: 3019800.0},
      {id: "gurfurlur/opening/tiles/fire-first", origin: 3119800.0, end: 3167700.0},
      {id: "gurfurlur/opening/tiles/water-first", origin: 3219800.0, end: 3268600.0},
    ],
  },
  {
    fixture: "yuweyawata",
    arenas: [
      {id: "zaghnal/arena", origin: 1000000.0, loopStart: 1116200.0, loopEnd: 1193900.0},
      {id: "kanilokka/arena", origin: 2000000.0, loopStart: 2106900.0, loopEnd: 2174000.0},
      {id: "lunipyati/crater-carve", origin: 3500000.0, loopStart: 3525100.0, loopEnd: 3599900.0},
    ],
    segments: [
      {id: "lunipyati/opening", origin: 3000000.0, end: 3032700.0},
      {id: "lunipyati/opening/order/leaping-earth-first", origin: 3100000.0, end: 3161900.0},
      {id: "lunipyati/opening/order/boulder-dance-first", origin: 3300000.0, end: 3366900.0},
    ],
  },
  {
    fixture: "strayborough-deadwalk",
    arenas: [],
    repeats: [
      {
        title: "retains leonogg's rows and distinct first and repeated entry windows",
        bounds: {
          opening: "leonogg/opening",
          rotation: "leonogg/rotation",
          origin: 1000000.0,
          start: 1103400.0,
          end: 1182700.0,
        },
      },
      {
        title: "retains jack's rows and distinct first and repeated entry windows",
        bounds: {
          opening: "jack/opening",
          rotation: "jack/rotation",
          origin: 2000000.0,
          start: 2074800.0,
          end: 2150500.0,
        },
      },
      {
        title: "retains traumerei's rows and distinct first and repeated entry windows",
        bounds: {
          opening: "traumerei/opening",
          rotation: "traumerei/rotation",
          origin: 3000000.0,
          start: 3062400.0,
          end: 3185200.0,
        },
      },
    ],
  },
]

dungeons->Array.forEach(dungeon => {
  let {fixture, arenas} = dungeon
  let {Source.rows: rows, diagnostics} = expected(dungeon.source->Option.getOr(fixture))
  let phases = document(dungeonSources, "/src/content/encounters/07-dt/dungeons/", fixture)
  arenas->Array.forEach(({id, origin, loopStart, loopEnd}) =>
    Vitest.verify(
      fixture ++ " retains " ++ id ++ " rows, sync windows and loop boundary",
      () => {
        Vitest.expect(diagnostics)->Vitest.equal([])
        let phase = phases->Array.find(phase => phase.TimelineScopes.id == id)->Option.getOrThrow
        let loop = phase.loops->Array.get(0)->Option.getOrThrow
        Source.scheduleMatches(
          rows->Array.filter(row => row.Source.atMs > origin && row.atMs < loopStart),
          Source.phaseBody(phase),
          origin,
        )
        Source.scheduleMatches(
          rows->Array.filter(row => row.Source.atMs >= loopStart && row.atMs < loopEnd),
          Source.loopBody(loop),
          loopStart,
        )
        let interval: loopWindow = {startMs: loopStart -. origin, everyMs: loopEnd -. loopStart}
        Vitest.expect(loop)->Vitest.matches(interval)
      },
    )
  )
  dungeon.segments->Option.forEach(segments =>
    segments->Array.forEach(
      ({id, origin, end}) =>
        Vitest.verify(
          fixture ++ " retains " ++ id ++ " rows between route transitions",
          () => {
            let phase =
              phases->Array.find(phase => phase.TimelineScopes.id == id)->Option.getOrThrow
            Source.scheduleMatches(
              rows->Array.filter(row => row.Source.atMs > origin && row.atMs < end),
              Source.phaseBody(phase),
              origin,
            )
          },
        ),
    )
  )
  dungeon.repeats->Option.forEach(repeats =>
    repeats->Array.forEach(
      ({title, bounds}) =>
        Vitest.verify(
          fixture ++ " " ++ title,
          () => {
            Vitest.expect(diagnostics)->Vitest.equal([])
            Source.repeatingStepMatches(rows, phases, bounds)
          },
        ),
    )
  )
})
