open EncounterDefinition
module Fight = DancingGreenSavageState
type state = Fight.state
type context = Fight.context
let boss = Fight.boss
let initialState = Fight.initialState

let warnDeepCut = ({event, state, world}: context): decision<state> =>
  switch state.firstDeepCut->Null.toOption {
  | None => {state: {...state, firstDeepCut: Null.make(event.targetId)}}
  | Some(first) =>
    let targeted = world.player.matches(first) || world.player.matches(event.targetId)
    let alert = authoredAlert(
      targeted ? "global.tankCleaveOnYou" : "global.avoidTankCleave",
      ~options={severity: Info},
    )
    {state: {...state, firstDeepCut: Null.null}, alerts: [alert]}
  }

let rememberFlip = ({event, state}: context): decision<state> => {
  let mechanic = event.abilityId == "A780" ? "roleGroup" : "lightParty"
  {
    state: {...state, record: Null.make(mechanic)},
    alerts: [authoredAlert("stored." ++ mechanic, ~options={severity: Info})],
  }
}

let twists = [
  (["A728", "A729", "A72A", "A4DB"], 2, "W"),
  (["A72B", "A72C", "A72D", "A4DC"], 2, "E"),
  (["A730", "A731", "A732", "A4DD"], 3, "W"),
  (["A733", "A734", "A735", "A4DE"], 3, "E"),
  (["A739", "A73A", "A73B", "A4DF"], 4, "W"),
  (["A73C", "A73D", "A73E", "A4E0"], 4, "E"),
]->Array.map(((ids, hits, direction)) =>
  bindAbility({
    id: "snap-" ++ Int.toString(hits) ++ "-" ++ String.toLowerCase(direction),
    eventKind: StartsUsing,
    match: {abilityId: Many(ids), source: boss},
    postRun: ({state}: context) => {
      let mechanic = state.record->Null.toOption->Option.getOr("unknown")
      let alert =
        authoredAlert("twist." ++ mechanic, ~options={durationMs: 10000.0})->withValues(
          dict{"direction": Text(direction), "hits": Numeric(Int.toFloat(hits))},
        )
      {state: {...state, record: Null.null}, alerts: [alert]}
    },
  })
)

let rules =
  [
    bindMarker({
      id: "deep-cut",
      eventKind: HeadMarker,
      match: {markerId: One("01D7")},
      postRun: warnDeepCut,
    }),
    bindAbility({
      id: "flip",
      eventKind: StartsUsing,
      match: {abilityId: Many(["A780", "A781"]), source: boss},
      postRun: rememberFlip,
    }),
  ]
  ->Array.concat(twists)
  ->Array.concat([
    onCast("raidwide", {abilityId: Many(["A723", "A770"]), source: boss}, bigAoe()),
    onCast("disco", {abilityId: One("A756"), source: boss}, bigAoe()),
    bindAbility({
      id: "inside-out",
      eventKind: StartsUsing,
      match: {abilityId: One("A77C"), source: boss},
      alert: authoredAlert("insideOut", ~options={durationMs: 8500.0}),
    }),
    bindAbility({
      id: "outside-in",
      eventKind: StartsUsing,
      match: {abilityId: One("A77E"), source: boss},
      alert: authoredAlert("outsideIn", ~options={durationMs: 8500.0}),
    }),
    bindAbility({
      id: "quarter-beats",
      eventKind: StartsUsing,
      match: {abilityId: One("A75B"), source: boss},
      alert: authoredAlert("partner", ~options={severity: Info}),
    }),
    onCast("eighth-beats", {abilityId: One("A75D"), source: boss}, spread()),
  ])
  ->Array.concat(DancingGreenSavageDebuffs.rules)
  ->Array.concat(DancingGreenSavageDances.rules)

let encounter = define({
  id: "dt-raid-r5s",
  zoneId: Zone("4E9"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})
