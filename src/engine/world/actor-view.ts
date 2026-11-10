import { sameActor } from "$src/engine/actor-id";
import {
  type CombatRole,
  type JobCapability,
  type JobCategory,
  jobs,
} from "$src/resources/ffxiv/jobs";

import type { ActorJobs, JobObservation } from "./actor-jobs";
import { observationFreshness } from "./observation-freshness";

type ActorView = Readonly<{
  id: string | undefined;
  generation: number | undefined;
  matches: (otherId: string | undefined) => boolean;
  job: (maxAgeMs?: number) => ReturnType<typeof jobResult>;
  isRole: (role: CombatRole, maxAgeMs?: number) => boolean;
  isCategory: (category: JobCategory, maxAgeMs?: number) => boolean;
  hasCapability: (capability: JobCapability, maxAgeMs?: number) => boolean;
}>;

const jobResult = (
    observation: JobObservation | undefined,
    elapsedMs: number,
    maxAgeMs?: number,
  ) => {
    const result = observationFreshness(observation, elapsedMs, maxAgeMs);
    if (result.kind === "unobserved") {
      return result;
    }
    return Object.freeze({ ...result, definition: jobs.get(result.observation.job) });
  },
  // A view belongs to one callback snapshot; methods never read a mutable global world or query the host.
  actorView = (
    state: ActorJobs,
    id: string | undefined,
    elapsedMs: number,
    unbound?: JobObservation,
  ): ActorView => {
    const record = id === undefined ? undefined : state.records[id],
      observation = id === undefined ? unbound : record?.observation,
      definition = (maxAgeMs?: number) => {
        const result = jobResult(observation, elapsedMs, maxAgeMs);
        return result.kind === "available" ? result.definition : undefined;
      };
    return Object.freeze({
      id,
      generation: record?.generation,
      matches: (otherId) => sameActor(id, otherId),
      job: (maxAgeMs?: number) => jobResult(observation, elapsedMs, maxAgeMs),
      isRole: (role: CombatRole, maxAgeMs?: number) => definition(maxAgeMs)?.combatRole === role,
      isCategory: (category: JobCategory, maxAgeMs?: number) =>
        definition(maxAgeMs)?.category === category,
      hasCapability: (capability: JobCapability, maxAgeMs?: number) =>
        definition(maxAgeMs)?.capabilities.includes(capability) === true,
    });
  };

export { actorView };
