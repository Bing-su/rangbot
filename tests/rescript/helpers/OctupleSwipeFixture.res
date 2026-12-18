module Input = CombatInputFixture

type date
@new external date: float => date = "Date"
@send external iso: date => string = "toISOString"

let minotaur: Input.actor = {id: "40000001", name: "Servomechanical Minotaur 16"}
let pi = Math.Constants.pi
let octupleOpening = (pi, 0.0, pi /. 2.0, -.pi /. 2.0)
let (front, back, right, left) = octupleOpening
let octupleRewind = [front, back, right, left, left, right, back, front]

let octupleCast = () => Input.cast("7C80", minotaur, None, Some({castTimeSeconds: 10.8}))

let octupleTelegraph = (atMs, heading) =>
  "263|" ++
  date(atMs)->iso ++
  "|40000002|7C7B|100|100|0|" ++
  Float.toString(heading) ++ "|dd76513d3dd59f5a"
