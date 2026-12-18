open EncounterDefinition

type state = {blazing: bool, marked: array<string>, withForce: bool}
type stateContext = {state: state}
type player = {
  id: option<string>,
  matches: string => bool,
  isRole: string => bool,
  isJob: string => bool,
  role: unit => option<string>,
  hasCapability: string => bool,
}
type world = {player: player}
type worldContext = {world: world}
type markerContext = {state: state, event: targetEvent, world: world}
type actorEvent = {targetId: string, source: string}
type actorContext = {event: actorEvent, world: world}
type headingEvent = {heading: float}
type headingContext = {event: headingEvent, state: state}
type ability = {abilityId: string}
type abilityContext = {event: ability}
type cueInfo = {player: player}
type cueMessage = {messageKey: string, values: dict<string>}
type cueResolve = {resolve: cueInfo => cueMessage}
type byName = {name: abilities}

@module("#src/content/Responses.res.js") external tankOrBlueMage: player => bool = "tankOrBlueMage"
@val @scope("Object")
external withResolve: (dict<unit>, authoredAlert, cueResolve) => authoredAlert = "assign"
external asTargetWorld: world => targetWorld = "%identity"
external bindSummon: decisionRule<combatantEvent, byName, 'context, 'state> => trigger = "%identity"

let source = "Seiryu"
let cast = castFrom(source)
let info = {severity: Info}
let alarm = {severity: Alarm}
let cardinals = ["N", "E", "S", "W"]

let support = player => {
  let role = player.role()
  role == Some("tank") || role == Some("healer")
}

let risingMarker = bindMarker({
  id: "serpent-ascending-markers",
  eventKind: HeadMarker,
  match: {markerId: One("00A9")},
  condition: ({state, event}: markerContext) =>
    state.blazing && !(state.marked->Array.includes(event.targetId)),
  postRun: ({state, event, world}: markerContext) => {
    let marked = state.marked->Array.concat([event.targetId])
    let next = {...state, marked}
    let player = world.player
    if player.matches(event.targetId) {
      let assigned = support(player) ? "spreadDpsTowers" : "spreadSupportTowers"
      let message = player.role()->Option.isNone ? "global.spread" : assigned
      {state: next, alerts: [authoredAlert(message, ~options=info)]}
    } else if (
      marked->Array.length != 4 || player.id->Option.isNone || marked->Array.some(player.matches)
    ) {
      {state: next}
    } else {
      let assigned = support(player) ? "getSupportTower" : "getDpsTower"
      let message = player.role()->Option.isNone ? "global.getTowers" : assigned
      {state: next, alerts: [authoredAlert(message, ~options=alarm)]}
    }
  },
})

let snakes = bindCastExtra({
  id: "find-snakes",
  eventKind: StartsUsingExtra,
  match: {id: One("ABEE")},
  postRun: ({event, state}: headingContext) => {
    // ACT heading is the serpent's facing. The safe side is the opposite cardinal.
    let bearing = CompassGeometry.headingBearingRadians(event.heading)
    let index = Float.mod(Math.round(bearing /. (CompassGeometry.pi /. 2.0) +. 2.0), 4.0)
    let alert = switch CompassGeometry.directionAtOption(cardinals, index) {
    | Some(("E" | "W") as dir) =>
      let message = state.withForce ? "knockbackTowardSnakes" : "goTowardSnakes"
      authoredAlert(message, ~options={...alarm, values: dict{"dir": dir}})
    | _ =>
      let message = state.withForce ? "knockbackTowardUnknownSnakes" : "goTowardUnknownSnakes"
      authoredAlert(message, ~options=alarm)
    }
    {state: {...state, withForce: true}, alerts: [alert]}
  },
})

let kanabo = withResolve(
  Dict.make(),
  authoredAlert("kanaboTether"),
  {
    resolve: ({player}) => {
      messageKey: "kanaboTether",
      values: dict{"duty": tankOrBlueMage(player) ? "take" : "avoid"},
    },
  },
)

let markBlazing = ({state}: stateContext) => {...state, blazing: true}

let encounter = define({
  id: "dt-trial-seiryu-un",
  zoneId: Zone("516"),
  initialState: () => {blazing: false, marked: [], withForce: false},
  triggers: [
    bindTimelineCue({
      id: "forbidden-arts-groups",
      on: {
        kind: TimelineCue,
        eventId: Many(["fight/main/forbidden-arts-1-5898", "fight/main/forbidden-arts-1-7686"]),
        beforeMs: 4000.0,
      },
      alert: authoredAlert("global.healerGroups", ~options=info),
    }),
    bindTimelineCue({
      id: "forbidden-arts-line-stack",
      on: {
        kind: TimelineCue,
        eventId: Many(["fight/main/forbidden-arts-4943", "fight/main/forbidden-arts-4963"]),
        beforeMs: 1000.0,
        suppressMs: 10000.0,
      },
      alert: authoredAlert("global.stackMarker", ~options=info),
    }),
    bindTimelineCue({
      id: "kanabo-tether",
      on: {
        kind: TimelineCue,
        eventId: Many(["fight/opening/kanabo-895", "fight/main/kanabo-6675"]),
        beforeMs: 7000.0,
      },
      alert: kanabo,
    }),
    CastActionGroup.bind({
      id: "blazing-aramitama",
      eventGroup: "blazing-aramitama",
      match: {source: source},
      events: {
        cast: {match: {abilityId: One("ABDB")}, updateState: markBlazing},
        effect: {match: {abilityId: One("ABDB")}, updateState: markBlazing},
      },
    }),
    cast("fifth-element", One("ABBA"), aoe()),
    bindAbility({
      id: "cursekeeper-swap",
      eventKind: StartsUsing,
      match: {abilityId: One("ABC9"), source},
      postRun: ({event, world}: actorContext) => {
        let personal = isTarget({event: {targetId: event.targetId}, world: asTargetWorld(world)})
        if personal {
          {alerts: [authoredAlert("tankSwap")]}
        } else if world.player.isRole("tank") {
          {alerts: [authoredAlert("swapThenBuster")]}
        } else {
          {}
        }
      },
    }),
    bindAbility({
      id: "infirm-soul",
      eventKind: StartsUsing,
      match: {abilityId: One("ABC9"), source},
      condition: ({world}: worldContext) => !world.player.isRole("tank"),
      delayMs: Fixed(3000.0),
      alert: authoredAlert("awayFromTanks"),
    }),
    bindAbility({
      id: "serpent-ascending",
      eventKind: StartsUsing,
      match: {abilityId: One("AC02"), source},
      updateState: ({state}: stateContext) => {...state, marked: []},
      delayMs: Fixed(1000.0),
      alert: authoredAlert("global.baitPuddles", ~options=info),
    }),
    risingMarker,
    onActionEffect(
      "handprint-east",
      {abilityId: One("ABDC"), source: "Yama-no-shiki"},
      callout("getEast"),
    ),
    onActionEffect(
      "handprint-west",
      {abilityId: One("ABDD"), source: "Yama-no-shiki"},
      callout("getWest"),
    ),
    snakes,
    bindAbility({
      id: "interrupt",
      eventKind: StartsUsing,
      match: {abilityId: One("ABEB"), source: "Numa-no-shiki"},
      condition: ({world}: actorContext) => world.player.hasCapability("silence"),
      resolve: ({event}: actorContext) => dict{"name": event.source},
      alert: authoredAlert("interruptTarget"),
    }),
    bindSummon({
      id: "ao-no-shiki-stack",
      eventKind: AddedCombatant,
      match: {name: Many(["Ao-no-shiki", "Ao-No-Shiki"])},
      postRun: ({world}: worldContext) => {
        let message = support(world.player) ? "stackSouth" : "stackIfNoTether"
        {alerts: [authoredAlert(message, ~options=info)]}
      },
    }),
    cast("sigil-single-out", One("ABF8"), callout("global.getOut", ~options=info)),
    bindAbility({
      id: "sigil-order",
      eventKind: StartsUsing,
      match: {abilityId: Many(["ABFC", "ABFA"]), source},
      postRun: ({event}: abilityContext) => {
        let message = event.abilityId == "ABFC" ? "inThenOut" : "outThenIn"
        {alerts: [authoredAlert(message, ~options=info)]}
      },
    }),
    bindAbility({
      id: "sigil-second-move",
      eventKind: StartsUsing,
      match: {abilityId: Many(["ABFC", "ABFA"]), source},
      delayMs: Fixed(2700.0),
      postRun: ({event}: abilityContext) => {
        let message = event.abilityId == "ABFC" ? "global.getOut" : "global.getIn"
        {alerts: [authoredAlert(message, ~options=info)]}
      },
    }),
    bindAbility({
      id: "swim-sprint",
      eventKind: StartsUsing,
      match: {abilityId: One("ABC2")},
      delayMs: Fixed(28000.0),
      alert: authoredAlert("sprint"),
    }),
  ],
})
