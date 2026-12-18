open EncounterDefinition
module Data = ZeleniaExtremeState
module Compass = CompassGeometry

type state = Data.state
type mapEvent = {location: string, flags: string}
type tileContext = {state: state, event: mapEvent}
type poseEvent = {...Data.pose, id: string}
type poseContext = {state: state, event: poseEvent}
type setPosition = ActorSetPos
type positionRule = {
  id: string,
  eventKind: setPosition,
  condition: poseContext => bool,
  postRun: poseContext => decision<state>,
}
external bindSetPosition: positionRule => trigger = "%identity"

let tileUpdates: mapMatch = {
  location: Many([
    "04",
    "05",
    "06",
    "07",
    "08",
    "09",
    "0A",
    "0B",
    "0C",
    "0D",
    "0E",
    "0F",
    "10",
    "11",
    "12",
    "13",
  ]),
  flags: Many(["01000040", "00020001", "00800040"]),
}
let innerWNW = "0A"
let outerNNE = "0C"
let outerENE = "0D"
let outerSSE = "0F"
let outerSSW = "10"
let roseMarker: markerMatch = {markerId: One("0250")}
let thunderIV: castMatch = {abilityId: Many(["A9BA", "A9BB"])}
let info = {severity: Info}
let movement = {...info, durationMs: 11400.0}

let rosesHalf = (tiles: dict<Data.tile>): Null.t<Data.half> => {
  let southeast = tiles->Dict.get(outerSSE)
  let southwest = tiles->Dict.get(outerSSW)
  if southeast == Some(Red) || southwest == Some(Red) {
    Null.make(Data.North)
  } else if southeast == Some(Grey) && southwest == Some(Grey) {
    Null.make(Data.South)
  } else {
    Null.null
  }
}

let roseOnYou = ({world, event}: Data.markerContext) => {
  if world.player.matches(event.targetId) {
    Some(true)
  } else {
    switch (world.player.role(), world.actor(Some(event.targetId)).role()) {
    | (Some(role), Some(marked)) => Some((role == "dps") == (marked == "dps"))
    | _ => None
    }
  }
}

let chakramDirections = ({x, y, heading}: Data.pose, tile: Data.tile) => {
  let safe = tile == Grey ? ["NE", "SW"] : ["SE", "NW"]
  let facing = Math.round(2.0 -. 2.0 *. heading /. Compass.pi)
  let cleaved = if Float.mod(facing, 2.0) != 0.0 {
    y < 100.0 ? ["NE", "NW"] : ["SE", "SW"]
  } else if x < 100.0 {
    ["NW", "SW"]
  } else {
    ["NE", "SE"]
  }
  let first = safe->Array.find(corner => !(cleaved->Array.includes(corner)))
  let second = safe->Array.find(corner => cleaved->Array.includes(corner))
  switch (first, second) {
  | (Some(first), Some(second)) => Some((first, second))
  | _ => None
  }
}

let chakramDecision = (state: state): decision<state> => {
  switch (state.phase, state.chakram->Null.toOption, state.tiles->Dict.get(outerNNE)) {
  | (Bloom5, Some(chakram), Some(tile)) if state.bloom5Directions == Null.null =>
    switch chakramDirections(chakram, tile) {
    | Some((first, _) as directions) => {
        state: {...state, bloom5Directions: Null.make(directions)},
        alerts: [
          authoredAlert("bloom5Start", ~options={...info, values: dict{"direction": first}}),
        ],
      }
    | None => {state: state}
    }
  | _ => {state: state}
  }
}

let trackTile = ({state, event}: tileContext): decision<state> => {
  let color = event.flags == "00020001" ? Data.Grey : Data.Red
  let tiles = Dict.copy(state.tiles)
  tiles->Dict.set(event.location, color)
  chakramDecision({...state, tiles})
}

let warnBloom1 = ({event}: Data.markerContext): decision<state> => {
  let key = event.markerId == "00A7" ? "bloom1Clockwise" : "bloom1Counterclockwise"
  {alerts: [authoredAlert(key, ~options=info)]}
}

let canWarnBloom2 = ({state}: Data.castContext) =>
  state.phase == Bloom2 && state.tiles->Dict.has(innerWNW)
let warnBloom2 = ({state, event}: Data.castContext): decision<state> => {
  let west = state.tiles->Dict.get(innerWNW) == Some(Data.Red)
  let key = switch (event.abilityId == "A9BB", west) {
  | (true, true) => "bloom2InWest"
  | (true, false) => "bloom2InEast"
  | (false, true) => "bloom2OutEast"
  | (false, false) => "bloom2OutWest"
  }
  {alerts: [authoredAlert(key, ~options=movement)]}
}

let roseEvidence = (phase, context: Data.markerContext) =>
  context.state.phase == phase && roseOnYou(context)->Option.isSome
let warnBloom3 = context => {
  alerts: [
    authoredAlert(roseOnYou(context) == Some(true) ? "roseOnYou" : "soakTower", ~options=info),
  ],
}

let isBloom4 = ({state}: tileContext) => state.phase == Bloom4
let warnRoseHalf = ({state}: tileContext): decision<state> => {
  let half = rosesHalf(state.tiles)
  let next = {...state, bloom4Half: half}
  switch half->Null.toOption {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(half) => {
      state: next,
      alerts: [authoredAlert(half == North ? "rosesNorth" : "rosesSouth", ~options=info)],
    }
  }
}

let warnBloom4Rose = (context: Data.markerContext): decision<state> => {
  let rose = roseOnYou(context) == Some(true)
  let half =
    context.state.bloom4Half
    ->Null.toOption
    ->Option.orElse(rosesHalf(context.state.tiles)->Null.toOption)
  let cue = switch half {
  | None => authoredAlert(rose ? "roseOnYou" : "spreadOnYou", ~options=info)
  | Some(half) =>
    let north = rose == (half == North)
    let key = rose ? "bloom4PersonalRose" : "bloom4PersonalSpread"
    authoredAlert(key, ~options={...info, values: dict{"half": north ? "north" : "south"}})
  }
  {alerts: [cue]}
}

let isChakram = ({state, event}: poseContext) =>
  state.phase == Bloom5 &&
  state.chakram == Null.null &&
  RegExp.test(/^40[0-9A-F]{6}$/i, event.id) &&
  Math.abs(100.0 -. event.x) >= 2.0 &&
  Math.abs(100.0 -. event.y) >= 2.0

let recordChakram = ({state, event}: poseContext) =>
  chakramDecision({
    ...state,
    chakram: Null.make({Data.x: event.x, y: event.y, heading: event.heading}),
  })

let isBloom5 = ({state}: Data.castContext) => state.phase == Bloom5
let warnBloom5 = ({state, event}: Data.castContext): decision<state> => {
  let (first, second) = state.bloom5Directions->Null.toOption->Option.getOr(("unknown", "unknown"))
  let key = event.abilityId == "A9BB" ? "bloom5InFirst" : "bloom5OutFirst"
  {
    alerts: [
      authoredAlert(key, ~options={...movement, values: dict{"first": first, "second": second}}),
    ],
  }
}

let warnBloom6Rose = (context: Data.markerContext): decision<state> => {
  let rose = roseOnYou(context) == Some(true)
  {
    state: {...context.state, bloom6Rose: Null.make(rose)},
    alerts: [authoredAlert(rose ? "roseOnYou" : "towerLater", ~options=info)],
  }
}

let isBloom6 = ({state}: Data.castContext) => state.phase == Bloom6
let warnBloom6 = ({state, event}: Data.castContext): decision<state> => {
  // Holy Hazard follows the sixth Bloom and uses its personal rose assignment.
  let key = switch (state.bloom6Rose->Null.toOption, state.tiles->Dict.get(outerENE)) {
  | (None, _) => "bloom6Dodge"
  | (Some(false), _) => "bloom6Tower"
  | (Some(true), None) => "bloom6RoseUnknown"
  | (Some(true), Some(tile)) =>
    let inside = (event.abilityId == "A8E1") == (tile == Red)
    inside ? "bloom6RoseIn" : "bloom6RoseOut"
  }
  {alerts: [authoredAlert(key, ~options=movement)]}
}

let rules = [
  bindMapEffect({
    id: "bloom-tiles",
    eventKind: MapEffect,
    match: tileUpdates,
    postRun: trackTile,
  }),
  bindMarker({
    id: "bloom-1",
    eventKind: HeadMarker,
    match: {markerId: Many(["00A7", "00A8"])},
    postRun: warnBloom1,
  }),
  bindAbility({
    id: "bloom-2",
    eventKind: StartsUsing,
    match: thunderIV,
    condition: canWarnBloom2,
    suppressMs: Fixed(30000.0),
    postRun: warnBloom2,
  }),
  bindMarker({
    id: "bloom-3-rose-marker",
    eventKind: HeadMarker,
    match: roseMarker,
    condition: roseEvidence(Bloom3, _),
    suppressMs: Fixed(10000.0),
    postRun: warnBloom3,
  }),
  bindMapEffect({
    id: "bloom-4-rose-half",
    eventKind: MapEffect,
    match: tileUpdates,
    condition: isBloom4,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(100000.0),
    postRun: warnRoseHalf,
  }),
  bindMarker({
    id: "bloom-4-rose-marker",
    eventKind: HeadMarker,
    match: roseMarker,
    condition: roseEvidence(Bloom4, _),
    suppressMs: Fixed(10000.0),
    postRun: warnBloom4Rose,
  }),
  bindSetPosition({
    id: "bloom-5-chakram",
    eventKind: ActorSetPos,
    condition: isChakram,
    postRun: recordChakram,
  }),
  bindAbility({
    id: "bloom-5-movement",
    eventKind: StartsUsing,
    match: thunderIV,
    condition: isBloom5,
    suppressMs: Fixed(30000.0),
    postRun: warnBloom5,
  }),
  bindMarker({
    id: "bloom-6-rose-marker",
    eventKind: HeadMarker,
    match: roseMarker,
    condition: roseEvidence(Bloom6, _),
    suppressMs: Fixed(10000.0),
    postRun: warnBloom6Rose,
  }),
  bindAbility({
    id: "bloom-6-movement",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A8DF", "A8E1"])},
    condition: isBloom6,
    suppressMs: Fixed(30000.0),
    postRun: warnBloom6,
  }),
]
