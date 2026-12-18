module Evidence = PositionEvidence

type embrace = | @as("unknown") Unknown | @as("back") Back | @as("front") Front
type followup = | @as("death") Death | @as("aero") Aero
type bladeDirection = | @as("left") Left | @as("right") Right | @as("out") Out
type art =
  | @as("right") RightSwipe
  | @as("left") LeftSwipe
  | @as("stacks") Stacks
  | @as("protean") Protean
type side = | @as("lowX") LowX | @as("highX") HighX
type location = {player: Evidence.reference, side: side}

type state = {
  embrace: embrace,
  bladeFollowup: Null.t<followup>,
  outerDarkness: bool,
  playerSide: Null.t<location>,
  sideInvalidatedAt: float,
  arts: dict<array<art>>,
}

let initialState = () => {
  embrace: Unknown,
  bladeFollowup: Null.null,
  outerDarkness: false,
  playerSide: Null.null,
  sideInvalidatedAt: 0.0,
  arts: Dict.make(),
}

let boss = "Cloud of Darkness"
let info: EncounterDefinition.calloutOptions = {severity: Info}

let embraceKey = (value: embrace) => (value :> string)
let followupKey = (value: followup) => (value :> string)
let bladeKey = (value: bladeDirection) => (value :> string)
let artKey = (value: art) => (value :> string)
