open EncounterDefinition
open RokkonVariantState

type ability = {abilityId: string}
type abilityContext = {state: state, event: ability}
type stateContext = {state: state}
type xEvent = {x: option<CompassGeometry.logCoordinate>}
type xContext = {event: xEvent}
type mapEvent = {location: string}
type mapContext = {state: state, event: mapEvent}

let source = "Yozakura the Fleeting"
let cast = castFrom(source)
let info = {severity: Info}
let sealByAction = matchAbility([("837A", Fire), ("837B", Wind), ("837C", Thunder), ("837D", Rain)])
let sealDamage = matchAbility([("8375", Fire), ("8376", Wind), ("8377", Rain), ("8378", Thunder)])
let tatamiSpots = [
  ("38", "insideNorth"),
  ("39", "insideSouth"),
  ("37", "outsideNorth"),
  ("3A", "outsideSouth"),
]

let bloomWarning = seals =>
  if seals->Array.length != 2 {
    None
  } else {
    let wind = seals->Array.includes(Wind)
    let rain = seals->Array.includes(Rain)
    let message = switch (wind, rain) {
    | (true, true) => "inAndCards"
    | (true, false) => "inAndIntercards"
    | (false, true) => "outAndCards"
    | (false, false) => "outAndIntercards"
    }
    Some(message)
  }

let rules = [
  cast("glory-neverlasting", One("83A9"), tankBuster({})),
  cast("windblossom", One("8369"), callout("global.getIn", ~options=info)),
  cast("fireblossom", One("8368"), callout("global.getOut", ~options=info)),
  onCast("shadowflight", {abilityId: One("8380"), source: "Mirrored Yozakura"}, moveAway()),
  cast("kuge-rantsui", One("83AA"), aoe()),
  cast("drifting-petals", One("8393"), callout("unavoidableKnockback")),
  bindAbility({
    id: "seal-collect",
    eventKind: ActionEffect,
    match: {abilityId: Many(sealByAction.keys), source},
    updateState: ({state, event}: abilityContext) =>
      switch sealByAction.get(event.abilityId) {
      | Some(seal) if !(state.seals->Array.includes(seal)) => {
          ...state,
          seals: state.seals->Array.concat([seal]),
        }
      | _ => state
      },
  }),
  bindAbility({
    id: "riotous-bloom",
    eventKind: StartsUsing,
    match: {abilityId: One("8374"), source},
    postRun: ({state}: stateContext) =>
      switch bloomWarning(state.seals) {
      | Some(message) => {alerts: [authoredAlert(message)]}
      | None => {}
      },
  }),
  bindAbility({
    id: "seal-resolved",
    eventKind: StartsUsing,
    match: {abilityId: Many(sealDamage.keys), source},
    updateState: ({state, event}: abilityContext) => {
      let resolved = sealDamage.get(event.abilityId)
      {...state, seals: state.seals->Array.filter(seal => Some(seal) != resolved)}
    },
  }),
  bindAbility({
    id: "art-of-the-fluff",
    eventKind: StartsUsing,
    match: {abilityId: One("839E"), source: "Shiromaru"},
    postRun: ({event}: xContext) =>
      switch CompassGeometry.measured(event.x) {
      | Some(x) => {alerts: [authoredAlert(x > 737.0 ? "lookWest" : "lookEast")]}
      | None => {diagnostic: InsufficientEvidence}
      },
  }),
  bindAbility({
    id: "tatami-trap",
    eventKind: StartsUsing,
    match: {abilityId: One("8394"), source},
    updateState: ({state}: stateContext) => {...state, tatami: []},
  }),
  bindMapEffect({
    id: "tatami-collect",
    eventKind: MapEffect,
    match: {flags: One("00020001"), location: Many(["37", "38", "39", "3A"])},
    updateState: ({state, event}: mapContext) =>
      state.tatami->Array.includes(event.location)
        ? state
        : {...state, tatami: state.tatami->Array.concat([event.location])},
  }),
  bindAbility({
    id: "tatami-gaeshi",
    eventKind: StartsUsing,
    match: {abilityId: One("8395"), source},
    postRun: ({state}: stateContext) => {
      let safe =
        state.tatami->Array.length >= 2
          ? tatamiSpots->Array.find(((location, _)) => !(state.tatami->Array.includes(location)))
          : None
      let message = safe->Option.mapOr("avoidShakenTatami", ((_, message)) => message)
      {state: {...state, tatami: []}, alerts: [authoredAlert(message)]}
    },
  }),
  bindMarker({
    id: "root-arrangement",
    eventKind: HeadMarker,
    match: {markerId: One("00C5")},
    condition: isTarget,
    alert: authoredAlert("chasingAoe"),
  }),
]
