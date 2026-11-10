import { directions8 } from "$src/content/geometry";
import {
  type Command,
  assert,
  commands,
  constant,
  constantFrom,
  integer,
  modelRun,
  property,
  shuffledSubarray,
} from "fast-check";
import { expect, it, vi } from "vite-plus/test";

import {
  type AbilityTether,
  type CloneAssignment,
  type LockedTether,
  type ReplicationCollection,
  collectAbility,
  collectClone,
  collectLock,
  desiredTether,
  emptyReplication,
  initialPosition,
  solveReplication,
} from "./replication-two";

vi.setConfig({ testTimeout: 5000 });

const clones: CloneAssignment[] = directions8.map((direction, index) => ({
  direction,
  cloneId: `clone-${index}`,
  playerId: `player-${index}`,
}));
const abilities: AbilityTether[] = directions8.flatMap((direction, index) => {
  const { ability } = desiredTether(direction, "dn");
  return ability === "any" || ability === "none"
    ? []
    : [
        {
          sourceId: ability === "boss" ? "boss" : `ability-${index}`,
          direction: ability === "boss" ? null : direction,
          ability,
        },
      ];
});
const locks: LockedTether[] = abilities.map((tether) => {
  const clone = clones.find(
    (value) =>
      desiredTether(value.direction, "dn").ability === tether.ability &&
      (tether.ability === "boss" || value.direction === tether.direction),
  );
  if (clone === undefined) {
    throw new Error("Missing fixture owner");
  }
  return {
    playerId: clone.playerId,
    sourceId: tether.ability === "boss" ? "boss" : `locked-${tether.direction}`,
    direction: tether.direction,
  };
});
function collection() {
  let state = emptyReplication();
  for (const clone of clones) {
    state = collectClone(state, clone);
  }
  for (const ability of abilities) {
    state = collectAbility(state, ability);
  }
  for (const lock of locks) {
    state = collectLock(state, lock);
  }
  return state;
}

it("requires a closed collection window and complete ownership before assigning the no-tether player", () => {
  const state = collection();
  expect(solveReplication(state, false)).toBeUndefined();
  expect(solveReplication({ ...state, clones: state.clones.slice(1) }, true)).toBeUndefined();
  expect(solveReplication({ ...state, locks: state.locks.slice(1) }, true)).toBeUndefined();
  expect(solveReplication({ ...state, abilities: state.abilities.slice(1) }, true)).toBeUndefined();
  const plan = solveReplication(state, true);
  expect(plan?.detectedStrategy).toBe("dn");
  expect(plan?.players.find((player) => player.cloneDirection === "S")).toMatchObject({
    ability: "none",
  });
  expect(plan?.order.map((player) => player.cloneDirection)).toEqual([
    "N",
    "S",
    "NE",
    "SW",
    "E",
    "W",
    "SE",
    "NW",
  ]);
});

it("separates selected strategy from observed abilities without consuming the replay plan", () => {
  const plan = solveReplication(collection(), true);
  if (plan === undefined) {
    throw new Error("Missing complete plan");
  }
  expect(plan.players.map((player) => initialPosition(player, "none"))).toEqual(
    Array.from({ length: 8 }, () => undefined),
  );
  expect(plan.players.map((player) => initialPosition(player, "dn"))).toEqual([
    "N",
    "N",
    "NNE",
    "ESE",
    "S",
    "WSW",
    "NNW",
    "N",
  ]);
  const before = JSON.stringify(plan);
  for (const player of plan.order) {
    initialPosition(player, "dn");
  }
  expect(JSON.stringify(plan)).toBe(before);
});

it("rejects conflicting owners, reused sources and unknown ability sources", () => {
  const state = collection();
  expect(
    solveReplication(
      collectClone(state, { cloneId: "new", playerId: "player-0", direction: "N" }),
      true,
    ),
  ).toBeUndefined();
  expect(
    solveReplication(
      collectLock(state, { sourceId: "new", playerId: "player-0", direction: "NW" }),
      true,
    ),
  ).toBeUndefined();
  expect(
    solveReplication(
      {
        ...state,
        locks: [
          { sourceId: "unknown", playerId: "player-0", direction: null },
          ...state.locks.slice(1),
        ],
      },
      true,
    ),
  ).toBeUndefined();
});

it("collects permutations and duplicates without making the result depend on arrival order", () => {
  const operations = [
    ...clones.map((value) => (state: ReplicationCollection) => collectClone(state, value)),
    ...abilities.map((value) => (state: ReplicationCollection) => collectAbility(state, value)),
    ...locks.map((value) => (state: ReplicationCollection) => collectLock(state, value)),
  ];
  assert(
    property(
      shuffledSubarray(operations, { minLength: operations.length, maxLength: operations.length }),
      integer({ min: 0, max: 4 }),
      (ordered, repeats) => {
        let state = emptyReplication();
        for (const operation of ordered) {
          state = operation(state);
          for (let repeat = 0; repeat < repeats; repeat += 1) {
            state = operation(state);
          }
        }
        const result = solveReplication(state, true);
        expect(result?.order).toEqual(solveReplication(collection(), true)?.order);
      },
    ),
  );
});

it("matches a set-based collection model across observation, deadline, cancellation and restart commands", () => {
  type Model = { seen: Set<number>; closed: boolean };
  type Real = { collection: ReplicationCollection; closed: boolean };
  const operations = [
    ...clones.map((value) => (state: ReplicationCollection) => collectClone(state, value)),
    ...abilities.map((value) => (state: ReplicationCollection) => collectAbility(state, value)),
    ...locks.map((value) => (state: ReplicationCollection) => collectLock(state, value)),
  ];
  const verify = (model: Model, real: Real) => {
    expect(solveReplication(real.collection, real.closed) !== undefined).toBe(
      model.closed && model.seen.size === operations.length,
    );
  };
  const observe: Command<Model, Real>[] = operations.map((operation, index) => ({
    check: (model) => !model.closed,
    run: (model, real) => {
      model.seen.add(index);
      real.collection = operation(real.collection);
      verify(model, real);
    },
    toString: () => `observe(${index})`,
  }));
  const close: Command<Model, Real> = {
    check: () => true,
    run: (model, real) => {
      model.closed = true;
      real.closed = true;
      verify(model, real);
    },
    toString: () => "deadline",
  };
  const restart: Command<Model, Real> = {
    check: () => true,
    run: (model, real) => {
      model.seen.clear();
      model.closed = false;
      real.collection = emptyReplication();
      real.closed = false;
      verify(model, real);
    },
    toString: () => "cancel-and-restart",
  };
  assert(
    property(
      commands([constantFrom(...observe), constant(close), constant(restart)], { maxCommands: 80 }),
      (sequence) => {
        modelRun(
          () => ({
            model: { seen: new Set<number>(), closed: false },
            real: { collection: emptyReplication(), closed: false },
          }),
          sequence,
        );
      },
    ),
  );
});
