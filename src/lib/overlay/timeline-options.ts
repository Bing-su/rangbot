import { historyMs } from "$src/engine/timeline/timeline-completions";
import { z } from "zod";

const defaults = {
  fps: 60,
  motion: "smooth",
  history: 1,
  progressSeconds: 15,
  structure: true,
  decimals: "imminent",
} as const;

const schema = z.strictObject({
  fps: z.literal([30, 60]).default(defaults.fps),
  motion: z.enum(["none", "reduced", "brief", "smooth"]).default(defaults.motion),
  history: z.literal([0, 1, 2]).default(defaults.history),
  progressSeconds: z.literal([10, 15, 20]).default(defaults.progressSeconds),
  structure: z.boolean().default(defaults.structure),
  decimals: z.enum(["always", "imminent"]).default(defaults.decimals),
});

const timelineOptions = { defaults, schema, historyMs };
export { timelineOptions };
export type TimelineOptions = z.infer<typeof schema>;
