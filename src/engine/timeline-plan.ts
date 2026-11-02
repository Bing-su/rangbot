import type { Immutable } from "immer";
import { z } from "zod";

import type timelineDocument from "./timeline-document";

type Document = Immutable<ReturnType<typeof timelineDocument.read>>;
type Event = Document["events"][number];
type Branch = Document["phases"][number]["branches"][number];
type Loop = Document["phases"][number]["loops"][number];
type Signal = Event["syncs"][number];

const text = z.string().nonempty(),
  oneOrMany = <Schema extends z.ZodType>(schema: Schema) =>
    z.union([schema, z.tuple([schema]).rest(schema)]).transform((value) => [value].flat()),
  selectorSchema = z.strictObject({
    eventId: oneOrMany(text),
    kind: oneOrMany(z.literal("timelineCue")),
  }),
  bindingSchema = z.strictObject({
    beforeMs: z.number().int().nonnegative().max(Number.MAX_SAFE_INTEGER),
    id: text,
    on: selectorSchema,
  }),
  bindingsSchema = z.array(bindingSchema),
  branchEvents = (branch: Branch): Event[] => [
    ...branch.options.flatMap((option) => [...option.events, ...option.loops.flatMap(loopEvents)]),
    ...(branch.merge?.events ?? []),
  ],
  loopEvents = (loop: Loop): Event[] => [
    ...loop.events,
    ...loop.branches.flatMap(branchEvents),
    ...loop.onExit,
  ],
  definitions = (document: Document): readonly Event[] => [
    ...document.events,
    ...document.phases.flatMap((phase) => [
      ...phase.events,
      ...phase.branches.flatMap(branchEvents),
      ...phase.loops.flatMap(loopEvents),
    ]),
  ],
  branchSignals = (branch: Branch): Signal[] => [
    ...branch.options.flatMap((option) => [...option.when, ...option.loops.flatMap(loopSignals)]),
    ...(branch.merge?.when ?? []),
  ],
  loopSignals = (loop: Loop): Signal[] => [...loop.until, ...loop.branches.flatMap(branchSignals)],
  signals = (document: Document): readonly Signal[] => [
    ...Object.values(document.lifecycle).flat(),
    ...document.phases.flatMap((phase) => [
      ...phase.enter,
      ...phase.branches.flatMap(branchSignals),
      ...phase.loops.flatMap(loopSignals),
    ]),
    ...definitions(document).flatMap((event) => event.syncs),
  ],
  // Reject the whole plan so an invalid inactive option cannot silently lose its warning.
  // oxlint-disable-next-line max-statements
  read = (document: Document, input: unknown) => {
    const bindings = bindingsSchema.parse(input),
      events = definitions(document),
      ids = new Set<string>();
    for (const binding of bindings) {
      if (ids.has(binding.id)) {
        throw new Error(`Duplicate timeline binding: ${binding.id}`);
      }
      ids.add(binding.id);
      for (const eventId of binding.on.eventId) {
        const event = events.find((candidate) => candidate.id === eventId);
        if (event === undefined) {
          throw new Error(`Unknown timeline event in ${binding.id}: ${eventId}`);
        }
        if (binding.beforeMs > event.atMs) {
          throw new Error(`Timeline lead precedes scope activation: ${binding.id}/${eventId}`);
        }
      }
    }
    return bindings;
  },
  timelinePlan = { definitions, read, signals };

export default timelinePlan;
