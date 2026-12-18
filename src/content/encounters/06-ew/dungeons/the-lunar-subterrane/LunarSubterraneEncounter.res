open EncounterDefinition
module Geometry = LunarSubterraneGeometry

type orbBatch = {startedAtMs: float, points: dict<Null.t<CompassGeometry.point>>}
type state = {
  staff: array<Geometry.staffSample>,
  duranteSealMs: Null.t<float>,
  unsplitExplosionMs: Null.t<float>,
  laterFounts: bool,
  fountAtMs: Null.t<float>,
  orbs: Null.t<orbBatch>,
}
type coordinate = option<CompassGeometry.logCoordinate>
type staffEvent = {sourceId: string, x: coordinate, y: coordinate}
type orbEvent = {id: string, x: coordinate, y: coordinate}
type sealEvent = {param1: string}
type castEvent = {castTimeMs: float}
type sealContext = {event: sealEvent, nowMs: float}
type stateContext = {state: state}
type stateTime = {state: state, nowMs: float}
type staffContext = {state: state, nowMs: float, event: staffEvent}
type orbContext = {state: state, nowMs: float, event: orbEvent}
type castContext = {state: state, nowMs: float, event: castEvent}

let elf = "Dark Elf"
let elfCast = castFrom(elf)
let antlion = "Damcyan Antlion"
let antlionCast = castFrom(antlion)
let durante = "Durante"
let duranteCast = castFrom(durante)
let orb = "Aetheric Charge"
let info = {severity: Info}
let observationWindowMs = 2500.0
let collectDelayMs = 500.0
let cancelOnSeal: taskCancellation = {triggerId: One("arena-seal")}

let emptyState = (duranteSealMs): state => {
  staff: [],
  duranteSealMs,
  unsplitExplosionMs: Null.null,
  laterFounts: false,
  fountAtMs: Null.null,
  orbs: Null.null,
}

let rememberStaff = ({event, nowMs, state}: staffContext) => {
  let staff =
    state.staff->Array.filter(sample =>
      sample.actorId != event.sourceId && nowMs -. sample.atMs <= Geometry.staffSampleAgeMs
    )
  staff->Array.push({
    actorId: event.sourceId,
    atMs: nowMs,
    point: Geometry.roundedPosition(event.x, event.y),
  })
  {...state, staff}
}

let rememberOrb = ({event, nowMs, state}: orbContext) => {
  let batch = switch state.orbs->Null.toOption {
  | Some(batch) => {...batch, points: Dict.copy(batch.points)}
  | None => {startedAtMs: nowMs, points: Dict.make()}
  }
  batch.points->Dict.set(event.id, Geometry.roundedPosition(event.x, event.y))
  {...state, orbs: Null.make(batch)}
}

let callFountPattern = ({state}: orbContext): decision<state> => {
  let next = {...state, orbs: Null.null}
  switch (state.fountAtMs->Null.toOption, state.orbs->Null.toOption) {
  | (Some(at), Some(batch)) if Math.abs(batch.startedAtMs -. at) <= observationWindowMs =>
    let points = batch.points->Dict.valuesToArray
    if points->Array.length == 5 {
      {state: next, alerts: [authoredAlert(Geometry.fountSafeSpot(points), ~options=info)]}
    } else {
      {state: next}
    }
  | _ => {state: next}
  }
}

let earlyFount = ({state}: stateTime): decision<state> =>
  switch state.fountAtMs->Null.toOption {
  | Some(at) if !state.laterFounts =>
    let message = switch state.unsplitExplosionMs->Null.toOption {
    | Some(explosion) =>
      // The second summon follows the unsplit explosion by 31.8s, the third by 55.5s.
      let gap = at -. explosion
      gap >= 20000.0 && gap < 45000.0 ? "fountMiddle" : "watchOrbs"
    | None =>
      // The opening seal distinguishes the first summon at 35.5s from the second at 76.1s.
      let opening = state.duranteSealMs->Null.mapOr(false, seal => at -. seal < 55800.0)
      opening ? "awayFromOrbs" : "watchOrbs"
    }
    {alerts: [authoredAlert(message, ~options=info)]}
  | _ => {}
  }

let encounter = define({
  id: "ew-dungeon-the-lunar-subterrane",
  zoneId: Zone("48C"),
  initialState: () => emptyState(Null.null),
  triggers: [
    bindSystemLog({
      id: "arena-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: Many(["1153", "1154", "1155"])},
      updateState: ({event, nowMs}: sealContext) =>
        emptyState(event.param1 == "1155" ? Null.make(nowMs) : Null.null),
    }),
    elfCast("abyssal-outburst", One("87DE"), aoe()),
    onCast(
      "void-dark-spread",
      {abilityId: One("87E4"), source: elf},
      spread(),
      ~options={condition: isTarget},
    ),
    elfCast("staff-smite", One("8984"), tankBuster({})),
    elfCast("pink-sigil", One("87DB"), callout("blueSquareSafe")),
    elfCast("blue-sigil", One("87DC"), callout("pinkTriangleSafe")),
    bindAbility({
      id: "ruinous-hex-staves",
      eventKind: StartsUsing,
      match: {abilityId: Many(["89B6", "87DF"]), source: "Hexing Staff"},
      updateState: rememberStaff,
    }),
    bindAbility({
      id: "ruinous-confluence",
      eventKind: StartsUsing,
      match: {abilityId: One("8985"), source: elf},
      delayMs: Fixed(collectDelayMs),
      task: {policy: ReplacePending, cancelOn: cancelOnSeal},
      postRun: ({state, nowMs}: stateTime) => {
        state: {...state, staff: []},
        alerts: [authoredAlert(Geometry.staffSafeSpot(state.staff, nowMs))],
      },
    }),
    bindEffect({
      id: "doom",
      eventKind: GainsEffect,
      match: {effectId: One("D24")},
      condition: canCleanse,
      alert: authoredAlert("cleanseDoom"),
      resolve: cleanseTarget,
    }),
    antlionCast("sandblast", One("87FD"), aoe()),
    antlionCast("earthen-geyser", One("8806"), stack()),
    onActionEffect(
      "pound-sand",
      {abilityId: One("8806"), source: antlion},
      callout("global.getOut"),
      ~options={condition: isTarget},
    ),
    duranteCast("old-magic", One("88C3"), aoe()),
    onCast(
      "fallen-grace",
      {abilityId: One("8C2A"), source: durante},
      spread(),
      ~options={condition: isTarget},
    ),
    onActionEffect("antipodal-assault", {abilityId: One("38FC"), source: durante}, stack()),
    onActionEffect(
      "hard-slash",
      {abilityId: One("88C0"), source: durante},
      callout("sidesOnWall"),
      ~suppressMs=5000.0,
    ),
    duranteCast("twilight-phase", One("8CD8"), callout("global.sides")),
    duranteCast("dark-impact", One("88BA"), callout("global.getBehindAndOut")),
    duranteCast("arcane-edge", One("88C2"), tankBuster({})),
    bindAbility({
      id: "first-unsplit-explosion",
      eventKind: ActionEffect,
      match: {abilityId: One("88BE"), source: orb},
      updateState: ({nowMs, state}: stateTime) => {
        ...state,
        unsplitExplosionMs: Null.make(nowMs),
        laterFounts: false,
      },
    }),
    bindAbility({
      id: "later-fount-evidence",
      eventKind: ActionEffect,
      match: {abilityId: Many(["8C41", "88BD"]), source: durante},
      updateState: ({state}: stateContext) => {
        ...state,
        laterFounts: true,
        unsplitExplosionMs: Null.null,
      },
    }),
    bindAbility({
      id: "forsaken-fount-cast",
      eventKind: StartsUsing,
      match: {abilityId: One("88BB"), source: durante},
      updateState: ({event, nowMs, state}: castContext) => {
        ...state,
        fountAtMs: Null.make(nowMs +. event.castTimeMs),
      },
    }),
    bindAbility({
      id: "forsaken-fount-effect",
      eventKind: ActionEffect,
      match: {abilityId: One("88BB"), source: durante},
      updateState: ({nowMs, state}: stateTime) => {...state, fountAtMs: Null.make(nowMs)},
      delayMs: Fixed(1000.0),
      task: {policy: KeepPending, cancelOn: cancelOnSeal},
      postRun: earlyFount,
    }),
    bindCombatantName({
      id: "forsaken-fount-orbs",
      eventKind: AddedCombatant,
      match: {name: orb},
      condition: ({state}: orbContext) => state.laterFounts,
      updateState: rememberOrb,
      delayMs: Fixed(collectDelayMs),
      task: {policy: KeepPending, cancelOn: cancelOnSeal},
      postRun: callFountPattern,
    }),
  ],
})
