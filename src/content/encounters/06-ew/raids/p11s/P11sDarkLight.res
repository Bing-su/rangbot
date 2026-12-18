open EncounterDefinition
open! P11sState

let collecting = ({state}: context) =>
  state.phase->Null.toOption != Some(Letter) && !state.darkLightCalled

let rememberColor = ({state, event, world}: context) =>
  switch world.actor(event.targetId).id {
  | Some(id) =>
    let colors = Dict.copy(state.colors)
    let light = event.effectId == "DE1" || event.effectId == "DE3"
    colors->Dict.set(id, light ? Light : Dark)
    {...state, colors}
  | None => state
  }

let rememberPair = ({state, event, world}: context) =>
  switch (world.actor(event.sourceId).id, world.actor(event.targetId).id) {
  | (Some(left), Some(right)) =>
    let range = event.id == "00F0" || event.id == "00F1" ? Near : Far
    let bonds = Dict.copy(state.bonds)
    let sourceName = displayName(event.source)
    let targetName = displayName(event.target)
    bonds->Dict.set(left, {buddyId: right, buddyName: targetName, name: sourceName, range})
    bonds->Dict.set(right, {buddyId: left, buddyName: sourceName, name: targetName, range})
    {...state, bonds}
  | _ => state
  }

let colorLabel = color =>
  switch color {
  | Light => "light"
  | Dark => "dark"
  }
let rangeLabel = range =>
  switch range {
  | Near => "Near"
  | Far => "Far"
  }

let darkLight = ({state, world}: context): decision<state> => {
  switch world.player.id {
  | None => {diagnostic: InsufficientEvidence}
  | Some(me) =>
    switch (state.bonds->Dict.get(me), state.colors->Dict.get(me)) {
    | (Some(bond), Some(color)) =>
      let role = world.actor(bond.buddyId).role()->Option.getOr("unknown")
      let own = authoredAlert(
        colorLabel(color) ++ rangeLabel(bond.range),
        ~options={
          durationMs: 6000.0,
          values: dict{"player": bond.buddyName, "role": role},
        },
      )
      let others =
        state.bonds
        ->Dict.toArray
        ->Array.filter(((id, other)) => id != me && id != bond.buddyId && other.range == bond.range)
        ->Array.map(((_, other)) => other.name)
        ->Array.toSorted(String.compare)
      let alerts = switch (others->Array.get(0), others->Array.get(1)) {
      | (Some(player1), Some(player2)) => [
          own,
          silentAlert(
            "other" ++ rangeLabel(bond.range),
            {
              severity: Info,
              durationMs: 6000.0,
              values: dict{"player1": player1, "player2": player2},
            },
          ),
        ]
      | _ => [own]
      }
      {state: {...state, darkLightCalled: true}, alerts}
    | _ => {diagnostic: InsufficientEvidence}
    }
  }
}

let rules = [
  bindEffect({
    id: "dark-light-color",
    eventKind: GainsEffect,
    match: {effectId: Many(["DE1", "DE2", "DE3", "DE4"])},
    condition: collecting,
    updateState: rememberColor,
  }),
  bindTether({
    id: "dark-light-pair",
    eventKind: Tether,
    match: {id: Many(["00EC", "00ED", "00EE", "00EF", "00F0", "00F1"])},
    condition: collecting,
    updateState: rememberPair,
    delayMs: Fixed(500.0),
    task: {policy: KeepPending, cancelOn: onPhaseChange},
    postRun: darkLight,
  }),
]
