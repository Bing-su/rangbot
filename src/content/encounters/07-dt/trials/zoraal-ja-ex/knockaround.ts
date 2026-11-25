import {
  type Platform,
  type Position,
  projectToMain,
} from "$src/content/encounters/07-dt/trials/zoraal-ja-board";

type Quadrant = "north" | "east" | "south" | "west";
type PlatformObservation = { platform: Platform | null; quadrant: Quadrant };
const quadrants = ["north", "east", "south", "west"] as const;

// Each pair is in the player's left, right order while facing the boss.
const nearOptions = {
  northwest: ["west", "north"],
  northeast: ["north", "east"],
  southeast: ["east", "south"],
  southwest: ["south", "west"],
} satisfies Record<Platform, readonly [Quadrant, Quadrant]>;
const farOptions = {
  northwest: ["east", "south"],
  northeast: ["south", "west"],
  southeast: ["west", "north"],
  southwest: ["north", "east"],
} satisfies Record<Platform, readonly [Quadrant, Quadrant]>;

function mirrorPlatform({ x, y }: Position): Platform | null {
  if (x < 91) {
    return y < 91 ? "northwest" : "southwest";
  }
  if (y < 91) {
    return "northeast";
  }
  return y > 109 ? "southeast" : null;
}

function quadrantAt({ x, y }: Position): Quadrant {
  if (x < 98) {
    return "west";
  }
  if (x > 102) {
    return "east";
  }
  return y < 98 ? "north" : "south";
}

function observeKnockaroundSword(position: Position): PlatformObservation {
  const platform = mirrorPlatform(position);
  const point = platform === null ? position : projectToMain(position, platform, 21.21);
  return { platform, quadrant: quadrantAt(point) };
}

function knockaroundMessage(
  unsafe: readonly Quadrant[],
  platform: Platform | null,
  far: boolean | null,
): string {
  const safe = quadrants.filter((quadrant) => !unsafe.includes(quadrant));
  if (safe.length !== 2 || platform === null || far === null) {
    return "spreadSafe";
  }
  // The source prefers the boss-side quadrant when both candidate quadrants are safe.
  const [left, right] = (far ? farOptions : nearOptions)[platform];
  const preferRight = far && (platform === "northeast" || platform === "southwest");
  if (safe.includes(left) && !(preferRight && safe.includes(right))) {
    return "spreadLeft";
  }
  return safe.includes(right) ? "spreadRight" : "spreadSafe";
}

export { type Quadrant, knockaroundMessage, observeKnockaroundSword };
