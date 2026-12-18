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
type state = {
  wave: Null.t<Wave.cardinal>,
  snakingCount: Null.t<int>,
  snakingStarted: bool,
  snakeMid: Null.t<element>,
}
type context<'event> = {event: 'event, state: state, world: world}
type marker = {markerId: string, targetId: string, data0?: string}
type tether = {targetId: string, sourceId: string}
type cast = {castTimeMs: float}
type mist = {id: string}
type pattern = {location: string}
type shift = {x: float, y: float}
type stateContext = {state: state}

let redHot = "Red Hot"
let hotCast = castFrom(redHot)
let snakeMarkers = Many(["027B", "027C", "0295", "0296"])
let info = {severity: Info}

let initialState = () => {
  wave: Null.null,
  snakingCount: Null.null,
  snakingStarted: false,
  snakeMid: Null.null,
}

let seekDirection = (round, element, middle) =>
  switch (round->Null.toOption, middle->Null.toOption) {
  | (None, _) | (Some(3), None) => "unknown"
  | (Some(3), Some(middle)) if element == middle => "middle"
  | (Some(round), _) =>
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

let countSnake = ({state, world}: context<marker>) => {
  let count = switch state.snakingCount->Null.toOption {
  | Some(_) as count => count
  | None if !state.snakingStarted && Option.isSome(world.combatStart()) => Some(-1)
  | None => None
  }
  let next = switch count {
  | Some(count) if count < 3 => Null.make(count + 1)
  | _ => Null.null
  }
  {...state, snakingStarted: true, snakingCount: next}
}

let encounter = define({
  id: "dt-raid-r10n",
  zoneId: Zone("52A"),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: [
    bindMarker({
      id: "hot-impact",
      eventKind: HeadMarker,
      match: {markerId: One("0103")},
      response: sharedTankBuster(),
    }),
    bindMarker({
      id: "deep-impact",
      eventKind: HeadMarker,
      match: {markerId: One("0158")},
      response: tankBuster({}),
    }),
    bindMarker({
      id: "pyrotation",
      eventKind: HeadMarker,
      match: {markerId: One("0293")},
      response: stack(),
    }),
    bindMarker({
      id: "inferno",
      eventKind: HeadMarker,
      match: {markerId: One("0294")},
      condition: isTarget,
      response: spread(),
    }),
    bindMarker({
      id: "cutback",
      eventKind: HeadMarker,
      match: {markerId: One("0298")},
      condition: ({event, world}: context<marker>) => {
        event.data0
        ->EncounterActors.playerId
        ->Option.mapOr(false, id => world.player.id == Some(id))
      },
      alert: authoredAlert("coneSpread", ~options=info),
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
      match: {abilityId: One("B5A1"), source: redHot},
      updateState: ({state}: context<cast>) =>
        state.snakingStarted ? state : {...state, snakingCount: Null.make(-1)},
      delayMs: Computed(({event}: context<cast>) => event.castTimeMs),
      alert: authoredAlert("spectacular"),
    }),
    bindAbility({
      id: "snaking-recovery",
      eventKind: ActionEffect,
      match: {abilityId: One("B5A1"), source: redHot},
      condition: ({state}: stateContext) => !state.snakingStarted,
      updateState: ({state}: stateContext) => {...state, snakingCount: Null.make(-1)},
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
    bindAbility({
      id: "maelstrom",
      eventKind: StartsUsing,
      match: {abilityId: One("B59E")},
      suppressMs: Fixed(10000.0),
      alert: authoredAlert("dodgeCones", ~options=info),
    }),
    bindTether({
      id: "firesnaking-tether",
      eventKind: Tether,
      match: {id: One("017D")},
      condition: ({event, world}: context<tether>) => world.player.matches(event.sourceId),
      alert: authoredAlert("baitFire", ~options=info),
    }),
    bindTether({
      id: "watersnaking-tether",
      eventKind: Tether,
      match: {id: One("017C")},
      condition: ({event, world}: context<tether>) => world.player.matches(event.sourceId),
      alert: authoredAlert("baitWater", ~options=info),
    }),
    bindMarker({
      id: "snaking-count",
      eventKind: HeadMarker,
      match: {markerId: snakeMarkers},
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
      match: {markerId: snakeMarkers},
      condition: isPersonal,
      postRun: ({state, event}: context<marker>) => {
        let element = event.markerId == "027C" || event.markerId == "0296" ? Fire : Water
        let dir = seekDirection(state.snakingCount, element, state.snakeMid)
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
