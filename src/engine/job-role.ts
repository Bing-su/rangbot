import { damage, healers, tanks } from "$src/resources/ffxiv/jobs";

const jobRole = (job: number): "tank" | "healer" | "dps" | undefined => {
  if (tanks.has(job)) {
    return "tank" as const;
  }
  if (healers.has(job)) {
    return "healer" as const;
  }
  if (damage.has(job)) {
    return "dps" as const;
  }
  return undefined;
};

export { jobRole };
