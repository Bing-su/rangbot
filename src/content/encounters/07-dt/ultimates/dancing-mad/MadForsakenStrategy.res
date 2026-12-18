open EncounterDefinition
open! MadState
module Rules = MadRules

type group = A | B
type pathGroup = {group: group, members: array<string>}
type plan = Move(string) | Tower(pathMarker, string, string) | Partner(pathMarker, string, string)
let towerGroups = dict{
  "kroxy-rinon": [A, A, B, B, B, B, A],
  "abba": [B, B, A, A, B, B, A],
  "bowtie": [A, A, A, B, B, B, B],
}
let pathGroup = (path: pathOfLight, world: Input.world): option<pathGroup> => {
  let allMarked = path.firstMarks->Array.length == 8
  if (
    path.secondMarks->Array.length != 4 ||
      (allMarked && !(path.secondMarks->Array.every(id => path.firstMarks->Array.includes(id))))
  ) {
    None
  } else if path.secondMarks->Array.some(world.player.matches) {
    Some({group: A, members: path.secondMarks})
  } else if allMarked && path.firstMarks->Array.some(world.player.matches) {
    Some({
      group: B,
      members: path.firstMarks->Array.filter(id => !(path.secondMarks->Array.includes(id))),
    })
  } else {
    None
  }
}

type actorRoles = {isRole: string => bool, isCategory: string => bool}
external roles: Input.actor => actorRoles = "%identity"
let priorityTowerSide = (path: pathOfLight, world: Input.world, members: array<string>, marker) => {
  let player = world.player
  if player.isRole("healer") {
    Some("left")
  } else {
    let partners = members->Array.filter(id => {
      if player.matches(id) {
        false
      } else {
        let actor = roles(world.actor(Some(id)))
        if player.isRole("tank") {
          actor.isRole("healer")
        } else if isCategory(player, "melee") {
          actor.isCategory("physicalRanged") || actor.isCategory("magicalRanged")
        } else {
          player.isRole("dps") && actor.isCategory("melee")
        }
      }
    })
    switch partners {
    | [id] =>
      path.marks
      ->Dict.get(id)
      ->Option.map(partner => {
        let sameMark = partner.marker == marker
        if player.isRole("tank") {
          sameMark ? "right" : "left"
        } else if isCategory(player, "melee") && sameMark {
          "left"
        } else {
          "right"
        }
      })
    | _ => None
    }
  }
}
let even = round => mod(round, 2) == 0
let evenBaits = dict{
  "tank": "oppositeClone",
  "healer": "baitLeftConeLeft",
  "dps": "rightConeOrClone",
}
let oddBaits = dict{"tank": "leftStack", "healer": "baitLeftConeOut", "dps": "rightStack"}
let bowtieFifth = dict{
  "tank": "baitLeftConeLeft",
  "healer": "baitLeftConeOut",
  "dps": "rightHitSpread",
}
let baitPlan = (strategy, round, role) =>
  switch (strategy, round) {
  | ("bowtie", 2 | 4) => Some(Move("nearAvoid"))
  | ("bowtie", 6 | 8) => Some(Move("nearSpread"))
  | _ =>
    let baits = if strategy == "bowtie" && round == 5 {
      bowtieFifth
    } else if even(round) {
      evenBaits
    } else {
      oddBaits
    }
    role->Option.flatMap(role => baits->Dict.get(role))->Option.map(move => Move(move))
  }
let sideFor = (marker: pathMarker) => marker == Cone ? "left" : "right"
let bowtieEvenTower = (path: pathOfLight, world: Input.world, members, marker) => {
  let side = sideFor(marker)
  let partners =
    members->Array.filter(id =>
      !world.player.matches(id) &&
      path.marks->Dict.get(id)->Option.map(mark => mark.marker) == Some(marker)
    )
  switch partners {
  | [id] =>
    switch path.marks->Dict.get(id) {
    | Some({name}) if name != "" => Partner(marker, side, name)
    | _ => Tower(marker, side, "outside")
    }
  | _ => Tower(marker, side, "outside")
  }
}
let markedTowerPlan = (path, world, round, strategy, members, marker: pathMarker) =>
  if marker == Stack {
    priorityTowerSide(path, world, members, marker)->Option.map(side => Tower(
      marker,
      side,
      side == "left" ? "outer" : "inner",
    ))
  } else if !even(round) {
    Some(Tower(marker, sideFor(marker), "far"))
  } else if strategy == "bowtie" {
    Some(bowtieEvenTower(path, world, members, marker))
  } else {
    let side = priorityTowerSide(path, world, members, marker)->Option.getOr("any")
    Some(Tower(marker, side, marker == Cone ? "near" : "far"))
  }
let strategyPlan = (path: pathOfLight, world: Input.world, round, strategy) =>
  switch (towerGroups->Dict.get(strategy), pathGroup(path, world)) {
  | (Some(groups), Some(local)) =>
    let role = world.player.role()
    let marker = playerEntry(world, path.marks)->Option.map(mark => mark.marker)
    if groups->Array.get(round - 2) != Some(local.group) {
      round == 3 && marker == Some(Stack) ? None : baitPlan(strategy, round, role)
    } else if strategy == "bowtie" && round == 8 && role->Option.isSome {
      Some(Move(role == Some("dps") ? "spreadRight" : "spreadLeft"))
    } else {
      switch marker {
      | Some(marker) if marker != Stack || !even(round) =>
        markedTowerPlan(path, world, round, strategy, local.members, marker)
      | _ => Some(Move("checkTower"))
      }
    }
  | _ => None
  }

let strategyTower = (path, world, round, strategy) =>
  strategyPlan(path, world, round, strategy)->Option.map(plan => {
    let options = even(round) ? {...Rules.info, durationMs: 9000.0} : {}
    let round = Rules.numeric(round)
    let (key, values) = switch plan {
    | Move(move) => ("strategyMovement", dict{"round": round, "move": Text(move)})
    | Tower(marker, side, position) => (
        "strategyTower",
        dict{
          "round": round,
          "marker": Text(markerKey(marker)),
          "side": Text(side),
          "position": Text(position),
        },
      )
    | Partner(marker, side, player) => (
        "strategyPartner",
        dict{
          "round": round,
          "marker": Text(markerKey(marker)),
          "side": Text(side),
          "player": Text(player),
        },
      )
    }
    withValues(authoredAlert(key, ~options), values)
  })
let strategyEndingBait = (path, world, round, strategy, time) =>
  switch strategyPlan(path, world, round, strategy) {
  | Some(Move(move)) =>
    Some(authoredAlert("strategyBaitMovement", ~options={values: dict{"time": time, "move": move}}))
  | Some(Tower(marker, side, _)) =>
    Some(
      authoredAlert(
        "strategyBaitTower",
        ~options={values: dict{"time": time, "marker": markerKey(marker), "side": side}},
      ),
    )
  | _ => None
  }
