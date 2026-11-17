import { type Tile, tiles } from "$src/content/encounters/07-dt/trials/zoraal-ja-board";

import type { Priority } from "./settings";

type Side = "west" | "east";

function endChoice(priority: Priority): "N" | "S" | "NS" {
  if (priority === "north") {
    return "N";
  }
  return priority === "south" ? "S" : "NS";
}

export function vollokMessage(
  unsafe: readonly Tile[],
  priority: Priority,
  halfFull?: Side,
): string | undefined {
  const safe = tiles.filter((tile) => !unsafe.includes(tile));
  if (safe.length !== 8) {
    return undefined;
  }
  if (halfFull === undefined && safe.includes("insideEast") && safe.includes("insideNorth")) {
    return "allInside";
  }
  if (priority === "inside" && safe.includes("insideEast")) {
    if (halfFull === undefined) {
      return "insideEastWest";
    }
    return halfFull === "east" ? "insideEast" : "insideWest";
  }
  if (priority !== "inside" && safe.includes("northCorner")) {
    return (halfFull === undefined ? "corner" : "leanCorner") + endChoice(priority);
  }
  if (safe.includes("insideNorth")) {
    return (halfFull === undefined ? "inside" : "leanInside") + endChoice(priority);
  }
  if (halfFull === undefined) {
    return "outerIntercards";
  }
  return halfFull === "east" ? "intercardsEast" : "intercardsWest";
}
