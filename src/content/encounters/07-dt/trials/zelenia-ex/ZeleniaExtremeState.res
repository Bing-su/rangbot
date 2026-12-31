type phase =
  | @as("phase1") Phase1
  | @as("adds") Adds
  | @as("phase2") Phase2
  | @as("bloom1") Bloom1
  | @as("bloom2") Bloom2
  | @as("bloom3") Bloom3
  | @as("bloom4") Bloom4
  | @as("bloom5") Bloom5
  | @as("bloom6") Bloom6
type bait = | @as("near") Near | @as("far") Far
type baitWindow = Idle | Waiting(bait, float) | CalledUntil(float)
type tile = | @as("red") Red | @as("grey") Grey
type half = | @as("north") North | @as("south") South
type pose = {x: float, y: float, heading: float}
type state = {
  phase: phase,
  escelon: baitWindow,
  tiles: dict<tile>,
  bloom4Half: Null.t<half>,
  chakram: Null.t<pose>,
  bloom5Directions: Null.t<(string, string)>,
  bloom6Rose: Null.t<bool>,
}
type context = {state: state}
type cast = {abilityId: string, heading?: CompassGeometry.logCoordinate}
type castContext = {state: state, event: cast}
type player = {matches: string => bool, role: unit => option<string>, isRole: string => bool}
type actor = {role: unit => option<string>}
type world = {player: player, actor: option<string> => actor}
type marker = {targetId: string, markerId: string}
type markerContext = {state: state, event: marker, world: world}

let initialState = () => {
  phase: Phase1,
  escelon: Idle,
  tiles: Dict.make(),
  bloom4Half: Null.null,
  chakram: Null.null,
  bloom5Directions: Null.null,
  bloom6Rose: Null.null,
}

let baitKey = (value: bait) => (value :> string)
