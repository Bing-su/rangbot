open EncounterDefinition
open BlastBeat
module Fight = R9sState
let announce = (ring: batRing, bats: array<bat>, durationMs): decision<Fight.state> => {
  let destinations = bats->Array.filterMap(bat => bat.direction->Null.toOption)
  if (
    destinations->Array.length != bats->Array.length ||
      destinations->Array.length != (ring == Inner ? 2 : 3)
  ) {
    {
      diagnostic: InsufficientEvidence,
      alerts: [authoredAlert("batsUncertain", ~options={severity: Info, durationMs})],
    }
  } else {
    destinations->Array.sort((left, right) =>
      Int.compare(directions->Array.indexOf(left), directions->Array.indexOf(right))
    )
    let directionAt = index => destinations->Array.get(index)->Option.getOr("unknown")
    let values = dict{"first": directionAt(0), "second": directionAt(1), "third": directionAt(2)}
    let key = ring == Inner ? "batsInner" : "batsMiddle"
    {alerts: [authoredAlert(key, ~options={severity: Info, durationMs, values})]}
  }
}

let rules = BlastBeat.rules(
  ~read=(state: Fight.state) => state.bats,
  ~write=(state: Fight.state, bats) => {...state, bats},
  ~announce,
  ~outerKey="goMiddle",
)
