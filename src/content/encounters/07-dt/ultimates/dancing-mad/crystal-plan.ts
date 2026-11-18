import { type Direction8, type RuleContext, callout, rotate8 } from "$src/content/api";

import type { readDancingMadOptions } from "./settings";
import type { Bowels, Element } from "./state";

type Strategy = ReturnType<typeof readDancingMadOptions>["boa"];
type World = RuleContext["world"];
type Alert = ReturnType<typeof callout>;

type FirstMove = "bait" | "middle" | "middleNear" | "donut" | "wind" | "targets";
type NextMove =
  | "bait"
  | "donut"
  | "roleStacks"
  | "nearExdeath"
  | "jump"
  | "partner"
  | "middle"
  | "middleNear"
  | "knockback"
  | "knockbackFacing";

export function otherElement(element: Element): Element {
  return element === "fire" ? "water" : "fire";
}

export function shortElement({ durations }: Bowels): Element | undefined {
  const { fire, water } = durations;
  if (fire !== undefined && water !== undefined && fire < 20000 === water < 20000) {
    return undefined;
  }
  if (fire === undefined && water === undefined) {
    return undefined;
  }
  return (fire !== undefined && fire < 20000) || (water !== undefined && water >= 20000)
    ? "fire"
    : "water";
}

function ranged(world: World): boolean {
  return world.player.isCategory("physicalRanged") || world.player.isCategory("magicalRanged");
}

function elementOf(bowels: Bowels, world: World): Element | undefined {
  return bowels.players[world.player.id ?? ""]?.element;
}

function observedLocalAssignment(bowels: Bowels, world: World): boolean {
  if (elementOf(bowels, world) !== undefined) {
    return true;
  }
  const players = Object.values(bowels.players);
  // Both elemental pairs must be accounted for before treating an unmarked player as wind.
  return (
    world.player.id !== undefined &&
    players.length === 4 &&
    players.filter(({ element }) => element === "fire").length === 2
  );
}

function waterBait(bowels: Bowels, world: World): string {
  const names = Object.entries(bowels.players).filter(
    ([id, target]) =>
      target.element === "water" && target.name !== "" && world.actor(id).isRole("dps"),
  );
  return names.length === 1 ? (names[0]?.[1].name ?? "") : "";
}

function targetValues(bowels: Bowels, world: World, element: Element) {
  const names = Object.entries(bowels.players)
    .filter(
      ([id, mark]) => mark.element === element && mark.name !== "" && !world.player.matches(id),
    )
    .map(([, mark]) => mark.name);
  if (elementOf(bowels, world) === element) {
    return { players: names.join(", "), targets: names.length > 0 ? "withYou" : "you" };
  }
  return { players: names.join(", "), targets: names.length > 0 ? "others" : "missing" };
}

function shortMove(mine: Element | undefined, short: Element, waterPlayer: string): FirstMove {
  if (mine === short) {
    return "bait";
  }
  if (mine === "water") {
    return "donut";
  }
  if (mine === "fire") {
    return waterPlayer === "" ? "middle" : "middleNear";
  }
  return "wind";
}

function firstValues(
  bowels: Bowels,
  world: World,
  action: FirstMove,
  element: Element,
  side: "in" | "out",
) {
  return {
    action,
    element,
    side,
    ...targetValues(bowels, world, element),
    dir: bowels.directions[element] ?? "Unknown",
    windDir: bowels.directions.wind ?? "Unknown",
    waterPlayer: waterBait(bowels, world),
  };
}

const crystalPreviewOptions = { severity: "info", durationMs: 16000 } as const;

function crystalOrder(bowels: Bowels, short: Element) {
  const { directions } = bowels;
  const long = otherElement(short);
  return {
    short,
    long,
    shortDir: directions[short] ?? "Unknown",
    longDir: directions[long] ?? "Unknown",
    windDir: directions.wind ?? "Unknown",
  };
}

function previewLocations(bowels: Bowels, short: Element | undefined): Alert {
  if (short === undefined) {
    const { directions } = bowels;
    return callout("boaCrystalLocations", {
      ...crystalPreviewOptions,
      values: {
        fireDir: directions.fire ?? "Unknown",
        waterDir: directions.water ?? "Unknown",
        windDir: directions.wind ?? "Unknown",
      },
    });
  }
  return callout("boaCrystals", { ...crystalPreviewOptions, values: crystalOrder(bowels, short) });
}

export function crystalPreview(bowels: Bowels, world: World, strategy: Strategy): Alert {
  const short = shortElement(bowels);
  if (
    short === undefined ||
    strategy === "none" ||
    (strategy === "sg3k" && !observedLocalAssignment(bowels, world))
  ) {
    return previewLocations(bowels, short);
  }
  const crystals = crystalOrder(bowels, short);
  const mine = elementOf(bowels, world);
  const isTank = world.player.isRole("tank");
  if (isTank && (strategy === "lb3" || mine === undefined)) {
    const hero = bowels.hero ?? "unknown";
    return callout(`boaTankWind.${hero}`, {
      ...crystalPreviewOptions,
      values: { windDir: crystals.windDir },
    });
  }
  const lb3Action = ranged(world) ? "bait" : "wind";
  const action = strategy === "sg3k" ? shortMove(mine, short, waterBait(bowels, world)) : lb3Action;
  const side = strategy === "sg3k" && (isTank || world.player.isRole("dps")) ? "in" : "out";
  const values = firstValues(bowels, world, action, short, side);
  if (isTank) {
    if (bowels.hero === "exdeath") {
      return callout("boaTankExdeath", {
        ...crystalPreviewOptions,
        values: { ...values, ...crystals },
      });
    }
    return callout("boaFirstMove", { ...crystalPreviewOptions, values });
  }
  return callout("boaCrystalPlan", {
    ...crystalPreviewOptions,
    values: { ...values, ...crystals },
  });
}

function facingKnockback(mine: Element, bowels: Bowels, element: Element, early: boolean) {
  const windDir = bowels.directions.wind;
  const exdeathDir = windDir === undefined ? undefined : rotate8(windDir, 4);
  const destination = early ? bowels.directions[mine] : exdeathDir;
  const facingDir = bowels.directions[element];
  const next: NextMove =
    bowels.wind === null || facingDir === undefined ? "knockback" : "knockbackFacing";
  return {
    next,
    nextDir: destination ?? "Unknown",
    facing: bowels.wind ?? "head",
    facingDir: facingDir ?? "Unknown",
  };
}

function sg3kNext(bowels: Bowels, world: World, element: Element, early: boolean) {
  const mine = elementOf(bowels, world);
  if (mine === undefined) {
    return { next: "partner" as const };
  }
  if (mine !== element) {
    if (early || mine === "water") {
      return facingKnockback(mine, bowels, element, early);
    }
    return { next: "nearExdeath" as const };
  }
  if (!early) {
    return mine === "fire"
      ? { next: "nearExdeath" as const }
      : facingKnockback(mine, bowels, element, false);
  }
  if (element === "water") {
    return { next: "donut" as const };
  }
  return { next: waterBait(bowels, world) === "" ? ("middle" as const) : ("middleNear" as const) };
}

function nextValues(
  bowels: Bowels,
  world: World,
  strategy: Strategy,
  element: Element,
  early: boolean,
) {
  const other = otherElement(element);
  if (strategy === "lb3") {
    let next: NextMove;
    if (early) {
      const partyNext = element === "fire" ? "donut" : "roleStacks";
      next = ranged(world) ? "bait" : partyNext;
    } else {
      next = world.player.isCategory("physicalRanged") ? "jump" : "nearExdeath";
    }
    return {
      next,
      nextElement: other,
      nextDir: bowels.directions[other] ?? "Unknown",
      facing: "head",
      facingDir: "Unknown",
    };
  }
  return {
    nextElement: other,
    nextDir: "Unknown",
    facing: "head",
    facingDir: "Unknown",
    ...sg3kNext(bowels, world, element, early),
  };
}

export function crystalResolution(
  bowels: Bowels,
  world: World,
  strategy: Strategy,
  element: Element,
): Alert {
  const mine = elementOf(bowels, world);
  const severity = mine === element || (strategy === "lb3" && ranged(world)) ? "alert" : "info";
  const short = shortElement(bowels);
  if (
    strategy === "none" ||
    short === undefined ||
    (strategy === "sg3k" && !observedLocalAssignment(bowels, world))
  ) {
    return callout("boaGenericResolution", {
      severity,
      values: firstValues(bowels, world, "targets", element, "out"),
    });
  }
  const lb3Action = ranged(world) ? "bait" : "targets";
  const action =
    strategy === "sg3k" ? shortMove(mine, element, waterBait(bowels, world)) : lb3Action;
  const side = strategy === "sg3k" && world.player.isRole("dps") ? "in" : "out";
  return callout("boaResolve", {
    severity,
    values: {
      ...firstValues(bowels, world, action, element, side),
      ...nextValues(bowels, world, strategy, element, short === element),
    },
  });
}

export function windDestination(
  wind: Direction8 | undefined,
  world: World,
  strategy: Strategy,
): Direction8 | undefined {
  if (wind === undefined || strategy !== "lb3") {
    return wind;
  }
  if (world.player.isRole("healer")) {
    return rotate8(wind, -2);
  }
  if (world.player.isRole("tank") || world.player.isCategory("melee")) {
    return rotate8(wind, 4);
  }
  return ranged(world) ? rotate8(wind, 2) : undefined;
}
