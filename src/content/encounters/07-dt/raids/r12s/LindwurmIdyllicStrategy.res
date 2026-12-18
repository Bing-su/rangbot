module Geometry = LindwurmGeometry
module Model = LindwurmIdyllicModel
type side = E | W
external sideKey: side => string = "%identity"

type quadrant = {ability: Model.ability, group: side, quadrant: int}
let assignment = (ability, group, quadrant) => {ability, group, quadrant}
type ordered = {
  ability: Model.ability,
  group: side,
  baseOrder: int,
  stack: Geometry.direction,
  defamation: Geometry.direction,
}
let order = (ability, group, baseOrder, stack, defamation) => {
  ability,
  group,
  baseOrder,
  stack,
  defamation,
}

let dn = dict{
  "N": assignment(Stack, E, 1),
  "NE": assignment(Stack, E, 2),
  "E": assignment(Stack, W, 3),
  "SE": assignment(Stack, W, 4),
  "S": assignment(Defamation, E, 1),
  "SW": assignment(Defamation, E, 2),
  "W": assignment(Defamation, W, 3),
  "NW": assignment(Defamation, W, 4),
}
let caro = dict{
  "N": assignment(Defamation, E, 1),
  "NE": assignment(Stack, E, 2),
  "E": assignment(Stack, E, 3),
  "SE": assignment(Defamation, E, 4),
  "S": assignment(Defamation, W, 1),
  "SW": assignment(Stack, W, 2),
  "W": assignment(Stack, W, 3),
  "NW": assignment(Defamation, W, 4),
}
let nukemaru = dict{
  "N": assignment(Stack, E, 1),
  "NE": assignment(Defamation, E, 1),
  "E": assignment(Defamation, W, 4),
  "SE": assignment(Defamation, E, 2),
  "S": assignment(Defamation, W, 3),
  "SW": assignment(Stack, W, 3),
  "W": assignment(Stack, W, 4),
  "NW": assignment(Stack, E, 2),
}

// EM sends the second west group from the southwest clone to southeast.
let em = dict{
  "N": order(Stack, W, 1, "N", "SW"),
  "NE": order(Stack, E, 1, "S", "NE"),
  "E": order(Stack, E, 3, "E", "SE"),
  "SE": order(Defamation, E, 3, "SE", "E"),
  "S": order(Defamation, E, 1, "NE", "S"),
  "SW": order(Defamation, W, 1, "SE", "N"),
  "W": order(Defamation, W, 3, "NW", "W"),
  "NW": order(Stack, W, 3, "W", "NW"),
}

type values = {
  desired: Model.ability,
  group: side,
  order: int,
  direction: Geometry.direction,
  clone: Geometry.direction,
  later: Model.ability,
}
type plan = {messageKey: string, values: values}

let quadrantTable = strategy =>
  switch strategy {
  | "dn" => Some(dn)
  | "caro" => Some(caro)
  | "nukemaru" => Some(nukemaru)
  | _ => None
  }

let idyllicTetherPlan = (strategy, clone: Geometry.direction, first: Model.ability): option<plan> =>
  if strategy == "em" {
    em
    ->Dict.get(clone)
    ->Option.map(assignment => {
      messageKey: "idyllicGetOrder",
      values: {
        desired: assignment.ability,
        group: assignment.group,
        order: assignment.baseOrder + (first == assignment.ability ? 0 : 1),
        direction: first == Stack ? assignment.stack : assignment.defamation,
        clone,
        later: first,
      },
    })
  } else {
    quadrantTable(strategy)
    ->Option.flatMap(table => table->Dict.get(clone))
    ->Option.flatMap(assignment => {
      let destinations = assignment.ability == first ? Geometry.cardinals : Geometry.intercardinals
      destinations
      ->Array.get(assignment.quadrant - 1)
      ->Option.map(direction => {
        messageKey: "idyllicGetQuadrant",
        values: {
          desired: assignment.ability,
          group: assignment.group,
          order: assignment.quadrant,
          direction,
          clone,
          later: first,
        },
      })
    })
  }
