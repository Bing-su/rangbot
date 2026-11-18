import type { RuleContext } from "$src/content/api";

export const phantomJobEffects = [
  "1092",
  "1106",
  "1107",
  "1108",
  "1109",
  "1110",
  "1111",
  "110A",
  "110B",
  "110C",
  "110D",
  "110E",
  "110F",
  "12C3",
  "12C4",
  "12C5",
  "14D0",
  "14D1",
  "14D2",
  "14D3",
  "14D4",
  "14D5",
  "14D6",
  "14D7",
] as const;

export type PhantomJob = { effectId: string; level: number };

export function readPhantomJob({
  effectId,
  count,
}: {
  effectId: string;
  count: string;
}): PhantomJob {
  // The upper byte identifies the job and may lose its leading zero in the log.
  return { effectId, level: Number.parseInt(count.slice(-2), 16) };
}

export function currentPhantomJob({ world }: Pick<RuleContext, "world">): PhantomJob | null {
  const playerId = world.player.id;
  if (playerId === undefined) {
    return null;
  }
  const latest = world.latestStatusApplication(playerId, phantomJobEffects)?.event;
  return latest?.kind === "GainsEffect" ? readPhantomJob(latest) : null;
}
