open EncounterDefinition
module Position = ActorPositionEvidence
module Wave = XtremesWave

type worldPlayer = {id: option<string>, matches: string => bool}
type combatStart
type world = {
  player: worldPlayer,
  actorPosition: Position.read,
  combatStart: unit => option<combatStart>,
}
type element = | @as("fire") Fire | @as("water") Water
type snaking = Unseen | Opening | Round(int) | Unknown
type state = {
  wave: Null.t<Wave.cardinal>,
  snaking: snaking,
  snakeMid: Null.t<element>,
}
type context<'event> = {event: 'event, state: state, world: world}
type marker = {markerId: string, targetId: string, data0?: string}
type tether = {targetId: string, sourceId: string}
type cast = {castTimeMs: float}
type mist = {id: string}
type pattern = {location: string}
type shift = {x: float, y: float}

let snakingStart = One("B5A1")
let redHot = "Red Hot"
let hotCast = castFrom(redHot)
let snakeMarkers = matchMarkers([("027B", Water), ("027C", Fire), ("0295", Water), ("0296", Fire)])

let initialState = () => {
  wave: Null.null,
  snaking: Unseen,
  snakeMid: Null.null,
}

let seekDirection = (snaking, element, middle) =>
  switch (snaking, middle->Null.toOption) {
  | (Unseen | Opening | Unknown, _) | (Round(3), None) => "unknown"
  | (Round(3), Some(middle)) if element == middle => "middle"
  | (Round(round), _) =>
    let index = round + (element == Fire ? 4 : 0)
    CompassGeometry.directions8->Array.get(index)->Option.getOr("unknown")
  }

let isPersonal = ({event, world}: context<marker>) => world.player.matches(event.targetId)

let observeWave = ({event, state, world}: context<tether>): decision<state> =>
  switch Position.available(world.actorPosition, event.targetId, 30000.0) {
  | None => {state: {...state, wave: Null.null}, diagnostic: InsufficientEvidence}
  | Some(position) =>
    let wave = Wave.waveDirection(position.x, position.y)->Null.fromOption
    {state: {...state, wave}}
  }

let swell = ({event, state}: context<shift>): decision<state> =>
  switch state.wave->Null.toOption {
  | None => {
      alerts: [authoredAlert("swellUnknown", ~options=info)],
      diagnostic: InsufficientEvidence,
    }
  | Some(wave) =>
    let avoid = Wave.swellAvoid(wave, event.x, event.y)->Wave.avoidanceKey
    {
      alerts: [
        authoredAlert(
          "swell",
          ~options={...info, values: dict{"wave": Wave.cardinalKey(wave), "avoid": avoid}},
        ),
      ],
    }
  }

let beforeMarkers = ({state}: context<'event>) =>
  state.snaking == Unseen || state.snaking == Opening

let markOpening = (context: context<'event>) =>
  beforeMarkers(context) ? {...context.state, snaking: Opening} : context.state

let countSnake = ({state, world}: context<marker>) => {
  let snaking = switch state.snaking {
  | Unseen if Option.isSome(world.combatStart()) => Round(0)
  | Opening => Round(0)
  | Round(n) if n < 3 => Round(n + 1)
  | Unseen | Round(_) | Unknown => Unknown
  }
  {...state, snaking}
}

let encounter = define({
  id: "dt-raid-r10n",
  zoneId: Zone("52A"),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: [
    onHeadMarker("hot-impact", One("0103"), sharedTankBuster()),
    onHeadMarker("deep-impact", One("0158"), tankBuster()),
    onHeadMarker("pyrotation", One("0293"), stack()),
    onHeadMarker("inferno", One("0294"), spread(), ~condition=isTarget),
    onHeadMarker("cutback", One("0298"), callout("coneSpread", ~options=info), ~condition=(
      {event, world}: context<marker>,
    ) => {
      event.data0
      ->EncounterActors.playerId
      ->Option.mapOr(false, id => world.player.id == Some(id))
    }),
    hotCast("raidwide", Many(["B582", "B57E"]), aoe()),
    bindTether({
      id: "wave",
      eventKind: Tether,
      match: {source: "Deep Blue", id: One("0174")},
      delayMs: Fixed(100.0),
      postRun: observeWave,
    }),
    bindCastExtra({
      id: "sick-swell",
      eventKind: StartsUsingExtra,
      match: {id: One("B593")},
      postRun: swell,
    }),
    bindCastExtra({
      id: "deep-varial",
      eventKind: StartsUsingExtra,
      match: {id: One("B598")},
      postRun: ({event}: context<shift>) => {
        let dir = Wave.waveDirection(event.x, event.y)->Option.mapOr("unknown", Wave.cardinalKey)
        {alerts: [authoredAlert("edge." ++ dir, ~options=info)]}
      },
    }),
    bindAbility({
      id: "spectacular",
      eventKind: StartsUsing,
      match: {abilityId: snakingStart, source: redHot},
      updateState: markOpening,
      delayMs: Computed(({event}: context<cast>) => event.castTimeMs),
      alert: authoredAlert("spectacular"),
    }),
    bindExecution({
      id: "snaking-recovery",
      eventKind: ActionExecution,
      match: {abilityId: snakingStart, source: redHot},
      condition: beforeMarkers,
      updateState: markOpening,
    }),
    hotCast("hot-aerial", One("B58A"), callout("towers", ~options={...info, durationMs: 12000.0})),
    bindExtraControl({
      id: "steam-burst",
      eventKind: ActorControlExtra,
      match: {category: One("0197"), param1: One("11D4")},
      condition: ({event}: context<mist>) => EncounterActors.isNpc(event.id),
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("orbs", ~options=info),
    }),
    onCast(
      "maelstrom",
      {abilityId: One("B59E")},
      callout("dodgeCones", ~options=info),
      ~suppressMs=10000.0,
    ),
    onTether("firesnaking-tether", One("017D"), callout("baitFire", ~options=info), ~condition=(
      {event, world}: context<tether>,
    ) => world.player.matches(event.sourceId)),
    onTether("watersnaking-tether", One("017C"), callout("baitWater", ~options=info), ~condition=(
      {event, world}: context<tether>,
    ) => world.player.matches(event.sourceId)),
    bindMarker({
      id: "snaking-count",
      eventKind: HeadMarker,
      match: {markerId: Many(snakeMarkers.keys)},
      suppressMs: Fixed(3000.0),
      updateState: countSnake,
    }),
    bindMapEffect({
      id: "snaking-pattern",
      eventKind: MapEffect,
      match: {location: Many(["06", "08"]), flags: One("00020001")},
      suppressMs: Fixed(9999000.0),
      updateState: ({state, event}: context<pattern>) => {
        ...state,
        snakeMid: Null.make(event.location == "06" ? Fire : Water),
      },
    }),
    bindMarker({
      id: "snaking-bait",
      eventKind: HeadMarker,
      match: {markerId: Many(snakeMarkers.keys)},
      condition: isPersonal,
      postRun: ({state, event}: context<marker>) => {
        let element = snakeMarkers.require(event.markerId)
        let dir = seekDirection(state.snaking, element, state.snakeMid)
        let element = element == Fire ? "fire" : "water"
        {
          alerts: [
            authoredAlert(
              "snake",
              ~options={...info, values: dict{"element": element, "dir": dir}},
            ),
          ],
        }
      },
    }),
  ],
})
