module Board = ZoraalJaBoard
type corner = | @as("north") North | @as("east") East | @as("south") South | @as("west") West
let cornerKey = (value: corner) => (value :> string)
let tileKey = (value: Board.tile) => (value :> string)
let corners = [North, East, South, West]
let innerTiles: array<Board.tile> = [InsideNorth, InsideSouth, InsideEast, InsideWest]

let cornerDirection = (tile: Board.tile) =>
  switch tile {
  | NorthCorner => Some(North)
  | EastCorner => Some(East)
  | SouthCorner => Some(South)
  | WestCorner => Some(West)
  | _ => None
  }

let vollokCorner = (observation, mirrored) =>
  Board.swordPosition(observation)->Option.flatMap(position => {
    let point = mirrored
      ? Board.projectToMain(position, Board.platformAt(position), 21.21)
      : position
    Board.boardTile(point)->Option.flatMap(cornerDirection)
  })

let trackCleaves = (platform: Board.platform, corner) =>
  switch (platform, corner) {
  | (Northeast, North) => [Board.InsideNorth, Board.InsideWest]
  | (Northeast, East) => [Board.InsideEast, Board.InsideSouth]
  | (Southeast, East) => [Board.InsideSouth, Board.InsideWest]
  | (Southeast, South) => [Board.InsideNorth, Board.InsideEast]
  | (Southwest, South) => [Board.InsideSouth, Board.InsideEast]
  | (Southwest, West) => [Board.InsideWest, Board.InsideNorth]
  | (Northwest, West) => [Board.InsideNorth, Board.InsideEast]
  | (Northwest, North) => [Board.InsideWest, Board.InsideSouth]
  | _ => []
  }

let trackUnsafeTiles = observation =>
  switch Board.swordPosition(observation) {
  | None => []
  | Some(position) =>
    // Track swords stand farther back on their mirror platform than Chasm swords.
    let platform = Board.platformAt(position)
    Board.projectToMain(position, platform, 22.98)
    ->Board.boardTile
    ->Option.flatMap(cornerDirection)
    ->Option.mapOr([], corner => trackCleaves(platform, corner))
  }

let safeVollokCorner = unsafe =>
  switch corners->Array.filter(corner => !Array.includes(unsafe, corner)) {
  | [only] => Some(only)
  | _ => None
  }

let safeTrackTile = unsafe =>
  switch innerTiles->Array.filter(tile => !Array.includes(unsafe, tile)) {
  // Source strategy calls the first remaining inner tile when one or two are open.
  | [first] | [first, _] => Some(first)
  | _ => None
  }
