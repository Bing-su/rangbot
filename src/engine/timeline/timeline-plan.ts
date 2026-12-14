import type { Immutable } from "immer";
import { z } from "zod";

import type { timelineDocument } from "./timeline-document";
import { timelineScopes } from "./timeline-scopes";

type Document = Immutable<ReturnType<typeof timelineDocument.read>>;
type Event = Document["events"][number];
type Signal = Event["syncs"][number];
const documentEvents = new WeakMap<Document, ReadonlyMap<string, Event>>();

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
  eventDefinitions = (document: Document) => {
    const entries = [];
    for (const scope of timelineScopes(document)) {
      if (scope.kind !== "branch") {
        for (const event of scope.body.events) {
          entries.push({ event, phase: scope.phase });
        }
      }
    }
    return entries;
  },
  definitions = (document: Document): readonly Event[] =>
    eventDefinitions(document).map(({ event }) => event),
  displayLabels = (document: Document) => {
    const labels = definitions(document)
      .filter((event) => event.visible)
      .map(({ id, name }) => ({ id, name }));
    for (const scope of timelineScopes(document)) {
      if ((scope.kind === "phase" || scope.kind === "option") && scope.body.name !== undefined) {
        labels.push({ id: scope.body.id, name: scope.body.name });
      }
    }
    for (const choice of document.choices) {
      for (const option of choice.options) {
        if (option.name !== undefined) {
          labels.push({ id: option.id, name: option.name });
        }
      }
    }
    return labels;
  },
  byId = (document: Document): ReadonlyMap<string, Event> => {
    let events = documentEvents.get(document);
    if (events === undefined) {
      events = new Map(definitions(document).map((event) => [event.id, event]));
      documentEvents.set(document, events);
    }
    return events;
  },
  signals = (document: Document): readonly Signal[] => {
    const result = [
      ...Object.values(document.lifecycle).flat(),
      ...document.syncs.map(({ signal }) => signal),
    ];
    const eventSignals: Signal[] = [];
    for (const scope of timelineScopes(document)) {
      switch (scope.kind) {
        case "phase":
          result.push(...scope.body.enter);
          break;
        case "sequence":
          result.push(...scope.body.on);
          break;
        case "option":
        case "merge":
          result.push(...scope.body.when);
          break;
        case "loop":
          result.push(...scope.body.until);
          break;
        case "branch":
          continue;
        case "fight":
          eventSignals.push(...scope.body.events.flatMap((event) => event.syncs));
          continue;
        default:
          throw new Error("Unknown timeline document scope");
      }
      result.push(...scope.body.syncs.map(({ signal }) => signal));
      eventSignals.push(...scope.body.events.flatMap((event) => event.syncs));
    }
    return result.concat(eventSignals);
  },
  // Reject the whole plan so an invalid inactive option cannot silently lose its warning.
  read = (document: Document, input: readonly unknown[]) => {
    const bindings = bindingsSchema.parse(input),
      events = definitions(document),
      ids = new Set<string>();
    for (const binding of bindings) {
      if (ids.has(binding.id)) {
        throw new Error(`Duplicate timeline binding: ${binding.id}`);
      }
      ids.add(binding.id);
      for (const eventId of binding.on.eventId) {
        const matching = events.filter((candidate) => candidate.id === eventId);
        if (matching.length === 0) {
          throw new Error(`Unknown timeline event in ${binding.id}: ${eventId}`);
        }
        for (const definition of matching) {
          const dueMs = definition.atMs - binding.beforeMs;
          if (definition.shared && dueMs < (definition.selectionEndMs ?? 0)) {
            throw new Error(`Shared cue precedes choice selection close: ${eventId}`);
          }
          if (dueMs < 0) {
            throw new Error(`Timeline lead precedes scope activation: ${binding.id}/${eventId}`);
          }
        }
      }
    }
    return bindings;
  },
  timelinePlan = { byId, definitions, displayLabels, eventDefinitions, read, signals };

export { timelinePlan };
