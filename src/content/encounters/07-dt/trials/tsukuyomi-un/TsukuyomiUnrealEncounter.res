open EncounterDefinition

type moon = | @as("in") In | @as("out") Out
type moonlight = {lit: Null.t<int>, shadowed: Null.t<int>}
type state = {moon: Null.t<moon>, moonlight: moonlight}
type ability = {abilityId: string}
type abilityContext = {event: ability, state: state}
type effect = {effectId: string, targetId: string}
type effectContext = {state: state, event: effect, world: targetWorld}
type stateContext = {state: state}
type castTarget = {targetId: string, target: string}
type player = {isRole: string => bool}
type world = {player: player}
type tormentContext = {event: castTarget, world: world}
external asTargetWorld: world => targetWorld = "%identity"

let source = "Tsukuyomi"
let cast = castFrom(source)
let info = {severity: Info}
let emptyMoonlight = (): moonlight => {lit: Null.null, shadowed: Null.null}

let torment = ({event, world}: tormentContext): decision<state> => {
  let isPersonal = isTarget({event: {targetId: event.targetId}, world: asTargetWorld(world)})
  let alert = if isPersonal {
    authoredAlert("global.tankBusterOnYou")
  } else if world.player.isRole("tank") {
    authoredAlert("tankSwap", ~options={severity: Alarm})
  } else if world.player.isRole("healer") && event.target != "" {
    authoredAlert("global.tankBusterOnPlayer", ~options={values: dict{"player": event.target}})
  } else {
    authoredAlert("outOfFront", ~options=info)
  }
  {alerts: [alert]}
}

let blade = ({event, state}: abilityContext): decision<state> => {
  let left = event.abilityId == "B14E"
  let message = switch (left, state.moon->Null.toOption) {
  | (true, Some(In)) => "leftAndIn"
  | (true, Some(Out)) => "leftAndOut"
  | (true, None) => "global.goLeft"
  | (false, Some(In)) => "rightAndIn"
  | (false, Some(Out)) => "rightAndOut"
  | (false, None) => "global.goRight"
  }
  {alerts: [authoredAlert(message, ~options=info)]}
}

let progressMoonlight = ({state, event}: effectContext): decision<state> => {
  let lit = event.effectId == "602"
  let previous = lit ? state.moonlight.lit : state.moonlight.shadowed
  // The first gain after Selenomancy calls the opening move.
  let count = mod(previous->Null.getOr(3) + 1, 5)
  let moonlight: moonlight = {
    lit: Null.make(lit ? count : 0),
    shadowed: Null.make(lit ? 0 : count),
  }
  let next = {...state, moonlight}
  if count == 4 {
    {state: next, alerts: [authoredAlert(lit ? "moveToBlack" : "moveToWhite", ~options=info)]}
  } else {
    {state: next}
  }
}

let encounter = define({
  id: "dt-trial-tsukuyomi-un",
  zoneId: Zone("526"),
  initialState: () => {moon: Null.null, moonlight: emptyMoonlight()},
  triggers: [
    cast("reprimand", One("B12E"), aoe()),
    cast("nightfall-gun", One("B130"), callout("global.stackMarker")),
    cast("nightfall-spear", One("B131"), callout("global.rolePositions", ~options=info)),
    bindAbility({
      id: "torment-unto-death",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B12F", "B16A"]), source},
      postRun: torment,
    }),
    bindEffect({
      id: "moon-phase",
      eventKind: GainsEffect,
      match: {effectId: Many(["5FF", "600"]), target: source},
      updateState: ({event, state}: effectContext) => {
        ...state,
        moon: Null.make(event.effectId == "5FF" ? Out : In),
      },
    }),
    bindAbility({
      id: "moon-blade",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B14E", "B14F"]), source},
      postRun: blade,
    }),
    bindMarker({
      id: "meteor",
      eventKind: HeadMarker,
      match: {markerId: One("0083")},
      condition: isTarget,
      alert: authoredAlert("meteorOnYou", ~options={severity: Alarm}),
    }),
    bindMarker({
      id: "lunacy-stack",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      alert: authoredAlert("global.stackMarker"),
    }),
    bindMarker({
      id: "hagetsu-spread",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      condition: isTarget,
      response: spread(),
    }),
    bindBattleTalk({
      id: "dance-of-the-dead",
      eventKind: BattleTalk2,
      match: {instanceContentTextId: One("4C41")},
      response: aoe(),
    }),
    bindAbility({
      id: "supreme-selenomancy",
      eventKind: ActionEffect,
      match: {abilityId: One("B169"), source},
      suppressMs: Fixed(5000.0),
      updateState: ({state}: stateContext) => {...state, moonlight: emptyMoonlight()},
    }),
    bindEffect({
      id: "moonlight-stacks",
      eventKind: GainsEffect,
      match: {effectId: Many(["602", "603"])},
      condition: ({event, world}: effectContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      postRun: progressMoonlight,
    }),
  ],
})
