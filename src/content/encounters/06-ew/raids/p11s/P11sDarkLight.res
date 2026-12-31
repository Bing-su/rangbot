open EncounterDefinition
open! P11sState

type range = Near | Far
type assignment = (Observation.partnership<range>, color)

let phase = (state: state) =>
  switch state.phase->Null.toOption {
  | None => Some("opening")
  | Some(Letter) => None
  | Some(current) => Some((current :> string))
  }

let announceAssignment = ((partner, myColor): assignment): Observation.guidance => {
  let color = (myColor :> string)
  let distance = partner.link == Near ? "Near" : "Far"
  let role = partner.role->Null.toOption->Option.getOr("unknown")
  let own = authoredAlert(
    color ++ distance,
    ~options={
      durationMs: 6000.0,
      values: dict{"player": displayName(partner.name), "role": role},
    },
  )
  let names =
    partner.others
    ->Array.filterMap(((name, range)) => range == partner.link ? Some(displayName(name)) : None)
    ->Array.toSorted(String.compare)
  switch (names->Array.get(0), names->Array.get(1)) {
  | (Some(player1), Some(player2)) =>
    Show([
      own,
      silentAlert(
        "other" ++ distance,
        {
          severity: Info,
          durationMs: 6000.0,
          values: dict{"player1": player1, "player2": player2},
        },
      ),
    ])
  | _ => Show([own])
  }
}

let rules = {
  let colors = Observation.byTarget([("DE1", Light), ("DE2", Dark), ("DE3", Light), ("DE4", Dark)])
  let myPair = Observation.partnerOf(
    Observation.player,
    [("00EC", Far), ("00ED", Far), ("00EE", Far), ("00EF", Far), ("00F0", Near), ("00F1", Near)],
  )
  let assignment = Observation.pair(myPair, colors(Observation.player))
  [
    Observation.on(assignment, ~afterFirstMs=500.0).oncePerPhase(
      "dark-light-pair",
      ~phase,
      ~cancelOn=onPhaseChange,
      announceAssignment,
    ),
  ]
}
