// The delayed rule opens the window before the collector sees the first row.
// Suppressed rows may join an open window but cannot start the next one.
type t = Null.t<array<string>>

let start = () => Null.make([])
let closed = Null.null

let collect = (window, targetId) =>
  window->Null.map(players =>
    EncounterActors.addDistinctPlayer(players, targetId)->Option.getOr(players)
  )

let marked = (window, playerId) =>
  switch (window->Null.toOption, playerId) {
  | (Some(players), Some(id)) if players->Array.length > 0 => Some(players->Array.includes(id))
  | _ => None
  }
