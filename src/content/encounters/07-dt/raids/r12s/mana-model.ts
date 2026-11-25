import { type Point2, distance2d } from "$src/content/api";

export type SphereElement = "water" | "wind" | "lightning" | "fire";
export type ManaSphere = { element: SphereElement | "blackHole"; point: Point2 | null };
export type ManaPlan = {
  popSide: "E" | "W";
  blackHole: "E" | "W";
  elements: readonly [SphereElement, SphereElement];
};
export type ManaState = { spheres: Readonly<Record<string, ManaSphere>>; plan: ManaPlan | null };

export const sphereTypes = new Map<string, ManaSphere["element"]>([
  ["19205", "blackHole"],
  ["19206", "water"],
  ["19207", "wind"],
  ["19208", "lightning"],
  ["19209", "fire"],
]);

export function initialMana(): ManaState {
  return { spheres: {}, plan: null };
}

function closeSphere(sphere: ManaSphere): sphere is { element: SphereElement; point: Point2 } {
  const point = sphere.point;
  if (point === null || sphere.element === "blackHole") {
    return false;
  }
  return Math.round(distance2d(point, { x: point.x < 100 ? 90 : 110, y: 100 })) < 7;
}

export function solveMana(spheres: ManaState["spheres"]): ManaPlan | undefined {
  const close = Object.values(spheres).filter(closeSphere);
  const [first, second] = close;
  if (close.length !== 2 || first === undefined || second === undefined) {
    return undefined;
  }
  if (first.point.x < 100 !== second.point.x < 100 || first.element === second.element) {
    return undefined;
  }
  const elements = new Set([first.element, second.element]);
  const water = elements.has("water");
  const fire = elements.has("fire");
  const lightning = elements.has("lightning");
  // Only these three pairs leave a safe platform; contradictory shapes cannot select a side.
  if (!((water && fire) || (water && lightning) || (fire && elements.has("wind")))) {
    return undefined;
  }
  const popSide = first.point.x < 100 ? "E" : "W";
  const nonPop = popSide === "E" ? "W" : "E";
  return {
    popSide,
    blackHole: water ? popSide : nonPop,
    elements:
      first.element < second.element
        ? [first.element, second.element]
        : [second.element, first.element],
  };
}
