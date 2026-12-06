import type { RuleContext } from "./authoring";

export type Player = RuleContext<"StartsUsing">["world"]["player"];

export function tankOrBlueMage(player: Player): boolean {
  return player.isRole("tank") || player.isJob("BLU");
}
