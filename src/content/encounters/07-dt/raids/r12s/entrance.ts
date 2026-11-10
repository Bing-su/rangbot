import type { Direction8 } from "$src/content/api";

export type TowerAssignment = "front" | "right" | "rear" | "left";
export type EntrancePattern = "cardinal" | "intercardinal";

const assignments: Readonly<Record<string, TowerAssignment>> = {
  "436": "front",
  "437": "right",
  "438": "rear",
  "439": "left",
};
const directions: Readonly<Record<TowerAssignment, Readonly<Record<EntrancePattern, Direction8>>>> =
  {
    front: { cardinal: "S", intercardinal: "SW" },
    right: { cardinal: "W", intercardinal: "NW" },
    rear: { cardinal: "N", intercardinal: "NE" },
    left: { cardinal: "E", intercardinal: "SE" },
  };

export function towerAssignment(count: string): TowerAssignment | null {
  return assignments[count] ?? null;
}

// A missing assignment stays unknown; a later pattern alone cannot choose a tower.
export function solveEntrance(
  assignment: TowerAssignment | null,
  pattern: EntrancePattern,
): Direction8 | undefined {
  return assignment === null ? undefined : directions[assignment][pattern];
}
