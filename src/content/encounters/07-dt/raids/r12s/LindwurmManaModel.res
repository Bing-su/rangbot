module Geometry = LindwurmGeometry
module Compass = CompassGeometry

type sphereElement =
  | @as("water") Water
  | @as("wind") Wind
  | @as("lightning") Lightning
  | @as("fire") Fire
  | @as("blackHole") BlackHole
external elementKey: sphereElement => string = "%identity"

type sphere = {element: sphereElement, point: Null.t<Compass.point>}
type side = E | W
external sideKey: side => string = "%identity"
type manaPlan = {
  popSide: side,
  blackHole: side,
  elements: Geometry.ordered<sphereElement>,
}
type manaState = {spheres: dict<sphere>, plan: Null.t<manaPlan>}

let sphereType = (npcId): option<sphereElement> =>
  switch npcId {
  | "19205" => Some(BlackHole)
  | "19206" => Some(Water)
  | "19207" => Some(Wind)
  | "19208" => Some(Lightning)
  | "19209" => Some(Fire)
  | _ => None
  }

let initialMana = () => {spheres: dict{}, plan: Null.null}

let closeSphere = sphere =>
  switch sphere.point->Null.toOption {
  | Some(point) if sphere.element != BlackHole =>
    let anchor: Compass.point = {x: point.x < 100.0 ? 90.0 : 110.0, y: 100.0}
    Compass.round(Compass.distance2d(point, anchor)) < 7.0 ? Some((sphere.element, point)) : None
  | _ => None
  }

let usablePair = (first, second) =>
  switch (first, second) {
  | (Water, Fire | Lightning) | (Fire | Lightning, Water) | (Fire, Wind) | (Wind, Fire) => true
  | _ => false
  }

let solveMana = (spheres: dict<sphere>): option<manaPlan> =>
  switch spheres->Dict.valuesToArray->Array.filterMap(closeSphere) {
  | [(first, a), (second, b)] if a.x < 100.0 == (b.x < 100.0) && usablePair(first, second) =>
    let (popSide, other) = a.x < 100.0 ? (E, W) : (W, E)
    Some({
      popSide,
      blackHole: first == Water || second == Water ? popSide : other,
      elements: elementKey(first) < elementKey(second) ? [first, second] : [second, first],
    })
  | _ => None
  }
