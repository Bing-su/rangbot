open EncounterDefinition
module Fight = WickedThunderSavageState
type state = Fight.state
type context = Fight.context
let boss = Fight.boss

let warnRoll = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.abilityId == "95D2" ? "rollEast" : "rollWest")],
}
let personalDoor = (context: context) => context.state.phase == "door" && Fight.personal(context)
let rememberStream = ({state, event}: context) => {
  ...state,
  streamColor: Null.make(event.effectId == "FA0" ? "blue" : "yellow"),
}

let warnStream = ({state, event, world}: context): decision<state> =>
  switch state.streamColor->Null.toOption {
  | None => {diagnostic: InsufficientEvidence}
  | Some(color) =>
    let side = (color == "yellow") == (event.abilityId == "95D6") ? "N" : "S"
    let next = {...state, streamSide: Null.make(side)}
    switch world.player.role() {
    | None => {state: next, diagnostic: InsufficientEvidence}
    | Some(role) =>
      // After a cold start only the absolute side is known.
      let move = switch state.streamSide->Null.toOption {
      | Some(previous) if state.seenConductor => previous == side ? "stay" : "swap"
      | _ => side
      }
      let key = role == "tank" ? "streamTank" : "streamOther"
      {
        state: next,
        alerts: [
          authoredAlert(
            key,
            ~options={severity: move == "stay" ? Info : Alert, values: dict{"move": move}},
          ),
        ],
      }
    }
  }

let warnConductor = ({state, event, world, context}: context): decision<state> => {
  let next = {...state, seenConductor: true}
  let strategy = context.options.ionCluster
  let suffix = if strategy == "DN" && (event.effectId == "FA4" || event.effectId == "FA5") {
    world.player.role()->Option.map(role => role == "dps" ? "Dps" : "Support")
  } else {
    Some("")
  }
  switch suffix {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(suffix) => {
      state: next,
      alerts: [
        authoredAlert(
          "conductor." ++ strategy ++ "." ++ event.effectId ++ suffix,
          ~options={durationMs: 5000.0},
        ),
      ],
    }
  }
}

let warnJolt = (context: context): decision<state> => {
  let {event, world} = context
  if Fight.personal(context) {
    {alerts: [authoredAlert("global.tankBusterOnYou")]}
  } else {
    switch world.player.role() {
    | None => {diagnostic: InsufficientEvidence}
    | Some("tank") => {alerts: [authoredAlert("tankSwap", ~options={severity: Alarm})]}
    | Some(_)
      if event.target == "" || world.actor(Some(event.sourceId)).matches(event.targetId) => {
        alerts: [authoredAlert("global.tankBuster")],
      }
    | Some(_) => {
        alerts: [
          authoredAlert(
            "global.tankBusterOnPlayer",
            ~options={values: dict{"player": event.target}},
          ),
        ],
      }
    }
  }
}

let rules = [
  bindAbility({
    id: "roll",
    eventKind: ActionEffect,
    match: {abilityId: Many(["95D2", "95D3"]), source: "Wicked Thunder"},
    postRun: warnRoll,
  }),
  bindEffect({
    id: "stream-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["FA0", "FA1"])},
    condition: personalDoor,
    updateState: rememberStream,
  }),
  bindAbility({
    id: "electron-stream",
    eventKind: StartsUsing,
    match: {abilityId: Many(["95D6", "95D7"]), source: "Wicked Thunder"},
    postRun: warnStream,
  }),
  bindEffect({
    id: "conductor-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["FA2", "FA3", "FA4", "FA5", "FA6"])},
    condition: Fight.personal,
    postRun: warnConductor,
  }),
  bindAbility({
    id: "wicked-jolt",
    eventKind: StartsUsing,
    match: {abilityId: One("95F0")},
    postRun: warnJolt,
  }),
]
