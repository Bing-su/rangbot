module F = DawntrailTimelineFixture
open F
let raid = load("r12s")
let check = (title, run) => F.check(raid.name, title, run)

// The source uses virtual clocks to store mutually exclusive routes.
let sections = [
  clock("p1/opening", 0.0, 0.0, 342599.0),
  clock("p1/opening/dodge-1/scourge-left", 442600.0, 442600.0, 464400.0),
  clock("p1/opening/dodge-1/scourge-right", 540600.0, 540600.0, 562400.0),
  clock("p1/opening/dodge-1/raptor-left", 641100.0, 641100.0, 662900.0),
  clock("p1/opening/dodge-1/raptor-right", 742700.0, 742700.0, 764500.0),
  clock("p1/slaughtershed-2", 864400.0, 864400.0, 871500.0),
  clock("p1/slaughtershed-2/dodge-2/scourge-left", 971600.0, 971600.0, 993300.0),
  clock("p1/slaughtershed-2/dodge-2/scourge-right", 1069900.0, 1069900.0, 1091700.0),
  clock("p1/slaughtershed-2/dodge-2/raptor-left", 1171500.0, 1171500.0, 1193300.0),
  clock("p1/slaughtershed-2/dodge-2/raptor-right", 1271500.0, 1271500.0, 1293300.0),
  clock("p1/slaughtershed-3", 1393300.0, 1393300.0, 1400400.0),
  clock("p1/slaughtershed-3/dodge-3/scourge-left", 1498800.0, 1498800.0, 1546700.0),
  clock("p1/slaughtershed-3/dodge-3/scourge-right", 1600400.0, 1600400.0, 1646700.0),
  clock("p1/slaughtershed-3/dodge-3/raptor-left", 1700400.0, 1700400.0, 1746700.0),
  clock("p1/slaughtershed-3/dodge-3/raptor-right", 1800400.0, 1800400.0, 1846700.0),
  clock("p1/enrage-alt", 1926500.0, 1926500.0, 1931500.0),
  clock("p1/enrage-cast", 2027700.0, 2027700.0, 2036800.0),
  clock("p1/enrage-impact", 2036700.0, 2036700.0, 2117700.0),
  clock("p1/transition", 2036800.0, 2036800.0, 2117700.0),
  clock("p2/start", 3000500.0, 3015700.0, 3015700.0),
  clock("p2/opening-cast", 3010700.0, 3015700.0, 3015700.0),
  clock("p2/main", 3015700.0, 3015700.0, 3552300.0),
]
let enrageHit = row =>
  row.TimelineSourceParity.signal
  ->Option.flatMap(signal => signal.fields->Dict.get("id"))
  ->Option.mapOr(false, ids => ids->Array.includes("B53A"))

sections->Array.forEach(section =>
  check("preserves every " ++ section.id ++ " row, duration and visible sync", () => {
    requireSource(raid)
    let expected =
      rows(raid)
      // The successful transition retains untargetability and skips the simultaneous enrage hit.
      ->Array.filter(
        row =>
          within(section, row) && row.visible && !(section.id == "p1/transition" && enrageHit(row)),
      )
      ->Array.map(
        row => {
          ...sourceEvent(row),
          atMs: row.atMs -. section.origin,
          syncs: TimelineSourceParity.sourceSignals(row, section.origin),
        },
      )
    let phase = TimelineFixture.phase(raid.timeline, section.id)
    let prefix = section.id ++ "/"
    let actual =
      phase.events->Array.filter(
        event =>
          (event.id->String.startsWith(prefix) &&
            !(event.id->String.slice(~start=prefix->String.length)->String.includes("/"))) ||
            (event.shared && section.id->String.includes("/dodge-")),
      )
    equal(actual->Array.map(event => authoredEvent(event, 0.0)), expected)
  })
)
sections
->Array.filter(section => section.id != "p1/slaughtershed-2" && section.id != "p1/slaughtershed-3")
->Array.forEach(section =>
  check("preserves every " ++ section.id ++ " hidden sync", () => compareHidden(raid, section))
)

check("accounts for every authored phase in the source comparison", () => {
  equal(
    TimelineFixture.phases(raid.timeline)->Array.map(phase => phase.id)->Set.fromArray,
    sections->Array.map(section => section.id)->Set.fromArray,
  )
})
check("accounts for source preview copies replaced by shared rows, alternatives and joins", () => {
  let visible = rows(raid)->Array.filter(row => row.visible)
  equal(visible->Array.length, 347)
  let previews =
    visible->Array.filter(row => !(sections->Array.some(section => within(section, row))))
  equal(
    previews->Array.map(row => (row.atMs, row.name)),
    [
      (349600.0, "Dramatic Lysis x4"),
      (349600.0, "Fourth-wall Fusion"),
      (350000.0, "Burst"),
      (355100.0, "Serpentine Scourge/Raptor Knuckles?"),
      (356100.0, "Serpentine Scourge/--knockback--?"),
      (359800.0, "Serpentine Scourge/Raptor Knuckles?"),
      (360800.0, "Serpentine Scourge/--knockback--?"),
      (367400.0, "Slaughtershed 2 (castbar)"),
      (369800.0, "Slaughtershed 2"),
      (878500.0, "Dramatic Lysis x4"),
      (878500.0, "Fourth-wall Fusion"),
      (878900.0, "Burst"),
      (884000.0, "Serpentine Scourge/Raptor Knuckles?"),
      (884800.0, "Serpentine Scourge/--knockback--?"),
      (888600.0, "Serpentine Scourge/Raptor Knuckles?"),
      (889400.0, "Serpentine Scourge/--knockback--?"),
      (896300.0, "Slaughtershed 3 (castbar)"),
      (898700.0, "Slaughtershed 3"),
      (1407400.0, "Dramatic Lysis x4"),
      (1407400.0, "Fourth-wall Fusion"),
      (1407800.0, "Burst"),
      (1412900.0, "Serpentine Scourge/Raptor Knuckles?"),
      (1413900.0, "Serpentine Scourge/--knockback--?"),
      (1417600.0, "Serpentine Scourge/Raptor Knuckles?"),
      (1418600.0, "Serpentine Scourge/--knockback--?"),
      (1431500.0, "The Fixer (Enrage)?"),
      (1436700.0, "Refreshing Overkill (Enrage)?"),
    ],
  )
})
[
  ("p1/slaughtershed-2", 864400.0, [878500.0, 878900.0]),
  ("p1/slaughtershed-3", 1393300.0, [1407800.0]),
]->Array.forEach(((id, base, times)) =>
  check("keeps " ++ id ++ " pre-selection shared actions as hidden syncs", () => {
    let phase = TimelineFixture.phase(raid.timeline, id)
    let expected =
      rows(raid)
      ->Array.filter(row => times->Array.includes(row.atMs))
      ->Array.flatMap(row => TimelineSourceParity.sourceSignals(row, base))
    equal(phase.syncs->Array.map(sync => authoredSync(sync.signal, 0.0)), expected)
  })
)
