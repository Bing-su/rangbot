import { iconSchema } from "$src/engine/icon";
import { playerSnapshotFields } from "$src/engine/input/player-snapshot";
import { type PositionRequest, positionQuery } from "$src/engine/input/position-query";
import { instructionSchema } from "$src/engine/instruction";
import type { LogEvent } from "$src/engine/log/log-event";
import { CompiledTimeline } from "$src/engine/timeline/timeline-document";
import type { world } from "$src/engine/world/world";
import { contentSettingsSchema } from "$src/settings/content-options";
import { triggerOptions } from "$src/settings/trigger-options";
import { z } from "zod";

import {
  type CancelContext,
  type ContinuationContext,
  type PostRunContext,
  type RuleContext,
  type RuleState,
  type SharedState,
  type WatchExpiryContext,
  encounterLogRule,
} from "./encounter-log-rule";

type WorldQueries = ReturnType<typeof world.queries>;

interface SessionContextInput {
  logLanguage: string;
  options?: z.output<typeof triggerOptions> | undefined;
}

const callable = z.function();
// Preserve callback identity while validating authored content. Call sites validate decisions.
const authoredCallback = <Callback>() =>
  z.custom<Callback>((value) => callable.safeParse(value).success);

const maximumLogLanguageLength = 32,
  maximumTerritoryIdLength = 8,
  identifier = z
    .string()
    .regex(/^[0-9a-f]+$/i)
    .transform((value) => value.toUpperCase()),
  zoneIdentifier = identifier.transform((value) => value.replace(/^0+(?=.)/, "")),
  milliseconds = z.number().int().nonnegative(),
  conditionResult = z.boolean(),
  severitySchema = z.enum(["info", "alert", "alarm"]),
  soundSchema = z.enum(["powerUp"]),
  contextSchema = z.strictObject({
    logLanguage: z.string().nonempty().max(maximumLogLanguageLength),
    options: triggerOptions.default({}),
  }),
  // Authored state and decisions have no protocol-sized quota, e.g. an alliance needs 24 outputs.
  valuesSchema = z.record(z.string().nonempty(), z.union([z.string(), z.number().finite()])),
  sharedStateSchema = z.record(valuesSchema.keyType, z.json()),
  captureSchema = sharedStateSchema,
  alertFields = {
    icon: iconSchema.optional(),
    messageKey: z.string().nonempty(),
    severity: severitySchema.optional(),
    sound: soundSchema.optional(),
    speechKey: z.string().nonempty().optional(),
  },
  visibleAlertFields = {
    ...alertFields,
    countdownMs: milliseconds.positive().optional(),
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
      expiresAtMs: milliseconds.optional(),
      id: valuesSchema.keyType.optional(),
      instruction: instructionSchema.optional(),
      messageKey: valuesSchema.keyType,
      speechKey: valuesSchema.keyType.optional(),
      values: valuesSchema.optional(),
    })
    .refine(hasOutput, { message: "An invisible trigger must request audio" })
    .refine((alert) => alert.expiresAtMs === undefined || alert.durationMs === undefined, {
      message: "Choose durationMs or expiresAtMs, not both",
    }),
  postRunSchema = z.strictObject({
    localState: valuesSchema.optional(),
    state: sharedStateSchema.optional(),
    retract: z.array(valuesSchema.keyType).readonly().optional(),
    cancelTasks: z.union([z.literal(true), z.array(valuesSchema.keyType).readonly()]).optional(),
    alerts: z.array(decisionAlertSchema).readonly().optional(),
    diagnostic: valuesSchema.keyType.optional(),
  }),
  resolvedAlertSchema = z.strictObject({
    instruction: instructionSchema.optional(),
    messageKey: z.string().nonempty(),
    values: valuesSchema.optional(),
  }),
  timelineEntryId = z.string().nonempty(),
  timelineTriggerSchema = z
    .strictObject({
      ...visibleAlertFields,
      beforeMs: milliseconds,
      condition:
        authoredCallback<
          (context: { readonly state: SharedState | undefined }) => boolean
        >().optional(),
      delayMs: milliseconds.optional(),
      elapsedValueKey: valuesSchema.keyType.optional(),
      entryId: timelineEntryId,
      outputId: valuesSchema.keyType.optional(),
      order: milliseconds.optional(),
      resolveParameters: z.array(z.string()).optional(),
      suppression: z
        .strictObject({ group: z.string().nonempty(), durationMs: milliseconds })
        .optional(),
      resolve: authoredCallback<
        (world: WorldQueries) => {
          messageKey: string;
          values: Readonly<Record<string, string | number>>;
        }
      >().optional(),
      waitMs: milliseconds.positive().optional(),
    })
    .refine(hasOutput, { message: "An invisible trigger must request audio" })
    .refine(
      (trigger) => (trigger.waitMs === undefined) === (trigger.elapsedValueKey === undefined),
      {
        message: "A measured wait requires both waitMs and elapsedValueKey",
      },
    ),
  taskSchema = z
    .strictObject({
      key: authoredCallback<(context: ContinuationContext) => string>().optional(),
      policy: z.enum(["once", "replace"]).optional(),
      cancelOn: z
        .union([
          z.strictObject({
            triggerId: z.union([
              z.string().trim().nonempty(),
              z.array(z.string().trim().nonempty()).nonempty(),
            ]),
          }),
          z.strictObject({
            on: encounterLogRule.matcherSchema,
            matches: authoredCallback<(context: CancelContext) => boolean>(),
          }),
        ])
        .optional(),
    })
    .refine((task) => task.policy === undefined || task.key !== undefined, {
      message: "A task replacement policy requires a key",
      path: ["policy"],
    })
    .optional(),
  encounterLogRuleSchema = z
    .strictObject({
      order: milliseconds.optional(),
      id: z.string().trim().nonempty(),
      on: encounterLogRule.matcherSchema,
      phases: z.array(z.string().nonempty()).nonempty().optional(),
      groupId: z.string().nonempty().optional(),
      groupCondition: authoredCallback<(context: RuleContext) => boolean>().optional(),
      updateState: authoredCallback<(context: RuleContext) => SharedState>().optional(),
      condition: authoredCallback<(context: RuleContext) => boolean>().optional(),
      capture: authoredCallback<(context: RuleContext) => SharedState>().optional(),
      delayMs: z
        .union([milliseconds, authoredCallback<(context: ContinuationContext) => number>()])
        .optional(),
      request:
        authoredCallback<
          (context: ContinuationContext) => PositionRequest | undefined
        >().optional(),
      watch: z
        .strictObject({
          intervalMs: milliseconds.min(100),
          timeoutMs: milliseconds.positive(),
          until: authoredCallback<(context: ContinuationContext) => boolean>(),
          onExpire:
            authoredCallback<
              (context: WatchExpiryContext) => z.input<typeof postRunSchema> | undefined
            >().optional(),
        })
        .optional(),
      guard: authoredCallback<(context: ContinuationContext) => boolean>().optional(),
      instance: authoredCallback<(context: RuleContext["event"]) => string>().optional(),
      task: taskSchema,
      initialLocalState: authoredCallback<() => RuleState>().optional(),
      preRun: authoredCallback<(context: RuleContext) => RuleState>().optional(),
      outputId: authoredCallback<(context: ContinuationContext) => string>().optional(),
      postRun:
        authoredCallback<
          (context: PostRunContext) => z.input<typeof postRunSchema> | undefined
        >().optional(),
      resolve: authoredCallback<(context: ContinuationContext) => RuleState>().optional(),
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
        .union([milliseconds, authoredCallback<(context: RuleContext) => number>()])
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
  encounterSchema = z.strictObject({
    id: z.string().nonempty().default("encounter"),
    contentSettings: contentSettingsSchema.optional(),
    encounterLogRules: z
      .array(encounterLogRuleSchema)
      .refine((rules) => new Set(rules.map(({ id }) => id)).size === rules.length, {
        message: "Encounter log rule IDs must be unique",
      })
      .default([]),
    initialState: authoredCallback<() => SharedState>().optional(),
    rootActor: authoredCallback<(event: LogEvent) => string | undefined>().optional(),
    resetOn: z.array(encounterLogRule.matcherSchema).default([]),

    timeline: z.union([z.string().nonempty(), z.instanceof(CompiledTimeline)]).optional(),
    messageContract: z.record(valuesSchema.keyType, z.array(z.string())).default({}),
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
      elapsedMs: milliseconds,
      kind: z.literal("zoneSnapshot"),
      sequence: milliseconds,
      zoneId: identifier.refine(
        (value) => value.length <= maximumTerritoryIdLength && !/^0+$/.test(value),
      ),
    }),
  ]),
  sessionSchemas = {
    conditionResult,
    taskSchema,
    timelineEntryId,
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
export type { SessionContextInput };
