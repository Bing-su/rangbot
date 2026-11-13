import { cardinals } from "$src/content/api";

export type Cardinal = (typeof cardinals)[number];

export function waveDirection(x: number, y: number): Cardinal | undefined {
  if (x === 100 && y === 100) {
    return undefined;
  }

  // Use the source's four-sector rounding directly to preserve intercardinal ties.
  const index = Math.round(2 - (2 * Math.atan2(x - 100, y - 100)) / Math.PI) % 4;
  return cardinals[index];
}

export function swellAvoid(wave: Cardinal, x: number, y: number): Cardinal | "middle" {
  if (wave === "E" || wave === "W") {
    if (y < 95) {
      return "N";
    }
    return y > 105 ? "S" : "middle";
  }
  if (x < 95) {
    return "W";
  }
  return x > 105 ? "E" : "middle";
}
