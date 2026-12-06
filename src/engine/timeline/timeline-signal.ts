import { hexFieldWidth, hexKey, hexDigits as hexValue } from "../log/hex-field";
import { fieldOf, sameLiteral } from "../log/log-field";

function signalField(kind: string, key: string) {
  if (kind === "Ability" || kind === "StartsUsing") {
    return fieldOf(kind, key === "id" ? "abilityId" : key);
  }
  if (kind === "HeadMarker") {
    return fieldOf("headMarker", key === "id" ? "markerId" : key);
  }
  if (kind === "ChangeZone") {
    return fieldOf("zone", key === "id" ? "zoneId" : key);
  }
  return fieldOf(kind, key);
}

export function sameSignalLiteral(kind: string, key: string, left: string, right: string): boolean {
  return sameLiteral(signalField(kind, key), left, right);
}

export function compileSignalPattern(source: string, ignoreCase = false): RegExp {
  return RegExp(`^(?:${source})(?![\\s\\S])`, ignoreCase ? "i" : "");
}

const hexAtom = /(?:[0-9A-F]|\[[0-9A-F-]+\])(?:\{(\d+)\})?/gi;
// Huge repetitions fall back to conservative overlap instead of building a huge sample string.
const maximumSampleWidth = 1024;

export function fixedHexPatternWidths(source: string): number[] | undefined {
  const unanchored = source.replace(/^\^|\$$/g, ""),
    body =
      unanchored.startsWith("(") && unanchored.endsWith(")")
        ? unanchored.slice(unanchored.startsWith("(?:") ? 3 : 1, -1)
        : unanchored;
  const widths = new Set<number>();
  for (const alternative of body.split("|")) {
    let offset = 0,
      width = 0;
    for (const atom of alternative.matchAll(hexAtom)) {
      if (atom.index !== offset) {
        return undefined;
      }
      offset += atom[0].length;
      width += Number(atom[1] ?? 1);
    }
    if (offset !== alternative.length || width > maximumSampleWidth) {
      return undefined;
    }
    widths.add(width);
  }
  return [...widths];
}

export function patternMayMatchLiteral(
  kind: string,
  key: string,
  literal: string,
  pattern: string,
  ignoreCase: boolean,
): boolean {
  if (hexFieldWidth(signalField(kind, key)) === undefined || !hexValue.test(literal)) {
    return compileSignalPattern(pattern, ignoreCase).test(literal);
  }
  // A regex can see any padded spelling of the literal. An unknown width cannot prove disjointness.
  const widths = fixedHexPatternWidths(pattern);
  if (widths === undefined) {
    return true;
  }
  // Portable observations retain their casing, and a hexadecimal literal matches every spelling.
  const regex = compileSignalPattern(pattern, true),
    canonical = hexKey(literal);
  return widths.some(
    (width) => canonical.length <= width && regex.test(canonical.padStart(width, "0")),
  );
}
