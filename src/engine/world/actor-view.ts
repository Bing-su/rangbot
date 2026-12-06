import { normalizeActorId } from "$src/engine/actor-id";
import type { JobAbbreviation } from "$src/resources/ffxiv/job-ids";
import {
  type CombatRole,
  type JobCapability,
  type JobCategory,
  jobs,
} from "$src/resources/ffxiv/jobs";

import type { ActorJobs, JobObservation } from "./actor-jobs";
import { observationFreshness } from "./observation-freshness";

export type ActorReference = Readonly<{ id: string; generation: number | null }>;

type ActorView = Readonly<{
  id: string | undefined;
  generation: number | undefined;
  reference: ActorReference | null;
  matches: (otherId: string | undefined) => boolean;
  matchesReference: (reference: ActorReference | null) => boolean;
  job: (maxAgeMs?: number) => ReturnType<typeof jobResult>;
  isJob: (job: JobAbbreviation, maxAgeMs?: number) => boolean;
  role: (maxAgeMs?: number) => CombatRole | undefined;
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
    const view: ActorView = {
      id,
      generation: record?.removed ? undefined : record?.generation,
      get reference() {
        return id === undefined || record?.removed
          ? null
          : Object.freeze({ id, generation: record?.generation ?? null });
      },
      matches: (otherId) =>
        id !== undefined && otherId !== undefined && id === normalizeActorId(otherId),
      matchesReference: (reference) =>
        reference !== null &&
        !record?.removed &&
        view.matches(reference.id) &&
        (record?.generation ?? null) === reference.generation,
      job: (maxAgeMs?: number) => jobResult(observation, elapsedMs, maxAgeMs),
      isJob: (job: JobAbbreviation, maxAgeMs?: number) =>
        definition(maxAgeMs)?.abbreviation === job,
      role: (maxAgeMs?: number) => definition(maxAgeMs)?.combatRole,
      isRole: (role: CombatRole, maxAgeMs?: number) => definition(maxAgeMs)?.combatRole === role,
      isCategory: (category: JobCategory, maxAgeMs?: number) =>
        definition(maxAgeMs)?.category === category,
      hasCapability: (capability: JobCapability, maxAgeMs?: number) =>
        definition(maxAgeMs)?.capabilities.includes(capability) === true,
    };
    return Object.freeze(view);
  };

export { actorView };
