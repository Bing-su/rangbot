import { chatRuleSchema } from "$src/engine/chat/chat-rule-schema";
import { instructionSchema } from "$src/engine/instruction";
import type { LogEvent } from "$src/engine/log/log-event";
import type { world } from "$src/engine/world/world";
import { triggerOptions } from "$src/settings/trigger-options";
import { z } from "zod";

type CastEvent = Readonly<Extract<LogEvent, { kind: "StartsUsing" }>>;
type WorldQueries = ReturnType<typeof world.queries>;
type CastPredicate = (event: CastEvent, context: TriggerContext, world: WorldQueries) => boolean;
type GameLogEvent = Extract<LogEvent, { kind: "gameLog" }>;
type AbilityEvent = Extract<LogEvent, { kind: "Ability" | "NetworkAOEAbility" }>;
type TriggerContext = Readonly<{
  logLanguage: string;
  options: Readonly<Record<string, string>>;
}>;
type PlayerState = Readonly<{
  job: number | undefined;
  name: string | undefined;
  playerId: string | undefined;
}>;
type ChatObservations = Readonly<{ player: PlayerState; world: WorldQueries }>;

const maximumLogLanguageLength = 32,
  maximumCombatantNameLength = 128,
  maximumProximityDistance = 1000,
  maximumProximityWatches = 16,
  maximumWatchDurationMs = 60_000,
  maximumTerritoryIdLength = 8,
  maximumValueKeyLength = 64,
  maximumValueLength = 256,
  maximumValues = 16,
  identifier = z
    .string()
    .regex(/^[0-9a-f]+$/i)
    .transform((value) => value.toUpperCase()),
  zoneIdentifier = identifier.transform((value) => value.replace(/^0+(?=.)/, "")),
  milliseconds = z.number().int().nonnegative(),
  severitySchema = z.enum(["info", "alert", "alarm"]),
  soundSchema = z.enum(["powerUp"]),
  contextSchema = z.strictObject({
    logLanguage: z.string().nonempty().max(maximumLogLanguageLength),
    options: triggerOptions.default({}),
  }),
  valuesSchema = z
    .record(
      z.string().nonempty().max(maximumValueKeyLength),
      z.union([z.string().max(maximumValueLength), z.number().finite()]),
    )
    .refine((value) => Object.keys(value).length <= maximumValues),
  resolvedAlertSchema = z.strictObject({
    instruction: instructionSchema.optional(),
    messageKey: z.string().nonempty(),
    values: valuesSchema.optional(),
  }),
  triggerSchema = z
    .strictObject({
      abilityId: identifier.optional(),
      condition: z.custom<CastPredicate>((value) => typeof value === "function").optional(),
      consumeFlag: z.boolean().optional(),
      delayMs: milliseconds,
      durationMs: milliseconds.positive().optional(),
      guard: z.custom<CastPredicate>((value) => typeof value === "function").optional(),
      instruction: instructionSchema.optional(),
      messageKey: z.string().nonempty(),
      messageKeys: z.array(z.string().nonempty()).default([]),
      requiresFlag: z.string().nonempty().max(maximumValueKeyLength).optional(),
      resolve: z
        .custom<(event: CastEvent, world: WorldQueries) => unknown>(
          (value) => typeof value === "function",
        )
        .optional(),
      severity: severitySchema.optional(),
      sound: soundSchema.optional(),
      speechKey: z.string().nonempty().optional(),
    })
    .refine((trigger) => trigger.abilityId !== undefined || trigger.requiresFlag !== undefined, {
      message: "A cast trigger needs an ability ID or a flag",
    })
    .refine((trigger) => trigger.consumeFlag !== true || trigger.requiresFlag !== undefined, {
      message: "A consuming trigger needs a flag",
    })
    .refine((trigger) => trigger.resolve === undefined || trigger.instruction === undefined, {
      message: "A trigger must use either a fixed instruction or a resolver",
    }),
  resyncSchema = z.strictObject({
    abilityId: identifier,
    offsetMs: milliseconds,
    targetMs: milliseconds.optional(),
    windowAfterMs: milliseconds.optional(),
    windowMs: milliseconds,
  }),
  headMarkerSchema = z.strictObject({
    delayMs: milliseconds,
    durationMs: milliseconds.positive().optional(),
    markerId: identifier,
    messageKey: z.string().nonempty(),
    selfMessageKey: z.string().nonempty().optional(),
    selfSeverity: severitySchema.optional(),
    severity: severitySchema.optional(),
    sound: soundSchema.optional(),
    speechKey: z.string().nonempty().optional(),
    target: z.enum(["self", "any"]),
  }),
  chatMatch = {
    ...chatRuleSchema.shape,
    mode: chatRuleSchema.shape.mode.default("exact"),
  },
  chatSyncSchema = z.strictObject({
    ...chatMatch,
    offsetMs: milliseconds,
    windowAfterMs: milliseconds.optional(),
  }),
  chatResetSchema = z.strictObject(chatMatch),
  chatActionSchema = z.strictObject({
    ...chatMatch,
    setFlag: z.string().nonempty().max(maximumValueKeyLength),
  }),
  chatResyncSchema = z.strictObject({
    ...chatMatch,
    offsetMs: milliseconds,
    windowMs: milliseconds,
  }),
  chatJumpSchema = z.strictObject({
    ...chatMatch,
    offsetMs: milliseconds,
    targetMs: milliseconds,
    windowAfterMs: milliseconds,
    windowBeforeMs: milliseconds,
  }),
  chatTriggerSchema = z
    .strictObject({
      ...chatMatch,
      counterKey: z.string().nonempty().optional(),
      delayMs: milliseconds,
      display: z.boolean().optional(),
      durationMs: milliseconds.positive().optional(),
      messageKey: z.string().nonempty(),
      resolve: z
        .custom<
          (
            context: TriggerContext,
            event: Readonly<GameLogEvent>,
            observations: ChatObservations,
          ) => unknown
        >((value) => typeof value === "function")
        .optional(),
      severity: severitySchema.optional(),
      sound: soundSchema.optional(),
      speechKey: z.string().nonempty().optional(),
      suppressMs: milliseconds.optional(),
      suppressionKey: z.string().nonempty().optional(),
    })
    .refine(
      (trigger) =>
        trigger.display !== false || trigger.speechKey !== undefined || trigger.sound !== undefined,
      {
        message: "An invisible trigger must request audio",
      },
    )
    .refine((trigger) => trigger.counterKey === undefined || trigger.resolve === undefined, {
      message: "A counter trigger cannot also resolve values",
    }),
  timelineTriggerSchema = z
    .strictObject({
      beforeMs: milliseconds,
      delayMs: milliseconds.optional(),
      display: z.boolean().optional(),
      durationMs: milliseconds.positive().optional(),
      elapsedValueKey: z.string().nonempty().max(maximumValueKeyLength).optional(),
      entryId: z.string().nonempty(),
      messageKey: z.string().nonempty(),
      severity: severitySchema.optional(),
      sound: soundSchema.optional(),
      speechKey: z.string().nonempty().optional(),
      waitMs: milliseconds.positive().optional(),
    })
    .refine(
      (trigger) =>
        trigger.display !== false || trigger.speechKey !== undefined || trigger.sound !== undefined,
      { message: "An invisible trigger must request audio" },
    )
    .refine(
      (trigger) => (trigger.waitMs === undefined) === (trigger.elapsedValueKey === undefined),
      {
        message: "A measured wait requires both waitMs and elapsedValueKey",
      },
    ),
  proximityWatchSchema = z.strictObject({
    ...chatMatch,
    distance: z.number().finite().positive().max(maximumProximityDistance),
    messageKey: z.string().nonempty(),
    targetNames: z.strictObject({
      en: z.string().nonempty().max(maximumCombatantNameLength),
      ko: z.string().nonempty().max(maximumCombatantNameLength),
    }),
    timeoutMs: milliseconds.positive().max(maximumWatchDurationMs),
  }),
  encounterSchema = z
    .strictObject({
      abilityCondition: z
        .custom<(event: Readonly<AbilityEvent>, context: TriggerContext) => boolean>(
          (value) => typeof value === "function",
        )
        .optional(),
      abilityResyncs: z.array(resyncSchema).default([]),
      chatActions: z.array(chatActionSchema).default([]),
      chatJumps: z.array(chatJumpSchema).default([]),
      chatResets: z.array(chatResetSchema).default([]),
      chatResyncs: z.array(chatResyncSchema).default([]),
      chatSync: z.array(chatSyncSchema).default([]),
      chatTriggers: z.array(chatTriggerSchema).default([]),
      entries: z.unknown().optional(),
      headMarkers: z.array(headMarkerSchema).default([]),
      proximityWatches: z.array(proximityWatchSchema).max(maximumProximityWatches).default([]),
      resyncs: z.array(resyncSchema).default([]),
      syncAbilityExecutionId: identifier.optional(),
      syncAbilityId: identifier.optional(),
      // Both cast and execution anchors use this offset.
      syncOffsetMs: milliseconds.default(0),
      timeline: z.string().nonempty().optional(),
      timelineTriggers: z.array(timelineTriggerSchema).default([]),
      triggers: z.array(triggerSchema).default([]),
      zoneId: zoneIdentifier,
    })
    .refine(
      (encounter) => (encounter.timeline !== undefined) !== (encounter.entries !== undefined),
      {
        message: "Provide either flat entries or a structured timeline source",
      },
    ),
  inputSchema = z.discriminatedUnion("kind", [
    z.strictObject({
      elapsedMs: milliseconds,
      kind: z.literal("log"),
      line: z.string(),
      sequence: milliseconds,
    }),
    z.strictObject({
      elapsedMs: milliseconds,
      kind: z.literal("overlayEvent"),
      payload: z.string(),
      sequence: milliseconds,
    }),
    z.strictObject({
      elapsedMs: milliseconds,
      kind: z.literal("sourceLost"),
      sequence: milliseconds,
    }),
    z.strictObject({ elapsedMs: milliseconds, kind: z.literal("tick"), sequence: milliseconds }),
    z.strictObject({
      elapsedMs: milliseconds,
      kind: z.literal("combatStateUnavailable"),
      sequence: milliseconds,
    }),
    z.strictObject({
      elapsedMs: milliseconds,
      kind: z.literal("jobGaugeUnavailable"),
      sequence: milliseconds,
    }),
    z.strictObject({
      elapsedMs: milliseconds,
      kind: z.literal("partyRosterUnavailable"),
      sequence: milliseconds,
    }),
    z.strictObject({ elapsedMs: milliseconds, kind: z.literal("reset"), sequence: milliseconds }),
    z.strictObject({
      distance: z.number().finite().nonnegative(),
      elapsedMs: milliseconds,
      kind: z.literal("proximity"),
      sequence: milliseconds,
      watchId: milliseconds.positive(),
    }),
    z.strictObject({
      elapsedMs: milliseconds,
      kind: z.literal("zoneSnapshot"),
      sequence: milliseconds,
      zoneId: identifier.refine(
        (value) => value.length <= maximumTerritoryIdLength && !/^0+$/.test(value),
      ),
    }),
  ]),
  sessionSchemas = {
    chatTriggerSchema,
    contextSchema,
    encounterSchema,
    inputSchema,
    resolvedAlertSchema,
    resyncSchema,
    severitySchema,
    soundSchema,
    triggerSchema,
    valuesSchema,
    zoneIdentifier,
  };

export { sessionSchemas };
