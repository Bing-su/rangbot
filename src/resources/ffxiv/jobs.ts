import { parse } from "smol-toml";
import { z } from "zod";

import { type JobAbbreviation, jobIds } from "./job-ids";
import source from "./jobs.toml?raw";

const categorySchema = z.enum([
    "tank",
    "healer",
    "melee",
    "physicalRanged",
    "magicalRanged",
    "crafter",
    "gatherer",
  ]),
  capabilitySchema = z.enum(["stun", "silence", "sleep", "cleanse", "feint", "addle"]),
  definitionSchema = z.strictObject({
    category: categorySchema,
    limited: z.boolean().default(false),
    capabilities: z
      .array(capabilitySchema)
      .refine(
        (values) => new Set(values).size === values.length,
        "Job capabilities must be unique",
      ),
  }),
  // Enum keys make missing jobs and misspelled abbreviations fail at the same boundary.
  // eslint-disable-next-line typescript/no-unsafe-type-assertion -- This local literal has exactly the declared own string keys, e.g. PLD.
  abbreviationSchema = z.enum(Object.keys(jobIds) as JobAbbreviation[]),
  definitionsSchema = z.record(abbreviationSchema, definitionSchema),
  sourceSchema = z.strictObject({ revision: z.string().regex(/^[a-f0-9]{40}$/) });

type JobCategory = z.infer<typeof categorySchema>;
type JobCapability = z.infer<typeof capabilitySchema>;
type CombatRole = "tank" | "healer" | "dps";
type JobDefinition = Readonly<{
  id: number;
  abbreviation: JobAbbreviation;
  category: JobCategory;
  combatRole: CombatRole | undefined;
  limited: boolean;
  capabilities: readonly JobCapability[];
}>;

const combatRoles: Record<JobCategory, CombatRole | undefined> = {
    tank: "tank",
    healer: "healer",
    melee: "dps",
    physicalRanged: "dps",
    magicalRanged: "dps",
    crafter: undefined,
    gatherer: undefined,
  },
  readJobs = (text: string): Readonly<{ get: (id: number) => JobDefinition | undefined }> => {
    const { source: provenance, ...entries } = parse(text);
    sourceSchema.parse(provenance);
    const definitions = definitionsSchema.parse(entries),
      byId = new Map<number, JobDefinition>();
    for (const abbreviation of abbreviationSchema.options) {
      const definition = definitions[abbreviation];
      byId.set(
        jobIds[abbreviation],
        Object.freeze({
          ...definition,
          id: jobIds[abbreviation],
          abbreviation,
          combatRole: combatRoles[definition.category],
          capabilities: Object.freeze(definition.capabilities),
        }),
      );
    }
    // Keep the mutable lookup private; unknown IDs do not invent a known job.
    return Object.freeze({ get: (id: number): JobDefinition | undefined => byId.get(id) });
  },
  jobs = readJobs(source);

export { jobs, readJobs };
export type { CombatRole, JobCapability, JobCategory, JobDefinition };
