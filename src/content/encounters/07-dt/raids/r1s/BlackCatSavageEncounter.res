open EncounterDefinition
module Fight = BlackCatSavageState
module Evidence = PositionEvidence

type state = Fight.state
type event = {
  sourceId: string,
  abilityId: string,
  targetId: string,
  target: string,
  location: string,
}
type player = {matches: string => bool}
type world = {...Evidence.world, player: player}
type context = {state: state, event: event, world: world}
type captured = {actor: Null.t<Evidence.reference>}
type mouser = {...context, capture: captured}

let initialState = Fight.initialState
let info = {severity: Info}
let partnerStacks = authoredAlert("partnerStacks", ~options=info)
let healerGroups = authoredAlert("global.healerGroups", ~options=info)

let warnTiles = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(event.location == "00" ? "knockbackNwSe" : "knockbackNeSw", ~options=info),
  ],
}

let captureMouser = ({event, world}: mouser): captured => {
  actor: world.actor(Some(event.sourceId)).reference,
}
let currentMouser = ({event, world, capture}: mouser) =>
  world.actor(Some(event.sourceId)).matchesReference(capture.actor)
let warnMouser = ({event, state}: mouser): decision<state> =>
  switch state.placements->Dict.get(event.sourceId) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(point) if Math.abs(point.y -. 105.0) < 1.0 =>
    let options = {severity: Info, durationMs: 11000.0}
    if Math.abs(point.x -. 95.0) < 1.0 {
      {alerts: [authoredAlert("mouserStay", ~options)]}
    } else if Math.abs(point.x -. 105.0) < 1.0 {
      {alerts: [authoredAlert("mouserReturn", ~options)]}
    } else {
      {}
    }
  | _ => {}
  }

let rememberPawprint = ({event, state}: context) => {
  let target: Fight.target = {id: event.targetId, name: event.target}
  {...state, pawprint: Null.make(target)}
}

let warnPawprint = ({event, state, world}: context): decision<state> =>
  switch state.pawprint->Null.toOption {
  | None => {diagnostic: InsufficientEvidence}
  | Some(target) =>
    let launching = event.abilityId == "9446"
    let alert = world.player.matches(target.id)
      ? authoredAlert(launching ? "launchSelf" : "stunSelf", ~options=info)
      : authoredAlert(
          launching ? "launchOther" : "stunOther",
          ~options={...info, values: dict{"player": target.name}},
        )
    {alerts: [alert]}
  }

let rules =
  BlackCatSavagePlacements.rules
  ->Array.concat([
    bindMapEffect({
      id: "shockwave-safe-tiles",
      eventKind: MapEffect,
      match: {location: Many(["00", "03"]), flags: One("00080004")},
      postRun: warnTiles,
    }),
    onCast(
      "one-two-paw-left-right",
      {abilityId: One("9436"), source: "Black Cat"},
      leftThenRight({durationMs: 9500.0}),
    ),
    onCast(
      "one-two-paw-right-left",
      {abilityId: One("9439"), source: "Black Cat"},
      rightThenLeft({durationMs: 9500.0}),
    ),
    onCast("biscuit-maker", {abilityId: One("9495"), source: "Black Cat"}, tankBuster({})),
    onCast("bloody-scratch", {abilityId: One("9494"), source: "Black Cat"}, bigAoe()),
    bindPositionCast({
      id: "mouser",
      eventKind: StartsUsing,
      match: {abilityId: One("996C")},
      delayMs: Fixed(200.0),
      capture: captureMouser,
      guard: currentMouser,
      postRun: warnMouser,
    }),
    bindMarker({
      id: "nailchipper",
      eventKind: HeadMarker,
      match: {markerId: One("00F4")},
      condition: isTarget,
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("outSpread", ~options={severity: Info}),
    }),
    bindMarker({
      id: "grimalkin-gale",
      eventKind: HeadMarker,
      match: {markerId: One("0178")},
      suppressMs: Fixed(5000.0),
      response: spread(),
    }),
    bindMarker({
      id: "pawprint",
      eventKind: HeadMarker,
      match: {markerId: One("021A")},
      updateState: rememberPawprint,
    }),
    bindAbility({
      id: "elevate-and-eviscerate",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9446", "9448"]), source: "Copy Cat"},
      postRun: warnPawprint,
    }),
    bindAbility({
      id: "quadruple-swipe",
      eventKind: StartsUsing,
      match: {abilityId: One("945D"), source: "Black Cat"},
      alert: partnerStacks,
    }),
    bindAbility({
      id: "quadruple-swipe-clone",
      eventKind: StartsUsing,
      match: {abilityId: One("945D"), source: "Black Cat"},
      delayMs: Fixed(24400.0),
      alert: partnerStacks,
    }),
    bindAbility({
      id: "double-swipe",
      eventKind: StartsUsing,
      match: {abilityId: One("945F"), source: "Black Cat"},
      alert: healerGroups,
    }),
    bindAbility({
      id: "double-swipe-clone",
      eventKind: StartsUsing,
      match: {abilityId: One("945F"), source: "Black Cat"},
      delayMs: Fixed(24400.0),
      alert: healerGroups,
    }),
    onCast("overshadow", {abilityId: One("9497"), source: "Black Cat"}, stack()),
    bindAbility({
      id: "splintering-nails",
      eventKind: StartsUsing,
      match: {abilityId: One("9499"), source: "Black Cat"},
      alert: authoredAlert("rolePositions", ~options={severity: Info}),
    }),
  ])
  ->Array.concat(BlackCatSavageLeaps.rules)

let encounter = define({
  id: "dt-raid-r1s",
  zoneId: Zone("4CA"),
  initialState,
  triggers: rules,
})
