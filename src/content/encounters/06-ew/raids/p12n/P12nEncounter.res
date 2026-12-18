open EncounterDefinition
type state = AthenaWings.state
type combatStart = {elapsedMs: float}
type world = {combatStart: unit => option<combatStart>}
type castEvent = {castTimeMs: float}
type timedCast = {event: castEvent, nowMs: float, state: state, world: world}
type clockContext = {nowMs: float, state: state, world: world}
type impactContext = {nowMs: float, state: state}
type stateContext = {state: state}

let source = "Athena"
let cast = castFrom(source)
let info = {severity: Info}
let initialState = (): state => {
  openingOriginMs: Null.null,
  finalSuperchainCount: Null.null,
  pendingSuperchainImpactMs: Null.null,
  wings: AthenaWings.empty(),
}

// The opening raidwide sync precedes the next cast of the same ability at 84.3s.
let openingRaidwideAtMs = 7000.0
let openingRaidwideLatestMs = 27000.0
// Glaukopis and the next Coil bracket the opening impacts at 104.6s and 130.8s.
let openingWindowStart = 92500.0
let openingWindowMidpoint = 117700.0
let openingWindowEnd = 144000.0
let impactToleranceMs = 2500.0

let syncOpening = ({nowMs, state, world}: clockContext) =>
  switch world.combatStart() {
  | Some(pull) if nowMs -. pull.elapsedMs <= openingRaidwideLatestMs => {
      ...state,
      openingOriginMs: Null.make(nowMs -. openingRaidwideAtMs),
    }
  | _ => state
  }

let openingSuperchain = (state: state, world, impactAtMs): decision<state> => {
  let origin = switch state.openingOriginMs->Null.toOption {
  | Some(_) as precise => precise
  | None => world.combatStart()->Option.map(pull => pull.elapsedMs)
  }
  switch origin {
  | None => {diagnostic: InsufficientEvidence}
  | Some(origin) =>
    let impactMs = impactAtMs -. origin
    if impactMs < openingWindowStart || impactMs >= openingWindowEnd {
      {diagnostic: InsufficientEvidence}
    } else if impactMs >= openingWindowMidpoint {
      {
        state: {
          ...state,
          finalSuperchainCount: Null.make(0),
          pendingSuperchainImpactMs: Null.make(impactAtMs),
        },
        alerts: [authoredAlert("shortThenLongDonuts", ~options=info)],
      }
    } else {
      {state, alerts: [authoredAlert("followDonut", ~options=info)]}
    }
  }
}

let superchain = ({event, nowMs, state, world}: timedCast): decision<state> => {
  let impactAtMs = nowMs +. event.castTimeMs
  switch state.finalSuperchainCount->Null.toOption {
  | None => openingSuperchain(state, world, impactAtMs)
  | Some(count) =>
    let key = mod(count, 2) == 0 ? "followDonutAvoidCleave" : "avoidSpheres"
    {
      state: {
        ...state,
        finalSuperchainCount: Null.make(count + 1),
        pendingSuperchainImpactMs: Null.make(impactAtMs),
      },
      alerts: [authoredAlert(key, ~options=info)],
    }
  }
}

let trackImpact = ({nowMs, state}: impactContext) =>
  switch state.finalSuperchainCount->Null.toOption {
  | None => state
  | Some(count) =>
    let castObserved =
      state.pendingSuperchainImpactMs->Null.mapOr(false, predicted =>
        nowMs <= predicted +. impactToleranceMs
      )
    {
      ...state,
      finalSuperchainCount: Null.make(castObserved ? count : count + 1),
      pendingSuperchainImpactMs: Null.null,
    }
  }

let encounter = define({
  id: "ew-raid-p12n",
  zoneId: Zone("481"),
  initialState,
  triggers: [
    cast("on-the-soul", One("82D9"), aoe()),
    bindAbility({
      id: "opening-raidwide-clock",
      eventKind: StartsUsing,
      match: {abilityId: One("82D9"), source, phase: "fight/opening"},
      updateState: syncOpening,
    }),
    ...AthenaWings.rules(source),
    cast("glaukopis", One("82D5"), tankCleave(~options={severity: Alert}, ())),
    bindAbility({
      id: "superchain-theory",
      eventKind: StartsUsing,
      match: {abilityId: One("82BC"), source},
      postRun: superchain,
    }),
    bindExecution({
      id: "superchain-theory-impact",
      eventKind: ActionExecution,
      match: {abilityId: One("82BC"), source},
      updateState: trackImpact,
    }),
    bindAbility({
      id: "final-phase",
      eventKind: StartsUsing,
      match: {abilityId: Many(["82D1", "82D2"]), source},
      updateState: ({state}: stateContext) => {
        ...state,
        finalSuperchainCount: Null.make(0),
        pendingSuperchainImpactMs: Null.null,
      },
    }),
    cast("parthenos", One("82D8"), callout("global.sides")),
    cast("unnatural-enchainment", One("82BF"), callout("avoidChainedPlatforms")),
    bindMarker({
      id: "dialogos-spread",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      condition: isTarget,
      response: spread(),
    }),
    cast("dialogos-stack", One("82D6"), stack()),
  ],
})
