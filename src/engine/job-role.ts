// IDs follow the historical cactbot job table; unknown jobs must not select role-specific content.
/* oxlint-disable no-magic-numbers -- Job IDs are defined by the input protocol. */
const tanks = new Set([1, 3, 19, 21, 32, 37]),
  healers = new Set([6, 24, 28, 33, 40]),
  damage = new Set([
    2, 4, 5, 7, 20, 22, 23, 25, 26, 27, 29, 30, 31, 34, 35, 36, 38, 39, 41, 42, 43,
  ]),
  jobRole = (job: number) => {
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

export default jobRole;
