open EncounterDefinition
type point = CompassGeometry.point
type pair = {first: Null.t<point>}

let near = (point: point) => Math.abs(point.y -. 100.0) < 10.0
let empty = () => {first: Null.null}

let collect = describe =>
  ({event, localState}: Mechanic.context<pair, point>): Mechanic.decision<pair> => {
    let point: point = {x: event.x, y: event.y}
    switch localState.first->Null.toOption {
    | None => {localState: {first: Null.make(point)}}
    | Some(first) =>
      switch describe(first, point) {
      | Some(values) => {
          localState: empty(),
          alerts: [authoredAlert("flails", ~options={...info, values})],
        }
      | None => {localState: empty(), diagnostic: InsufficientEvidence}
      }
    }
  }

let rule = (castId, describe) =>
  Mechanic.make(
    ~id="plummet",
    ~initial=empty,
    [
      Mechanic.castExtra({
        match: {id: One(castId)},
        postRun: collect(describe),
      }),
    ],
  )
