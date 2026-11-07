import { chatRuleSchema } from "$src/engine/chat/chat-rule-schema";
import { iconSchema } from "$src/engine/icon";
import { playerSnapshotFields } from "$src/engine/input/player-snapshot";
import { type PositionRequest, positionQuery } from "$src/engine/input/position-query";
import { instructionSchema } from "$src/engine/instruction";
import type { LogEvent } from "$src/engine/log/log-event";
import type { world } from "$src/engine/world/world";
import { triggerOptions } from "$src/settings/trigger-options";
import { z } from "zod";

import {
  type CancelContext,
  type ContinuationContext,
  type PostRunContext,
  type RuleContext,
  type RuleState,
  type SharedState,
  encounterLogRule,
} from "./encounter-log-rule";

type WorldQueries = ReturnType<typeof world.queries>;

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
  sharedStateSchema = z
    .record(valuesSchema.keyType, z.json())
    .refine((value) => Object.keys(value).length <= maximumValues),
  captureSchema = z
    .record(valuesSchema.keyType, z.union([valuesSchema.valueType, z.boolean()]))
    .refine((value) => Object.keys(value).length <= maximumValues),
  alertFields = {
    icon: iconSchema.optional(),
    messageKey: z.string().nonempty(),
    severity: severitySchema.optional(),
    sound: soundSchema.optional(),
    speechKey: z.string().nonempty().optional(),
  },
  visibleAlertFields = {
    ...alertFields,
    display: z.boolean().optional(),
    durationMs: milliseconds.positive().optional(),
  },
  hasOutput = (alert: {
    display?: boolean | undefined;
    speechKey?: string | undefined;
    sound?: string | undefined;
  }) => alert.display !== false || alert.speechKey !== undefined || alert.sound !== undefined,
  decisionAlertSchema = z
    .strictObject({
      ...visibleAlertFields,
      id: valuesSchema.keyType.optional(),
      instruction: instructionSchema.optional(),
      messageKey: valuesSchema.keyType,
      speechKey: valuesSchema.keyType.optional(),
      values: valuesSchema.optional(),
    })
    .refine(hasOutput, { message: "An invisible trigger must request audio" }),
  postRunSchema = z.strictObject({
    localState: valuesSchema.optional(),
    state: sharedStateSchema.optional(),
    retract: z.array(valuesSchema.keyType).max(maximumValues).readonly().optional(),
    cancelTasks: z.array(valuesSchema.keyType).max(maximumValues).readonly().optional(),
    alerts: z.array(decisionAlertSchema).max(maximumValues).readonly().optional(),
    diagnostic: z.literal("insufficientEvidence").optional(),
  }),
  resolvedAlertSchema = z.strictObject({
    instruction: instructionSchema.optional(),
    messageKey: z.string().nonempty(),
    values: valuesSchema.optional(),
  }),
  chatMatch = {
    ...chatRuleSchema.shape,
    mode: chatRuleSchema.shape.mode.default("exact"),
  },
  timelineTriggerSchema = z
    .strictObject({
      ...visibleAlertFields,
      beforeMs: milliseconds,
      delayMs: milliseconds.optional(),
      elapsedValueKey: z.string().nonempty().max(maximumValueKeyLength).optional(),
      entryId: z.string().nonempty(),
      outputId: valuesSchema.keyType.optional(),
      order: milliseconds.optional(),
      resolveParameters: z.array(z.string()).optional(),
      resolve: z
        .custom<
          (world: WorldQueries) => {
            messageKey: string;
            values: Readonly<Record<string, string | number>>;
          }
        >((value) => typeof value === "function")
        .optional(),
      waitMs: milliseconds.positive().optional(),
    })
    .refine(hasOutput, { message: "An invisible trigger must request audio" })
    .refine(
      (trigger) => (trigger.waitMs === undefined) === (trigger.elapsedValueKey === undefined),
      {
        message: "A measured wait requires both waitMs and elapsedValueKey",
      },
    ),
  encounterLogRuleSchema = z
    .strictObject({
      outputMessages: z.record(valuesSchema.keyType, z.array(z.string())).optional(),
      order: milliseconds.optional(),
      id: z.string().trim().nonempty(),
      on: encounterLogRule.matcherSchema,
      phases: z.array(z.string().nonempty()).nonempty().optional(),
      groupId: z.string().nonempty().optional(),
      groupCondition: z
        .custom<(context: RuleContext) => boolean>((value) => typeof value === "function")
        .optional(),
      updateState: z
        .custom<(context: RuleContext) => SharedState>((value) => typeof value === "function")
        .optional(),
      condition: z
        .custom<(context: RuleContext) => boolean>((value) => typeof value === "function")
        .optional(),
      capture: z
        .custom<(context: RuleContext) => RuleState>((value) => typeof value === "function")
        .optional(),
      delayMs: z
        .union([
          milliseconds,
          z.custom<(context: ContinuationContext) => number>(
            (value) => typeof value === "function",
          ),
        ])
        .optional(),
      request: z
        .custom<(context: ContinuationContext) => PositionRequest | undefined>(
          (value) => typeof value === "function",
        )
        .optional(),
      watch: z
        .strictObject({
          intervalMs: milliseconds.min(100),
          timeoutMs: milliseconds.positive(),
          until: z.custom<(context: ContinuationContext) => boolean>(
            (value) => typeof value === "function",
          ),
        })
        .optional(),
      guard: z
        .custom<(context: ContinuationContext) => boolean>((value) => typeof value === "function")
        .optional(),
      instance: z
        .custom<(context: RuleContext["event"]) => string>((value) => typeof value === "function")
        .optional(),
      task: z
        .strictObject({
          key: z.custom<(context: ContinuationContext) => string>(
            (value) => typeof value === "function",
          ),
          policy: z.enum(["once", "replace"]).optional(),
          cancelOn: z
            .strictObject({
              on: encounterLogRule.matcherSchema,
              matches: z.custom<(context: CancelContext) => boolean>(
                (value) => typeof value === "function",
              ),
            })
            .optional(),
        })
        .optional(),
      initialLocalState: z
        .custom<() => RuleState>((value) => typeof value === "function")
        .optional(),
      preRun: z
        .custom<(context: RuleContext) => RuleState>((value) => typeof value === "function")
        .optional(),
      outputId: z
        .custom<(context: ContinuationContext) => string>((value) => typeof value === "function")
        .optional(),
      postRun: z
        .custom<(context: PostRunContext) => z.input<typeof postRunSchema> | undefined>(
          (value) => typeof value === "function",
        )
        .optional(),
      resolve: z
        .custom<(context: ContinuationContext) => RuleState>((value) => typeof value === "function")
        .optional(),
      alert: z
        .strictObject({
          ...visibleAlertFields,
          instruction: instructionSchema.optional(),
        })
        .refine(hasOutput, { message: "An invisible trigger must request audio" })
        .optional(),
      resolveParameters: z.array(z.string()).optional(),
      scope: z.enum(["encounter", "phase", "territory"]).default("encounter"),
      suppressMs: z
        .union([
          milliseconds,
          z.custom<(context: RuleContext) => number>((value) => typeof value === "function"),
        ])
        .optional(),
    })
    .refine((rule) => rule.watch === undefined || rule.request !== undefined, {
      message: "A combatant watch requires a query request",
      path: ["watch"],
    })
    .refine(
      (rule) =>
        (rule.resolve === undefined && rule.outputId === undefined) || rule.alert !== undefined,
      {
        message: "An encounter log resolver or output ID requires an alert",
        path: ["resolve"],
      },
    )
    .refine((rule) => rule.scope !== "territory" || rule.updateState === undefined, {
      message: "Territory rules cannot update encounter state",
      path: ["scope"],
    }),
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
  encounterSchema = z.strictObject({
    encounterLogRules: z
      .array(encounterLogRuleSchema)
      .refine((rules) => new Set(rules.map(({ id }) => id)).size === rules.length, {
        message: "Encounter log rule IDs must be unique",
      })
      .default([]),
    proximityWatches: z.array(proximityWatchSchema).max(maximumProximityWatches).default([]),
    initialState: z.custom<() => SharedState>((value) => typeof value === "function").optional(),
    rootActor: z
      .custom<(event: LogEvent) => string | undefined>((value) => typeof value === "function")
      .optional(),
    resetOn: z.array(encounterLogRule.matcherSchema).default([]),

    timeline: z.string().nonempty().optional(),
    timelineAudience: z
      .record(
        z.string().nonempty(),
        z.strictObject({
          requiresPlayer: z.literal(true).optional(),
          roles: z
            .array(z.enum(["tank", "healer", "dps"]))
            .nonempty()
            .optional(),
        }),
      )
      .default({}),
    timelineTriggers: z.array(timelineTriggerSchema).default([]),
    zoneId: zoneIdentifier,
  }),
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
      sequence: milliseconds,
      kind: z.literal("positionQueryResult"),
      ...positionQuery.reply,
    }),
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
      elapsedMs: milliseconds,
      kind: z.literal("playerSnapshot"),
      sequence: milliseconds,
      ...playerSnapshotFields,
    }),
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
    captureSchema,
    contextSchema,
    encounterSchema,
    inputSchema,
    resolvedAlertSchema,
    severitySchema,
    soundSchema,
    valuesSchema,
    sharedStateSchema,
    postRunSchema,
    zoneIdentifier,
  };

export { sessionSchemas };
