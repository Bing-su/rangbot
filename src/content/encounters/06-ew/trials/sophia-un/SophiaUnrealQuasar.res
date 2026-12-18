open EncounterDefinition
module Data = SophiaUnrealState
type state = Data.state

type strength = Soft | Hard
type split = Insufficient | Balanced | Meteor | Tilt(Data.scaleSide, strength)
type coordinate = option<CompassGeometry.logCoordinate>
type snapshot = {x: coordinate, y: coordinate}
type scaleEvent = {sourceId: string, sourceSnapshot: snapshot}
type scaleContext = {state: state, event: scaleEvent}

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"
let sideKey = (value: Data.scaleSide) => (value :> string)

let tetherCollectionMs = 500.0
let tetherSuppressionMs = 5000.0
let scaleCount = 8.0
let scalesPerSide = 4
let westScaleOffsets = Map.fromArray([(-4.0, 0.0), (-11.0, 1.0), (9.0, 2.0), (3.0, 3.0)])
let eastScaleOffsets = Map.fromArray([(3.0, 4.0), (9.0, 5.0), (-4.0, 6.0), (-11.0, 7.0)])

let scaleSide = (id, base): option<Data.scaleSide> =>
  base
  ->Null.toOption
  ->Option.flatMap(base => {
    let offset = parseInt(id, 16) -. base
    offset >= 0.0 && offset < scaleCount
      ? Some(offset < Int.toFloat(scalesPerSide) ? Data.West : Data.East)
      : None
  })

let classifyQuasarSplit = (east, west) => {
  let fewest = min(east, west)
  let most = max(east, west)
  if fewest == 0 || most > scalesPerSide {
    Insufficient
  } else if east == west && most <= 3 {
    Balanced
  } else if most == 3 && fewest == 1 {
    // Three orange weights balance one blue weight.
    Meteor
  } else {
    let side = east > west ? Data.East : Data.West
    if most - fewest == 1 {
      Tilt(side, Soft)
    } else if most == 4 && fewest == 2 {
      Tilt(side, Hard)
    } else {
      Insufficient
    }
  }
}

let quasarSplit = (wave: Data.quasarWave, base) => {
  let east = ref(0)
  let west = ref(0)
  let known = wave.tethers->Array.every(id =>
    switch scaleSide(id, base) {
    | None => false
    | Some(Data.East) =>
      east := east.contents + 1
      true
    | Some(Data.West) =>
      west := west.contents + 1
      true
    }
  )
  known ? classifyQuasarSplit(east.contents, west.contents) : Insufficient
}

let tiltWarning = (side, strength, durationMs, ~id=?) =>
  authoredAlert(
    strength == Soft ? "tiltSoft" : "tiltHard",
    ~options={
      durationMs,
      ?id,
      values: dict{"side": sideKey(side)},
    },
  )

let earlyTiltId = (wave: Data.quasarWave) => "quasar-tilt-" ++ Float.toString(wave.startedAtMs)

let resolveBlueCast = (state: state, wave: Data.quasarWave, id): decision<state> => {
  let split = quasarSplit(wave, state.scaleBase)
  let next = {...state, quasar: Null.make({...wave, castHandled: true})}
  if split == Meteor {
    wave.earlySide->Null.toOption->Option.isNone ? {} : {state: next, retract: [earlyTiltId(wave)]}
  } else {
    switch scaleSide(id, state.scaleBase) {
    | None => {diagnostic: InsufficientEvidence}
    | Some(blueSide) =>
      // The blue cast identifies the unsafe side even if a tether was missed.
      let safeSide = blueSide == Data.West ? Data.East : Data.West
      switch (wave.earlySide->Null.toOption, split) {
      | (Some(side), _) if side == safeSide => {state: next}
      | (Some(_), _) => {
          state: next,
          retract: [earlyTiltId(wave)],
          alerts: [
            authoredAlert(
              "tiltCorrection",
              ~options={durationMs: 10000.0, values: dict{"side": sideKey(safeSide)}},
            ),
          ],
        }
      | (None, Insufficient) => {diagnostic: InsufficientEvidence}
      | (None, _) if !(wave.tethers->Array.includes(id)) => {diagnostic: InsufficientEvidence}
      | (None, Tilt(side, _)) if side != safeSide => {state: next, diagnostic: InsufficientEvidence}
      | (None, Tilt(_, strength)) => {
          state: next,
          alerts: [tiltWarning(safeSide, strength, 10000.0)],
        }
      | (None, _) => {state: next, alerts: [tiltWarning(safeSide, Hard, 10000.0)]}
      }
    }
  }
}

let recordScales = ({state, event}: scaleContext) => {
  let {x, y} = event.sourceSnapshot
  switch (CompassGeometry.measured(x), CompassGeometry.measured(y)) {
  | (Some(x), Some(y)) if x != 0.0 =>
    let offsets = x < 0.0 ? westScaleOffsets : eastScaleOffsets
    switch offsets->Map.get(Math.floor(y)) {
    | Some(offset) => // Scale actors have consecutive IDs in physical order.
      {...state, scaleBase: Null.make(parseInt(event.sourceId, 16) -. offset)}
    | None => state
    }
  | _ => state
  }
}

let collectQuasar = ({state, event, world, nowMs}: Data.sourceContext) => {
  let id = world.actor(event.sourceId).id->Option.getOr("")
  switch state.quasar->Null.toOption {
  | Some(wave) if nowMs -. wave.startedAtMs < tetherSuppressionMs =>
    if wave.tethers->Array.includes(id) {
      state
    } else {
      {...state, quasar: Null.make({...wave, tethers: wave.tethers->Array.concat([id])})}
    }
  | _ =>
    let wave: Data.quasarWave = {
      startedAtMs: nowMs,
      tethers: [id],
      earlySide: Null.null,
      castHandled: false,
    }
    {...state, quasar: Null.make(wave)}
  }
}

let readyQuasar = (state: state, nowMs) =>
  state.quasar
  ->Null.toOption
  ->Option.filter(wave =>
    !wave.castHandled &&
    nowMs -. wave.startedAtMs >= tetherCollectionMs &&
    Data.activeClones(state.clones, nowMs)->Option.isNone
  )

let rules = [
  bindAbility({
    id: "record-scale-positions",
    eventKind: ActionEffect,
    match: {abilityId: Many(["7DA2", "7DA3"])},
    condition: ({state}: scaleContext) => state.scaleBase->Null.toOption->Option.isNone,
    updateState: recordScales,
  }),
  bindTether({
    id: "collect-quasar-tethers",
    eventKind: Tether,
    match: {id: One("0011")},
    condition: ({state, nowMs}: Data.sourceContext) =>
      Data.activeClones(state.clones, nowMs)->Option.isNone,
    updateState: collectQuasar,
  }),
  bindTether({
    id: "tilt-via-tethers",
    eventKind: Tether,
    match: {id: One("0011")},
    condition: ({state, nowMs}: Data.stateTime) =>
      Data.activeClones(state.clones, nowMs)->Option.isNone,
    delayMs: Fixed(tetherCollectionMs),
    suppressMs: Fixed(tetherSuppressionMs),
    postRun: ({state, nowMs}: Data.stateTime) =>
      switch readyQuasar(state, nowMs) {
      | None => {}
      | Some(wave) =>
        switch quasarSplit(wave, state.scaleBase) {
        | Insufficient => {diagnostic: InsufficientEvidence}
        | Tilt(side, strength) => {
            state: {...state, quasar: Null.make({...wave, earlySide: Null.make(side)})},
            alerts: [tiltWarning(side, strength, 12000.0, ~id=earlyTiltId(wave))],
          }
        | _ => {}
        }
      },
  }),
  bindAbility({
    id: "tilt-via-blue-cast",
    eventKind: StartsUsing,
    match: {abilityId: One("7DA3"), source: Data.sophia},
    postRun: ({state, event, world, nowMs}: Data.sourceContext) =>
      switch readyQuasar(state, nowMs) {
      | None => {}
      | Some(wave) => resolveBlueCast(state, wave, world.actor(event.sourceId).id->Option.getOr(""))
      },
  }),
  bindAbility({
    id: "clear-quasar-tethers",
    eventKind: ActionEffect,
    match: {abilityId: One("7DA3")},
    updateState: ({state}: Data.stateContext) => {...state, quasar: Null.null},
  }),
]
