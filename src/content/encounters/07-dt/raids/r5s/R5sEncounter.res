open EncounterDefinition
module Fight = R5sState
type state = Fight.state
type context = Fight.context
let boss = enemy(Fight.boss)
let initialState = Fight.initialState

let warnDeepCut = ({event, state, world}: context): decision<state> =>
  switch state.firstDeepCut->Null.toOption {
  | None => {state: {...state, firstDeepCut: Null.make(event.targetId)}}
  | Some(first) =>
    let targeted = world.player.matches(first) || world.player.matches(event.targetId)
    let alert = authoredAlert(
      targeted ? "global.tankCleaveOnYou" : "global.avoidTankCleave",
      ~options=info,
    )
    {state: {...state, firstDeepCut: Null.null}, alerts: [alert]}
  }

let flip = boss.casts([("A780", "roleGroup"), ("A781", "lightParty")])
type snap = {hits: int, direction: string}
let twistIds =
  [
    (["A728", "A729", "A72A", "A4DB"], 2, "W"),
    (["A72B", "A72C", "A72D", "A4DC"], 2, "E"),
    (["A730", "A731", "A732", "A4DD"], 3, "W"),
    (["A733", "A734", "A735", "A4DE"], 3, "E"),
    (["A739", "A73A", "A73B", "A4DF"], 4, "W"),
    (["A73C", "A73D", "A73E", "A4E0"], 4, "E"),
  ]->Array.flatMap(((ids, hits, direction)) => ids->Array.map(id => (id, {hits, direction})))

let twist = boss.casts(twistIds)

let announceTwist = (({hits, direction}, record)): Observation.guidance => {
  let mechanic = record->Option.getOr("unknown")
  Show([
    authoredAlert("twist." ++ mechanic, ~options={durationMs: 10000.0})->withValues(
      dict{"direction": Text(direction), "hits": Numeric(Int.toFloat(hits))},
    ),
  ])
}

let rules =
  [
    bindMarker({
      id: "deep-cut",
      eventKind: HeadMarker,
      match: {markerId: One("01D7")},
      postRun: warnDeepCut,
    }),
    flip.on("flip", Decide((_, mechanic) => announce("stored." ++ mechanic, ~options=info))),
    Observation.onEach("twist", twist, ~latest=flip, ~access=Once, announceTwist),
    boss.cast("raidwide", ["A723", "A770"], bigAoe()),
    boss.cast("disco", ["A756"], bigAoe()),
    boss.cast("inside-out", ["A77C"], callout("insideOut", ~options={durationMs: 8500.0})),
    boss.cast("outside-in", ["A77E"], callout("outsideIn", ~options={durationMs: 8500.0})),
    boss.cast("quarter-beats", ["A75B"], callout("partner", ~options=info)),
    boss.cast("eighth-beats", ["A75D"], spread()),
  ]
  ->Array.concat(R5sDebuffs.rules)
  ->Array.concat(R5sDances.rules)

let encounter = define({
  id: "dt-raid-r5s",
  zoneId: Zone("4E9"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
