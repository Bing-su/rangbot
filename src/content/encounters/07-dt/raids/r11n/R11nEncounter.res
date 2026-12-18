open EncounterDefinition
module Compass = CompassGeometry

type state = {
  trophyActive: bool,
  models: dict<string>,
  links: dict<string>,
  vertical: int,
  horizontal: int,
}
type ability = {sourceId: string, abilityId: string}
type player = {matches: string => bool, isRole: string => bool}
type world = {player: player}
type context<'event> = {state: state, event: 'event, world: world}
type stateContext = {state: state}
type model = {id: string, param1: string}
type tether = {sourceId: string, targetId: string}
type heading = {heading: float}
type point = {x: float, y: float}
type playerContext = {world: world}
type target = {targetId: string, target: string, sourceId?: string}
type targetContext = {event: target, world: world}

@module("#src/content/Responses.res.js") @scope("responses")
external targetedStack: calloutOptions => response<targetContext, state> = "stack"

let boss = "The Tyrant"
let cast = castFrom(boss)
let info = {severity: Info}
let weaponModels = [("11D1", "sword"), ("11D2", "axe"), ("11D3", "scythe")]
let weapons = Map.fromArray(weaponModels)
let modelMatch: extraControlMatch = {
  category: One("0197"),
  param1: Many(weaponModels->Array.map(((id, _)) => id)),
}
let initialState = () => {
  trophyActive: false,
  models: Dict.make(),
  links: Dict.make(),
  vertical: 0,
  horizontal: 0,
}

let noteModel = ({state, event}: context<model>) => {
  let models = Dict.copy(state.models)
  models->Dict.set(event.id, weapons->Map.get(event.param1)->Option.getOr("unknown"))
  {...state, models}
}

let noteLink = ({state, event}: context<tether>) => {
  let links = Dict.copy(state.links)
  links->Dict.set(event.sourceId, event.targetId)
  {...state, links}
}

let linkedWeapons = (source, links) =>
  links
  ->Dict.get(source)
  ->Option.flatMap(first =>
    links
    ->Dict.get(first)
    ->Option.flatMap(second =>
      links
      ->Dict.get(second)
      ->Option.flatMap(
        third =>
          Set.fromArray([source, first, second, third])->Set.size == 4
            ? Some((first, second, third))
            : None,
      )
    )
  )

let weaponOrder = ({event, state}: context<ability>): decision<state> => {
  let durationMs = 15000.0
  let weapon = id => state.models->Dict.get(id)->Option.getOr("unknown")
  switch linkedWeapons(event.sourceId, state.links) {
  | None => {
      alerts: [authoredAlert("unknown", ~options={durationMs: durationMs})],
      diagnostic: InsufficientEvidence,
    }
  | Some((first, second, third)) => {
      alerts: [
        authoredAlert(
          "combo",
          ~options={
            durationMs,
            values: dict{"first": weapon(first), "second": weapon(second), "third": weapon(third)},
          },
        ),
      ],
    }
  }
}

let weaponRules = [
  bindAbility({
    id: "trophy-start",
    eventKind: StartsUsing,
    match: {abilityId: Many(["B3CC", "B7EB"]), source: boss},
    updateState: ({state, event}: context<ability>) => {
      ...state,
      trophyActive: state.trophyActive || event.abilityId == "B7EB",
      models: Dict.make(),
      links: Dict.make(),
    },
  }),
  bindExecution({
    id: "trophy-recovery",
    eventKind: ActionExecution,
    match: {abilityId: Many(["B7EB", "B7EC"]), source: boss},
    condition: ({state}: stateContext) => !state.trophyActive,
    updateState: ({state}: stateContext) => {
      ...state,
      trophyActive: true,
      models: Dict.make(),
      links: Dict.make(),
    },
  }),
  bindExtraControl({
    id: "weapon-model",
    eventKind: ActorControlExtra,
    match: modelMatch,
    condition: ({state}: context<model>) => !state.trophyActive,
    updateState: noteModel,
  }),
  bindTether({
    id: "weapon-link",
    eventKind: Tether,
    match: {id: One("00F9")},
    condition: ({state, event}: context<tether>) =>
      !state.trophyActive &&
      EncounterActors.isNpc(event.sourceId) &&
      EncounterActors.isNpc(event.targetId),
    updateState: noteLink,
  }),
  bindAbility({
    id: "assault-evolved",
    eventKind: StartsUsing,
    match: {abilityId: One("B3CD"), source: boss},
    condition: ({state}: context<ability>) => !state.trophyActive,
    postRun: weaponOrder,
  }),
  bindExtraControl({
    id: "ultimate-trophy",
    eventKind: ActorControlExtra,
    match: modelMatch,
    condition: ({state}: context<model>) => state.trophyActive,
    delayMs: Fixed(2400.0),
    postRun: ({event}: context<model>) => {
      let key = weapons->Map.get(event.param1)->Option.mapOr("unknown", weapon => "next." ++ weapon)
      {alerts: [authoredAlert(key)]}
    },
  }),
]

let collectDomination = ({state, event}: context<heading>) =>
  switch Compass.direction8(Compass.headingBearingRadians(event.heading)) {
  | "N" | "S" => {...state, vertical: state.vertical + 1}
  | "E" | "W" => {...state, horizontal: state.horizontal + 1}
  | _ => state
  }

let announceDomination = ({state}: stateContext): decision<state> => {
  let key = if state.vertical == 1 {
    "northSouth"
  } else if state.horizontal == 1 {
    "eastWest"
  } else {
    "unknownAvoid"
  }
  {alerts: [authoredAlert(key, ~options=info)]}
}

let avalanche = (id, abilityId, key) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId, source: boss},
    delayMs: Computed(ReactionTiming.beforeCastEnds(6000.0)),
    alert: authoredAlert(key, ~options=info),
  })

let encounter = define({
  id: "dt-raid-r11n",
  zoneId: Zone("52C"),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: [
    ...weaponRules,
    cast("raidwide", Many(["B3B6", "B3D1"]), aoe()),
    cast("axe", One("B3BA"), callout("axe", ~options=info)),
    cast("scythe", One("B3BC"), callout("global.getIn")),
    cast("sword", One("B3BE"), callout("global.intercards")),
    bindMarker({
      id: "void-stardust",
      eventKind: HeadMarker,
      match: {markerId: One("0276")},
      condition: isTarget,
      alert: authoredAlert("stardust", ~options=info),
    }),
    bindCastExtra({
      id: "domination-collect",
      eventKind: StartsUsingExtra,
      match: {id: One("B7B9")},
      updateState: collectDomination,
    }),
    bindAbility({
      id: "domination-call",
      eventKind: StartsUsing,
      match: {abilityId: One("B7B9"), source: boss},
      delayMs: Fixed(500.0),
      suppressMs: Fixed(1000.0),
      postRun: announceDomination,
    }),
    bindMarker({
      id: "raw-steel-buster",
      eventKind: HeadMarker,
      match: {markerId: One("0258")},
      condition: ({event, world}: targetContext) =>
        world.player.isRole("tank") || world.player.matches(event.targetId),
      response: sharedTankBuster(),
    }),
    bindMarker({
      id: "raw-steel-spread",
      eventKind: HeadMarker,
      match: {markerId: One("0137")},
      condition: isTarget,
      response: spread(),
    }),
    cast("charybdistopia", One("B3D7"), callout("hpToOne", ~options=info)),
    bindAbility({
      id: "one-and-only",
      eventKind: StartsUsing,
      match: {abilityId: One("B3DC"), source: boss},
      delayMs: Computed(ReactionTiming.beforeCastEnds(5000.0)),
      response: aoe(),
    }),
    bindAbility({
      id: "cosmic-kiss",
      eventKind: StartsUsing,
      match: {abilityId: One("B3DE"), source: "Comet"},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("global.getTowers", ~options=info),
    }),
    bindTether({
      id: "foregone-fatality",
      eventKind: Tether,
      match: {id: One("0164")},
      suppressMs: Fixed(9000.0),
      postRun: ({world}: playerContext) => {
        let severity = world.player.isRole("tank") ? Alert : Info
        {alerts: [authoredAlert("global.tankTethers", ~options={severity: severity})]}
      },
    }),
    bindMarker({
      id: "massive-meteor",
      eventKind: HeadMarker,
      match: {markerId: One("013E")},
      postRun: ({event, world} as context: targetContext) => {
        let options =
          !world.player.matches(event.targetId) && world.player.isRole("tank") ? info : {}
        targetedStack(options).evaluate(context)
      },
    }),
    cast("double-tyrannhilation", One("B3E5"), callout("hide")),
    cast("flatliner", One("B3E8"), callout("flatliner", ~options=info)),
    cast("majestic-meteor", One("B3E9"), callout("puddles", ~options=info)),
    bindCastExtra({
      id: "mammoth-meteor",
      eventKind: StartsUsingExtra,
      match: {id: One("B3EC")},
      suppressMs: Fixed(1000.0),
      postRun: ({event}: context<point>) =>
        if event.x == 100.0 || event.y == 100.0 {
          {diagnostic: InsufficientEvidence}
        } else {
          let opposite = event.x > 100.0 != (event.y > 100.0)
          {alerts: [authoredAlert(opposite ? "nwse" : "nesw", ~options=info)]}
        },
    }),
    bindAbility({
      id: "explosion",
      eventKind: StartsUsing,
      match: {abilityId: One("B3ED"), source: boss},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("knockbackTowers"),
    }),
    cast("avalanche-west", Many(["B3F3", "B3F5"]), callout("westTower", ~options=info)),
    cast("avalanche-east", Many(["B3EF", "B3F1"]), callout("eastTower", ~options=info)),
    avalanche("avalanche-north", Many(["B3F0", "B3F6"]), "north"),
    avalanche("avalanche-south", Many(["B3F2", "B3F4"]), "south"),
    cast("heartbreak-kick", One("B3FF"), callout("towerStack", ~options={durationMs: 9000.0})),
    bindMarker({
      id: "great-wall-of-fire",
      eventKind: HeadMarker,
      match: {markerId: One("0256")},
      response: sharedTankBuster(),
    }),
  ],
})
