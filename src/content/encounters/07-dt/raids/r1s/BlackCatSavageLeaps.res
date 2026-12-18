open EncounterDefinition
module Fight = BlackCatSavageState
type state = Fight.state
type event = {abilityId: string, sourceId: string}
type context = {event: event, state: state}

let landingSide = (side: Fight.side, half: Fight.half) =>
  switch (side, half) {
  | (_, Fight.South) => side
  | (Fight.West, Fight.North) => Fight.East
  | (Fight.East, Fight.North) => Fight.West
  }
let direction = side => side == Fight.West ? "W" : "E"

let warnPaw = ({event, state}: context): decision<state> => {
  let side = event.abilityId == "944D" || event.abilityId == "944E" ? Fight.West : Fight.East
  let outsideFirst = event.abilityId == "944D" || event.abilityId == "9450"
  let previous = state.paw->Null.toOption
  let paw: Fight.paw = {
    side,
    outsideFirst,
    half: previous->Option.mapOr(Null.null, paw => paw.half),
    resolved: previous->Option.mapOr(false, paw => paw.resolved),
  }
  let key = outsideFirst ? "outsideInside" : "insideOutside"
  {
    state: {...state, paw: Null.make(paw)},
    alerts: [
      authoredAlert(key, ~options={severity: Info, values: dict{"direction": direction(side)}}),
    ],
  }
}

let hasPaw = ({state}: context) => state.paw->Null.toOption->Option.isSome
let rememberCrossing = ({event, state}: context) => {
  let previous = state.crossing->Null.toOption
  let crossing: Fight.leap = {
    side: event.abilityId == "9457" ? Fight.West : Fight.East,
    half: previous->Option.mapOr(Null.null, crossing => crossing.half),
    resolved: previous->Option.mapOr(false, crossing => crossing.resolved),
  }
  {...state, crossing: Null.make(crossing)}
}

let cloneAlert = (key, side, half) =>
  authoredAlert(
    key,
    ~options={severity: Info, values: dict{"direction": direction(landingSide(side, half))}},
  )

let warnClone = ({event, state}: context): decision<state> =>
  switch state.placements->Dict.get(event.sourceId) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(point) =>
    let half = point.y < 100.0 ? Fight.North : Fight.South
    switch (state.paw->Null.toOption, state.crossing->Null.toOption) {
    | (Some(paw), _) if paw.half->Null.toOption->Option.isNone => {
        state: {...state, paw: Null.make({...paw, half: Null.make(half)})},
      }
    | (_, Some(crossing)) if crossing.half->Null.toOption->Option.isNone => {
        state: {...state, crossing: Null.make({...crossing, half: Null.make(half)})},
      }
    | (Some(paw), Some(crossing)) =>
      if !paw.resolved && paw.half->Null.toOption == Some(half) {
        let key = paw.outsideFirst ? "clonePawOutsideFirst" : "clonePawInsideFirst"
        {
          state: {...state, paw: Null.make({...paw, resolved: true})},
          alerts: [cloneAlert(key, paw.side, half)],
        }
      } else if !crossing.resolved && crossing.half->Null.toOption == Some(half) {
        {
          state: {...state, crossing: Null.make({...crossing, resolved: true})},
          alerts: [cloneAlert("cloneCrossing", crossing.side, half)],
        }
      } else {
        {}
      }
    | _ => {}
    }
  }

let rules = [
  bindAbility({
    id: "leaping-one-two-paw",
    eventKind: StartsUsing,
    match: {abilityId: Many(["944D", "944E", "944F", "9450"]), source: "Black Cat"},
    postRun: warnPaw,
  }),
  bindAbility({
    id: "leaping-quadruple-crossing",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9457", "982F"]), source: "Black Cat"},
    condition: hasPaw,
    updateState: rememberCrossing,
    alert: authoredAlert("proximity", ~options={severity: Info}),
  }),
  bindTether({
    id: "soulshade-leaps",
    eventKind: Tether,
    match: {id: One("0066")},
    postRun: warnClone,
  }),
]
