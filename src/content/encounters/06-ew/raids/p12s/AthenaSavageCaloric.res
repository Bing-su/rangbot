open EncounterDefinition
module Fight = AthenaSavageState
type state = Fight.state
type context = Fight.context
let pallas = Fight.pallas
let info = {severity: Info}

let firstMarker = ({state, event}: context) =>
  state.caloric.round <= 1 && Fight.markerId(state, event.markerId) == Some(Int.toFloat(0x012f))
let firstRound = ({state}: context) => state.caloric.round == 1
let secondRound = ({state}: context) => state.caloric.round == 2

let rememberBeacon = ({state, event, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) if !(state.caloric.beacons->Dict.get(id)->Option.isSome) =>
    let beacons = Dict.copy(state.caloric.beacons)
    beacons->Dict.set(id, event.target)
    {...state, caloric: {...state.caloric, beacons}}
  | _ => state
  }

let warnBeacons = ({state, world}: context): decision<state> =>
  switch state.caloric.beacons->Dict.toArray {
  | [(firstId, first), (secondId, second)] =>
    let alert = if world.player.matches(Some(firstId)) || world.player.matches(Some(secondId)) {
      let partner = world.player.matches(Some(firstId)) ? second : first
      authoredAlert("fireBeacon", ~options={values: dict{"partner": partner}})
    } else {
      authoredAlert(
        "fireBeacons",
        ~options={...info, values: dict{"first": first, "second": second}},
      )
    }
    {alerts: [alert]}
  | _ => {}
  }

let rememberBuff = ({state, event, world}: context): decision<state> =>
  switch world.actor(Some(event.targetId)).id {
  | None => {}
  | Some(id) =>
    let heat = event.effectId == "E06" ? "fire" : "wind"
    let group = Dict.copy(state.caloric.group)
    group->Dict.set(id, {name: event.target, heat})
    let again = heat == "fire" && event.durationMs < 12000.0 && world.player.matches(Some(id))
    {
      state: {...state, caloric: {...state.caloric, group}},
      alerts: again ? [authoredAlert("fireAgain")] : [],
    }
  }

let warnAssignment = ({state, world}: context): decision<state> => {
  let caloric = state.caloric
  let self = world.player.id
  let first =
    self->Option.flatMap(id => caloric.group->Dict.get(id)->Option.map(member => member.heat))
  let next = {
    ...state,
    caloric: {...caloric, first: first->Null.fromOption, group: Dict.make(), beacons: Dict.make()},
  }
  switch (self, first) {
  | (Some(self), Some("wind")) if caloric.beacons->Dict.get(self)->Option.isSome => {
      state: next,
      alerts: [authoredAlert("windBeacon", ~options={severity: Info, durationMs: 8000.0})],
    }
  | (Some(self), Some(first)) =>
    let team =
      caloric.group
      ->Dict.toArray
      ->Array.filterMap(((id, member)) =>
        if (
          id != self &&
          member.heat == first &&
          (first == "fire" || caloric.beacons->Dict.get(id)->Option.isNone)
        ) {
          Some(member.name)
        } else {
          None
        }
      )
      ->Array.toSorted(String.compare)
      ->Array.join(", ")
    {
      state: next,
      alerts: [
        authoredAlert(first ++ "Group", ~options={durationMs: 8000.0, values: dict{"team": team}}),
      ],
    }
  | _ => {state: next}
  }
}

let finalDelay = ({state, event}: context) => state.caloric.round == 1 && event.durationMs > 11000.0
let warnFinal = ({state, world}: context): decision<state> =>
  switch (state.caloric.first->Null.toOption, world.player.id) {
  | (Some("wind"), _) => {alerts: [authoredAlert("spreadWind")]}
  | (Some("fire"), Some(id)) if state.caloric.group->Dict.get(id)->Option.isNone => {
      alerts: [authoredAlert("stackFire")],
    }
  | _ => {}
  }

let warnSecondMarkers = (context: context): decision<state> => {
  let {state, event} = context
  let mark = Fight.markerId(state, event.markerId)
  let personal = Fight.personal(context)
  if mark == Some(Int.toFloat(0x01d6)) {
    let alert = personal
      ? authoredAlert("fireMarkerSelf", ~options={severity: Alarm})
      : authoredAlert("fireMarkerOther", ~options={...info, values: dict{"player": event.target}})
    {alerts: [alert]}
  } else if mark == Some(Int.toFloat(0x01d5)) && personal {
    {alerts: [authoredAlert("windSpread", ~options=info)]}
  } else {
    {}
  }
}

let warnTransfer = ({state, event, world}: context): decision<state> => {
  let old = state.caloric.carrier->Null.toOption
  switch world.actor(Some(event.targetId)).id {
  | Some(carrier) if old != Some(carrier) =>
    let transfers = state.caloric.transfers + 1
    let next = {...state, caloric: {...state.caloric, carrier: Null.make(carrier), transfers}}
    let local = world.player.matches(Some(carrier))
    let passed = old->Option.isSome && world.player.matches(old)
    let alerts = if passed || (local && transfers == 8) {
      [authoredAlert("moveAway", ~options={severity: Info, durationMs: 3000.0})]
    } else if local {
      [authoredAlert("passFire", ~options={durationMs: 3000.0})]
    } else {
      []
    }
    {state: next, alerts}
  | _ => {}
  }
}
let ekpyrosisDelay = context => secondRound(context) ? 3000.0 : 0.0

let rules = [
  bindMarkerObserver({
    id: "caloric-first-marker",
    eventKind: HeadMarker,
    condition: firstMarker,
    updateState: rememberBeacon,
  }),
  bindAbility({
    id: "caloric-first-beacons",
    eventKind: StartsUsing,
    match: {abilityId: One("8338"), source: pallas},
    condition: firstRound,
    delayMs: Fixed(1000.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("pallas-phase")}},
    postRun: warnBeacons,
  }),
  bindEffect({
    id: "caloric-first-buffs",
    eventKind: GainsEffect,
    match: {effectId: Many(["E06", "E07"])},
    condition: firstRound,
    postRun: rememberBuff,
  }),
  bindAbility({
    id: "caloric-first-assignment",
    eventKind: ActionEffect,
    match: {abilityId: One("8338"), source: pallas},
    condition: firstRound,
    delayMs: Fixed(2000.0),
    suppressMs: Fixed(1000.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("pallas-phase")}},
    postRun: warnAssignment,
  }),
  bindEffect({
    id: "caloric-first-final",
    eventKind: GainsEffect,
    match: {effectId: One("E06")},
    condition: finalDelay,
    delayMs: Fixed(12800.0),
    suppressMs: Fixed(2000.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("pallas-phase")}},
    postRun: warnFinal,
  }),
  bindMarkerObserver({
    id: "caloric-second-markers",
    eventKind: HeadMarker,
    postRun: warnSecondMarkers,
  }),
  bindEffect({
    id: "caloric-fire-transfer",
    eventKind: GainsEffect,
    match: {effectId: One("E08")},
    condition: secondRound,
    postRun: warnTransfer,
  }),
  bindAbility({
    id: "ekpyrosis",
    eventKind: StartsUsing,
    match: {abilityId: One("831E"), source: pallas},
    delayMs: Computed(ekpyrosisDelay),
    alert: authoredAlert("ekpyrosis"),
  }),
  bindAbility({
    id: "ekpyrosis-spread",
    eventKind: ActionEffect,
    match: {abilityId: One("831F"), source: pallas},
    delayMs: Fixed(500.0),
    suppressMs: Fixed(2000.0),
    response: spread(~options={severity: Alert}, ()),
  }),
]
