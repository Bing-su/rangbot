open EncounterDefinition
module Data = DoomtrainExtremeState

let info = {severity: Info}
let turrets = Many(["B271", "B272", "B273", "B276"])
let turretKey = (state: Data.state) => state.turretSide->Null.mapOr("unknown", Data.turretKey)

let expressMessage = (state: Data.state) =>
  switch state.phase {
  | Car1 => "expressFirstCar"
  | Car2 => "expressSecondCar"
  | _ => state.car6Count == 3 ? "expressThenBusters" : "expressLastCar"
  }

let express = ({state, event}: Data.castContext): decision<Data.state> => {
  let movement = event.abilityId == "B266" ? "push" : "pull"
  {
    state: {
      ...state,
      car2Count: state.car2Count + (state.phase == Car2 ? 1 : 0),
      car6Count: state.car6Count + (state.phase == Car6 ? 1 : 0),
    },
    alerts: [
      authoredAlert(
        expressMessage(state),
        ~options={
          ...info,
          durationMs: 11100.0,
          values: dict{
            "movement": movement,
            "stored": state.stored->Null.mapOr("unknown", Data.storedKey),
            "side": turretKey(state),
          },
        },
      ),
    ],
  }
}

let lastTurrets = ({state}: Data.context): decision<Data.state> => {
  let key = switch state.turretSide->Null.toOption {
  | None => "dodgeTurrets"
  | Some(_) if state.car6Count == 0 => "turretAvoid"
  | Some(East) => "upAndDodge"
  | Some(West) => "downAndDodge"
  }
  {
    state: {...state, car6Count: state.car6Count + 1},
    alerts: [
      authoredAlert(
        key,
        ~options={
          ...info,
          durationMs: 6700.0,
          values: dict{"side": turretKey(state)},
        },
      ),
    ],
  }
}

let rules = [
  bindAbility({
    id: "stored-pairs-spread",
    eventKind: StartsUsing,
    match: {abilityId: Many(["B25F", "B260"])},
    postRun: ({state, event}: Data.castContext) => {
      let stored = event.abilityId == "B260" ? Data.Pairs : Data.Spread
      {
        state: {...state, stored: Null.make(stored)},
        alerts: [
          authoredAlert(
            "storedMechanic",
            ~options={...info, values: dict{"stored": Data.storedKey(stored)}},
          ),
        ],
      }
    },
  }),
  bindAbility({
    id: "turret-side",
    eventKind: StartsUsing,
    match: {abilityId: turrets},
    suppressMs: Fixed(1000.0),
    updateState: ({state, event}: Data.castContext) => {
      let side =
        event.x->CompassGeometry.measured->Option.map(x => x < 100.0 ? Data.West : Data.East)
      {...state, turretSide: Null.fromOption(side)}
    },
  }),
  bindAbility({
    id: "car-two-turret-tankbusters",
    eventKind: StartsUsing,
    match: {abilityId: turrets},
    condition: ({state}: Data.context) => state.phase == Car2 && state.car2Count == 1,
    postRun: ({state}: Data.context) => {
      state: {...state, car2Count: state.car2Count + 1},
      alerts: [
        authoredAlert(
          "turretsThenBusters",
          ~options={
            ...info,
            durationMs: 9200.0,
            values: dict{"side": turretKey(state)},
          },
        ),
      ],
    },
  }),
  bindAbility({
    id: "car-six-turret",
    eventKind: StartsUsing,
    match: {abilityId: turrets},
    condition: ({state}: Data.context) => state.phase == Car6,
    suppressMs: Fixed(1000.0),
    postRun: lastTurrets,
  }),
  bindAbility({
    id: "express-windpipe",
    eventKind: StartsUsing,
    match: {abilityId: Many(["B266", "B280"])},
    condition: ({state}: Data.castContext) =>
      switch state.phase {
      | Car1 | Car2 | Car6 => true
      | _ => false
      },
    postRun: express,
  }),
  bindAbility({
    id: "psychokinesis",
    eventKind: StartsUsing,
    match: {abilityId: One("B264")},
    postRun: ({state}: Data.context) => {
      let psychokinesisCount = state.psychokinesisCount + 1
      let busters = state.phase != Car6 && psychokinesisCount == 2
      let key = busters ? "spreadThenBusters" : "spreadThenBait"
      {
        state: {...state, psychokinesisCount},
        alerts: [authoredAlert(key, ~options={...info, durationMs: 7000.0})],
      }
    },
  }),
]
