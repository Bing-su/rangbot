open EncounterDefinition
module Spheres = ValigarmandaSpheres
module Compass = CompassGeometry

type phase = | @as("start") Start | @as("storm") Storm | @as("ice") Ice
type avalanche = | @as("frontRight") FrontRight | @as("backLeft") BackLeft
type stormDebuff = | @as("ice") IceDebuff | @as("lightning") LightningDebuff
type state = {
  phase: phase,
  firstStormDebuff: Null.t<stormDebuff>,
  occupiedLanes: Spheres.lanes<Spheres.lane>,
  avalanche: Null.t<avalanche>,
  iceNorthSpheres: array<string>,
}
type context = {state: state}
type cast = {abilityId: string}
type castContext = {state: state, event: cast}
type effect = {targetId: string, durationMs: float, effectId: string}
type effectContext = {state: state, world: targetWorld, event: effect}
type extra = {x: float}
type extraContext = {event: extra}
type sphere = {id: string, x: Compass.logCoordinate, y: Compass.logCoordinate}
type sphereContext = {state: state, event: sphere}
type map = {flags: string, location: string}
type mapContext = {state: state, event: map}
type player = {isRole: string => bool}
type world = {player: player}
type playerContext = {world: world}

external avalancheKey: avalanche => string = "%identity"

let boss = "Valigarmanda"
let cast = castFrom(boss)
let sphere = "Arcane Sphere"
let info = {severity: Info}
let wedges = [
  (Many(["900E", "9010"]), "leftWedge"),
  (Many(["900F", "9011"]), "middleWedge"),
  (Many(["900D", "9012"]), "rightWedge"),
]

let positions = (front, out, donut) =>
  matchAbility([(front, "frontCorner"), (out, "outOfMelee"), (donut, "donut")])

let partnerPositions = positions("8FC7", "8FCB", "8FCF")
let puddlePositions = positions("8FC5", "8FC9", "8FCD")
let avalanchePositions = positions("8FC6", "8FCA", "8FCE")
let icePositions = positions("8FC8", "8FCC", "8FD0")

let observeSkyruin = ({state, event}: castContext) => {
  let phase = event.abilityId == "95C3" ? Storm : Ice
  phase == state.phase
    ? state
    : {...state, phase, occupiedLanes: [], avalanche: Null.null, iceNorthSpheres: []}
}

let shapeWarning = (place, followup) =>
  authoredAlert(place ++ followup, ~options={durationMs: 7000.0})

let shapeThen = (id, positions: matchTable<string>, followup) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: Many(positions.keys), source: boss},
    postRun: ({event}: castContext) =>
      switch positions.get(event.abilityId) {
      | None => {}
      | Some(place) => {alerts: [shapeWarning(place, followup)]}
      },
  })

let spreadTile = (debuff, durationMs): decision<state> =>
  switch debuff {
  | None => {}
  | Some(debuff) =>
    let key = debuff == IceDebuff ? "elevatedSpread" : "groundSpread"
    {alerts: [authoredAlert(key, ~options={durationMs: durationMs})]}
  }

let avalancheDodge = (state: state): decision<state> => {
  let key = switch state.avalanche->Null.toOption {
  | None => "dodgeAvalanche"
  | Some(BackLeft) => "avalancheLeft"
  | Some(FrontRight) => "avalancheRight"
  }
  {state: {...state, avalanche: Null.null}, alerts: [authoredAlert(key)]}
}

let avalancheCombo = ({state, event}: castContext): decision<state> =>
  switch (state.avalanche->Null.toOption, avalanchePositions.get(event.abilityId)) {
  | (Some(avalanche), Some(place)) =>
    let safe = if place == "frontCorner" {
      avalanche == BackLeft ? "coneNorthwest" : "coneNortheast"
    } else {
      avalancheKey(avalanche)
    }
    {
      state: {...state, avalanche: Null.null},
      alerts: [authoredAlert(place ++ "-" ++ safe, ~options={durationMs: 7000.0})],
    }
  | _ => {}
  }

let stormSpheres = ({state}: sphereContext): decision<state> => {
  if state.phase != Storm {
    {}
  } else {
    let key =
      state.occupiedLanes
      ->Spheres.safeSphereLane
      ->Option.mapOr("dodgeOnElevatedTile", Spheres.laneKey)
    {state: {...state, occupiedLanes: []}, alerts: [authoredAlert(key)]}
  }
}

let iceSpheres = ({state, event}: sphereContext): decision<state> => {
  switch event.y {
  | Compass.Measured(y) if y <= 90.0 && !(state.iceNorthSpheres->Array.includes(event.id)) =>
    let next = {...state, iceNorthSpheres: state.iceNorthSpheres->Array.concat([event.id])}
    switch event.x {
    | Compass.Blank(_) => {state: next}
    | Measured(x) => {state: next, alerts: [authoredAlert(x > 100.0 ? "northwest" : "northeast")]}
    }
  | _ => {}
  }
}

let isTank = ({world}: playerContext) => world.player.isRole("tank")

let fireStacks = ["EEA", "EE9"]->Array.map(effectId =>
  bindEffect({
    id: "calamitys-fire-stacks-" ++ String.toLowerCase(effectId),
    eventKind: GainsEffect,
    match: {effectId: One(effectId)},
    delayMs: Computed(effectLeadTime(6000.0, _)),
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.healerGroups", ~options={durationMs: 6000.0}),
  })
)

let fireWedges = wedges->Array.map(((abilityId, safe)) =>
  bindAbility({
    id: "mountain-fire-" ++ safe,
    eventKind: ActionEffect,
    match: {abilityId, source: boss},
    alert: authoredAlert(safe),
  })
)

let tulidisaster = [5000.0, 13500.0, 21500.0]->Array.mapWithIndex((delayMs, index) =>
  bindAbility({
    id: "tulidisaster-" ++ Int.toString(index + 1),
    eventKind: StartsUsing,
    match: {abilityId: One("9008")},
    delayMs: Fixed(delayMs),
    response: aoe(),
  })
)

let rules =
  [
    CastActionGroup.bind({
      id: "skyruin-phase",
      eventGroup: "skyruin",
      match: {abilityId: Many(["95C3", "8FD1"]), source: boss},
      events: {
        cast: {updateState: observeSkyruin},
        effect: {updateState: observeSkyruin},
      },
    }),
    bindMapEffect({
      id: "spikesicle",
      eventKind: MapEffect,
      match: {flags: One("00020004"), location: Many(["04", "05"])},
      suppressMs: Fixed(5000.0),
      postRun: ({event}: mapContext) => {
        alerts: [authoredAlert(event.location == "04" ? "west" : "east")],
      },
    }),
    bindAbility({
      id: "skyruin-bleed",
      eventKind: StartsUsing,
      match: {abilityId: Many(["95C4", "95C3", "8FD1"]), source: boss},
      delayMs: Fixed(6000.0),
      alert: authoredAlert("bleedAoe", ~options=info),
    }),
    cast("triscourge", One("8FE7"), aoe()),
    bindMapEffect({
      id: "volcano",
      eventKind: MapEffect,
      match: {flags: One("00200010"), location: Many(["0E", "0F"])},
      postRun: ({event}: mapContext) => {
        alerts: [authoredAlert(event.location == "0E" ? "west" : "east")],
      },
    }),
    shapeThen("shape-then-partners", partnerPositions, "Partners"),
    onGainsEffect(
      "calamitys-chill",
      {effectId: One("EEE")},
      ~condition=isEffectTarget,
      ~delayMs=Computed(effectLeadTime(4000.0, _)),
      authoredAlert("moveAround", ~options={durationMs: 6000.0}),
    ),
    bindEffect({
      id: "calamitys-bolt",
      eventKind: GainsEffect,
      match: {effectId: One("EEF")},
      condition: isEffectTarget,
      delayMs: Computed(effectLeadTime(6000.0, _)),
      response: spread(~options={durationMs: 6000.0}, ()),
    }),
  ]
  ->Array.concat(fireStacks)
  ->Array.concat([
    bindAbility({
      id: "mountain-fire-tank",
      eventKind: ActionEffect,
      match: {abilityId: One("900C"), source: boss},
      condition: isTank,
      alert: authoredAlert("towerSwap", ~options={...info, durationMs: 30500.0}),
    }),
    bindAbility({
      id: "mountain-fire-first-wedge",
      eventKind: ActionEffect,
      match: {abilityId: One("900C"), source: boss},
      delayMs: Fixed(1000.0),
      alert: authoredAlert("middleWedge"),
    }),
  ])
  ->Array.concat(fireWedges)
  ->Array.concat([
    cast("disaster-zone", Many(["8FD5", "8FD7", "8FD9"]), bigAoe()),
    cast("ruin-foretold", One("9692"), aoe()),
    bindEffect({
      id: "beacon-wild-charge",
      eventKind: GainsEffect,
      match: {effectId: One("B7B")},
      suppressMs: Fixed(99999000.0),
      postRun: context => {alerts: [authoredAlert(isTank(context) ? "beaconTank" : "beaconParty")]},
    }),
  ])
  ->Array.concat(tulidisaster)
  ->Array.concat([
    bindEffect({
      id: "first-storm-debuff",
      eventKind: GainsEffect,
      match: {effectId: Many(["EEC", "EF0"])},
      condition: ({event, world}: effectContext) =>
        isTarget({event: {targetId: event.targetId}, world}) && event.durationMs <= 60000.0,
      updateState: ({state, event}: effectContext) => {
        ...state,
        firstStormDebuff: Null.make(event.effectId == "EEC" ? IceDebuff : LightningDebuff),
      },
    }),
    bindCastExtra({
      id: "hail-of-feathers",
      eventKind: StartsUsingExtra,
      match: {id: One("901D")},
      postRun: ({event}: extraContext) => {
        alerts: [authoredAlert(event.x < 100.0 ? "east" : "west")],
      },
    }),
    bindAbility({
      id: "feather-of-ruin",
      eventKind: ActionEffect,
      match: {abilityId: One("8FDE"), source: "Feather of Ruin"},
      delayMs: Fixed(5000.0),
      suppressMs: Fixed(99999000.0),
      alert: authoredAlert("killFeather", ~options={...info, durationMs: 8000.0}),
    }),
    bindAbility({
      id: "post-feather-spread",
      eventKind: ActionEffect,
      match: {abilityId: One("8FDF"), source: boss},
      postRun: ({state}: context) => spreadTile(state.firstStormDebuff->Null.toOption, 10000.0),
    }),
    shapeThen("shape-then-puddles", puddlePositions, "Puddles"),
    bindAbility({
      id: "crackling-cataclysm",
      eventKind: StartsUsing,
      match: {abilityId: One("8FC1"), source: boss},
      suppressMs: Fixed(2000.0),
      alert: authoredAlert("moveAway", ~options={severity: Alarm}),
    }),
    bindCombatantName({
      id: "storm-sphere-collect",
      eventKind: AddedCombatant,
      match: {name: sphere},
      condition: ({state}: sphereContext) => state.phase == Storm,
      updateState: ({event, state}: sphereContext) => {
        let occupiedLanes = Spheres.collectSphereLane(state.occupiedLanes, event.y)
        occupiedLanes === state.occupiedLanes ? state : {...state, occupiedLanes}
      },
    }),
    bindCombatantName({
      id: "storm-sphere-lane",
      eventKind: AddedCombatant,
      match: {name: sphere},
      condition: ({state}: sphereContext) => state.phase == Storm,
      delayMs: Fixed(1000.0),
      suppressMs: Fixed(2000.0),
      postRun: stormSpheres,
    }),
    bindAbility({
      id: "post-sphere-spread",
      eventKind: ActionEffect,
      match: {abilityId: One("985A"), source: sphere},
      suppressMs: Fixed(1000.0),
      postRun: ({state}: context) => {
        let other =
          state.firstStormDebuff
          ->Null.toOption
          ->Option.map(debuff => debuff == IceDebuff ? LightningDebuff : IceDebuff)
        spreadTile(other, 9000.0)
      },
    }),
    bindAbility({
      id: "ruinfall-tower",
      eventKind: StartsUsing,
      match: {abilityId: One("8FFD"), source: boss},
      postRun: context => {
        alerts: [authoredAlert(isTank(context) ? "soakTower" : "avoidTower", ~options=info)],
      },
    }),
    bindAbility({
      id: "ruinfall-knockback",
      eventKind: StartsUsing,
      match: {abilityId: One("8FFF"), source: boss},
      delayMs: Fixed(3000.0),
      response: knockback(),
    }),
    bindEffect({
      id: "scourge-of-ice-and-fire",
      eventKind: GainsEffect,
      match: {effectId: One("EEB")},
      delayMs: Fixed(5000.0),
      suppressMs: Fixed(1000.0),
      postRun: context => {
        alerts: [authoredAlert(isTank(context) ? "awayFromGroup" : "global.healerGroups")],
      },
    }),
    bindMapEffect({
      id: "avalanche-collect",
      eventKind: MapEffect,
      match: {flags: Many(["00020001", "00200010"]), location: One("03")},
      updateState: ({state, event}: mapContext) => {
        ...state,
        avalanche: Null.make(event.flags == "00020001" ? FrontRight : BackLeft),
      },
    }),
    bindAbility({
      id: "shape-then-avalanche",
      eventKind: StartsUsing,
      match: {abilityId: Many(avalanchePositions.keys), source: boss},
      postRun: avalancheCombo,
    }),
    bindCombatantName({
      id: "ice-sphere-corner",
      eventKind: AddedCombatant,
      match: {name: sphere},
      condition: ({state}: sphereContext) => state.phase == Ice,
      postRun: iceSpheres,
    }),
    bindAbility({
      id: "spikesicle-avalanche",
      eventKind: ActionEffect,
      match: {abilityId: One("8FF2"), source: boss},
      condition: ({state}: context) => state.phase == Ice,
      delayMs: Fixed(5000.0),
      postRun: ({state}: context) => avalancheDodge(state),
    }),
    bindAbility({
      id: "ice-shape",
      eventKind: StartsUsing,
      match: {abilityId: Many(icePositions.keys), source: boss},
      condition: ({state}: castContext) => state.phase == Ice && state.avalanche == Null.null,
      postRun: ({event}: castContext) =>
        switch icePositions.get(event.abilityId) {
        | None => {}
        | Some(place) => {alerts: [shapeWarning(place, "")]}
        },
    }),
    bindAbility({
      id: "ice-spheres-avalanche",
      eventKind: ActionEffect,
      match: {abilityId: One("8FC2"), source: sphere},
      condition: ({state}: context) =>
        state.phase == Ice && state.iceNorthSpheres->Array.length == 2,
      suppressMs: Fixed(2000.0),
      postRun: ({state}: context) => avalancheDodge(state),
    }),
    cast("freezing-dust", One("8FF0"), callout("moveAround")),
    cast("wrath-unfurled", One("9945"), aoe()),
  ])

let encounter = define({
  id: "dt-trial-valigarmanda-ex",
  zoneId: Zone("4AC"),
  initialState: () => {
    phase: Start,
    firstStormDebuff: Null.null,
    occupiedLanes: [],
    avalanche: Null.null,
    iceNorthSpheres: [],
  },
  triggers: rules,
})
