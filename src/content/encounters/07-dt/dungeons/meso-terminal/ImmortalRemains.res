open EncounterDefinition
module Compass = CompassGeometry
module Query = PositionQueryFields
type state = MesoTerminalState.state
type stateContext = {state: state}
type bombardmentContext = {state: state, query: option<Query.outcome>}
type ability = {abilityId: string}
type executionContext = {event: ability}
type orientation = {heading: float, y: float}
type orientationContext = {event: orientation, state: state}

let remains = "Immortal Remains"
let cast = castFrom(remains)
let preservedTerrors = Query.npc({bnpcId: 18624.0, maxAgeMs: 1000.0, timeoutMs: 1000.0})

let northTerrorSide = positions => {
  let sides = Set.make()
  positions->Array.forEach(({x, y}: Query.sample) => {
    let absX = Math.round(Math.abs(x))
    let row = Math.round(y)
    if (absX == 10.0 && row == -13.0) || (absX == 17.0 && row == -12.0) {
      sides->Set.add(x < 0.0 ? "W" : "E")
    }
  })
  switch sides->Set.values->Array.fromIterator {
  | [side] => Some(side)
  | _ => None
  }
}

let terrorSide = query => Query.positions(query)->Option.flatMap(northTerrorSide)
let afterStorm = ({state}: bombardmentContext) => state.bombardment == MesoTerminalState.AfterStorm

let finishBombardment = state => {
  ...state,
  MesoTerminalState.bombardment: Done,
  bombardmentSide: Null.null,
}

let clearLightning = ({state}: stateContext) => {
  ...state,
  diagonal: Null.null,
  orthogonal: Null.null,
}

let collectLightning = ({event, state}: orientationContext) => {
  let facing = Compass.direction8(Compass.headingBearingRadians(event.heading))
  switch facing {
  | "NE" | "SW" => {...state, diagonal: Null.make("NE-SW")}
  | "NW" | "SE" => {...state, diagonal: Null.make("NW-SE")}
  | "N" | "S" => {...state, orthogonal: Null.make("vertical")}
  | _ => {...state, orthogonal: Null.make(event.y < 0.0 ? "north" : "south")}
  }
}

let warnLightning = ({state} as context: stateContext): decision<state> => {
  let next = clearLightning(context)
  switch (state.orthogonal->Null.toOption, state.diagonal->Null.toOption) {
  | (Some("vertical"), Some(diagonal)) => {
      state: next,
      alerts: [authoredAlert(diagonal == "NE-SW" ? "leanRight" : "leanLeft")],
    }
  | (Some(orthogonal), Some(diagonal)) =>
    let southSafe = orthogonal == "north"
    let southeastSafe = diagonal == "NE-SW"
    let westSafe = southSafe != southeastSafe
    let direction = (southSafe ? "S" : "N") ++ (westSafe ? "W" : "E")
    {state: next, alerts: [authoredAlert("direction." ++ direction)]}
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let rules = [
  cast("recollection", One("AB31"), aoe()),
  bindAbility({
    id: "memory-of-the-storm",
    eventKind: StartsUsing,
    match: {abilityId: One("AB2D"), source: remains},
    updateState: ({state}: stateContext) =>
      state.bombardment == MesoTerminalState.BeforeStorm
        ? {...state, bombardment: AfterStorm}
        : state,
    alert: authoredAlert("global.stackMarker"),
  }),
  cast("memory-of-the-pyre", One("AB30"), tankBuster()),
  bindExecution({
    id: "turmoil",
    eventKind: ActionExecution,
    match: {abilityId: Many(["AB26", "AB27"]), source: remains},
    postRun: ({event}: executionContext) => {
      alerts: [authoredAlert(event.abilityId == "AB26" ? "direction.E" : "direction.W")],
    },
  }),
  bindEffectPosition({
    id: "first-bombardment-collect",
    eventKind: GainsEffect,
    match: {effectId: One("9F8")},
    condition: afterStorm,
    guard: afterStorm,
    suppressMs: Fixed(1000.0),
    task: {cancelOn: DungeonArena.cancelOnOpening},
    request: _ => Some(preservedTerrors),
    postRun: ({query, state}: bombardmentContext) => {
      state: {...state, bombardmentSide: terrorSide(query)->Null.fromOption},
    },
  }),
  bindEffect({
    id: "first-bombardment",
    eventKind: GainsEffect,
    match: {effectId: One("9F8")},
    condition: afterStorm,
    guard: afterStorm,
    task: {cancelOn: DungeonArena.cancelOnOpening},
    delayMs: Fixed(1000.0),
    suppressMs: Fixed(1000.0),
    postRun: ({state}: bombardmentContext) => {
      let alert = switch state.bombardmentSide->Null.toOption {
      | None => authoredAlert("global.dirUnknown")
      | Some(direction) =>
        authoredAlert("bombardmentSide", ~options={values: dict{"direction": direction}})
      }
      {state: finishBombardment(state), alerts: [alert]}
    },
  }),
  bindPositionExecution({
    id: "impression-bombardment",
    eventKind: ActionExecution,
    match: {abilityId: One("AB29"), source: remains},
    updateState: ({state}: bombardmentContext) => finishBombardment(state),
    task: {cancelOn: DungeonArena.cancelOnOpening},
    delayMs: Fixed(1000.0),
    suppressMs: Fixed(1000.0),
    request: _ => Some(preservedTerrors),
    postRun: ({query}: bombardmentContext) => {
      let alert = switch terrorSide(query) {
      | None => authoredAlert("global.dirUnknown")
      | Some(side) =>
        authoredAlert(
          "bombardmentKnockback",
          ~options={values: dict{"direction": side == "W" ? "NW" : "NE"}},
        )
      }
      {alerts: [alert]}
    },
  }),
  bindAbility({
    id: "memento",
    eventKind: StartsUsing,
    match: {abilityId: One("AB21"), source: remains},
    updateState: clearLightning,
  }),
  bindExecution({
    id: "keraunography-resolved",
    eventKind: ActionExecution,
    match: {abilityId: One("B078"), source: remains},
    updateState: clearLightning,
  }),
  bindCastExtra({
    id: "collect-keraunography",
    eventKind: StartsUsingExtra,
    match: {id: One("AB25")},
    updateState: collectLightning,
  }),
  bindAbility({
    id: "keraunography",
    eventKind: StartsUsing,
    match: {abilityId: One("AB25"), source: remains},
    task: {cancelOn: DungeonArena.cancelOnOpening},
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    postRun: warnLightning,
  }),
]
