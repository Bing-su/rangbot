open EncounterDefinition
module Compass = CompassGeometry
type state = MesoTerminalState.state

type actor = {matches: option<string> => bool}
type player = {matches: string => bool, hasCapability: string => bool, isRole: string => bool}
type world = {actor: string => actor, player: player}
type playerContext = {world: world}
type combatContext<'event> = {state: state, event: 'event, world: world}
type positionContext = {state: state, event: Compass.point}
type stateContext = {state: state}
type knockbackContext = {event: Compass.point}
type executioner = {sourceId: string, targetId: string, source: string}
type poison = {target: string}

let chirurgeon = "Chirurgeon General"
let cast = castFrom(chirurgeon)
let center: Compass.point = {x: 270.0, y: 12.0}

let isAssignedExecutioner = (state: state, world: world, sourceId) =>
  world.actor(sourceId).matches(state.executionerId->Null.toOption)
let assignedExecutioner = ({event, state, world}: combatContext<executioner>) =>
  isAssignedExecutioner(state, world, event.sourceId)

let collectSphere = ({event, state}: positionContext) => {
  let point: Compass.point = {x: Math.round(event.x), y: Math.round(event.y)}
  if state.spheres->Array.some(observed => observed.x == point.x && observed.y == point.y) {
    state
  } else {
    {...state, spheres: state.spheres->Array.concat([point])}
  }
}

let resolveSpheres = ({state}: stateContext): decision<state> => {
  let next = {...state, spheres: []}
  switch state.spheres {
  | [first, second] =>
    let key = if first.x == second.x && first.x != center.x {
      first.x < center.x ? "direction.E" : "direction.W"
    } else if first.y == second.y && first.y != center.y {
      first.y > center.y ? "direction.N" : "direction.S"
    } else {
      "global.dirUnknown"
    }
    {state: next, alerts: [authoredAlert(key)]}
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let cleanse = ({world}: combatContext<poison>) => world.player.hasCapability("cleanse")
let resolvePoison = ({event}: combatContext<poison>) => dict{"target": event.target}

let encounter = define({
  id: "dt-dungeon-meso-terminal",
  zoneId: Zone("50C"),
  initialState: MesoTerminalState.initialState,
  triggers: [
    DungeonArena.opening(Many(["1496", "1497", "1498"]), MesoTerminalState.initialState),
    cast("medicine-field", One("AB16"), aoe()),
    cast("biochemical-front", One("AB1A"), getBehind()),
    bindCastExtra({
      id: "pungent-aerosol",
      eventKind: StartsUsingExtra,
      match: {id: One("AB1F")},
      postRun: ({event}: knockbackContext) =>
        switch Compass.bearingRadians(center, event) {
        | None => {diagnostic: InsufficientEvidence}
        | Some(bearing) => {
            alerts: [
              authoredAlert(
                "knockbackFrom",
                ~options={...info, values: dict{"direction": Compass.direction4(bearing)}},
              ),
            ],
          }
        },
    }),
    bindCastExtra({
      id: "collect-sterile-spheres",
      eventKind: StartsUsingExtra,
      match: {id: One("AB1D")},
      updateState: collectSphere,
    }),
    bindAbility({
      id: "sterile-spheres",
      eventKind: StartsUsing,
      match: {abilityId: One("AB1D"), source: chirurgeon},
      task: {cancelOn: DungeonArena.cancelOnOpening},
      delayMs: Fixed(1000.0),
      suppressMs: Fixed(1000.0),
      postRun: resolveSpheres,
    }),
    cast("concentrated-dose", One("AB17"), tankBuster()),
    bindEffect({
      id: "poison",
      eventKind: GainsEffect,
      match: {effectId: One("838"), source: chirurgeon},
      condition: cleanse,
      alert: authoredAlert("cleanseTarget", ~options=info),
      resolve: resolvePoison,
    }),
    bindAbility({
      id: "shackles-of-fate",
      eventKind: StartsUsing,
      match: {abilityId: One("AA3D")},
      condition: ({event, world}: combatContext<executioner>) =>
        world.player.matches(event.targetId),
      updateState: ({event, state}: combatContext<executioner>) => {
        ...state,
        executionerId: Null.make(event.sourceId),
      },
    }),
    onCast("head-splitting-roar", {abilityId: One("AA3B"), source: "Hooded Headsman"}, aoe()),
    onCast(
      "chopping-block",
      {abilityId: One("AA4B")},
      callout("global.getOut"),
      ~condition=assignedExecutioner,
    ),
    onCast(
      "execution-wheel",
      {abilityId: One("AA4C")},
      callout("global.getIn"),
      ~condition=assignedExecutioner,
    ),
    onActionExecution(
      "flaying-flail",
      {abilityId: One("AA47")},
      callout("avoidFlails", ~options=info),
      ~condition=({state, world, event}) => isAssignedExecutioner(state, world, event.sourceId),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=1000.0,
    ),
    bindCombatant({
      id: "hellmaker-adds",
      eventKind: AddedCombatant,
      match: {npcBaseId: One("48D2")},
      condition: ({world}: playerContext) => world.player.isRole("dps"),
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("killAdds", ~options=info),
    }),
    bindAbility({
      id: "will-breaker",
      eventKind: StartsUsing,
      match: {abilityId: One("AF38")},
      condition: context =>
        assignedExecutioner(context) && context.world.player.hasCapability("silence"),
      alert: authoredAlert("interruptTarget"),
      resolve: ({event}: combatContext<executioner>) => dict{"name": event.source},
    }),
    onCast(
      "relentless-torment",
      {abilityId: One("AA45")},
      tankBuster(),
      ~condition=assignedExecutioner,
    ),
    bindEffect({
      id: "death-penalty",
      eventKind: GainsEffect,
      match: {effectId: Many(["11F2", "1441"])},
      condition: cleanse,
      alert: authoredAlert("cleanseTarget", ~options=alarm),
      resolve: resolvePoison,
    }),
    ...ImmortalRemains.rules,
  ],
})
