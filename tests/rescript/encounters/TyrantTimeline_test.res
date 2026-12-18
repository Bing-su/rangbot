module F = DawntrailTimelineFixture
open F
type cometRoute = {weapon: string, weaponId: string, comet: string, cometId: string}
type namedDelay = {name: option<string>, remainingMs: float}

let raid = load("r11s")
let check = (title, run) => F.check(raid.name, title, run)
let plan = sessionDocument(raid.name)
let definitions = TimelinePlan.definitions(F.document(raid))
let runtimeDefinitions = TimelinePlan.byId(plan)
let started = () => TimelineRuntime.create(plan, None, None)->combat(0.0)
let cast = (frame, atMs, id) => F.cast(frame, atMs, "The Tyrant", id)
let hit = (frame, atMs, id) => ability(frame, atMs, "The Tyrant", id)
let next = (frame, name) => byName(plan, name, forecast(frame, 10000.0, 100))
let cues = (frame: TimelineState.frame, name) =>
  frame.cues->Array.filter(cue => cueName(plan, cue) == Some(name))->Array.length
let name = id => runtimeDefinitions->Map.get(id)->Option.map(event => event.name)
let named = rows =>
  rows->Array.map((row: TimelineState.upcomingRow): namedDelay => {
    name: name(row.eventId),
    remainingMs: row.remainingMs,
  })
let danceStarted = weaponId =>
  started()
  ->cast(15700.0, weaponId)
  ->advance(83900.0)
  ->cast(84900.0, "B415")
  ->cast(117200.0, "B406")

let sections = [
  clock("fight/opening", 0.0, 1.0, 15700.0),
  clock("fight/opening/raw-steel/axe", 115700.0, 115700.0, 179800.0),
  clock("fight/opening/raw-steel/scythe", 715700.0, 715700.0, 779800.0),
  clock("fight/comets-after-axe", 182300.0, 183900.0, 183900.0),
  clock("fight/comets-after-scythe", 782300.0, 783900.0, 783900.0),
  clock("fight/comets-after-axe/comet-order/comet", 284900.0, 284900.0, 317199.0),
  clock("fight/comets-after-axe/comet-order/crushing", 484900.0, 484900.0, 517199.0),
  clock("fight/comets-after-scythe/comet-order/comet", 884900.0, 884900.0, 917199.0),
  clock("fight/comets-after-scythe/comet-order/crushing", 1084900.0, 1084900.0, 1117199.0),
  clock("fight/dance-after-axe", 517200.0, 517200.0, 573900.0),
  clock("fight/dance-after-scythe", 1117200.0, 1117200.0, 1173900.0),
  clock("fight/charybdistopia-onward", 1173900.0, 1173900.0, 1659800.0),
]
sections->Array.forEach(section =>
  check("preserves source rows and syncs in " ++ section.id, () => {
    compareClock(
      raid,
      section,
      event =>
        !(event.id->String.endsWith("/comets-second-puddle")) &&
        !(event.id->String.endsWith("/comets-third-puddle")),
    )
    compareHidden(raid, section)
  })
)
[("axe", 184900.0), ("scythe", 784900.0)]->Array.forEach(((weapon, base)) =>
  check("keeps the " ++ weapon ++ " pre-branch puddles in both real alternatives", () => {
    let expected =
      rows(raid)
      ->Array.filter(
        row => row.visible && (row.atMs == base +. 1000.0 || row.atMs == base +. 3000.0),
      )
      ->Array.map(row => {...sourceEvent(row), atMs: row.atMs -. base, syncs: []})
    ["comet", "crushing"]->Array.forEach(
      branch => {
        let prefix = "fight/comets-after-" ++ weapon ++ "/comet-order/" ++ branch ++ "/comets-"
        let actual =
          definitions
          ->Array.filter(event => event.id->String.startsWith(prefix))
          ->Array.map(event => authoredEvent(event, 0.0))
        equal(actual, expected)
      },
    )
  })
)
check("accounts for every authored row and parses the pinned source without diagnostics", () => {
  requireSource(raid)
  let owners = sections->Array.map(section => section.id)->Set.fromArray
  equal(
    definitions->Array.every(event => {
      let owner = event.id->String.slice(~start=0, ~end=event.id->String.lastIndexOf("/"))
      owners->Set.has(owner)
    }),
    true,
  )
  equal(definitions->Array.length, 284)
})
check("excludes only the source preview copies from the actual section comparisons", () => {
  let outside =
    rows(raid)->Array.filter(row => !(sections->Array.some(section => within(section, row))))
  equal(
    outside->Array.filter(row => row.visible)->Array.map(row => (row.atMs, row.name)),
    [
      (17700.0, "Raw Steel Trophy (Scythe/Axe)"),
      (24000.0, "Raw Steel (Axe)?"),
      (25100.0, "Heavy Hitter (Scythe)/Impact x6 (Axe)"),
      (25100.0, "Raw Steel x2 (Scythe)?"),
      (33100.0, "--middle--"),
      (38400.0, "Trophy Weapons"),
      (185900.0, "Cometite 2"),
      (187900.0, "Cometite 3"),
      (189900.0, "Comet/Crushing Comet?"),
      (192700.0, "Assault Evolved"),
      (192900.0, "--jump 1--"),
      (194800.0, "Weapon 1"),
      (194900.0, "Assault Evolved 1"),
      (785900.0, "Cometite 2"),
      (787900.0, "Cometite 3"),
      (789900.0, "Comet/Crushing Comet?"),
      (792700.0, "Assault Evolved"),
      (792900.0, "--jump 1--"),
      (794800.0, "Weapon 1"),
      (794900.0, "Assault Evolved 1"),
    ],
  )
  equal(
    outside->Array.filter(row =>
      normalSync(row) && row.signal->Option.mapOr(false, signal => signal.kind != "InCombat")
    ),
    [],
  )
})

["B422", "B423"]->Array.forEach(weaponId =>
  check("preserves the post-comet Crown prediction and sync after " ++ weaponId, () => {
    let frame = danceStarted(weaponId)
    equal(next(frame, "Crown of Arcadia"), Some(5000.0))
    let corrected = hit(frame, 123200.0, "B406")
    equal(cues(corrected, "Crown of Arcadia"), 1)
    equal(next(corrected, "--middle--"), Some(8200.0))
  })
)

let routes: array<cometRoute> = [
  {weapon: "axe", weaponId: "B422", comet: "comet", cometId: "B414"},
  {weapon: "axe", weaponId: "B422", comet: "crushing", cometId: "B415"},
  {weapon: "scythe", weaponId: "B423", comet: "comet", cometId: "B414"},
  {weapon: "scythe", weaponId: "B423", comet: "crushing", cometId: "B415"},
]
let cometsPhase = route => "fight/comets-after-" ++ route.weapon
let cometOrder = route => cometsPhase(route) ++ "/comet-order/" ++ route.comet
routes->Array.forEach(route => {
  let label = route.weapon ++ " / " ++ route.comet
  check("previews and schedules puddles in time order for " ++ label, () => {
    let weapon = started()->cast(15700.0, route.weaponId)
    let comets = advance(weapon, 82300.0)
    let preview = project(comets, 10000.0, 100)
    equal(byName(plan, "Cometite 1", preview.rows), Some(1600.0))
    let alternative =
      preview.alternatives->Array.find(
        option => option.optionId->String.endsWith("/" ++ route.comet),
      )
    equal(
      alternative->Option.map(option => option.rows->Array.slice(~start=0, ~end=2)->named),
      Some([
        {name: Some("Cometite 2"), remainingMs: 3600.0},
        {name: Some("Cometite 3"), remainingMs: 5600.0},
      ]),
    )
    let selected = cast(comets, 84900.0, route.cometId)
    equal(
      selected->forecast(4000.0, 100)->named,
      [
        {name: Some("Cometite 2"), remainingMs: 1000.0},
        {name: Some("Cometite 3"), remainingMs: 3000.0},
      ],
    )
  })
  check("accepts the full source selector window for " ++ label, () => {
    let weapon = started()->cast(15700.0, route.weaponId)
    [82400.0, 82500.0, 83900.0, 84900.0, 87399.0]->Array.forEach(
      atMs => {
        let frame = cast(weapon, atMs, route.cometId)
        equal(frame.phaseId, Some(cometOrder(route)))
        equal(frame.diagnostics, [])
      },
    )
    [82399.0, 87400.0]->Array.forEach(
      atMs => {
        let frame = cast(weapon, atMs, route.cometId)
        equal(frame.phaseId->Option.mapOr(false, id => id->String.includes("/comet-order/")), false)
      },
    )
  })
})

["B422", "B423"]->Array.forEach(weaponId =>
  check("corrects early and late Charybdistopia casts once after " ++ weaponId, () => {
    let dance = danceStarted(weaponId)
    [172900.0, 173900.0, 174900.0]->Array.forEach(
      atMs => {
        let before = atMs > 173900.0 ? advance(dance, 173900.0) : dance
        let entered = cast(before, atMs, "B425")
        equal(entered.phaseId, Some("fight/charybdistopia-onward"))
        equal(next(entered, "Charybdistopia"), Some(5000.0))
        let duplicate = cast(entered, atMs +. 400.0, "B425")
        equal(duplicate.clocks, entered.clocks)
        equal(duplicate.diagnostics, [])
      },
    )
  })
)
[
  ("axe", "B422", "comet", "B414", "B423", "Scythe"),
  ("axe", "B422", "crushing", "B415", "B423", "Scythe"),
  ("scythe", "B423", "comet", "B414", "B422", "Axe"),
  ("scythe", "B423", "crushing", "B415", "B422", "Axe"),
]->Array.forEach(((weapon, weaponId, comet, cometId, followupId, trophy)) =>
  check(
    "replays " ++ weapon ++ " / " ++ comet ++ " / " ++ trophy ++ " to enrage without virtual time",
    () => {
      let route = {weapon, weaponId, comet, cometId}
      let steel = started()->cast(15700.0, weaponId)
      equal(steel.phaseId, Some("fight/opening/raw-steel/" ++ weapon))
      let comets = advance(steel, 83900.0)
      equal(comets.phaseId, Some(cometsPhase(route)))
      let selected = cast(comets, 84900.0, cometId)
      equal(selected.phaseId, Some(cometOrder(route)))
      let dance = cast(selected, 117200.0, "B406")
      equal(dance.phaseId, Some("fight/dance-after-" ++ weapon))
      let followup = cast(dance, 154400.0, followupId)
      equal(Option.isSome(next(followup, "Raw Steel Trophy " ++ trophy)), true)
      let onwards = advance(followup, 173900.0)
      equal(onwards.phaseId, Some("fight/charybdistopia-onward"))
      let enraged = advance(onwards, 659800.0)
      equal(cues(enraged, "Heartbreaker (Enrage)"), 2)
      equal(enraged.diagnostics, [])
    },
  )
)
check("shows actual choices as alternatives without committing preview rows", () => {
  let frame = started()
  let projection = project(frame, 90000.0, 200)
  let options = projection.alternatives->Array.map(option => option.optionId)
  equal(options->Array.includes("fight/opening/raw-steel/axe"), true)
  equal(options->Array.includes("fight/opening/raw-steel/scythe"), true)
  equal(projection.rows->Array.some(row => row.eventId->String.includes("/raw-steel/axe/")), false)
  let unresolved = advance(frame, 100000.0)
  equal(unresolved.cues->Array.some(cue => cue.eventId->String.includes("/raw-steel/")), false)
  equal(unresolved.diagnostics, [])
})
check("clears predictions on wipe and starts a fresh pull", () => {
  let wiped = started()->cast(15700.0, "B422")->wipe(20000.0)
  equal(forecast(wiped, 100000.0, 100), [])
  equal(combat(wiped, 21000.0).phaseId, Some("fight/opening"))
})
