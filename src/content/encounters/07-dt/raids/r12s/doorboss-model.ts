import type { Direction8, Point2, RelativeDirection, Side } from "$src/content/api";

export type NorthCorner = "NE" | "NW";
export type DoorbossState = {
  orbs: Readonly<Record<string, { side: Side; color: "green" | "purple" }>>;
  purpleSide: Side | null;
  conflictingOrbs: boolean;
  act1Corner: NorthCorner | null;
  curtainCorner: NorthCorner | null;
  stackCorner: NorthCorner | null;
  cleave: RelativeDirection | null;
  reach: "E" | "W" | null;
};

export function initialDoorboss(): DoorbossState {
  return {
    orbs: {},
    purpleSide: null,
    conflictingOrbs: false,
    act1Corner: null,
    curtainCorner: null,
    stackCorner: null,
    cleave: null,
    reach: null,
  };
}

type BlobRegion = Readonly<{
  field: "act1Corner" | "curtainCorner" | "stackCorner";
  corner: NorthCorner;
  minX: number;
  maxX: number;
  minY: number;
  maxY: number;
}>;
// These open bounds identify different source patterns; a partial position cannot select a region.
const blobRegions: readonly BlobRegion[] = [
  { field: "act1Corner", corner: "NW", minX: 112, maxX: Infinity, minY: 87.9, maxY: 89.7 },
  { field: "act1Corner", corner: "NE", minX: -Infinity, maxX: 89, minY: 87.9, maxY: 89.7 },
  { field: "curtainCorner", corner: "NE", minX: -Infinity, maxX: 92, minY: 86.5, maxY: 87.5 },
  { field: "curtainCorner", corner: "NW", minX: 109, maxX: Infinity, minY: 86.5, maxY: 87.5 },
  { field: "stackCorner", corner: "NW", minX: 88.75, maxX: 89.75, minY: 96, maxY: 97 },
  { field: "stackCorner", corner: "NE", minX: 110.25, maxX: 111.25, minY: 96, maxY: 97 },
];

export function observeBlob(state: DoorbossState, point: Point2): DoorbossState {
  const region = blobRegions.find(
    (bounds) =>
      point.x > bounds.minX &&
      point.x < bounds.maxX &&
      point.y > bounds.minY &&
      point.y < bounds.maxY,
  );
  if (region === undefined || state.stackCorner !== null || state[region.field] !== null) {
    return state;
  }
  if (region.field !== "act1Corner" && state.act1Corner === null) {
    return state;
  }
  if (region.field === "stackCorner" && state.curtainCorner === null) {
    return state;
  }
  return { ...state, [region.field]: region.corner };
}

export function observeOrb(
  state: DoorbossState,
  id: string,
  color: "green" | "purple",
  x: number,
): DoorbossState {
  if (x === 100) {
    return state;
  }
  const side: Side = x < 100 ? "left" : "right";
  const previous = state.orbs[id];
  if (previous !== undefined) {
    return previous.color === color && previous.side === side
      ? state
      : { ...state, conflictingOrbs: true };
  }
  const orbs = { ...state.orbs, [id]: { side, color } };
  const purples = Object.values(orbs).filter((orb) => orb.color === "purple");
  const leftGreen = Object.values(orbs).filter(
    (orb) => orb.color === "green" && orb.side === "left",
  ).length;
  const rightGreen = Object.values(orbs).filter(
    (orb) => orb.color === "green" && orb.side === "right",
  ).length;
  let purpleSide = state.purpleSide;
  if (color === "purple") {
    purpleSide = side;
  } else if (leftGreen === 4) {
    purpleSide = "right";
  } else if (rightGreen === 4) {
    purpleSide = "left";
  }
  const conflicting =
    purples.some((orb) => orb.side !== purpleSide) ||
    (leftGreen >= 4 && purpleSide === "left") ||
    (rightGreen >= 4 && purpleSide === "right");
  return { ...state, orbs, purpleSide, conflictingOrbs: state.conflictingOrbs || conflicting };
}

export function actOneSafeSpots(state: DoorbossState, tank: boolean): readonly Direction8[] {
  const corner = state.act1Corner;
  if (corner === null) {
    return [];
  }
  const side = corner === "NW" ? "E" : "W";
  if (state.reach === null) {
    return [corner, side];
  }
  const partyDirection = state.reach === side ? side : corner;
  if (!tank) {
    return [partyDirection];
  }
  return [partyDirection === side ? corner : side];
}

export function curtainSafeSpot(corner: NorthCorner | null, point: Point2): Direction8 | undefined {
  if (corner === null) {
    return undefined;
  }
  if (point.y <= 100) {
    return corner;
  }
  if (point.x < 100) {
    return corner === "NE" ? "SW" : "NW";
  }
  return corner === "NE" ? "NE" : "SE";
}
