open EncounterDefinition
module Data = DoomtrainExtremeState

type player = {...targetContext, state: Data.state}

let laterStage = matchAbility([
  ("B246", Data.Adds),
  ("B24C", Data.Car3),
  ("B283", Data.Car3),
  ("B284", Data.Car4),
  ("B285", Data.Car5),
  ("B286", Data.Car6),
])
let nextCar = Map.fromArray([
  (Data.Car3, Data.Car4),
  (Data.Car4, Data.Car5),
  (Data.Car5, Data.Car6),
])
let thirdRailBaits = Many([
  "train/restored/third-rail-bait-5710",
  "train/restored/third-rail-bait-6498",
  "train/restored/third-rail-bait-7022",
  "train/restored/third-rail-bait-7335",
  "train/restored/third-rail-bait-8093",
  "train/restored/third-rail-bait-8754",
  "train/restored/third-rail-bait-9164",
])
let info = {severity: Info}

let openingTransfer = ({state}: Data.context) =>
  switch state.phase {
  | Car1 => {...state, phase: Car2}
  | Car2 => {...state, phase: Car3}
  | _ => state
  }

let timedCast = (id, ability, key, durationMs) =>
  onCast(id, {abilityId: One(ability)}, callout(key, ~options={...info, durationMs}))

let rules = [
  bindTimelineCue({
    id: "third-rail-bait",
    on: {kind: TimelineCue, eventId: thirdRailBaits, beforeMs: 2000.0},
    alert: authoredAlert("global.baitPuddles", ~options=info),
  }),
  bindAbility({
    id: "car-transfer-opening",
    eventKind: StartsUsing,
    match: {abilityId: One("B237")},
    updateState: openingTransfer,
  }),
  bindAbility({
    id: "adds-entry",
    eventKind: StartsUsing,
    match: {abilityId: One("B246")},
    updateState: ({state}: Data.context) => {...state, phase: Adds},
  }),
  bindAbility({
    id: "later-stage",
    eventKind: ActionEffect,
    match: {abilityId: Many(laterStage.keys)},
    updateState: ({state, event}: Data.castContext) => {
      ...state,
      phase: laterStage.get(event.abilityId)->Option.getOr(state.phase),
    },
  }),
  bindAbility({
    id: "car-transfer-late",
    eventKind: StartsUsing,
    match: {abilityId: One("B28F")},
    updateState: ({state}: Data.context) => {
      ...state,
      phase: nextCar->Map.get(state.phase)->Option.getOr(state.phase),
    },
  }),
  bindAbility({
    id: "third-rail-move",
    eventKind: ActionEffect,
    match: {abilityId: One("B261")},
    alert: authoredAlert("global.move"),
  }),
  bindMarker({
    id: "later-tankbusters",
    eventKind: HeadMarker,
    match: {markerId: One("0157")},
    condition: ({event, world, state}: player) =>
      isTarget({event, world}) && (state.phase == Car3 || state.phase == Car4),
    response: tankBuster({}),
  }),
  timedCast("three-towers", "B250", "threeTowers", 15000.0),
  bindAbility({
    id: "four-towers",
    eventKind: StartsUsing,
    match: {abilityId: One("B284")},
    updateState: ({state}: Data.context) => {
      ...state,
      hailActorId: Null.null,
      findingHailActor: false,
    },
    alert: authoredAlert("fourTowers", ~options={...info, durationMs: 17100.0}),
  }),
  timedCast("five-towers", "B285", "fiveTowers", 17500.0),
  timedCast("final-towers", "B286", "finalTowers", 11000.0),
  timedCast("headlight", "B27A", "downThenUp", 9600.0),
  timedCast("thunderous-breath", "B277", "upThenDown", 9600.0),
]

let encounter = define({
  id: "dt-trial-doomtrain-ex",
  zoneId: Zone("51C"),
  initialState: Data.initialState,
  triggers: rules
  ->Array.concat(DoomtrainExtremeCars.rules)
  ->Array.concat(DoomtrainExtremeAdds.rules)
  ->Array.concat(DoomtrainExtremeHail.rules),
})
