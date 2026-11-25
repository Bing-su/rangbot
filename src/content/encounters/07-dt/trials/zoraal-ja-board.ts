import { hasCoordinate } from "$src/content/geometry";
const tiles = [
  "northCorner",
  "northwestNorth",
  "northeastNorth",
  "northwestWest",
  "insideNorth",
  "northeastEast",
  "westCorner",
  "insideWest",
  "insideEast",
  "eastCorner",
  "southwestWest",
  "insideSouth",
  "southeastEast",
  "southwestSouth",
  "southeastSouth",
  "southCorner",
] as const;
type Tile = (typeof tiles)[number];
type Platform = "northwest" | "northeast" | "southwest" | "southeast";
type Position = { x: number; y: number };
type OptionalPosition = { x?: number | "" | undefined; y?: number | "" | undefined };

const axis = [89, 93, 96, 100, 104, 107, 111] as const;
const board = new Map<number, Partial<Record<number, Tile>>>([
  [89, { 100: "northCorner" }],
  [93, { 96: "northwestNorth", 104: "northeastNorth" }],
  [96, { 93: "northwestWest", 100: "insideNorth", 107: "northeastEast" }],
  [100, { 89: "westCorner", 96: "insideWest", 104: "insideEast", 111: "eastCorner" }],
  [104, { 93: "southwestWest", 100: "insideSouth", 107: "southeastEast" }],
  [107, { 96: "southwestSouth", 104: "southeastSouth" }],
  [111, { 100: "southCorner" }],
]);

function closestAxis(value: number) {
  let closest: number = axis[0];
  for (const coordinate of axis) {
    if (Math.abs(coordinate - value) < Math.abs(closest - value)) {
      closest = coordinate;
    }
  }
  return closest;
}

function swordPosition({ x, y }: OptionalPosition): Position | undefined {
  return hasCoordinate(x) && hasCoordinate(y) ? { x, y } : undefined;
}

function boardTile({ x, y }: Position): Tile | undefined {
  return board.get(closestAxis(y))?.[closestAxis(x)];
}

function platformAt({ x, y }: Position): Platform {
  return `${y < 100 ? "north" : "south"}${x < 100 ? "west" : "east"}`;
}

function projectToMain({ x, y }: Position, platform: Platform, offset: number): Position {
  return {
    x: x + (platform.endsWith("west") ? offset : -offset),
    y: y + (platform.startsWith("north") ? offset : -offset),
  };
}

export {
  type OptionalPosition,
  type Platform,
  type Position,
  type Tile,
  boardTile,
  platformAt,
  projectToMain,
  swordPosition,
  tiles,
};
