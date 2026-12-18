module Board = ZoraalJaBoard

type fireWind = | @as("fireInside") FireInside | @as("fireOutside") FireOutside
type cross = | @as("seCross") SoutheastCross | @as("swCross") SouthwestCross
type layout = {fireWind: Null.t<fireWind>, cross: Null.t<cross>}
type lane = {platform: Board.platform, inner: bool}
type advice = {effect: string, platform: Board.platform, tile: string}

let emptyLayout = () => {fireWind: Null.null, cross: Null.null}

let platformKey = (platform: Board.platform) =>
  switch platform {
  | Northwest => "northwest"
  | Northeast => "northeast"
  | Southwest => "southwest"
  | Southeast => "southeast"
  }

let lanes = (platform: Board.platform): array<Board.tile> =>
  switch platform {
  | Northeast => [NortheastNorth, NortheastEast, NorthCorner, EastCorner]
  | Southeast => [SoutheastEast, SoutheastSouth, EastCorner, SouthCorner]
  | Southwest => [SouthwestSouth, SouthwestWest, SouthCorner, WestCorner]
  | Northwest => [NorthwestWest, NorthwestNorth, WestCorner, NorthCorner]
  }

let leftTile = (platform: Board.platform): Board.tile =>
  switch platform {
  | Northwest => NorthwestNorth
  | Northeast => NortheastEast
  | Southeast => SoutheastSouth
  | Southwest => SouthwestWest
  }

let crossMap = (cross, tile: Board.tile): array<Board.tile> =>
  switch (cross, tile) {
  | (SoutheastCross, EastCorner) => [SoutheastEast, NorthwestNorth]
  | (SoutheastCross, SoutheastEast) => [SouthCorner, WestCorner]
  | (SoutheastCross, SoutheastSouth) => [EastCorner, NorthCorner]
  | (SoutheastCross, SouthwestSouth) => [SouthCorner, EastCorner]
  | (SoutheastCross, SouthwestWest) => [WestCorner, NorthCorner]
  | (SoutheastCross, WestCorner) => [SouthwestSouth, NortheastEast]
  | (SouthwestCross, EastCorner) => [SoutheastSouth, NorthwestWest]
  | (SouthwestCross, SoutheastEast) => [EastCorner, NorthCorner]
  | (SouthwestCross, SoutheastSouth) => [SouthCorner, WestCorner]
  | (SouthwestCross, SouthwestSouth) => [WestCorner, NorthCorner]
  | (SouthwestCross, SouthwestWest) => [SouthCorner, EastCorner]
  | (SouthwestCross, WestCorner) => [SouthwestWest, NortheastNorth]
  | _ => []
  }

// A sword on the south corner can start from either southern mirror platform.
let crossSouthCorner = (cross, platform: Board.platform): array<Board.tile> =>
  switch (cross, platform) {
  | (SoutheastCross, Southeast) => [SoutheastSouth, NorthwestWest]
  | (SoutheastCross, Southwest) => [SouthwestWest, NortheastNorth]
  | (SouthwestCross, Southeast) => [SoutheastEast, NorthwestNorth]
  | (SouthwestCross, Southwest) => [SouthwestSouth, NortheastEast]
  | _ => []
  }

let fireWindLane = (tile: Board.tile): option<lane> =>
  switch tile {
  | NortheastNorth => Some({platform: Northwest, inner: true})
  | NortheastEast => Some({platform: Southeast, inner: false})
  | EastCorner => Some({platform: Northwest, inner: false})
  | NorthwestNorth => Some({platform: Northeast, inner: true})
  | NorthwestWest => Some({platform: Southwest, inner: false})
  | WestCorner => Some({platform: Northeast, inner: false})
  | _ => None
  }

let mapSword = (position: Board.position) => {
  let platform: Board.platform = switch (position.x < 85.0, position.y < 85.0) {
  | (true, true) => Northwest
  | (false, true) => Northeast
  | (true, false) => Southwest
  | (false, false) => Southeast
  }
  // These swords sit at the back of their mirror tiles.
  (platform, Board.boardTile(Board.projectToMain(position, platform, 22.98)))
}

let firedLane = position => {
  let (platform, tile) = mapSword(position)
  switch tile {
  | Some(NorthCorner) =>
    Some({platform: platform == Northwest ? Southwest : Southeast, inner: true})
  | Some(tile) => fireWindLane(tile)
  | None => None
  }
}

let crossedTiles = (position, cross) => {
  let (platform, tile) = mapSword(position)
  switch tile {
  | Some(SouthCorner) => crossSouthCorner(cross, platform)
  | Some(tile) => crossMap(cross, tile)
  | None => []
  }
}

let observeTrackLayout = (layout, location) =>
  switch location {
  | "05" => {...layout, fireWind: Null.make(FireInside)}
  | "08" => {...layout, fireWind: Null.make(FireOutside)}
  | "02" => {...layout, cross: Null.make(SouthwestCross)}
  | "03" => {...layout, cross: Null.make(SoutheastCross)}
  | _ => layout
  }

let tileAdvice = (platform, first: Board.tile) =>
  switch first {
  | NorthCorner | EastCorner | SouthCorner | WestCorner => "corners"
  | _ => first == leftTile(platform) ? "left" : "right"
  }

let forgedTrackAdvice = (layout, swords: array<Board.position>): option<advice> =>
  switch (layout.cross->Null.toOption, layout.fireWind->Null.toOption) {
  | (Some(cross), Some(fireWind)) =>
    let blocked = Set.make()
    let lane = swords->Array.reduce(None, (lane, position) =>
      if position.y < 85.0 {
        firedLane(position)->Option.orElse(lane)
      } else {
        if position.y > 115.0 {
          crossedTiles(position, cross)->Array.forEach(tile => blocked->Set.add(tile)->ignore)
        }
        lane
      }
    )
    lane->Option.flatMap(({platform, inner}) =>
      switch lanes(platform)->Array.filter(tile => !(blocked->Set.has(tile))) {
      | [first, _] =>
        let effect = inner == (fireWind == FireInside) ? "fire" : "wind"
        Some({platform, effect, tile: tileAdvice(platform, first)})
      | _ => None
      }
    )
  | _ => None
  }
