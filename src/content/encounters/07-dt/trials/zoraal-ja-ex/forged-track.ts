import {
  type Platform,
  type Position,
  type Tile,
  boardTile,
  projectToMain,
} from "$src/content/encounters/07-dt/trials/zoraal-ja-board";

type FireWind = "fireInside" | "fireOutside";
type Cross = "seCross" | "swCross";
type TrackLayout = { fireWind: FireWind | null; cross: Cross | null };
type TrackAdvice = {
  effect: "fire" | "wind";
  platform: Platform;
  tile: "left" | "right" | "corners";
};

const lanes = {
  northeast: ["northeastNorth", "northeastEast", "northCorner", "eastCorner"],
  southeast: ["southeastEast", "southeastSouth", "eastCorner", "southCorner"],
  southwest: ["southwestSouth", "southwestWest", "southCorner", "westCorner"],
  northwest: ["northwestWest", "northwestNorth", "westCorner", "northCorner"],
} satisfies Record<Platform, readonly Tile[]>;
const leftTile = {
  northwest: "northwestNorth",
  northeast: "northeastEast",
  southeast: "southeastSouth",
  southwest: "southwestWest",
} satisfies Record<Platform, Tile>;

const crossMap = {
  seCross: new Map<Tile, readonly [Tile, Tile]>([
    ["eastCorner", ["southeastEast", "northwestNorth"]], // crosses to southeastEast
    ["southeastEast", ["southCorner", "westCorner"]], // crosses to southCorner
    ["southeastSouth", ["eastCorner", "northCorner"]], // crosses to eastCorner
    ["southwestSouth", ["southCorner", "eastCorner"]], // crosses to southCorner
    ["southwestWest", ["westCorner", "northCorner"]], // crosses to westcorner
    ["westCorner", ["southwestSouth", "northeastEast"]], // crosses to southwestSouth
  ]),
  swCross: new Map<Tile, readonly [Tile, Tile]>([
    ["eastCorner", ["southeastSouth", "northwestWest"]], // crosses to southeastSouth
    ["southeastEast", ["eastCorner", "northCorner"]], // crosses to eastCorner
    ["southeastSouth", ["southCorner", "westCorner"]], // crosses to southCorner
    ["southwestSouth", ["westCorner", "northCorner"]], // crosses to westCorner
    ["southwestWest", ["southCorner", "eastCorner"]], // crosses too southCorner
    ["westCorner", ["southwestWest", "northeastNorth"]], // crosses to southwestWest
  ]),
};

// A `southCorner` starting sword needs special handling, as it will hit different tiles
// depending on whether it originates from the southeast or southwest platform.
const crossMapSouthCorner = {
  seCross: new Map<Platform, readonly [Tile, Tile]>([
    ["southeast", ["southeastSouth", "northwestWest"]], // southCorner crosses to southeastSouth
    ["southwest", ["southwestWest", "northeastNorth"]], // southCorner crosses to southwestWest
  ]),
  swCross: new Map<Platform, readonly [Tile, Tile]>([
    ["southeast", ["southeastEast", "northwestNorth"]], // southCorner crosses to southeastEast
    ["southwest", ["southwestSouth", "northeastEast"]], // southCorner crosses to southwestSouth
  ]),
};

const fireWindSwords = new Map<Tile, { platform: Platform; inner: boolean }>([
  ["northeastNorth", { platform: "northwest", inner: true }],
  ["northeastEast", { platform: "southeast", inner: false }],
  ["eastCorner", { platform: "northwest", inner: false }],
  ["northwestNorth", { platform: "northeast", inner: true }],
  ["northwestWest", { platform: "southwest", inner: false }],
  ["westCorner", { platform: "northeast", inner: false }],
]);

function mapSword(position: Position) {
  const north = position.y < 85;
  const west = position.x < 85;
  const platform: Platform = `${north ? "north" : "south"}${west ? "west" : "east"}`;
  // These swords sit at the back of their mirror tiles.
  return { platform, tile: boardTile(projectToMain(position, platform, 22.98)) };
}

function firedLane(position: Position) {
  const { platform, tile } = mapSword(position);
  if (tile === "northCorner") {
    return { platform: platform === "northwest" ? "southwest" : "southeast", inner: true } as const;
  }
  return tile === undefined ? undefined : fireWindSwords.get(tile);
}

function crossedTiles(position: Position, cross: Cross): readonly Tile[] {
  const { platform, tile } = mapSword(position);
  if (tile === undefined) {
    return [];
  }
  return (
    (tile === "southCorner"
      ? crossMapSouthCorner[cross].get(platform)
      : crossMap[cross].get(tile)) ?? []
  );
}

function observeTrackLayout(layout: TrackLayout, location: string): TrackLayout {
  switch (location) {
    case "05":
      return { ...layout, fireWind: "fireInside" };
    case "08":
      return { ...layout, fireWind: "fireOutside" };
    case "02":
      return { ...layout, cross: "swCross" };
    case "03":
      return { ...layout, cross: "seCross" };
    default:
      return layout;
  }
}

function forgedTrackAdvice(
  layout: TrackLayout,
  swords: readonly Position[],
): TrackAdvice | undefined {
  const { cross, fireWind } = layout;
  if (cross === null || fireWind === null) {
    return undefined;
  }
  let lane: ReturnType<typeof firedLane>;
  const blocked = new Set<Tile>();
  for (const position of swords) {
    if (position.y < 85) {
      lane = firedLane(position) ?? lane;
    } else if (position.y > 115) {
      for (const tile of crossedTiles(position, cross)) {
        blocked.add(tile);
      }
    }
  }
  if (lane === undefined) {
    return undefined;
  }
  const { platform, inner } = lane;
  const safe = lanes[platform].filter((tile) => !blocked.has(tile));
  const first = safe[0];
  if (safe.length !== 2 || first === undefined) {
    return undefined;
  }
  const facingSide = first === leftTile[platform] ? "left" : "right";
  return {
    platform,
    effect: inner === (fireWind === "fireInside") ? "fire" : "wind",
    tile: first.endsWith("Corner") ? "corners" : facingSide,
  };
}

export { type TrackLayout, forgedTrackAdvice, observeTrackLayout };
