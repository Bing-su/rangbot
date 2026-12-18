open EncounterDefinition

type charge = {
  targetId: string,
  sourceId: string,
  effectId: string,
  applicationSequence: float,
}
type pair = {player: charge, drone: charge}
type state = {
  playerCharge: Null.t<charge>,
  droneCharges: dict<Null.t<charge>>,
  tetheredPair: Null.t<pair>,
}
type tether = {sourceId: string, targetId: string}
type cast = {source: string, sourceId: string}
type context<'event> = OrthosFloor.context<state, 'event>

@module("#src/content/Responses.res.js")
external isChargeTarget: context<OrthosFloor.effectReference> => bool = "isYou"
@module("#src/content/Responses.res.js") external isTetherTarget: context<tether> => bool = "isYou"
@module("#src/content/Responses.res.js") @scope("responses")
external lineOfSightResponse: unit => response<context<cast>, state> = "breakLineOfSight"

let kaliya = "Proto-Kaliya"
let cast = castFrom(kaliya)
let drone = "Weapons Drone"
let initialState = () => {
  playerCharge: Null.null,
  droneCharges: Dict.make(),
  tetheredPair: Null.null,
}

let observedCharge = ({event, world}: context<OrthosFloor.effectReference>) => {
  let result = world.statusEffect(event, None)
  switch result.observation {
  | Some(observation) if result.kind == "active" =>
    let {targetId, sourceId, effectId} = event
    Null.make({targetId, sourceId, effectId, applicationSequence: observation.applicationSequence})
  | _ => Null.null
  }
}

let activeCharge = (world, charge) => {
  let {targetId, sourceId, effectId} = charge
  OrthosFloor.isActive(world, {targetId, sourceId, effectId}, Some(charge.applicationSequence))
}

// The next Ring requires new tether and charge observations even if cleanup is missed.
let ringDecision = ({state, world}: context<cast>): decision<state> =>
  switch state.tetheredPair->Null.toOption {
  | Some(pair) if activeCharge(world, pair.player) && activeCharge(world, pair.drone) =>
    let matchingCharge = (pair.player.effectId == "D5A") == (pair.drone.effectId == "D58")
    {
      state: initialState(),
      alerts: [authoredAlert(matchingCharge ? "pushIntoSafeSpot" : "pullIntoSafeSpot")],
    }
  | _ => {state: initialState(), diagnostic: InsufficientEvidence}
  }

let pairDroneId = state =>
  state.tetheredPair->Null.toOption->Option.map(pair => pair.drone.targetId)

let recordDroneCharge = (
  {state, event, world} as context: context<OrthosFloor.effectReference>,
) => {
  let actor = world.actor(event.targetId)
  switch actor.id {
  | None => state
  | Some(id) =>
    let droneCharges = state.droneCharges->Dict.copy
    droneCharges->Dict.set(id, observedCharge(context))
    {
      ...state,
      droneCharges,
      tetheredPair: actor.matches(pairDroneId(state)) ? Null.null : state.tetheredPair,
    }
  }
}

let tetherDrone = ({event, state, world}: context<tether>) => {
  let actor = world.actor(event.sourceId)

  // Either participant gaining a new charge invalidates the pair before this rule runs.
  if actor.matches(pairDroneId(state)) {
    state
  } else {
    let drone =
      actor.id
      ->Option.flatMap(id => state.droneCharges->Dict.get(id))
      ->Option.flatMap(Null.toOption)
    let tetheredPair = switch (state.playerCharge->Null.toOption, drone) {
    | (Some(player), Some(drone)) => Null.make({player, drone})
    | _ => Null.null
    }
    {...initialState(), tetheredPair}
  }
}

let lineOfSight = lineOfSightResponse()
let winds = asResponse({
  evaluate: ({event, world} as context: context<cast>) =>
    world.player.hasCapability("stun")
      ? {
          alerts: [
            authoredAlert(
              "stunOrBreakLineOfSight",
              ~options={values: dict{"target": event.source}},
            ),
          ],
        }
      : lineOfSight.evaluate(context),
})

let encounter = OrthosFloor.restarting(
  ~id="ew-deep-dungeon-eureka-orthos-71-80",
  ~zoneId="452",
  ~initialState,
  [
    onCast(
      "slowcall",
      {abilityId: One("7F7B"), source: "Orthos Toco Toco"},
      callout("global.awayFromFront"),
    ),
    onCast(
      "rear",
      {abilityId: One("81A8"), source: "Orthos Primelephas"},
      callout("global.outOfMelee"),
    ),
    onCast("wide-blaster", {abilityId: One("81A6"), source: "Orthos Coeurl"}, getBehind()),
    onCast(
      "tail-swing",
      {abilityId: One("7F87"), source: "Orthos Coeurl"},
      callout("frontOrSides"),
    ),
    onCast(
      "scythe-tail",
      {abilityId: One("7F90"), source: "Orthos Thunderbeast"},
      callout("global.getOut"),
    ),
    onCast(
      "spark",
      {abilityId: One("7F94"), source: "Orthos Thunderbeast"},
      callout("global.getIn"),
    ),
    onCast(
      "the-killing-paw",
      {abilityId: One("81A9"), source: "Orthos Gulo Gulo"},
      callout("stayBehind", ~options={durationMs: 5000.0}),
    ),
    onCast(
      "chirp",
      {abilityId: One("7F7D"), source: "Orthos Skatene"},
      callout("global.outOfMelee"),
    ),
    onCast("blistering-roar", {abilityId: One("81AF"), source: "Orthos Flamebeast"}, getBehind()),
    onCast(
      "eye-of-the-fierce",
      {abilityId: One("7F9B"), source: "Bird of Orthos"},
      callout("global.lookAway"),
    ),
    onCast(
      "revelation",
      {abilityId: One("7F9A"), source: "Bird of Orthos"},
      awayFrom(authoredAlert("global.avoidAoe")),
    ),
    onCast("winds-of-winter", {abilityId: One("81AA"), source: "Orthos Kargas"}, winds),
    onCast(
      "ripe-banana",
      {abilityId: One("81AB"), source: "Orthos Sasquatch"},
      asResponse(lineOfSight),
    ),
    cast("resonance", One("7ABE"), tankCleave()),
    cast("centralized-nerve-gas", One("7ABF"), getBehind()),
    cast("leftward-nerve-gas", One("7AC0"), goRight()),
    cast("rightward-nerve-gas", One("7AC1"), goLeft()),
    bindEffect({
      id: "player-charge",
      eventKind: GainsEffect,
      match: {effectId: Many(["D5A", "D5B"])},
      condition: isChargeTarget,
      updateState: (context: context<OrthosFloor.effectReference>) => {
        ...context.state,
        playerCharge: observedCharge(context),
        tetheredPair: Null.null,
      },
    }),
    bindEffect({
      id: "drone-charge",
      eventKind: GainsEffect,
      match: {effectId: Many(["D58", "D59"]), target: drone},
      updateState: recordDroneCharge,
    }),
    bindTether({
      id: "charge-tether",
      eventKind: Tether,
      match: {id: One("0026"), source: drone},
      condition: isTetherTarget,
      updateState: tetherDrone,
    }),
    bindAbility({
      id: "nerve-gas-ring",
      eventKind: StartsUsing,
      match: {abilityId: One("7AC2"), source: kaliya},
      postRun: ringDecision,
    }),
    bindAbility({
      id: "nerve-gas-ring-cleanup",
      eventKind: StartsUsing,
      match: {abilityId: One("7AC5"), source: kaliya},
      updateState: _ => initialState(),
    }),
  ],
)
