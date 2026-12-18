module Geometry = LindwurmGeometry
type towerAssignment =
  | @as("front") Front
  | @as("right") Right
  | @as("rear") Rear
  | @as("left") Left
type entrancePattern = | @as("cardinal") Cardinal | @as("intercardinal") Intercardinal
external towerKey: towerAssignment => string = "%identity"

let towerAssignment = (count): Null.t<towerAssignment> =>
  switch count {
  | "436" => Some(Front)
  | "437" => Some(Right)
  | "438" => Some(Rear)
  | "439" => Some(Left)
  | _ => None
  }->Null.fromOption

let solveEntrance = (assignment: Null.t<towerAssignment>, pattern: entrancePattern): option<
  Geometry.direction,
> =>
  switch assignment->Null.toOption {
  | None => None
  | Some(Front) => Some(pattern == Cardinal ? "S" : "SW")
  | Some(Right) => Some(pattern == Cardinal ? "W" : "NW")
  | Some(Rear) => Some(pattern == Cardinal ? "N" : "NE")
  | Some(Left) => Some(pattern == Cardinal ? "E" : "SE")
  }
