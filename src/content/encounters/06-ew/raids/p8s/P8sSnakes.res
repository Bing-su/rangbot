open EncounterDefinition
module Fight = P8sState
module Compass = Fight.Compass
type state = Fight.state
type context = Fight.context
type event = Fight.event
type gorgon = Fight.gorgon
type snakeTarget = Fight.snakeTarget
let center = Fight.center

let direction8 = CompassGeometry.direction8
let directions8 = CompassGeometry.directions8
let octant = position => Compass.bearingRadians(center, position)->Option.map(direction8)

let gorgonDirections = gorgons => {
  let directions =
    gorgons->Array.filterMap((gorgon: gorgon) => octant(gorgon.position))->Set.fromArray
  let sorted = directions8->Array.filter(direction => directions->Set.has(direction))
  if sorted->Array.length != gorgons->Array.length {
    None
  } else {
    switch sorted {
    | [_, _, _, _] =>
      Some(
        authoredAlert(
          sorted->Array.includes("N") ? "lookIntercards" : "lookCardinals",
          ~options=info,
        ),
      )
    | [dir1, dir2] =>
      Some(authoredAlert("gorgons", ~options={...info, values: dict{"dir1": dir1, "dir2": dir2}}))
    | _ => None
    }
  }
}

let gaze = ("D17", #Gaze)
let firstDebuffs = matchEffects([("BBC", #Order(1)), ("BBD", #Order(2)), gaze, ("CFE", #Poison)])
let secondDebuffs = matchEffects([gaze, ("D18", #Shriek), ("CFF", #Stack)])
let snakeDebuffs =
  firstDebuffs.keys->Array.concat(secondDebuffs.keys)->Set.fromArray->Set.values->Array.fromIterator

let collectDebuff = (target: snakeTarget, event: event, second) =>
  if second {
    switch secondDebuffs.get(event.effectId) {
    | Some(#Gaze) => {...target, earlyGaze: event.durationMs < 24000.0}
    | Some(#Shriek) => {...target, secondEffect: "shriek"}
    | Some(#Stack) => {...target, secondEffect: "stack"}
    | None => target
    }
  } else {
    switch firstDebuffs.get(event.effectId) {
    | Some(#Order(order)) => {...target, firstOrder: order}
    | Some(#Gaze) => {...target, firstEffect: "gaze"}
    | Some(#Poison) => {...target, firstEffect: "poison"}
    | None => target
    }
  }

let selfTarget = ({state, world}: context) =>
  world.player.id->Option.flatMap(id => state.snakeTargets->Dict.get(id))
let firstSnakeAlerts = (context: context) =>
  switch selfTarget(context) {
  | Some(own) =>
    switch (own.firstOrder, own.firstEffect) {
    | (Some(order), Some(effect)) =>
      let partner =
        context.state.snakeTargets
        ->Dict.toArray
        ->Array.find(((id, target)) =>
          !context.world.player.matches(id) &&
          target.firstOrder == Some(order) &&
          target.firstEffect == Some(effect)
        )
      let player = partner->Option.mapOr("???", ((_, target)) => target.name)
      [
        authoredAlert(
          "snake." ++ Int.toString(order) ++ "-" ++ effect,
          ~options={
            severity: order == 1 ? Alert : Info,
            values: dict{"player": player},
          },
        ),
      ]
    | _ => []
    }
  | None => []
  }

let secondSnakeAlerts = (context: context) =>
  switch selfTarget(context) {
  | Some(own) =>
    switch own.earlyGaze {
    | None => []
    | Some(early) =>
      let friends =
        context.state.snakeTargets
        ->Dict.toArray
        ->Array.filterMap(((id, target)) =>
          if (
            !context.world.player.matches(id) &&
            target.earlyGaze->Option.isSome &&
            target.secondEffect == own.secondEffect
          ) {
            Some(target.name)
          } else {
            None
          }
        )
      let alert = authoredAlert(
        early ? "snake.early-gaze" : "snake.late-gaze",
        ~options={durationMs: 6000.0},
      )
      let options: calloutOptions = {severity: Info, durationMs: 6000.0}
      switch own.secondEffect {
      | Some(effect) =>
        let player = friends->Array.get(0)->Option.getOr("???")
        [alert, silentAlert("snake." ++ effect, {...options, values: dict{"player": player}})]
      | None =>
        switch (friends->Array.get(0), friends->Array.get(1), friends->Array.get(2)) {
        | (Some(player1), Some(player2), Some(player3)) => [
            alert,
            silentAlert(
              "snake.no-debuff",
              {
                ...options,
                values: dict{"player1": player1, "player2": player2, "player3": player3},
              },
            ),
          ]
        | _ => [alert]
        }
      }
    }
  | None => []
  }

let unknownGorgon = ({state, event}: context) =>
  event.npcNameId == "11517" &&
  event.npcBaseId == "15052" &&
  !(state.gorgons->Array.some(gorgon => gorgon.id == event.id))

let collectGorgon = ({state, event}: context) =>
  switch (Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(x), Some(y)) =>
    let gorgon: gorgon = {id: event.id, position: {x, y}}
    {...state, gorgons: state.gorgons->Array.concat([gorgon])}
  | _ => state
  }

let warnGorgons = ({state}: context): decision<state> => {
  let sorted = state.gorgons->Array.toSorted((left, right) => String.compare(left.id, right.id))
  let count = state.gorgonWave < 2 ? 2 : 4
  let alert =
    sorted->Array.length < count ? None : gorgonDirections(sorted->Array.slice(~start=-count))
  {
    state: {...state, gorgonWave: state.gorgonWave + 1, gorgons: sorted->Array.slice(~end=-count)},
    alerts: alert->Option.mapOr([], alert => [alert]),
  }
}

let rememberDebuff = ({state, event}: context) => {
  let old = state.snakeTargets->Dict.get(event.targetId)->Option.getOr({name: event.target})
  let targets = Dict.copy(state.snakeTargets)
  targets->Dict.set(event.targetId, collectDebuff(old, event, state.secondSnakes))
  {...state, snakeTargets: targets}
}

let firstSnakes = ({state}: context) => !state.secondSnakes
let secondSnakes = ({state}: context) => state.secondSnakes
let warnFirstSnakes = (context: context): decision<state> => {
  state: {...context.state, secondSnakes: true, snakeTargets: Dict.make()},
  alerts: firstSnakeAlerts(context),
}
let warnSecondSnakes = context => {alerts: secondSnakeAlerts(context)}

let rules = [
  bindCombatantObserver({
    id: "gorgon-collect",
    eventKind: AddedCombatant,
    condition: unknownGorgon,
    updateState: collectGorgon,
  }),
  bindAbility({
    id: "gorgon-location",
    eventKind: StartsUsing,
    match: {abilityId: One("792B")},
    suppressMs: Fixed(1000.0),
    postRun: warnGorgons,
  }),
  bindEffect({
    id: "snake-debuff-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(snakeDebuffs)},
    updateState: rememberDebuff,
  }),
  bindEffect({
    id: "first-snake-assignments",
    eventKind: GainsEffect,
    match: {effectId: Many(firstDebuffs.keys)},
    condition: firstSnakes,
    delayMs: Fixed(300.0),
    suppressMs: Fixed(1000.0),
    postRun: warnFirstSnakes,
  }),
  bindEffect({
    id: "second-snake-assignments",
    eventKind: GainsEffect,
    match: {effectId: Many(secondDebuffs.keys)},
    condition: secondSnakes,
    delayMs: Fixed(300.0),
    suppressMs: Fixed(1000.0),
    postRun: warnSecondSnakes,
  }),
]
