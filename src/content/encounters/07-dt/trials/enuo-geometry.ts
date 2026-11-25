import {
  type Direction8,
  type Point2,
  bearingRadians,
  direction8,
  headingBearingRadians,
  rotate8,
} from "$src/content/api";

export type Rotation = "clockwise" | "counterclockwise";
export type PortalDirection = Direction8 | "middle";

export function portalDirection(point: Point2): PortalDirection {
  const center = { x: 100, y: 100 };
  if (Math.abs(point.x - center.x) < 1 && Math.abs(point.y - center.y) < 1) {
    return "middle";
  }
  const bearing = bearingRadians(center, point);
  return bearing === undefined ? "middle" : direction8(bearing);
}

type GazePath = {
  cone: Direction8;
  first: Direction8;
  last: Direction8;
};

export function gazePath(heading: number, rotation: Rotation): GazePath {
  const cone = direction8(headingBearingRadians(heading));
  const step = rotation === "clockwise" ? 1 : -1;
  return { cone, first: rotate8(cone, -step), last: rotate8(cone, step * 2) };
}
