import { cardinals as cardinal, intercardinals as intercardinal } from "$src/content/api";
import type { Direction8 } from "$src/content/api";

import type { IdyllicAbility } from "./idyllic-model";

type QuadrantAssignment = { ability: IdyllicAbility; group: "E" | "W"; quadrant: 1 | 2 | 3 | 4 };
const quadrantStrategies = new Map<string, Readonly<Record<Direction8, QuadrantAssignment>>>([
  [
    "dn",
    {
      N: { ability: "stack", group: "E", quadrant: 1 },
      NE: { ability: "stack", group: "E", quadrant: 2 },
      E: { ability: "stack", group: "W", quadrant: 3 },
      SE: { ability: "stack", group: "W", quadrant: 4 },
      S: { ability: "defamation", group: "E", quadrant: 1 },
      SW: { ability: "defamation", group: "E", quadrant: 2 },
      W: { ability: "defamation", group: "W", quadrant: 3 },
      NW: { ability: "defamation", group: "W", quadrant: 4 },
    },
  ],
  [
    "caro",
    {
      N: { ability: "defamation", group: "E", quadrant: 1 },
      NE: { ability: "stack", group: "E", quadrant: 2 },
      E: { ability: "stack", group: "E", quadrant: 3 },
      SE: { ability: "defamation", group: "E", quadrant: 4 },
      S: { ability: "defamation", group: "W", quadrant: 1 },
      SW: { ability: "stack", group: "W", quadrant: 2 },
      W: { ability: "stack", group: "W", quadrant: 3 },
      NW: { ability: "defamation", group: "W", quadrant: 4 },
    },
  ],
  [
    "nukemaru",
    {
      N: { ability: "stack", group: "E", quadrant: 1 },
      NE: { ability: "defamation", group: "E", quadrant: 1 },
      E: { ability: "defamation", group: "W", quadrant: 4 },
      SE: { ability: "defamation", group: "E", quadrant: 2 },
      S: { ability: "defamation", group: "W", quadrant: 3 },
      SW: { ability: "stack", group: "W", quadrant: 3 },
      W: { ability: "stack", group: "W", quadrant: 4 },
      NW: { ability: "stack", group: "E", quadrant: 2 },
    },
  ],
]);
type EmAssignment = {
  ability: IdyllicAbility;
  group: "E" | "W";
  baseOrder: 1 | 3;
  stack: Direction8;
  defamation: Direction8;
};
// Preserve EM's SW-clone/second-west-group SE destination from the pinned source, including its asymmetry.
const emAssignments = {
  N: { ability: "stack", group: "W", baseOrder: 1, stack: "N", defamation: "SW" },
  NE: { ability: "stack", group: "E", baseOrder: 1, stack: "S", defamation: "NE" },
  E: { ability: "stack", group: "E", baseOrder: 3, stack: "E", defamation: "SE" },
  SE: { ability: "defamation", group: "E", baseOrder: 3, stack: "SE", defamation: "E" },
  S: { ability: "defamation", group: "E", baseOrder: 1, stack: "NE", defamation: "S" },
  SW: { ability: "defamation", group: "W", baseOrder: 1, stack: "SE", defamation: "N" },
  W: { ability: "defamation", group: "W", baseOrder: 3, stack: "NW", defamation: "W" },
  NW: { ability: "stack", group: "W", baseOrder: 3, stack: "W", defamation: "NW" },
} satisfies Readonly<Record<Direction8, EmAssignment>>;

export function idyllicTetherPlan(
  strategy: string,
  clone: Direction8,
  first: IdyllicAbility,
):
  | {
      messageKey: string;
      values: {
        desired: IdyllicAbility;
        group: "E" | "W";
        order: number;
        direction: Direction8;
        clone: Direction8;
        later: IdyllicAbility;
      };
    }
  | undefined {
  if (strategy === "em") {
    const assignment = emAssignments[clone];
    return {
      messageKey: "idyllicGetOrder",
      values: {
        desired: assignment.ability,
        group: assignment.group,
        order: assignment.baseOrder + Number(first !== assignment.ability),
        direction: assignment[first],
        clone,
        later: first,
      },
    };
  }
  const assignment = quadrantStrategies.get(strategy)?.[clone];
  if (assignment === undefined) {
    return undefined;
  }

  const destinations = assignment.ability === first ? cardinal : intercardinal;
  const direction = destinations[assignment.quadrant - 1];
  if (direction === undefined) {
    throw new Error("Invalid quadrant assignment");
  }
  return {
    messageKey: "idyllicGetQuadrant",
    values: {
      desired: assignment.ability,
      group: assignment.group,
      order: assignment.quadrant,
      direction,
      clone,
      later: first,
    },
  };
}
