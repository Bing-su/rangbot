type turn = | @as("cw") Clockwise | @as("ccw") Counterclockwise
type direction =
  | @as("front") Front
  | @as("right") ToRight
  | @as("back") Back
  | @as("left") ToLeft
let directionKey = (value: direction) => (value :> string)

type reload = {actions: array<string>, failed: array<int>}
type state = {
  armaments: int,
  ketudukeActive: bool,
  bossTurn: Null.t<turn>,
  playerTurn: Null.t<turn>,
  blightSafe: Null.t<direction>,
  reload: Null.t<reload>,
}
let initialState = (): state => {
  armaments: 0,
  ketudukeActive: false,
  bossTurn: Null.null,
  playerTurn: Null.null,
  blightSafe: Null.null,
  reload: Null.null,
}
