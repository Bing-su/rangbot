import type { Immutable } from "immer";
import { z } from "zod";

import type { timelineDocument } from "./timeline-document";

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
  nestedEvents = (item: Branch | Loop): Event[] => {
    if ("options" in item) {
      return [
        ...item.options.flatMap((option) => [
          ...option.events,
          ...option.loops.flatMap(nestedEvents),
        ]),
        ...(item.merge?.events ?? []),
      ];
    }
    return [...item.events, ...item.branches.flatMap(nestedEvents)];
  },
  definitions = (document: Document): readonly Event[] => [
    ...document.events,
    ...document.phases.flatMap((phase) => [
      ...phase.events,
      ...phase.sequences.flatMap((sequence) => sequence.events),
      ...phase.branches.flatMap(nestedEvents),
      ...phase.loops.flatMap(nestedEvents),
    ]),
  ],
  nestedSignals = (item: Branch | Loop): Signal[] => {
    if ("options" in item) {
      return [
        ...item.options.flatMap((option) => [
          ...option.when,
          ...option.syncs.map((sync) => sync.signal),
          ...option.loops.flatMap(nestedSignals),
        ]),
        ...(item.merge?.when ?? []),
        ...(item.merge?.syncs.map((sync) => sync.signal) ?? []),
      ];
    }
    return [
      ...item.until,
      ...item.syncs.map((sync) => sync.signal),
      ...item.branches.flatMap(nestedSignals),
    ];
  },
  signals = (document: Document): readonly Signal[] => [
    ...Object.values(document.lifecycle).flat(),
    ...document.syncs.map((sync) => sync.signal),
    ...document.phases.flatMap((phase) => [
      ...phase.enter,
      ...phase.syncs.map((sync) => sync.signal),
      ...phase.sequences.flatMap((sequence) => [
        ...sequence.on,
        ...sequence.syncs.map((sync) => sync.signal),
      ]),
      ...phase.branches.flatMap(nestedSignals),
      ...phase.loops.flatMap(nestedSignals),
    ]),
    ...definitions(document).flatMap((event) => event.syncs),
  ],
  // Reject the whole plan so an invalid inactive option cannot silently lose its warning.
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
        for (const definition of events.filter((candidate) => candidate.id === eventId)) {
          if (
            definition.shared &&
            definition.atMs - binding.beforeMs < (definition.selectionEndMs ?? 0)
          ) {
            throw new Error(`Shared cue precedes choice selection close: ${eventId}`);
          }
        }
        if (binding.beforeMs > event.atMs) {
          throw new Error(`Timeline lead precedes scope activation: ${binding.id}/${eventId}`);
        }
      }
    }
    return bindings;
  },
  timelinePlan = { definitions, read, signals };

export { timelinePlan };
