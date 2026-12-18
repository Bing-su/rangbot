module F = TimelineFixture
module S = TimelineSourceParity
module Input = CombatInputFixture
module Driver = EncounterDriver

@module("#src/content/encounters/07-dt/trials/arkveld/timeline.kdl?raw")
external arkveld: string = "default"
@module("#src/content/encounters/07-dt/trials/arkveld-ex/timeline.kdl?raw")
external arkveldEx: string = "default"
@module("#src/content/encounters/07-dt/trials/byakko-un/timeline.kdl?raw")
external byakko: string = "default"
@module("#src/content/encounters/07-dt/trials/seiryu-un/timeline.kdl?raw")
external seiryu: string = "default"
@module("#src/content/encounters/07-dt/trials/suzaku-un/timeline.kdl?raw")
external suzaku: string = "default"
@module("$project/tests/fixtures/cactbot/arkveld.txt?raw")
external arkveldSource: string = "default"
@module("$project/tests/fixtures/cactbot/arkveld-ex.txt?raw")
external arkveldExSource: string = "default"
@module("$project/tests/fixtures/cactbot/byakko-un.txt?raw")
external byakkoSource: string = "default"
@module("$project/tests/fixtures/cactbot/seiryu-un.txt?raw")
external seiryuSource: string = "default"
@module("$project/tests/fixtures/cactbot/suzaku-un.txt?raw")
external suzakuSource: string = "default"

type trial = {
  id: string,
  zone: string,
  source: string,
  timeline: string,
  openingMs: float,
  mainClockMs?: float,
  visibleRows: int,
  names: array<(string, string)>,
  recurringAction: string,
  checkpoints: array<(string, string, float)>,
}
let arkveldNames = [("en", "Guardian Arkveld"), ("ko", "수호룡 알슈베르도")]
let trials: array<trial> = [
  {
    id: "dt-trial-seiryu-un",
    zone: "516",
    source: seiryuSource,
    timeline: seiryu,
    openingMs: 12500.0,
    mainClockMs: 400000.0,
    visibleRows: 99,
    names: [("en", "Seiryu"), ("ko", "청룡")],
    recurringAction: "ABBA",
    checkpoints: [("ABC0", "dragon-s-wake-4270", 27000.0), ("ABDB", "jump-5159", 4000.0)],
  },
  {
    id: "dt-trial-arkveld",
    zone: "514",
    source: arkveldSource,
    timeline: arkveld,
    openingMs: 5600.0,
    visibleRows: 73,
    names: arkveldNames,
    recurringAction: "AB33",
    checkpoints: [("AB5D", "edge-2061", 14000.0), ("B091", "wyvern-s-weal-2236", 10200.0)],
  },
  {
    id: "dt-trial-arkveld-ex",
    zone: "51A",
    source: arkveldExSource,
    timeline: arkveldEx,
    openingMs: 5000.0,
    visibleRows: 101,
    names: arkveldNames,
    recurringAction: "AB33",
    checkpoints: [("AB9E", "roar-raidwide-2365", 21400.0), ("AB92", "wyvern-s-weal-3151", 12100.0)],
  },
  {
    id: "dt-trial-byakko-un",
    zone: "4D7",
    source: byakkoSource,
    timeline: byakko,
    openingMs: 10900.0,
    visibleRows: 111,
    names: [("en", "Byakko"), ("ko", "백호")],
    recurringAction: "9BFD",
    checkpoints: [("9C22", "fell-swoop-2651", 15000.0), ("9C1F", "jump-4535", 2000.0)],
  },
  {
    id: "dt-trial-suzaku-un",
    zone: "4F8",
    source: suzakuSource,
    timeline: suzaku,
    openingMs: 9500.0,
    visibleRows: 89,
    names: [("en", "Suzaku"), ("ko", "주작")],
    recurringAction: "A807",
    checkpoints: [("A814", "scarlet-hymn-1364", 5100.0), ("A801", "targetable-1782", 5200.0)],
  },
]
let registered = id =>
  EncounterRegistry.registry
  ->Array.find(entry => entry.id == id)
  ->Option.getOrThrow(~message="Missing " ++ id)
let driver = (id, source, zone, language) => {
  let entry = registered(id)
  let run = Driver.create(
    {encounter: EncounterCompiler.unknown(entry.encounter)},
    source,
    language,
    None,
  )
  run.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0, "zoneId": zone}))->ignore
  run
}
let signature = (signal: TimelineScopes.signal, offset) => {
  let compare = S.authoredSignal(signal)
  {...compare, atMs: compare.atMs->Option.map(atMs => atMs +. offset)}
}
let alternatives = /^\([0-9A-F]+(?:\|[0-9A-F]+)+\)$/
let sourceSync = row =>
  S.sourceSignals(row, 0.0)->Array.map(signal => {
    ...signal,
    fields: signal.fields
    ->Dict.toArray
    ->Array.map(((key, values)) => (
      key,
      values->Array.flatMap(
        value =>
          alternatives->RegExp.test(value)
            ? value->String.slice(~start=1, ~end=-1)->String.split("|")
            : [value],
      ),
    ))
    ->Dict.fromArray,
  })
let equal = F.equal
let wipeLine = "Director 21:80000000:4000000F:00:00:00:00"
trials->Array.forEach(trial => {
  let {
    id,
    source,
    timeline,
    visibleRows,
    ?mainClockMs,
    zone,
    openingMs,
    names,
    checkpoints,
    recurringAction,
  } = trial
  Vitest.verify("preserves visible rows, durations and sync windows for " ++ id, () => {
    let clock = mainClockMs->Option.getOr(0.0)
    let fixture = F.load(id, timeline, source)
    F.requireSource(fixture)
    let authored = TimelinePlan.definitions(fixture.document)
    equal(authored->Array.length, visibleRows)
    let actual = authored->Array.map(
      (event): S.comparedRow => {
        let offset = event.id->String.startsWith("fight/main/") ? clock : 0.0
        {
          name: event.name,
          atMs: event.atMs +. offset,
          durationMs: event.durationMs,
          syncs: event.syncs->Array.map(sync => signature(sync, offset)),
        }
      },
    )
    let expected =
      fixture.rows
      ->Array.filter(row => row.visible)
      ->Array.map(
        (row): S.comparedRow => {
          name: row.name,
          atMs: row.atMs,
          durationMs: row.durationMs,
          syncs: clock != 0.0 && row.atMs == clock ? [] : sourceSync(row),
        },
      )
    equal(actual, expected)
    let hidden =
      F.phases(fixture)->Array.flatMap(
        phase =>
          phase.syncs->Array.map(
            sync => signature(sync.signal, phase.id == "fight/main" ? clock : 0.0),
          ),
      )
    equal(
      hidden,
      fixture.rows
      ->Array.filter(row => !row.visible && row.jump->Option.isNone)
      ->Array.flatMap(sourceSync),
    )
  })
  Vitest.verify("starts " ++ id ++ " only on a pull and clears the schedule on wipe", () => {
    let run = driver(id, id, zone, None)
    run.log(100.0, "260 104:0:1:0:1")->ignore
    equal(run.upcoming(), [])
    run.log(200.0, "260 104:0:0:1:0")->ignore
    let started = run.log(300.0, "260 104:0:1:0:1")->F.requireSessionFrame
    equal(started.phaseId, Some(mainClockMs->Option.isSome ? "fight/opening" : "fight/main"))
    equal(run.upcoming()->Array.get(0)->Option.map(row => row.remainingMs), Some(openingMs))
    run.log(400.0, wipeLine)->ignore
    equal(run.upcoming(), [])
  })
  checkpoints->Array.forEach(((action, event, remainingMs)) =>
    names->Array.forEach(
      ((language, boss)) =>
        Vitest.verify(
          "recovers " ++ id ++ " from " ++ action ++ " in " ++ language,
          () => {
            let run = driver(id, id, zone, Some(language))
            let hit = (atMs, id, actorId, name) =>
              run.log(atMs, Input.action(id, {id: actorId, name}, None))
            hit(100.0, recurringAction, "40000001", boss)->ignore
            hit(200.0, action, "40000002", "Other")->ignore
            equal(run.upcoming(), [])
            let frame = hit(1000.0, action, "40000001", boss)
            let next = run.upcoming()->Array.find(row => row.id->String.endsWith("/" ++ event))
            equal(next->Option.map(row => row.remainingMs), Some(remainingMs))
            equal(frame.alerts, [])
          },
        ),
    )
  )
})
[(1299.0, "1", 1299.0), (1300.0, "1", 300.0), (1299.0, "0", 300.0)]->Array.forEach(((
  atMs,
  combat,
  originMs,
)) =>
  Vitest.verify(
    "runs Recollection without forecasts and checks sync at " ++
    Float.toString(atMs) ++
    " ms with combat=" ++
    combat,
    () => {
      let run = driver("dt-trial-zelenia", "recollection", "4F6", None)
      let initial = run.log(100.0, "260 104:0:1:0:1")->F.requireSessionFrame
      equal(initial.running, false)
      run.log(200.0, "260 104:0:0:1:0")->ignore
      let pull = run.log(300.0, "260 104:0:1:0:1")->F.requireSessionFrame
      pull->Vitest.expect->Vitest.matches({"running": true, "phaseId": "fight/main"})
      equal(TimelinePlan.definitions(pull.document), [])
      equal(run.upcoming(), [])
      let observed = run.log(atMs, "260 104:0:" ++ combat ++ ":0:" ++ combat)->F.requireSessionFrame
      let clock = observed.clocks->Array.find(clock => clock.id != "fight")
      equal(clock->Option.map(clock => clock.originMs), Some(originMs))
      let wiped = run.log(1400.0, wipeLine)->F.requireSessionFrame
      equal(wiped.running, false)
    },
  )
)
