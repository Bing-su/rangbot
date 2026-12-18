module Board = ZoraalJaBoard
type quadrant = | @as("north") North | @as("east") East | @as("south") South | @as("west") West
type observation = {platform: Null.t<Board.platform>, quadrant: quadrant}

let quadrants = [North, East, South, West]

// Each pair is in the player's left, right order while facing the boss.
let optionsAt = (platform: Board.platform, far) =>
  switch (platform, far) {
  | (Northwest, false) => (West, North)
  | (Northeast, false) => (North, East)
  | (Southeast, false) => (East, South)
  | (Southwest, false) => (South, West)
  | (Northwest, true) => (East, South)
  | (Northeast, true) => (South, West)
  | (Southeast, true) => (West, North)
  | (Southwest, true) => (North, East)
  }

let mirrorPlatform = ({x, y}: Board.position): option<Board.platform> => {
  if x < 91.0 {
    Some(y < 91.0 ? Northwest : Southwest)
  } else if y < 91.0 {
    Some(Northeast)
  } else if y > 109.0 {
    Some(Southeast)
  } else {
    None
  }
}

let quadrantAt = ({x, y}: Board.position) => {
  if x < 98.0 {
    West
  } else if x > 102.0 {
    East
  } else if y < 98.0 {
    North
  } else {
    South
  }
}

let observe = position => {
  let platform = mirrorPlatform(position)
  let point = platform->Option.mapOr(position, value => Board.projectToMain(position, value, 21.21))
  {platform: Null.fromOption(platform), quadrant: quadrantAt(point)}
}

let message = (unsafe, platform, far) => {
  let safe = quadrants->Array.filter(quadrant => !(unsafe->Array.includes(quadrant)))
  switch (safe->Array.length, platform->Null.toOption, far->Null.toOption) {
  | (2, Some(platform), Some(far)) =>
    let (left, right) = optionsAt(platform, far)
    // Prefer the boss-side quadrant when both candidate quadrants are safe.
    let preferRight = far && (platform == Northeast || platform == Southwest)
    let safeRight = safe->Array.includes(right)
    if safe->Array.includes(left) && !(preferRight && safeRight) {
      "spreadLeft"
    } else if safeRight {
      "spreadRight"
    } else {
      "spreadSafe"
    }
  | _ => "spreadSafe"
  }
}
