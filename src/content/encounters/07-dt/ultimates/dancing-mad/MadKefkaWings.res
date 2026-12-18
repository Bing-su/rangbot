open EncounterDefinition
open! MadState
module Rules = MadRules
let kefka = MadPhase.kefka
let inP2 = ({state}: context) => state.phase == P2
let directions16 = [
  "N",
  "NNE",
  "NE",
  "ENE",
  "E",
  "ESE",
  "SE",
  "SSE",
  "S",
  "SSW",
  "SW",
  "WSW",
  "W",
  "WNW",
  "NW",
  "NNW",
]
let trineDirections = ({first}: trines) => {
  let observed = first->Dict.valuesToArray
  let directions = directions16->Array.filter(direction => observed->Array.includes(direction))
  switch (directions->Array.get(0), directions->Array.get(1), directions->Array.get(2)) {
  | (Some(firstDir), Some(secondDir), Some(thirdDir)) =>
    Some(dict{"firstDir": firstDir, "secondDir": secondDir, "thirdDir": thirdDir})
  | _ => None
  }
}
let futureOrPast_postRun = ({event}: context) =>
  Rules.infoAlert(event.abilityId == "BAD2" ? "future" : "past")
let trineStart_condition = ({state} as context: context) =>
  inP2(context) && state.trines.startedAtMs->Null.toOption->Option.isNone
let trineStart_updateState = ({state, nowMs}: context) => {
  ...state,
  trines: {...state.trines, startedAtMs: Null.make(nowMs)},
}
let trinePositions_postRun = ({event, nowMs, state}: context): option<Rules.decision> => {
  let memory = memory(event)
  let trines = state.trines
  switch (event.change, MemoryFields.memoryNpcId(memory), MemoryFields.memoryPosition(memory)) {
  | ("Add", Some(("1EBFB2" | "1EBFB3") as kind), Some({x, y})) =>
    if Compass.absolute(x -. center.x) < 1.0 && Compass.absolute(y -. center.y) < 1.0 {
      let facing = Null.make(kind == "1EBFB2" ? East : West)
      Some({state: {...state, trines: {...trines, facing}}})
    } else {
      // The first set of three spawns within two seconds of the Trine action.
      switch (trines.startedAtMs->Null.toOption, Compass.bearingRadians(center, {x, y})) {
      | (Some(start), Some(bearing))
        if nowMs -. start < 2000.0 &&
        trines.first->Dict.keysToArray->Array.length < 3 &&
        !(trines.first->Dict.has(event.id)) =>
        let next = {...trines, first: Input.collect(trines.first, event.id, direction16(bearing))}
        let alerts =
          trineDirections(next)->Option.mapOr([], values => [
            authoredAlert("trinesLater", ~options={...Rules.info, durationMs: 12000.0, values}),
          ])
        Some({state: {...state, trines: next}, alerts})
      | _ => None
      }
    }
  | _ => None
  }
}
let wingsOfDestructionSide_postRun = ({event}: context) =>
  Rules.infoAlert(event.abilityId == "BACD" ? "global.goRight" : "global.goLeft")
let wingsOfDestructionTrines_postRun = ({state, world}: context) => {
  let wings = switch world.player.role() {
  | None => "unknown"
  | Some("tank") => state.trines.facing->Null.toOption->Option.mapOr("tank", facingKey)
  | Some(_) => "party"
  }
  let alert = switch trineDirections(state.trines) {
  | None => authoredAlert("wings." ++ wings)
  | Some(dirs) =>
    authoredAlert("wingsWithTrines", ~options={values: Input.collect(dirs, "wings", wings)})
  }
  Rules.alerts([alert])
}

let rules = [
  onCast("ultimate-embrace", {source: kefka, abilityId: One("C24C")}, sharedTankBuster()),
  onCast(
    "forsaken-raidwide",
    {source: kefka, abilityId: One("BABC")},
    bigAoe(~options={durationMs: 6700.0}, ()),
  ),
  bindAbility({
    id: "future-or-past",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: Many(["BAD2", "BAD3"])},
    postRun: futureOrPast_postRun,
  }),
  onCast("p2-light-of-judgment", {source: kefka, abilityId: One("BABD")}, bigAoe()),
  bindAbility({
    id: "trine-start",
    eventKind: ActionEffect,
    match: {source: kefka, abilityId: One("BADF")},
    condition: trineStart_condition,
    updateState: trineStart_updateState,
  }),
  Rules.observeMemory({
    id: "trine-positions",
    eventKind: CombatantMemory,
    condition: inP2,
    postRun: trinePositions_postRun,
  }),
  bindAbility({
    id: "wings-of-destruction-side",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: Many(["BACD", "BACE"])},
    postRun: wingsOfDestructionSide_postRun,
  }),
  bindAbility({
    id: "wings-of-destruction-trines",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("C487")},
    postRun: wingsOfDestructionTrines_postRun,
  }),
  bindAbility({
    id: "aero-iii-assault",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: One("C3F7")},
    alert: authoredAlert("global.getUnder"),
  }),
]
