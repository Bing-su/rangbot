import type { RuleContext } from "$src/content/api";

export function inCombat({ world }: Pick<RuleContext, "world">): boolean {
  const combat = world.combatState();
  return combat.kind === "available" && combat.observation.event.inGameCombat;
}
