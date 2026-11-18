import {
  type Direction8,
  type RuleContext,
  callout,
  cardinals,
  directions8,
} from "$src/content/api";

import type { DancingMadOptions } from "./settings";
import type { HoleDirection, InLine, State } from "./state";

type World = RuleContext["world"];
type Alert = ReturnType<typeof callout>;
export type BlackHoleOptions = Pick<DancingMadOptions, "blackHole" | "blackHoleTether">;
type Slot = 1 | 2 | 3;
type Assignment =
  | { kind: "keep" | "pass" }
  | { kind: "take" | "prepare"; slot: Slot }
  | { kind: "takeBoth" | "prepareBoth" };
type PlayerAssignment = {
  line: InLine["number"];
  dps: boolean;
  accretion: boolean | undefined;
};

export function clockwiseHoles(
  directions: ReadonlySet<HoleDirection>,
  kefkaSide: Direction8 | null,
): HoleDirection[] {
  const first = kefkaSide === null ? 0 : Math.round(directions8.indexOf(kefkaSide) / 2) % 4;
  return [...cardinals.slice(first), ...cardinals.slice(0, first)].filter((dir) =>
    directions.has(dir),
  );
}

function singleOrPair(
  round: number,
  player: PlayerAssignment,
  strategy: DancingMadOptions["blackHole"],
): Assignment | undefined {
  const { line, dps, accretion } = player;
  if (round === 10) {
    return line === 3 && dps === (strategy !== "dsa") ? { kind: "take", slot: 1 } : undefined;
  }
  if (round === 9) {
    if (line !== 3) {
      return undefined;
    }
    if (strategy === "modified") {
      return dps ? undefined : { kind: "takeBoth" };
    }
    return { kind: "take", slot: dps ? 1 : 2 };
  }
  if (line !== 1 || accretion !== false) {
    return undefined;
  }
  if (round === 2) {
    if (strategy === "modified") {
      return dps ? { kind: "takeBoth" } : undefined;
    }
    return { kind: "take", slot: dps ? 1 : 2 };
  }
  if (dps === (strategy === "dsa")) {
    return { kind: "take", slot: 1 };
  }
  return strategy === "modified" ? { kind: "prepareBoth" } : { kind: "prepare", slot: dps ? 1 : 2 };
}

function handoff(
  round: number,
  player: PlayerAssignment,
  swapDps: boolean,
): Assignment | undefined {
  const { line, dps, accretion } = player;
  const firstRound = round <= 5 ? 3 : 6;
  const holdingLine = firstRound === 3 ? 1 : 2;
  const swapping = dps === swapDps;
  const playerSlot = dps ? 1 : 2;
  if (line === holdingLine) {
    if (accretion === undefined) {
      return undefined;
    }
    if (round === firstRound) {
      return { kind: "take", slot: accretion ? 3 : playerSlot };
    }
    if (accretion || (round === firstRound + 1 && !swapping)) {
      return { kind: "keep" };
    }
    return (round === firstRound + 1) === swapping ? { kind: "pass" } : undefined;
  }
  if (line !== holdingLine + 1 || (firstRound === 3 && accretion !== false)) {
    return undefined;
  }
  if (round === firstRound) {
    return swapping ? { kind: "prepare", slot: playerSlot } : undefined;
  }
  if (round === firstRound + 1) {
    return { kind: swapping ? "take" : "prepare", slot: playerSlot };
  }
  return swapping ? { kind: "keep" } : { kind: "take", slot: playerSlot };
}

function nextPair(first: HoleDirection | undefined, side: Direction8 | null): HoleDirection[] {
  if (first === undefined || side === null) {
    return [];
  }
  const index = cardinals.indexOf(first);
  const opposite = cardinals[(index + 2) % 4];
  const next = cardinals[(index + 3) % 4];
  return opposite === undefined || next === undefined
    ? []
    : clockwiseHoles(new Set([opposite, next]), side);
}

function assignmentAlert(
  assignment: Assignment,
  round: number,
  directions: readonly HoleDirection[],
  side: Direction8 | null,
  directionMode: DancingMadOptions["blackHoleTether"],
): Alert | undefined {
  if (assignment.kind === "keep" || assignment.kind === "pass") {
    return callout(`blackHole.${assignment.kind}`, {
      severity: assignment.kind === "keep" ? "info" : "alert",
      values: { round },
    });
  }
  const prepare = assignment.kind === "prepare" || assignment.kind === "prepareBoth";
  const severity = prepare ? "info" : "alert";
  const available = round === 1 && prepare ? nextPair(directions[0], side) : directions;
  if ("slot" in assignment) {
    if (directionMode === "clock") {
      return callout(`blackHole.${assignment.kind}Clock`, {
        severity,
        values: { round, slot: assignment.slot },
      });
    }
    const dir = available[assignment.slot - 1];
    if (dir === undefined || (side === null && (round !== 1 || prepare) && round !== 10)) {
      return undefined;
    }
    return callout(`blackHole.${assignment.kind}`, { severity, values: { round, dir } });
  }
  if (directionMode === "clock") {
    return callout(`blackHole.${assignment.kind}`, { severity, values: { round } });
  }
  const [dir1, dir2] = available;
  return dir1 === undefined || dir2 === undefined || side === null
    ? undefined
    : callout(`blackHole.${assignment.kind}Directions`, {
        severity,
        values: { round, dir1, dir2 },
      });
}

export function blackHoleAssignment(
  state: State,
  world: World,
  round: number,
  directions: readonly HoleDirection[],
  options: BlackHoleOptions,
): Alert | undefined {
  const { blackHole: strategy, blackHoleTether } = options;
  const id = world.player.id;
  const line = state.accretion.lines[id ?? ""]?.number;
  const role = world.player.role();
  if (strategy === "none" || id === undefined || line === undefined || role === undefined) {
    return undefined;
  }
  const seen = state.accretion.observedTargets;
  const unmarked = seen.length === 2 ? false : undefined;
  const accretion = seen.includes(id) ? true : unmarked;
  const player = { line, dps: role === "dps", accretion };
  const assignment =
    round >= 3 && round <= 8
      ? handoff(round, player, strategy !== "sda")
      : singleOrPair(round, player, strategy);
  return assignment === undefined
    ? undefined
    : assignmentAlert(assignment, round, directions, state.blackHoles.kefkaSide, blackHoleTether);
}
