open EncounterDefinition
open! MadState
module Rules = MadRules

let otherElement = element => element == Fire ? Water : Fire
let shortElement = ({durations}: bowels): option<element> =>
  switch (durations->Dict.get("fire"), durations->Dict.get("water")) {
  | (Some(fire), Some(water)) if fire < 20000.0 == (water < 20000.0) => None
  | (None, None) => None
  | (fire, water) =>
    let fireShort = fire->Option.mapOr(false, duration => duration < 20000.0)
    let waterLong = water->Option.mapOr(false, duration => duration >= 20000.0)
    Some(fireShort || waterLong ? Fire : Water)
  }
let ranged = (world: Input.world) =>
  isCategory(world.player, "physicalRanged") || isCategory(world.player, "magicalRanged")
let elementOf = (bowels: bowels, world) =>
  playerEntry(world, bowels.players)->Option.map(player => player.element)
let observedLocalAssignment = (bowels: bowels, world: Input.world) => {
  let players = bowels.players->Dict.valuesToArray
  // Both marked pairs must be present before treating an unmarked player as wind.
  elementOf(bowels, world)->Option.isSome ||
    (world.player.id->Option.isSome &&
    players->Array.length == 4 &&
    players->Array.filter(player => player.element == Fire)->Array.length == 2)
}
type actorRoles = {isRole: string => bool}
external actorRoles: Input.actor => actorRoles = "%identity"
let waterBait = (bowels: bowels, world: Input.world) =>
  switch bowels.players
  ->Dict.toArray
  ->Array.filter(((id, target)) =>
    target.element == Water && target.name != "" && actorRoles(world.actor(Some(id))).isRole("dps")
  ) {
  | [(_, target)] => target.name
  | _ => ""
  }

let shortMove = (mine, short, waterPlayer) =>
  switch mine {
  | Some(mine) if mine == short => "bait"
  | Some(Water) => "donut"
  | Some(Fire) => waterPlayer == "" ? "middle" : "middleNear"
  | _ => "wind"
  }
let direction = (bowels: bowels, key) => bowels.directions->Dict.get(key)->Option.getOr("Unknown")

let firstValues = (bowels: bowels, world: Input.world, action, element, side) => {
  let names =
    bowels.players
    ->Dict.toArray
    ->Array.filterMap(((id, mark)) =>
      mark.element == element && mark.name != "" && !world.player.matches(id)
        ? Some(mark.name)
        : None
    )
  let targets = switch (elementOf(bowels, world) == Some(element), names->Array.length != 0) {
  | (true, true) => "withYou"
  | (true, false) => "you"
  | (false, true) => "others"
  | (false, false) => "missing"
  }
  dict{
    "action": action,
    "element": elementKey(element),
    "side": side,
    "players": names->Array.join(", "),
    "targets": targets,
    "dir": direction(bowels, elementKey(element)),
    "windDir": direction(bowels, "wind"),
    "waterPlayer": waterBait(bowels, world),
  }
}

let previewOptions = {...Rules.info, durationMs: 16000.0}
let crystalOrder = (bowels, short) => {
  let long = otherElement(short)
  dict{
    "short": elementKey(short),
    "long": elementKey(long),
    "shortDir": direction(bowels, elementKey(short)),
    "longDir": direction(bowels, elementKey(long)),
    "windDir": direction(bowels, "wind"),
  }
}

let previewLocations = (bowels, short) =>
  switch short {
  | None =>
    let values = dict{
      "fireDir": direction(bowels, "fire"),
      "waterDir": direction(bowels, "water"),
      "windDir": direction(bowels, "wind"),
    }
    authoredAlert("boaCrystalLocations", ~options={...previewOptions, values})
  | Some(short) =>
    authoredAlert("boaCrystals", ~options={...previewOptions, values: crystalOrder(bowels, short)})
  }
@val @scope("Object")
external mergeValues: (dict<unit>, dict<string>, dict<string>) => dict<string> = "assign"

let crystalPreview = (bowels: bowels, world: Input.world, strategy) =>
  switch shortElement(bowels) {
  | Some(short)
    if strategy != "none" && (strategy != "sg3k" || observedLocalAssignment(bowels, world)) =>
    let mine = elementOf(bowels, world)
    let tank = world.player.isRole("tank")
    if tank && (strategy == "lb3" || mine->Option.isNone) {
      let hero = bowels.hero->Null.toOption->Option.mapOr("unknown", heroKey)
      let values = dict{"windDir": direction(bowels, "wind")}
      authoredAlert("boaTankWind." ++ hero, ~options={...previewOptions, values})
    } else {
      let action = if strategy == "sg3k" {
        shortMove(mine, short, waterBait(bowels, world))
      } else if ranged(world) {
        "bait"
      } else {
        "wind"
      }
      let side = strategy == "sg3k" && (tank || world.player.isRole("dps")) ? "in" : "out"
      let values = firstValues(bowels, world, action, short, side)
      if tank && bowels.hero->Null.toOption != Some(Exdeath) {
        authoredAlert("boaFirstMove", ~options={...previewOptions, values})
      } else {
        let values = mergeValues(Dict.make(), values, crystalOrder(bowels, short))
        authoredAlert(
          tank ? "boaTankExdeath" : "boaCrystalPlan",
          ~options={...previewOptions, values},
        )
      }
    }
  | short => previewLocations(bowels, short)
  }

let facingKnockback = (mine, bowels: bowels, element, early) => {
  let windDir = bowels.directions->Dict.get("wind")
  let exdeathDir = windDir->Option.map(dir => rotate8(dir, 4.0))
  let destination = early ? bowels.directions->Dict.get(elementKey(mine)) : exdeathDir
  let facingDir = bowels.directions->Dict.get(elementKey(element))
  let wind = bowels.wind->Null.toOption
  let next = wind->Option.isNone || facingDir->Option.isNone ? "knockback" : "knockbackFacing"
  dict{
    "next": next,
    "nextDir": destination->Option.getOr("Unknown"),
    "facing": wind->Option.mapOr("head", windKey),
    "facingDir": facingDir->Option.getOr("Unknown"),
  }
}
let sg3kNext = (bowels, world, element, early) =>
  switch elementOf(bowels, world) {
  | None => dict{"next": "partner"}
  | Some(mine) if mine != element =>
    early || mine == Water
      ? facingKnockback(mine, bowels, element, early)
      : dict{"next": "nearExdeath"}
  | Some(mine) if !early =>
    mine == Fire ? dict{"next": "nearExdeath"} : facingKnockback(mine, bowels, element, false)
  | Some(_) if element == Water => dict{"next": "donut"}
  | Some(_) => dict{"next": waterBait(bowels, world) == "" ? "middle" : "middleNear"}
  }
let nextValues = (bowels, world: Input.world, strategy, element, early) => {
  let other = elementKey(otherElement(element))
  if strategy == "lb3" {
    let next = if early {
      ranged(world) ? "bait" : element == Fire ? "donut" : "roleStacks"
    } else if isCategory(world.player, "physicalRanged") {
      "jump"
    } else {
      "nearExdeath"
    }
    dict{
      "next": next,
      "nextElement": other,
      "nextDir": direction(bowels, other),
      "facing": "head",
      "facingDir": "Unknown",
    }
  } else {
    let defaults = dict{
      "nextElement": other,
      "nextDir": "Unknown",
      "facing": "head",
      "facingDir": "Unknown",
    }
    mergeValues(Dict.make(), defaults, sg3kNext(bowels, world, element, early))
  }
}
let crystalResolution = (bowels, world: Input.world, strategy, element) => {
  let mine = elementOf(bowels, world)
  let severity = mine == Some(element) || (strategy == "lb3" && ranged(world)) ? Alert : Info
  switch shortElement(bowels) {
  | Some(short)
    if strategy != "none" && (strategy != "sg3k" || observedLocalAssignment(bowels, world)) =>
    let action = if strategy == "sg3k" {
      shortMove(mine, element, waterBait(bowels, world))
    } else if ranged(world) {
      "bait"
    } else {
      "targets"
    }
    let side = strategy == "sg3k" && world.player.isRole("dps") ? "in" : "out"
    let values = mergeValues(
      Dict.make(),
      firstValues(bowels, world, action, element, side),
      nextValues(bowels, world, strategy, element, short == element),
    )
    authoredAlert("boaResolve", ~options={severity, values})
  | _ =>
    let values = firstValues(bowels, world, "targets", element, "out")
    authoredAlert("boaGenericResolution", ~options={severity, values})
  }
}
let windDestination = (wind, world: Input.world, strategy) =>
  switch wind {
  | Some(wind) if strategy == "lb3" =>
    if world.player.isRole("healer") {
      Some(rotate8(wind, -2.0))
    } else if world.player.isRole("tank") || isCategory(world.player, "melee") {
      Some(rotate8(wind, 4.0))
    } else if ranged(world) {
      Some(rotate8(wind, 2.0))
    } else {
      None
    }
  | _ => wind
  }
