import { type RuleContext, callout } from "$src/content/api";

import type { readDancingMadOptions } from "./settings";
import type { PathMarker, PathOfLight } from "./state";

type World = RuleContext["world"];
type Strategy = ReturnType<typeof readDancingMadOptions>["forsaken"];
type Group = "A" | "B";
type PathGroup = { group: Group; members: readonly string[] };
type Side = "left" | "right";
type TowerMarker = "cone" | "spread";
type Movement =
  | "baitLeftConeLeft"
  | "oppositeClone"
  | "rightConeOrClone"
  | "leftStack"
  | "baitLeftConeOut"
  | "rightStack"
  | "nearAvoid"
  | "nearSpread"
  | "spreadLeft"
  | "spreadRight"
  | "rightHitSpread"
  | "checkTower";
type Plan =
  | { kind: "move"; move: Movement }
  | {
      kind: "tower";
      marker: PathMarker;
      side: Side | "any";
      position: "near" | "far" | "inner" | "outer" | "outside";
    }
  | { kind: "partner"; marker: TowerMarker; side: Side; player: string };

const towerGroups = {
  "kroxy-rinon": ["A", "A", "B", "B", "B", "B", "A"],
  abba: ["B", "B", "A", "A", "B", "B", "A"],
  bowtie: ["A", "A", "A", "B", "B", "B", "B"],
} as const satisfies Record<Exclude<Strategy, "none">, readonly Group[]>;

export function pathGroup(path: PathOfLight, world: World): PathGroup | undefined {
  if (path.secondMarks.length !== 4) {
    return undefined;
  }
  if (
    path.firstMarks.length === 8 &&
    !path.secondMarks.every((id) => path.firstMarks.includes(id))
  ) {
    return undefined;
  }
  if (path.secondMarks.some(world.player.matches)) {
    return { group: "A", members: path.secondMarks };
  }
  if (path.firstMarks.length !== 8 || !path.firstMarks.some(world.player.matches)) {
    return undefined;
  }
  return {
    group: "B",
    members: path.firstMarks.filter((id) => !path.secondMarks.includes(id)),
  };
}

export function priorityTowerSide(
  path: PathOfLight,
  world: World,
  members: readonly string[],
  marker: PathMarker,
): Side | undefined {
  const { player } = world;
  if (player.isRole("healer")) {
    return "left";
  }
  const partners = members.filter((id) => {
    if (player.matches(id)) {
      return false;
    }
    const actor = world.actor(id);
    if (player.isRole("tank")) {
      return actor.isRole("healer");
    }
    if (player.isCategory("melee")) {
      return actor.isCategory("physicalRanged") || actor.isCategory("magicalRanged");
    }
    return player.isRole("dps") && actor.isCategory("melee");
  });
  const partner = path.marks[partners[0] ?? ""];
  if (partners.length !== 1 || partner === undefined) {
    return undefined;
  }
  const sameMark = partner.marker === marker;
  if (player.isRole("tank")) {
    return sameMark ? "right" : "left";
  }
  return player.isCategory("melee") && sameMark ? "left" : "right";
}

type Role = ReturnType<World["player"]["role"]>;

const evenBaits = {
  tank: "oppositeClone",
  healer: "baitLeftConeLeft",
  dps: "rightConeOrClone",
} as const;
const oddBaits = {
  tank: "leftStack",
  healer: "baitLeftConeOut",
  dps: "rightStack",
} as const;
const bowtieFifthBaits = {
  tank: "baitLeftConeLeft",
  healer: "baitLeftConeOut",
  dps: "rightHitSpread",
} as const;

function baitPlan(
  strategy: Exclude<Strategy, "none">,
  round: number,
  role: Role,
): Plan | undefined {
  if (strategy === "bowtie") {
    switch (round) {
      case 2:
      case 4:
        return { kind: "move", move: "nearAvoid" };
      case 6:
      case 8:
        return { kind: "move", move: "nearSpread" };
      default:
        if (round === 5 && role !== undefined) {
          return { kind: "move", move: bowtieFifthBaits[role] };
        }
    }
  }
  if (role === undefined) {
    return undefined;
  }
  return { kind: "move", move: round % 2 === 0 ? evenBaits[role] : oddBaits[role] };
}

function bowtieEvenTower(
  path: PathOfLight,
  world: World,
  members: readonly string[],
  marker: TowerMarker,
): Plan {
  const side = marker === "cone" ? "left" : "right";
  const partners = members.filter(
    (id) => !world.player.matches(id) && path.marks[id]?.marker === marker,
  );
  const player = path.marks[partners[0] ?? ""]?.name;
  if (partners.length === 1 && player !== undefined && player !== "") {
    return { kind: "partner", marker, side, player };
  }
  return { kind: "tower", marker, side, position: "outside" };
}

function markedTowerPlan(
  path: PathOfLight,
  world: World,
  round: number,
  strategy: Exclude<Strategy, "none">,
  members: readonly string[],
  marker: PathMarker,
): Plan | undefined {
  if (marker === "stack") {
    const side = priorityTowerSide(path, world, members, marker);
    if (side === undefined) {
      return undefined;
    }
    return { kind: "tower", marker, side, position: side === "left" ? "outer" : "inner" };
  }
  if (round % 2 !== 0) {
    return { kind: "tower", marker, side: marker === "cone" ? "left" : "right", position: "far" };
  }
  if (strategy === "bowtie") {
    return bowtieEvenTower(path, world, members, marker);
  }
  return {
    kind: "tower",
    marker,
    side: priorityTowerSide(path, world, members, marker) ?? "any",
    position: marker === "cone" ? "near" : "far",
  };
}

function strategyPlan(
  path: PathOfLight,
  world: World,
  round: number,
  strategy: Strategy,
): Plan | undefined {
  if (strategy === "none") {
    return undefined;
  }
  const local = pathGroup(path, world);
  if (local === undefined) {
    return undefined;
  }
  const role = world.player.role();
  const marker = path.marks[world.player.id ?? ""]?.marker;
  if (towerGroups[strategy][round - 2] !== local.group) {
    return round === 3 && marker === "stack" ? undefined : baitPlan(strategy, round, role);
  }
  if (strategy === "bowtie" && round === 8 && role !== undefined) {
    return { kind: "move", move: role === "dps" ? "spreadRight" : "spreadLeft" };
  }
  if (marker === undefined || (marker === "stack" && round % 2 === 0)) {
    return { kind: "move", move: "checkTower" };
  }
  return markedTowerPlan(path, world, round, strategy, local.members, marker);
}

const towerCalloutKeys = {
  move: "strategyMovement",
  tower: "strategyTower",
  partner: "strategyPartner",
} as const;

export function strategyTower(
  path: PathOfLight,
  world: World,
  round: number,
  strategy: Strategy,
): ReturnType<typeof callout> | undefined {
  const plan = strategyPlan(path, world, round, strategy);
  if (plan === undefined) {
    return undefined;
  }
  const options = round % 2 === 0 ? ({ severity: "info", durationMs: 9000 } as const) : {};
  const { kind, ...values } = plan;
  return callout(towerCalloutKeys[kind], { ...options, values: { round, ...values } });
}

export function strategyEndingBait(
  path: PathOfLight,
  world: World,
  round: number,
  strategy: Strategy,
  time: "future" | "past",
): ReturnType<typeof callout> | undefined {
  const plan = strategyPlan(path, world, round, strategy);
  if (plan?.kind === "move") {
    return callout("strategyBaitMovement", { values: { time, move: plan.move } });
  }
  if (plan?.kind === "tower") {
    return callout("strategyBaitTower", { values: { time, marker: plan.marker, side: plan.side } });
  }
  return undefined;
}
