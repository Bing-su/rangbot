import type { RuleContext } from "$src/content/authoring";

type JobContext = Pick<RuleContext, "world">;

export function canCleanse({ world }: JobContext): boolean {
  return world.player.hasCapability("cleanse");
}

export function canInterrupt({ world }: JobContext): boolean {
  return world.player.hasCapability("silence");
}

export function canStun({ world }: JobContext): boolean {
  return world.player.hasCapability("stun");
}
