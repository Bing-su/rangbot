import type { RuleContext } from "$src/content/api";
import { jobIds } from "$src/resources/ffxiv/job-ids";

export type Player = RuleContext<"StartsUsing">["world"]["player"];

export function tankOrBlueMage(player: Player): boolean {
  if (player.isRole("tank")) {
    return true;
  }
  const job = player.job();
  return job.kind === "available" && job.observation.job === jobIds.BLU;
}
