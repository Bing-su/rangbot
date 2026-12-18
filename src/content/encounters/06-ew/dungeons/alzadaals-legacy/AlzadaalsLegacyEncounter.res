open EncounterDefinition

type tentacleEffect = {location: string, flags: string, atMs: float}
type state = {effects: array<tentacleEffect>}
type tentacleDirections = {cyan: string, scarlet: string}
type mapEvent = {location: string, flags: string}
type mapContext = {state: state, event: mapEvent, nowMs: float}
type ability = {abilityId: string}
type digContext = {event: ability, nowMs: float, state: state}
type castEvent = {targetId: string, castTimeMs: float}
type castContext = {event: castEvent, world: targetWorld}

let rotate8 = CompassGeometry.rotate8

let ambujam = "Ambujam"
let ambujamCast = castFrom(ambujam)
let chariot = "Armored Chariot"
let chariotCast = castFrom(chariot)
let kapikuluCast = castFrom("Kapikulu")
let cyanLocation = "10"
let scarletLocation = "11"
let info = {severity: Info}
let tentacleDirections = matchFlags([
  ("00080004", {cyan: "S", scarlet: "NW"}),
  ("00200004", {cyan: "W", scarlet: "NE"}),
  ("00800004", {cyan: "N", scarlet: "SE"}),
  ("02000004", {cyan: "E", scarlet: "SW"}),
])
// The closest Digs are 26.8s apart. Evidence from a missed cast must expire before the next Dig.
let tentacleEvidenceMs = 20000.0

let initialState = (): state => {effects: []}
let recentEffects = (effects, nowMs) =>
  effects->Array.filter(effect => nowMs -. effect.atMs < tentacleEvidenceMs)

let observedDirection = (effects: array<tentacleEffect>, location) =>
  effects
  ->Array.find(effect => effect.location == location)
  ->Option.flatMap(effect => tentacleDirections.get(effect.flags))

let safeWedge = (cyan, scarlet) =>
  switch (cyan, scarlet) {
  | ("N", "SE") => Some(("W", "SW"))
  | ("N", "SW") => Some(("E", "SE"))
  | ("E", "NW") => Some(("S", "SW"))
  | ("E", "SW") => Some(("N", "NW"))
  | ("S", "NW") => Some(("E", "NE"))
  | ("S", "NE") => Some(("W", "NW"))
  | ("W", "NE") => Some(("S", "SE"))
  | ("W", "SE") => Some(("N", "NE"))
  | _ => None
  }

let digWarning = (effects, abilityId) => {
  let scarlet =
    observedDirection(effects, scarletLocation)->Option.map(directions => directions.scarlet)
  switch (effects->Array.length, scarlet) {
  | (1, Some(scarlet)) if abilityId == "6F55" =>
    let direction = rotate8(scarlet, 4.0)
    authoredAlert("safeDirection", ~options={...info, values: dict{"direction": direction}})
  | (2, Some(scarlet)) if abilityId != "6F55" =>
    let wedge =
      observedDirection(effects, cyanLocation)->Option.flatMap(directions =>
        safeWedge(directions.cyan, scarlet)
      )
    switch wedge {
    | Some((direction, otherDirection)) =>
      authoredAlert(
        "safeWedge",
        ~options={...info, values: dict{"direction": direction, "otherDirection": otherDirection}},
      )
    | None => authoredAlert("avoidTentacleExplosions", ~options=info)
    }
  | _ => authoredAlert("avoidTentacleExplosions", ~options=info)
  }
}

let encounter = define({
  id: "ew-dungeon-alzadaals-legacy",
  zoneId: Zone("41A"),
  initialState,
  triggers: [
    ambujamCast("big-wave", One("6F60"), callout("global.bleedAoe", ~options=info)),
    bindSystemLog({
      id: "ambujam-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: One("103E")},
      updateState: _ => initialState(),
    }),
    bindMapEffect({
      id: "tentacle-path",
      eventKind: MapEffect,
      match: {
        flags: Many(tentacleDirections.keys),
        location: Many([cyanLocation, scarletLocation]),
      },
      updateState: ({state, event, nowMs}: mapContext) => {
        let effect = {flags: event.flags, location: event.location, atMs: nowMs}
        let effects = recentEffects(state.effects, nowMs)->Array.concat([effect])
        {effects: effects}
      },
    }),
    bindExecution({
      id: "tentacle-dig",
      eventKind: ActionExecution,
      match: {abilityId: Many(["6F55", "6F59"]), source: ambujam},
      delayMs: Fixed(2300.0),
      task: {cancelOn: {triggerId: One("ambujam-seal")}},
      postRun: ({event, nowMs, state}: digContext) => {
        let recent = recentEffects(state.effects, nowMs)
        {state: initialState(), alerts: [digWarning(recent, event.abilityId)]}
      },
    }),
    ambujamCast("fountain", One("731A"), callout("dodgeFountains", ~options=info)),
    chariotCast("diffusion-ray", One("6F1E"), aoe()),
    chariotCast("rail-cannon", One("6F1F"), tankBuster({})),
    bindAbility({
      id: "articulated-bits",
      eventKind: StartsUsing,
      match: {abilityId: One("6F19"), source: chariot},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("avoidBitLasers", ~options=info),
    }),
    bindAbility({
      id: "graviton-cannon",
      eventKind: StartsUsing,
      match: {abilityId: One("7373"), source: chariot},
      condition: ({event, world}: castContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      delayMs: Computed(
        ({event}: castContext) => ReactionTiming.remaining(event.castTimeMs, 4000.0),
      ),
      response: spread(),
    }),
    kapikuluCast("billowing-bolts", One("6F70"), aoe()),
    kapikuluCast("spin-out", One("6F63"), callout("avoidSpikes", ~options=info)),
    kapikuluCast("power-serge", One("6F6A"), callout("avoidTetheredColor", ~options=info)),
    bindMarker({
      id: "magnitude-opus",
      eventKind: HeadMarker,
      match: {markerId: One("00A1")},
      response: stack(),
    }),
    bindMarker({
      id: "rotary-gale",
      eventKind: HeadMarker,
      match: {markerId: One("0060")},
      condition: isTarget,
      response: spread(),
    }),
    kapikuluCast("crewel-slice", One("6F72"), tankBuster({})),
  ],
})
