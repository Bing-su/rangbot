import type { world } from "$src/engine/world/world";
import type { Draft } from "immer";
import { z } from "zod";

import { actorIdSchema } from "./mechanic-evidence";

// This boundary describes normalized replay evidence, not additional supported host packets.
const eventFields = z.strictObject({
    actionSequence: z.string().min(1).optional(),
    actorId: actorIdSchema.optional(),
    count: z.string().min(1).optional(),
    damage: z.number().int().nonnegative().optional(),
    durationMs: z.number().finite().nonnegative().optional(),
    eventId: z.string().min(1).optional(),
    heading: z.number().finite().optional(),
    id: z.string().min(1).optional(),
    kind: z.enum([
      "GainsEffect",
      "LosesEffect",
      "StartsUsing",
      "Ability",
      "NetworkAOEAbility",
      "AddedCombatant",
      "RemovedCombatant",
      "ActorSetPos",
      "ActorControlExtra",
      "SpawnNpcExtra",
      "Tether",
      "timelineCue",
      "tick",
      "reset",
      "sourceLost",
      "unmapped",
    ]),
    name: z.string().min(1).optional(),
    occurrenceId: z.string().min(1).optional(),
    param1: z.string().min(1).optional(),
    scopeId: z.string().min(1).optional(),
    sourceId: actorIdSchema.optional(),
    targetId: actorIdSchema.optional(),
    visible: z.boolean().optional(),
    x: z.number().finite().optional(),
    y: z.number().finite().optional(),
  }),
  eventSchema = eventFields.superRefine((event, context) => {
    const required: Partial<Record<Event["kind"], readonly (keyof Event)[]>> = {
      Ability: ["id", "sourceId"],
      ActorControlExtra: ["id", "actorId", "param1"],
      ActorSetPos: ["actorId", "heading"],
      AddedCombatant: ["actorId"],
      GainsEffect: ["id", "targetId", "durationMs"],
      LosesEffect: ["id", "targetId"],
      NetworkAOEAbility: ["id", "sourceId"],
      RemovedCombatant: ["actorId"],
      SpawnNpcExtra: ["id", "actorId"],
      StartsUsing: ["id", "sourceId", "durationMs"],
      Tether: ["id", "sourceId"],
    };
    for (const field of required[event.kind] ?? []) {
      if (event[field] === undefined) {
        context.addIssue({ code: "custom", message: `Required for ${event.kind}`, path: [field] });
      }
    }
    if (event.kind === "timelineCue" && event.eventId === undefined && event.id === undefined) {
      context.addIssue({
        code: "custom",
        message: "timelineCue requires eventId",
        path: ["eventId"],
      });
    }
  });

const messageValuesSchema = z
    .record(z.string(), z.union([z.string(), z.number().finite()]))
    .readonly(),
  alertSchema = z.strictObject({
    id: actorIdSchema,
    messageKey: z.string().min(1),
    severity: z.enum(["info", "alert", "alarm"]).optional(),
    values: messageValuesSchema.optional(),
  });

type Event = Readonly<z.infer<typeof eventFields>>;
type Match = {
  readonly [Key in keyof Event]?:
    | Exclude<Event[Key], undefined>
    | readonly [Exclude<Event[Key], undefined>, ...Exclude<Event[Key], undefined>[]];
};
type Capture = Readonly<Record<string, string | number | boolean>>;
type Alert = Readonly<z.output<typeof alertSchema>>;
type Context<Data> = Readonly<{
  capture: Capture;
  data: Data;
  event: Event;
  nowMs: number;
  world: ReturnType<typeof world.queries>;
}>;
type Rule<Data> = Readonly<{
  condition?: (context: Context<Data>) => boolean;
  delayMs?: number | ((context: Context<Data>) => number);
  guard?: (context: Context<Data>) => boolean;
  id: string;
  key?: (context: Context<Data>) => string;
  on: Match | readonly [Match, ...Match[]];
  policy?: "once" | "replace";
  postRun?: (data: Draft<Data>, context: Context<Data>) => void;
  preRun?: (data: Draft<Data>, context: Context<Data>) => Capture | undefined;
  resolve?: (
    context: Context<Data>,
  ) => Readonly<{ alerts?: readonly Alert[]; diagnostic?: string; retract?: readonly string[] }>;
  suppressMs?: number;
}>;

export { alertSchema, eventSchema };
export type { Alert, Capture, Context, Event, Match, Rule };
