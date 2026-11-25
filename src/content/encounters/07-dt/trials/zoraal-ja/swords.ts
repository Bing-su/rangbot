import {
  type OptionalPosition,
  type Platform,
  type Tile,
  boardTile,
  platformAt,
  projectToMain,
  swordPosition,
} from "$src/content/encounters/07-dt/trials/zoraal-ja-board";
const corners = ["north", "east", "south", "west"] as const;
const innerTiles = ["insideNorth", "insideSouth", "insideEast", "insideWest"] as const;

type Corner = (typeof corners)[number];
type InnerTile = (typeof innerTiles)[number];

const trackCleaves = new Map<Platform, Partial<Record<Corner, readonly InnerTile[]>>>([
  [
    "northeast",
    {
      north: ["insideNorth", "insideWest"],
      east: ["insideEast", "insideSouth"],
    },
  ],
  [
    "southeast",
    {
      east: ["insideSouth", "insideWest"],
      south: ["insideNorth", "insideEast"],
    },
  ],
  [
    "southwest",
    {
      south: ["insideSouth", "insideEast"],
      west: ["insideWest", "insideNorth"],
    },
  ],
  [
    "northwest",
    {
      west: ["insideNorth", "insideEast"],
      north: ["insideWest", "insideSouth"],
    },
  ],
]);

const cornerDirections = new Map<Tile, Corner>([
  ["northCorner", "north"],
  ["eastCorner", "east"],
  ["southCorner", "south"],
  ["westCorner", "west"],
]);

export function vollokCorner(observation: OptionalPosition, mirrored: boolean): Corner | undefined {
  const position = swordPosition(observation);
  if (position === undefined) {
    return undefined;
  }
  const point = mirrored ? projectToMain(position, platformAt(position), 21.21) : position;
  const tile = boardTile(point);
  return tile === undefined ? undefined : cornerDirections.get(tile);
}

export function trackUnsafeTiles(observation: OptionalPosition): readonly InnerTile[] {
  const position = swordPosition(observation);
  if (position === undefined) {
    return [];
  }
  // Track swords stand farther back on their mirror platform than Chasm swords.
  const platform = platformAt(position);
  const tile = boardTile(projectToMain(position, platform, 22.98));
  const corner = tile === undefined ? undefined : cornerDirections.get(tile);
  return corner === undefined ? [] : (trackCleaves.get(platform)?.[corner] ?? []);
}

export function safeVollokCorner(unsafe: readonly Corner[]): Corner | undefined {
  const open = corners.filter((corner) => !unsafe.includes(corner));
  return open.length === 1 ? open[0] : undefined;
}

export function safeTrackTile(unsafe: readonly InnerTile[]): InnerTile | undefined {
  const open = innerTiles.filter((tile) => !unsafe.includes(tile));
  // Source strategy calls the first remaining inner tile when one or two are open.
  return open.length <= 2 ? open[0] : undefined;
}

export type { Corner, InnerTile };
