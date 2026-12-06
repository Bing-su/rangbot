import type { RuleContext } from "$src/content/authoring";

type JobContext = Pick<RuleContext, "world">;

export function shouldWarnForPhysicalTankBuster({ world: { player } }: JobContext): boolean {
  return (
    player.isRole("tank") ||
    player.isRole("healer") ||
    player.hasCapability("feint") ||
    player.isJob("BLU")
  );
}
