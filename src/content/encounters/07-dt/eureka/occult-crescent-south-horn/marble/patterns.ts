import {
  type Direction16,
  type Point2,
  direction16,
  directions16,
  headingBearingRadians,
} from "$src/content/api";

import { type Axis, type Clock, marbleCenter } from "./state";

const inside = (value: number, lower: number, upper: number): boolean =>
  value > lower && value < upper;

type Puddle = "NE" | "SE" | "SW" | "NW" | "center";

export function puddleLocation({ x, y }: Point2): Puddle | null {
  if (inside(x, -338, -336)) {
    return "center";
  }
  if (inside(x, -322, -319)) {
    if (inside(y, 140, 142)) {
      return "NE";
    }
    return inside(y, 172, 174) ? "SE" : null;
  }
  if (inside(x, -354, -352)) {
    if (inside(y, 140, 142)) {
      return "NW";
    }
    return inside(y, 172, 174) ? "SW" : null;
  }
  return null;
}

export function wallIcicleSide({ x, y }: Point2): "E" | "W" | null {
  if (y === marbleCenter.y) {
    return null;
  }
  if (inside(x, -320, -318) || inside(x, -345, -342)) {
    return "E";
  }
  return inside(x, -356, -352) || inside(x, -332, -330) ? "W" : null;
}

function diagonalSide(point: Point2) {
  const location = puddleLocation(point);
  if (location === "NE" || location === "SW") {
    return "W";
  }
  return location === "NW" || location === "SE" ? "E" : null;
}

function earlyCrossSide({ x, y }: Point2): "E" | "W" | null {
  const north = inside(y, 140, 142);
  const south = inside(y, 172, 174);
  const innerWest = inside(x, -344, -342);
  const innerEast = inside(x, -332, -330);
  if ((innerEast && south) || (innerWest && north)) {
    return "E";
  }
  return (innerWest && south) || (innerEast && north) ? "W" : null;
}

function lateCrossAxis({ x, y }: Point2): Axis | null {
  if (inside(x, -338, -336) && (inside(y, 134, 136) || inside(y, 178, 180))) {
    return "northSouth";
  }
  if (inside(y, 156, 158) && (inside(x, -316, -314) || inside(x, -360, -358))) {
    return "eastWest";
  }
  return null;
}

function consensus<T>(values: readonly (T | null)[]): T | null {
  const unique = new Set(values.filter((value) => value !== null));
  const [value] = unique;
  return unique.size === 1 ? (value ?? null) : null;
}

type MarbleCrossPattern = { side: "E" | "W" | null; crossAxis: Axis | null };

export function marbleCrossPattern(points: readonly Point2[], rain: number): MarbleCrossPattern {
  const empty = { side: null, crossAxis: null };
  if (points.length !== (rain === 2 ? 3 : 2)) {
    return empty;
  }
  if (rain === 1 || rain === 5) {
    return { ...empty, side: consensus(points.map(earlyCrossSide)) };
  }
  if (rain === 2) {
    return { ...empty, side: consensus(points.map(diagonalSide)) };
  }
  return { ...empty, crossAxis: consensus(points.map(lateCrossAxis)) };
}

export function rainTwoFirstDodge(location: Puddle | null, cross: boolean): Direction16 | null {
  if (location === null || location === "center") {
    return null;
  }
  const crossDodgeEast = location === "NW" || location === "SE";
  return cross === crossDodgeEast ? "ESE" : "WSW";
}

function earlyIcewindClock(x: number, facing: number): Clock | null {
  if (inside(x, -363, -361)) {
    if (facing <= 3) {
      return "clockwise";
    }
    return facing >= 5 && facing <= 8 ? "counterclockwise" : null;
  }
  if (inside(x, -313, -311)) {
    if (facing >= 8 && facing <= 11) {
      return "clockwise";
    }
    return facing >= 13 || facing === 0 ? "counterclockwise" : null;
  }
  return null;
}

export function icewindClock(x: number, heading: number, rain: number): Clock | null {
  const facing = directions16.indexOf(direction16(headingBearingRadians(heading)));
  if (rain === 2) {
    return earlyIcewindClock(x, facing);
  }
  const west = x < marbleCenter.x;
  const wnw = facing >= 13 && facing <= 15;
  const ese = facing >= 5 && facing <= 7;
  if (x === marbleCenter.x || (!wnw && !ese)) {
    return null;
  }
  return (west && wnw) || (!west && ese) ? "clockwise" : "counterclockwise";
}

export function firstTwisterAxis(clock: Clock): Axis {
  return clock === "clockwise" ? "northSouth" : "eastWest";
}

export function nextTwisterAxis(clock: Clock): Axis {
  return clock === "clockwise" ? "eastWest" : "northSouth";
}
