open EncounterDefinition
module Data = EnuoExtremeState
module Geometry = EnuoGeometry
module Compass = CompassGeometry

let direction16 = CompassGeometry.direction16
let info = {severity: Info}
let center = Geometry.center
let portalOptions = {...info, durationMs: 6000.0}

let portalWarning = ({state}: Data.extraContext): decision<Data.state> => {
  let next = {...state, portals: []}
  let alert = switch state.portals {
  | [only] =>
    let key = only.aoe == Donut ? "portalUnder" : "portalAway"
    Some(
      authoredAlert(
        key,
        ~options={
          ...portalOptions,
          values: dict{
            "direction": Geometry.portalKey(only.direction),
            "stack": Data.stackKey(state.stack),
          },
        },
      ),
    )
  | [_, _] =>
    let middle = state.portals->Array.find(portal => portal.direction == Geometry.Middle)
    let side = state.portals->Array.find(portal => portal.direction != Geometry.Middle)
    switch (middle, side) {
    | (Some(middle), Some(side)) =>
      let key = middle.aoe == Donut ? "underBoss" : "underPortal"
      Some(
        authoredAlert(
          key,
          ~options={
            ...portalOptions,
            values: dict{
              "direction": Geometry.portalKey(side.direction),
              "stack": Data.stackKey(state.stack),
            },
          },
        ),
      )
    | _ => None
    }
  | _ => None
  }
  switch alert {
  | Some(alert) => {state: next, alerts: [alert]}
  | None => {state: next, diagnostic: InsufficientEvidence}
  }
}

let samePassage = (first: Data.passage, second: Data.passage) =>
  first.sourceId == second.sourceId &&
  first.ability == second.ability &&
  first.x == second.x &&
  first.y == second.y &&
  first.heading == second.heading

let passageAdvice = (big: array<Data.passage>) =>
  switch big->Array.get(0) {
  | None => Some(authoredAlert("getMiddle", ~options=info))
  | Some(first) if big->Array.length == 2 =>
    let cone = first.heading->Compass.headingBearingRadians->Geometry.direction8
    let card = mod(Geometry.directions8->Array.indexOf(cone), 2) == 0
    Some(authoredAlert(card ? "intercardinalSafe" : "global.cardinals", ~options=info))
  | Some(first) =>
    Compass.bearingRadians(center, {x: first.x, y: first.y})->Option.map(bearing => {
      let danger = Geometry.direction8(bearing)
      let left = Geometry.rotate8(danger, 2.0)
      let right = Geometry.rotate8(danger, 6.0)
      let (first, second) = if (
        Geometry.directions8->Array.indexOf(left) < Geometry.directions8->Array.indexOf(right)
      ) {
        (left, right)
      } else {
        (right, left)
      }
      authoredAlert(
        "passageSafe",
        ~options={...info, values: dict{"first": first, "second": second}},
      )
    })
  }

let passageWarning = ({state, event, nowMs}: Data.extraContext): decision<Data.state> => {
  let line: Data.passage = {
    sourceId: event.sourceId,
    ability: event.id,
    x: event.x,
    y: event.y,
    heading: event.heading,
    atMs: nowMs,
  }
  // Each volley arrives together. The closest separate volleys are 11.3 seconds apart.
  let firstAt = state.passages->Array.get(0)->Option.mapOr(nowMs, passage => passage.atMs)
  let volley = nowMs -. firstAt < 5000.0 ? state.passages : []
  if volley->Array.some(samePassage(line, _)) {
    {}
  } else {
    let passages = volley->Array.concat([line])
    let big = passages->Array.filter(sample => sample.ability == "C341")
    if passages->Array.length + big->Array.length < 4 {
      {state: {...state, passages}}
    } else {
      let next = {...state, passages: []}
      switch passageAdvice(big) {
      | None => {state: next, diagnostic: InsufficientEvidence}
      | Some(alert) => {state: next, alerts: [alert]}
      }
    }
  }
}

let recordStack = ({state, event}: Data.markerContext) => {
  ...state,
  stack: event.markerId == "02BD" ? Healers : Party,
}

let collectPortal = ({state, event}: Data.extraContext) => {
  let portal: Data.portal = {
    sourceId: event.sourceId,
    direction: Geometry.portalDirection({x: event.x, y: event.y}),
    aoe: event.id == "C339" || event.id == "C33B" ? Circle : Donut,
  }
  let duplicate =
    state.portals->Array.some(previous =>
      previous.sourceId == portal.sourceId &&
      previous.direction == portal.direction &&
      previous.aoe == portal.aoe
    )
  duplicate ? state : {...state, portals: state.portals->Array.concat([portal])}
}

let dodgeTorrent = ({event}: Data.extraContext): decision<Data.state> =>
  switch Compass.bearingRadians(center, {x: event.x, y: event.y}) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(bearing) =>
    let direction = Geometry.rotate16(direction16(bearing), 9.0)
    {
      alerts: [
        authoredAlert("torrentSafe", ~options={...info, values: dict{"direction": direction}}),
      ],
    }
  }

let rules = [
  bindMarker({
    id: "return-to-nothing",
    eventKind: HeadMarker,
    match: {markerId: Many(["02BD", "02BE"])},
    updateState: recordStack,
  }),
  bindCastExtra({
    id: "naught-grows",
    eventKind: StartsUsingExtra,
    match: {id: Many(["C339", "C33A", "C33B", "C33C"])},
    delayMs: Fixed(500.0),
    task: {key: _ => "portals", policy: KeepPending},
    updateState: collectPortal,
    postRun: portalWarning,
  }),
  bindCastExtra({
    id: "silent-torrent",
    eventKind: StartsUsingExtra,
    match: {id: One("C34B")},
    postRun: dodgeTorrent,
  }),
  bindCastExtra({
    id: "passage-of-naught",
    eventKind: StartsUsingExtra,
    match: {id: Many(["C341", "C342", "C343"])},
    postRun: passageWarning,
  }),
]
