module Evidence = PositionEvidence

type embrace = | @as("unknown") Unknown | @as("back") Back | @as("front") Front
type art =
  | @as("right") RightSwipe
  | @as("left") LeftSwipe
  | @as("stacks") Stacks
  | @as("protean") Protean
type side = | @as("lowX") LowX | @as("highX") HighX
type location = {player: Evidence.reference, side: side}

type state = {
  embrace: embrace,
  outerDarkness: bool,
  playerSide: Null.t<location>,
  sideInvalidatedAt: float,
  arts: dict<array<art>>,
}

let initialState = () => {
  embrace: Unknown,
  outerDarkness: false,
  playerSide: Null.null,
  sideInvalidatedAt: 0.0,
  arts: Dict.make(),
}

let boss = "Cloud of Darkness"

let embraceKey = (value: embrace) => (value :> string)
let artKey = (value: art) => (value :> string)
