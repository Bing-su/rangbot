import { type Direction8, directions8 } from "$src/content/api";

import { type ReplicationCollection, emptyReplication } from "./replication-two";

export type IdyllicAbility = "stack" | "defamation";
type PlannedClone = { direction: Direction8; playerId: string; ability: IdyllicAbility };
export type IdyllicState = {
  collection: ReplicationCollection;
  spawned: readonly { id: string; direction: Direction8 }[];
  vision: number | null;
  pair: number;
  plan: readonly PlannedClone[] | null;
  actors: { ew: string | null; ns: string | null; snaking: string | null };
  cleaveOrigin: "N" | "S" | null;
  visionSeven: {
    sides: "frontBack" | "sides" | null;
    platform: "E" | "W" | null;
    announced: boolean;
  };
  visionEight: "frontBack" | "sides" | null;
};

export const initialIdyllic = (): IdyllicState => ({
  collection: emptyReplication(),
  spawned: [],
  vision: null,
  pair: 0,
  plan: null,
  actors: { ew: null, ns: null, snaking: null },
  cleaveOrigin: null,
  visionSeven: { sides: null, platform: null, announced: false },
  visionEight: null,
});

// Resolve once from complete ownership and slot evidence; later actor removal cannot consume the plan.
export function solveIdyllic(state: IdyllicState): PlannedClone[] | undefined {
  const { collection } = state;
  const first = state.spawned[0];
  if (
    first === undefined ||
    collection.conflicting ||
    collection.clones.length !== 8 ||
    collection.locks.length !== 8 ||
    collection.abilities.length !== 8
  ) {
    return undefined;
  }
  const firstParity = directions8.indexOf(first.direction) % 2;
  const ordered = [
    ...directions8.filter((_, index) => index % 2 === firstParity),
    ...directions8.filter((_, index) => index % 2 !== firstParity),
  ];
  const plan: PlannedClone[] = [];
  for (const direction of ordered) {
    const clone = collection.clones.find((value) => value.direction === direction);
    const lock = collection.locks.find((value) => value.playerId === clone?.playerId);
    const ability = collection.abilities.find(
      (value) => value.direction === lock?.direction,
    )?.ability;
    if (clone === undefined || (ability !== "stack" && ability !== "defamation")) {
      return undefined;
    }
    plan.push({ direction, playerId: clone.playerId, ability });
  }
  return plan;
}

export function visionStacks(
  state: IdyllicState,
  second: boolean,
): readonly Direction8[] | undefined {
  const plan = state.plan;
  if (plan === null) {
    return undefined;
  }
  return plan
    .slice(second ? 4 : 0, second ? 8 : 4)
    .filter((clone) => clone.ability === "stack")
    .map((clone) => clone.direction);
}

function pairAssignment(state: IdyllicState, index: number, playerId: string | undefined) {
  const direction = directions8[index];
  const opposite = directions8[index + 4];
  const ability = state.collection.abilities.find(
    (value) => value.direction === direction,
  )?.ability;
  if (ability !== "stack" && ability !== "defamation") {
    return undefined;
  }
  if (
    state.collection.abilities.find((value) => value.direction === opposite)?.ability !== ability
  ) {
    return undefined;
  }
  const owners = state.collection.locks.filter(
    (value) => value.direction === direction || value.direction === opposite,
  );
  if (owners.length !== 2) {
    return undefined;
  }
  const personal = owners.some((value) => value.playerId === playerId);
  return { message: `${ability}${personal ? "Self" : ""}`, personal };
}

export function visionFour(
  state: IdyllicState,
  playerId: string | undefined,
): { first: string; second: string; personal: boolean } | undefined {
  const index = state.pair;
  if (index > 3) {
    return { first: "towers", second: "towers", personal: false };
  }
  if (state.collection.conflicting) {
    return undefined;
  }
  const current = pairAssignment(state, index, playerId);
  const next = index === 3 ? { message: "towers" } : pairAssignment(state, index + 1, playerId);
  if (current === undefined || next === undefined) {
    return undefined;
  }
  return {
    first: current.message,
    second: next.message,
    personal: current.personal,
  };
}
