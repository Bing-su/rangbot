import { z } from "zod";

import triggerOptions from "../trigger-options";
import chatRuleSchema from "./chat-rule-schema";
import instructionSchema from "./instruction";
import jobRole from "./job-role";
import parseLine from "./parsed-log";
import timeline from "./timeline";
import timelineDocument from "./timeline-document";
import timelineInput from "./timeline-input";
import timelineRuntime from "./timeline-runtime";

type CastEvent = Readonly<
  Extract<Extract<ReturnType<typeof parseLine>, { kind: "event" }>["event"], { kind: "cast" }>
>;
type HeadMarkerEvent = Extract<
  Extract<ReturnType<typeof parseLine>, { kind: "event" }>["event"],
  { kind: "headMarker" }
>;
type GameLogEvent = Extract<
  Extract<ReturnType<typeof parseLine>, { kind: "event" }>["event"],
  { kind: "gameLog" }
>;
type AbilityEvent = Extract<
  Extract<ReturnType<typeof parseLine>, { kind: "event" }>["event"],
  { kind: "ability" }
>;
type TriggerContext = Readonly<{ logLanguage: string; options: Readonly<Record<string, string>> }>;
type PlayerState = Readonly<{
  job: number | undefined;
  name: string | undefined;
  partyIds: readonly string[] | undefined;
  playerId: string | undefined;
}>;
type Input = z.output<typeof inputSchema>;
type PreparedInput =
  | Exclude<Input, { kind: "log" }>
  | (Extract<Input, { kind: "log" }> & { parsed: ReturnType<typeof parseLine> });
interface Alert {
  display?: boolean | undefined;
  dueMs: number;
  durationMs?: number | undefined;
  instruction: z.infer<typeof instructionSchema> | undefined;
  messageKey: string;
  severity?: z.infer<typeof severitySchema> | undefined;
  sound?: z.infer<typeof soundSchema> | undefined;
  speechKey?: string | undefined;
  values?: Record<string, number | string> | undefined;
  timelineOwner?: Readonly<{ scopeId: string; occurrenceId: string }> | undefined;
}

const maximumLogLanguageLength = 32,
  maximumCombatantNameLength = 128,
  maximumProximityDistance = 1000,
  maximumProximityWatches = 16,
  maximumWatchDurationMs = 60_000,
  sequenceIncrement = 1,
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
      condition: z
        .custom<(event: CastEvent, context: TriggerContext) => boolean>(
          (value) => typeof value === "function",
        )
        .optional(),
      consumeFlag: z.boolean().optional(),
      delayMs: milliseconds,
      durationMs: milliseconds.positive().optional(),
      instruction: instructionSchema.optional(),
      messageKey: z.string().nonempty(),
      messageKeys: z.array(z.string().nonempty()).default([]),
      requiresFlag: z.string().nonempty().max(maximumValueKeyLength).optional(),
      resolve: z
        .custom<(event: CastEvent) => unknown>((value) => typeof value === "function")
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
          (context: TriggerContext, event: Readonly<GameLogEvent>, player: PlayerState) => unknown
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
      kind: z.literal("sourceLost"),
      sequence: milliseconds,
    }),
    z.strictObject({ elapsedMs: milliseconds, kind: z.literal("tick"), sequence: milliseconds }),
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
  // Keep unsupported legacy execution options explicit until the trigger executor owns their scopes.
  createStructured = (encounter: z.output<typeof encounterSchema>) => {
    if (encounter.timeline === undefined) {
      return undefined;
    }
    if (
      encounter.abilityCondition !== undefined ||
      encounter.syncAbilityId !== undefined ||
      encounter.syncAbilityExecutionId !== undefined ||
      encounter.syncOffsetMs !== 0 ||
      [
        encounter.abilityResyncs,
        encounter.resyncs,
        encounter.chatSync,
        encounter.chatJumps,
        encounter.chatResyncs,
        encounter.chatResets,
        encounter.chatActions,
        encounter.chatTriggers,
        encounter.triggers,
        encounter.headMarkers,
        encounter.proximityWatches,
      ].some((items) => items.length > 0)
    ) {
      throw new Error("Structured timelines cannot mix legacy clock controls or direct triggers");
    }
    if (encounter.timelineTriggers.some((trigger) => trigger.waitMs !== undefined)) {
      throw new Error("Structured timeline measured waits are not supported");
    }
    const document = timelineDocument.read(encounter.timeline),
      profile = timelineInput.inspect(document);
    if (profile.diagnostics.length > 0) {
      throw new Error(
        `Unsupported structured timeline inputs: ${JSON.stringify(profile.diagnostics)}`,
      );
    }
    return {
      chatRules: profile.chatRules,
      frame: timelineRuntime.create(
        document,
        encounter.timelineTriggers.map((trigger, index) => ({
          beforeMs: trigger.beforeMs,
          id: String(index),
          on: { eventId: trigger.entryId, kind: "timelineCue" },
        })),
      ),
    };
  },
  createContext = (input: unknown): TriggerContext => {
    const parsed = contextSchema.parse(input);
    return Object.freeze({ ...parsed, options: Object.freeze(parsed.options) });
  },
  create = (input: unknown, inputContext: unknown = { logLanguage: "unknown" }) => {
    const encounter = encounterSchema.parse(input),
      structured = createStructured(encounter),
      currentTimeline = timeline.create(
        // oxlint-disable-next-line no-ternary -- Structured schedules stay in their executor; invalid flat inputs still fail validation.
        structured === undefined ? encounter.entries : [],
      );
    for (const trigger of encounter.timelineTriggers.filter(() => structured === undefined)) {
      const entries = currentTimeline.entries.filter((entry) => entry.id === trigger.entryId);
      if (entries.length === 0 || entries.some((entry) => entry.offsetMs < trigger.beforeMs)) {
        throw new Error("Timeline trigger references an invalid entry or lead time");
      }
    }
    return {
      alerts: [] as Alert[],
      cleared: false,
      context: createContext(inputContext),
      counters: new Map<string, number>(),
      deferred: [] as {
        alert: Alert;
        elapsedValueKey: string;
        startedMs?: number | undefined;
        waitMs: number;
      }[],
      elapsedMs: 0,
      encounter,
      flags: new Set<string>(),
      initialZonePending: true,
      job: undefined as number | undefined,
      partyIds: undefined as readonly string[] | undefined,
      pending: [] as Alert[],
      playerId: undefined as string | undefined,
      playerName: undefined as string | undefined,
      proximityWatch: undefined as
        | {
            distance: number;
            expiresMs: number;
            messageKey: string;
            startedMs: number;
            targetName: string;
            watchId: number;
          }
        | undefined,
      role: undefined as ReturnType<typeof jobRole>,
      sequence: undefined as number | undefined,
      structured,
      suppression: new Map<string, number>(),
      timeline: currentTimeline,
      timelineFired: [] as string[],
      zoneId: undefined as string | undefined,
    };
  },
  // Keep the delivered alert fields explicit at each scheduling site.
  // oxlint-disable-next-line max-params, max-statements
  createAlert = (
    dueMs: number,
    instruction: z.infer<typeof instructionSchema> | undefined,
    messageKey: string,
    cue: {
      display?: boolean | undefined;
      durationMs?: number | undefined;
      severity?: z.infer<typeof severitySchema> | undefined;
      sound?: z.infer<typeof soundSchema> | undefined;
      speechKey?: string | undefined;
    },
  ) => {
    const alert: ReturnType<typeof create>["alerts"][number] = { dueMs, instruction, messageKey };
    if (cue.durationMs !== undefined) {
      if (!Number.isSafeInteger(dueMs + cue.durationMs)) {
        throw new RangeError("Alert expiration is outside the safe integer range");
      }
      alert.durationMs = cue.durationMs;
    }
    if (cue.display === false) {
      alert.display = false;
    }
    if (cue.severity !== undefined) {
      alert.severity = cue.severity;
    }
    if (cue.sound !== undefined) {
      alert.sound = cue.sound;
    }
    if (cue.speechKey !== undefined) {
      alert.speechKey = cue.speechKey;
    }
    return alert;
  },
  // Resolve windows before jumping so ambiguous evidence cannot silently choose a loop iteration.
  // oxlint-disable-next-line max-statements
  matchResync = (
    session: ReturnType<typeof create>,
    abilityId: string,
    anchors: z.output<typeof resyncSchema>[],
  ) => {
    const origin = session.timeline.originMs;
    if (origin === undefined) {
      return session;
    }
    // Match only after confirming the timeline has an origin.
    // oxlint-disable-next-line one-var
    const matches = anchors.filter((anchor) => {
        if (anchor.abilityId !== abilityId) {
          return false;
        }
        const difference = anchor.offsetMs - session.elapsedMs + origin;
        if (!Number.isSafeInteger(difference)) {
          throw new RangeError("Synchronization time is outside the safe integer range");
        }
        return (
          difference <= anchor.windowMs && -difference <= (anchor.windowAfterMs ?? anchor.windowMs)
        );
      }),
      [anchor, second] = matches;
    if (second !== undefined) {
      throw new Error("Ambiguous timeline synchronization");
    }
    if (anchor !== undefined) {
      const updated = {
        ...session,
        timeline: timeline.synchronize(
          session.timeline,
          anchor.targetMs ?? anchor.offsetMs,
          session.elapsedMs,
        ),
      };
      if (anchor.targetMs !== undefined) {
        return { ...updated, timelineFired: rearmTimeline(updated, anchor.targetMs) };
      }
      return updated;
    }
    return session;
  },
  resolveTrigger = (trigger: z.output<typeof triggerSchema>, event: CastEvent) => {
    if (trigger.resolve === undefined) {
      return {
        instruction: trigger.instruction,
        messageKey: trigger.messageKey,
        values: undefined,
      };
    }
    const result = trigger.resolve(event);
    if (result === undefined) {
      return { instruction: undefined, messageKey: trigger.messageKey, values: undefined };
    }
    // Validate resolver output before it can reach either presentation.
    // oxlint-disable-next-line one-var
    const resolved = resolvedAlertSchema.parse(result);
    if (
      resolved.messageKey !== trigger.messageKey &&
      !trigger.messageKeys.includes(resolved.messageKey)
    ) {
      throw new Error("Resolved message key was not declared");
    }
    return {
      instruction: resolved.instruction,
      messageKey: resolved.messageKey,
      values: resolved.values,
    };
  },
  entryAvailable = (
    entry: ReturnType<typeof timeline.create>["entries"][number],
    session: ReturnType<typeof create>,
  ) =>
    (entry.requiresPlayer !== true || session.playerName !== undefined) &&
    (entry.roles === undefined ||
      (session.role !== undefined && entry.roles.includes(session.role))),
  // Cast triggers may consume an armed flag, so evaluate them in declaration order.
  // oxlint-disable-next-line max-statements
  applyCast = (session: ReturnType<typeof create>, cast: CastEvent): ReturnType<typeof create> => {
    const abilityId = cast.abilityId.toUpperCase(),
      immutableCast = Object.freeze(cast),
      flags = new Set(session.flags),
      pending: Alert[] = [];
    for (const trigger of session.encounter.triggers) {
      if (
        (trigger.abilityId !== undefined && trigger.abilityId !== abilityId) ||
        (trigger.requiresFlag !== undefined && !flags.has(trigger.requiresFlag)) ||
        (trigger.condition !== undefined &&
          !z.boolean().parse(trigger.condition(immutableCast, session.context)))
      ) {
        // Nonmatching triggers leave the flag armed.
        // oxlint-disable-next-line no-continue
        continue;
      }
      const dueMs = session.elapsedMs + trigger.delayMs;
      if (!Number.isSafeInteger(dueMs)) {
        throw new RangeError("Alert time is outside the safe integer range");
      }
      // Resolve only after the delivery time has been validated.
      // oxlint-disable-next-line one-var
      const resolved = resolveTrigger(trigger, immutableCast),
        alert = createAlert(dueMs, resolved.instruction, resolved.messageKey, trigger);
      if (resolved.values !== undefined) {
        alert.values = resolved.values;
      }
      pending.push(alert);
      if (trigger.consumeFlag === true && trigger.requiresFlag !== undefined) {
        flags.delete(trigger.requiresFlag);
      }
    }
    // Construct the next session after all matching triggers have passed validation.
    // oxlint-disable-next-line one-var
    const updated = { ...session, flags, pending: [...session.pending, ...pending] };
    if (
      session.timeline.originMs === undefined &&
      session.encounter.syncAbilityId !== undefined &&
      abilityId === session.encounter.syncAbilityId
    ) {
      return {
        ...updated,
        timeline: timeline.synchronize(
          session.timeline,
          session.encounter.syncOffsetMs,
          session.elapsedMs,
        ),
      };
    }
    return matchResync(updated, abilityId, session.encounter.resyncs);
  },
  applyAbility = (
    session: ReturnType<typeof create>,
    ability: AbilityEvent,
  ): ReturnType<typeof create> => {
    // Only the first target represents the shared action for synchronization.
    if (ability.targetIndex !== 0) {
      return session;
    }
    if (
      session.encounter.abilityCondition !== undefined &&
      !z
        .boolean()
        .parse(session.encounter.abilityCondition(Object.freeze(ability), session.context))
    ) {
      return session;
    }
    const abilityId = ability.abilityId.toUpperCase();
    if (
      session.timeline.originMs === undefined &&
      abilityId === session.encounter.syncAbilityExecutionId
    ) {
      return {
        ...session,
        timeline: timeline.synchronize(
          session.timeline,
          session.encounter.syncOffsetMs,
          session.elapsedMs,
        ),
      };
    }
    return matchResync(session, abilityId, session.encounter.abilityResyncs);
  },
  applyHeadMarker = (
    session: ReturnType<typeof create>,
    marker: HeadMarkerEvent,
  ): ReturnType<typeof create> => {
    const pending = session.encounter.headMarkers
      .filter(
        (trigger) =>
          trigger.markerId === marker.markerId.toUpperCase() &&
          (trigger.target === "any" ||
            (session.playerId !== undefined && marker.targetId.toUpperCase() === session.playerId)),
      )
      // Validate delivery before choosing identity-specific wording.
      // oxlint-disable-next-line max-statements
      .map((trigger) => {
        const dueMs = session.elapsedMs + trigger.delayMs;
        if (!Number.isSafeInteger(dueMs)) {
          throw new RangeError("Alert time is outside the safe integer range");
        }
        // Select self wording only with known identity, e.g. a stack marker on the local actor ID.
        // oxlint-disable-next-line one-var
        const self =
            session.playerId !== undefined && marker.targetId.toUpperCase() === session.playerId,
          cue = { ...trigger };
        if (self) {
          cue.messageKey = trigger.selfMessageKey ?? trigger.messageKey;
          cue.severity = trigger.selfSeverity ?? trigger.severity;
        }
        // Keep name values local to the alert; no game identity is persisted in catalogs.
        // oxlint-disable-next-line one-var
        const alert = createAlert(dueMs, undefined, cue.messageKey, cue);
        if (trigger.target === "any") {
          alert.values = { target: marker.target || marker.targetId };
        }
        return alert;
      });
    return { ...session, pending: [...session.pending, ...pending] };
  },
  rearmTimeline = (session: ReturnType<typeof create>, targetMs: number) => {
    const rearmed = new Set(
      session.encounter.timelineTriggers.flatMap((trigger, triggerIndex) =>
        session.timeline.entries.flatMap((entry, entryIndex) => {
          if (entry.id === trigger.entryId && entry.offsetMs - trigger.beforeMs >= targetMs) {
            return [`${triggerIndex}:${entryIndex}`];
          }
          return [];
        }),
      ),
    );
    return session.timelineFired.filter((key) => !rearmed.has(key));
  },
  resolveChat = (
    trigger: z.output<typeof chatTriggerSchema>,
    session: ReturnType<typeof create>,
    log: GameLogEvent,
  ) => {
    if (trigger.resolve === undefined) {
      return { matched: true as const, values: undefined };
    }
    const player = Object.freeze({
        job: session.job,
        name: session.playerName,
        partyIds: session.partyIds,
        playerId: session.playerId,
      }),
      result = trigger.resolve(session.context, Object.freeze(log), player);
    if (result === undefined) {
      return { matched: false as const, values: undefined };
    }
    return { matched: true as const, values: valuesSchema.parse(result) };
  },
  // Validate and schedule matching triggers without mutating the previous session.
  // oxlint-disable-next-line max-statements
  scheduleChat = (
    session: ReturnType<typeof create>,
    matches: (entry: z.output<typeof chatTriggerSchema>) => boolean,
    log: GameLogEvent,
  ) => {
    const suppression = new Map(session.suppression),
      counters = new Map(session.counters),
      pending: ReturnType<typeof create>["pending"] = [];
    for (const trigger of session.encounter.chatTriggers.filter(matches)) {
      const key = trigger.suppressionKey ?? trigger.messageKey,
        previous = suppression.get(key);
      if (
        trigger.suppressMs === undefined ||
        previous === undefined ||
        session.elapsedMs - previous >= trigger.suppressMs
      ) {
        const resolved = resolveChat(trigger, session, log);
        if (!resolved.matched) {
          // A resolver may deliberately decline an event.
          // oxlint-disable-next-line no-continue
          continue;
        }
        // Calculate only after the resolver accepts the event.
        // oxlint-disable-next-line one-var
        const dueMs = session.elapsedMs + trigger.delayMs;
        if (!Number.isSafeInteger(dueMs)) {
          throw new RangeError("Alert time is outside the safe integer range");
        }
        if (trigger.suppressMs !== undefined) {
          suppression.set(key, session.elapsedMs);
        }
        // Construct the alert after validating its due time.
        // oxlint-disable-next-line one-var
        const alert = createAlert(dueMs, undefined, trigger.messageKey, trigger);
        if (trigger.counterKey !== undefined) {
          // Each matching event increments its named counter once.
          const count = (counters.get(trigger.counterKey) ?? 0) + 1;
          if (!Number.isSafeInteger(count)) {
            throw new RangeError("Trigger count is outside the safe integer range");
          }
          counters.set(trigger.counterKey, count);
          pending.push({ ...alert, values: { count } });
        } else if (resolved.values !== undefined) {
          pending.push({ ...alert, values: resolved.values });
        } else {
          pending.push(alert);
        }
      }
    }
    return { counters, pending, suppression };
  },
  // One chat event can select one anchor, while independently scheduling chat triggers.
  // oxlint-disable-next-line max-statements
  applyGameLog = (
    session: ReturnType<typeof create>,
    log: GameLogEvent,
  ): ReturnType<typeof create> => {
    const matches = (entry: {
        code: string;
        mode: "exact" | "prefix" | "suffix";
        text: string;
      }) => {
        if (entry.code !== log.code.toUpperCase()) {
          return false;
        }
        if (entry.mode === "suffix") {
          return log.text.endsWith(entry.text);
        }
        if (entry.mode === "prefix") {
          return log.text.startsWith(entry.text);
        }
        return entry.text === log.text;
      },
      origin = session.timeline.originMs,
      [sync, secondSync] = session.encounter.chatSync.filter((anchor) => {
        if (!matches(anchor)) {
          return false;
        }
        if (anchor.windowAfterMs === undefined || origin === undefined) {
          return true;
        }
        const difference = anchor.offsetMs - session.elapsedMs + origin;
        if (!Number.isSafeInteger(difference)) {
          throw new RangeError("Synchronization time is outside the safe integer range");
        }
        // The opening emote only re-synchronizes at or just after zero.
        return difference <= 0 && difference >= -anchor.windowAfterMs;
      }),
      [reset, secondReset] = session.encounter.chatResets.filter(matches),
      matchingResyncs = session.encounter.chatResyncs.filter((anchor) => {
        if (!matches(anchor) || origin === undefined) {
          return false;
        }
        const difference = anchor.offsetMs - session.elapsedMs + origin;
        if (!Number.isSafeInteger(difference)) {
          throw new RangeError("Synchronization time is outside the safe integer range");
        }
        return Math.abs(difference) <= anchor.windowMs;
      }),
      [resync, secondResync] = matchingResyncs,
      matchingJumps = session.encounter.chatJumps.filter((anchor) => {
        if (!matches(anchor) || origin === undefined) {
          return false;
        }
        const difference = anchor.offsetMs - session.elapsedMs + origin;
        if (!Number.isSafeInteger(difference)) {
          throw new RangeError("Synchronization time is outside the safe integer range");
        }
        return difference <= anchor.windowBeforeMs && difference >= -anchor.windowAfterMs;
      }),
      [jump, secondJump] = matchingJumps,
      scheduled = scheduleChat(session, matches, log),
      matchingWatches = session.encounter.proximityWatches.filter(matches);
    let nextTimeline = session.timeline,
      { timelineFired } = session;
    if (
      secondSync !== undefined ||
      secondReset !== undefined ||
      secondResync !== undefined ||
      secondJump !== undefined ||
      matchingWatches.length > sequenceIncrement ||
      (sync !== undefined && (resync !== undefined || jump !== undefined || reset !== undefined)) ||
      (resync !== undefined && (jump !== undefined || reset !== undefined)) ||
      (jump !== undefined && reset !== undefined)
    ) {
      throw new Error("Ambiguous game log synchronization");
    }
    if (sync !== undefined) {
      nextTimeline = timeline.synchronize(session.timeline, sync.offsetMs, session.elapsedMs);
    }
    if (resync !== undefined) {
      nextTimeline = timeline.synchronize(session.timeline, resync.offsetMs, session.elapsedMs);
    }
    if (jump !== undefined) {
      nextTimeline = timeline.synchronize(session.timeline, jump.targetMs, session.elapsedMs);
      timelineFired = rearmTimeline(session, jump.targetMs);
    }
    if (reset !== undefined) {
      return {
        ...session,
        cleared: true,
        counters: new Map(),
        deferred: [],
        flags: new Set(),
        pending: [],
        proximityWatch: undefined,
        suppression: new Map(),
        timeline: timeline.reset(session.timeline),
        timelineFired: [],
      };
    }
    // Resolve the one matching watch after checking for ambiguous rules.
    // oxlint-disable-next-line one-var
    const [watch] = matchingWatches;
    // oxlint-disable-next-line one-var
    let { proximityWatch } = session;
    if (watch !== undefined && session.sequence !== undefined) {
      const expiresMs = session.elapsedMs + watch.timeoutMs,
        watchId = session.sequence + sequenceIncrement;
      if (!Number.isSafeInteger(expiresMs) || !Number.isSafeInteger(watchId)) {
        throw new RangeError("Proximity watch expiration is outside the safe integer range");
      }
      // The chosen log language determines the game-world target name.
      let targetName = watch.targetNames.en;
      if (session.context.logLanguage === "ko") {
        targetName = watch.targetNames.ko;
      }
      proximityWatch = {
        distance: watch.distance,
        expiresMs,
        messageKey: watch.messageKey,
        startedMs: session.elapsedMs,
        targetName,
        watchId,
      };
    }
    return {
      ...session,
      counters: scheduled.counters,
      flags: new Set([
        ...session.flags,
        ...session.encounter.chatActions.filter(matches).map((action) => action.setFlag),
      ]),
      pending: [...session.pending, ...scheduled.pending],
      proximityWatch,
      suppression: scheduled.suppression,
      timeline: nextTimeline,
      timelineFired,
    };
  },
  updateZone = (session: ReturnType<typeof create>, value: string): ReturnType<typeof create> => {
    const zoneId = zoneIdentifier.parse(value);
    if (zoneId === session.zoneId) {
      return session;
    }
    return {
      ...session,
      cleared: true,
      counters: new Map(),
      deferred: [],
      flags: new Set(),
      job: undefined,
      partyIds: undefined,
      pending: [],
      playerId: undefined,
      playerName: undefined,
      proximityWatch: undefined,
      role: undefined,
      suppression: new Map(),
      timeline: timeline.reset(session.timeline),
      timelineFired: [],
      zoneId,
    };
  },
  // Each supported input kind has different session effects.
  // oxlint-disable-next-line max-statements
  applyLog = (
    session: ReturnType<typeof create>,
    parsed: ReturnType<typeof parseLine>,
  ): ReturnType<typeof create> => {
    if (parsed.kind === "invalid") {
      throw new Error("Invalid supported ACT log line");
    }
    if (parsed.kind === "event" && parsed.event.kind === "zone") {
      return {
        ...updateZone(session, parsed.event.zoneId),
        cleared: true,
        initialZonePending: false,
        job: undefined,
        partyIds: undefined,
        playerId: undefined,
        playerName: undefined,
        proximityWatch: undefined,
        role: undefined,
      };
    }
    if (parsed.kind === "event" && parsed.event.kind === "player") {
      const rawId = parsed.event.playerId.toUpperCase(),
        missingPlayer = /^0+$/.test(rawId) || /^0*E0000000$/.test(rawId);
      let playerId: string | undefined = rawId,
        playerName = parsed.event.name || undefined;
      if (missingPlayer) {
        playerId = undefined;
        playerName = undefined;
      }
      if (missingPlayer || (session.playerId !== undefined && session.playerId !== playerId)) {
        return {
          ...session,
          cleared: true,
          counters: new Map(),
          deferred: [],
          flags: new Set(),
          job: undefined,
          partyIds: undefined,
          pending: [],
          playerId,
          playerName,
          proximityWatch: undefined,
          role: undefined,
          suppression: new Map(),
          timeline: timeline.reset(session.timeline),
          timelineFired: [],
        };
      }
      if (session.playerId !== playerId) {
        return {
          ...session,
          job: undefined,
          playerId,
          playerName,
          proximityWatch: undefined,
          role: undefined,
        };
      }
      return { ...session, playerName };
    }
    if (parsed.kind === "event" && parsed.event.kind === "playerStats") {
      return { ...session, job: parsed.event.job, role: jobRole(parsed.event.job) };
    }
    if (parsed.kind === "event" && parsed.event.kind === "party" && session.zoneId !== undefined) {
      return { ...session, partyIds: Object.freeze(parsed.event.members) };
    }
    if (
      parsed.kind === "event" &&
      parsed.event.kind === "gameLog" &&
      session.zoneId === session.encounter.zoneId
    ) {
      return applyGameLog(session, parsed.event);
    }
    if (
      parsed.kind === "event" &&
      parsed.event.kind === "headMarker" &&
      session.zoneId === session.encounter.zoneId
    ) {
      return applyHeadMarker(session, parsed.event);
    }
    if (
      parsed.kind === "event" &&
      parsed.event.kind === "cast" &&
      session.zoneId === session.encounter.zoneId
    ) {
      return applyCast(session, parsed.event);
    }
    if (
      parsed.kind === "event" &&
      parsed.event.kind === "ability" &&
      session.zoneId === session.encounter.zoneId
    ) {
      return applyAbility(session, parsed.event);
    }
    return session;
  },
  // A timeline update must process each matching occurrence and preserve fired identities.
  // oxlint-disable-next-line max-statements
  deliver = (
    session: ReturnType<typeof create>,
    previous: ReturnType<typeof create>,
  ): ReturnType<typeof create> => {
    const due = session.pending.filter((alert) => alert.dueMs <= session.elapsedMs),
      pending = session.pending.filter((alert) => alert.dueMs > session.elapsedMs),
      deferred = [...session.deferred],
      fired = new Set(session.timelineFired),
      origin = session.timeline.originMs;
    if (origin !== undefined) {
      for (const [triggerIndex, trigger] of session.encounter.timelineTriggers.entries()) {
        for (const [entryIndex, entry] of session.timeline.entries.entries()) {
          if (entry.id === trigger.entryId && entryAvailable(entry, session)) {
            const key = `${triggerIndex}:${entryIndex}`,
              dueMs = origin + entry.offsetMs - trigger.beforeMs,
              originChanged = origin !== previous.timeline.originMs;
            if (!Number.isSafeInteger(dueMs)) {
              throw new RangeError("Timeline alert time is outside the safe integer range");
            }
            if (!fired.has(key) && dueMs <= session.elapsedMs) {
              fired.add(key);
              if (
                (!originChanged && dueMs > previous.elapsedMs) ||
                (originChanged && dueMs === session.elapsedMs)
              ) {
                let scheduledMs = dueMs;
                if (trigger.delayMs !== undefined) {
                  scheduledMs = session.elapsedMs + trigger.delayMs;
                }
                if (!Number.isSafeInteger(scheduledMs)) {
                  throw new RangeError("Alert time is outside the safe integer range");
                }
                // Build the alert after validating its scheduled time.
                // oxlint-disable-next-line one-var
                let alert = createAlert(scheduledMs, undefined, trigger.messageKey, trigger);
                if (entry.requiresPlayer === true && session.playerName !== undefined) {
                  alert = { ...alert, values: { player: session.playerName } };
                }
                if (trigger.waitMs !== undefined && trigger.elapsedValueKey !== undefined) {
                  deferred.push({
                    alert,
                    elapsedValueKey: trigger.elapsedValueKey,
                    waitMs: trigger.waitMs,
                  });
                } else if (scheduledMs <= session.elapsedMs) {
                  due.push(alert);
                } else {
                  pending.push(alert);
                }
              }
            }
          }
        }
      }
    }
    // Measure the wait from the clock value at which its delayed work starts.
    // oxlint-disable-next-line one-var
    const remaining: typeof deferred = [];
    for (const item of deferred) {
      if (item.startedMs === undefined && item.alert.dueMs <= session.elapsedMs) {
        remaining.push({ ...item, startedMs: session.elapsedMs });
      } else if (
        item.startedMs !== undefined &&
        session.elapsedMs - item.startedMs >= item.waitMs
      ) {
        const alert = createAlert(
          session.elapsedMs,
          item.alert.instruction,
          item.alert.messageKey,
          item.alert,
        );
        due.push({
          ...alert,
          values: {
            ...item.alert.values,
            [item.elapsedValueKey]: session.elapsedMs - item.startedMs,
          },
        });
      } else {
        remaining.push(item);
      }
    }
    // The filtered array is new, so sorting does not change the prior session.
    due.sort((left, right) => left.dueMs - right.dueMs);
    return {
      ...session,
      alerts: due,
      deferred: remaining,
      pending,
      timelineFired: [...fired],
    };
  },
  // Input kinds have distinct reset and delivery semantics.
  // oxlint-disable-next-line max-statements
  advance = (
    session: ReturnType<typeof create>,
    event: PreparedInput,
  ): ReturnType<typeof create> => {
    const current = {
      ...session,
      alerts: [],
      cleared: false,
      elapsedMs: event.elapsedMs,
      sequence: event.sequence,
    };
    if (
      event.elapsedMs < session.elapsedMs ||
      (session.sequence !== undefined && event.sequence <= session.sequence)
    ) {
      throw new RangeError("Session input is out of order");
    }
    if (
      current.proximityWatch !== undefined &&
      event.elapsedMs > current.proximityWatch.expiresMs
    ) {
      current.proximityWatch = undefined;
    }
    if (event.kind === "sourceLost") {
      return {
        ...current,
        cleared: true,
        counters: new Map(),
        deferred: [],
        flags: new Set(),
        initialZonePending: false,
        job: undefined,
        partyIds: undefined,
        pending: [],
        playerId: undefined,
        playerName: undefined,
        proximityWatch: undefined,
        role: undefined,
        suppression: new Map(),
        timeline: timeline.reset(session.timeline),
        timelineFired: [],
        zoneId: undefined,
      };
    }
    if (event.kind === "reset") {
      return {
        ...current,
        cleared: true,
        counters: new Map(),
        deferred: [],
        flags: new Set(),
        pending: [],
        proximityWatch: undefined,
        suppression: new Map(),
        timeline: timeline.reset(session.timeline),
        timelineFired: [],
      };
    }
    if (event.kind === "log") {
      return applyLog(current, event.parsed);
    }
    if (event.kind === "zoneSnapshot") {
      if (!current.initialZonePending) {
        return current;
      }
      return { ...updateZone(current, event.zoneId), initialZonePending: false };
    }
    if (event.kind === "proximity") {
      const watch = current.proximityWatch;
      if (
        watch === undefined ||
        watch.watchId !== event.watchId ||
        event.distance >= watch.distance
      ) {
        return current;
      }
      // Construct the alert only after matching the active watch.
      // oxlint-disable-next-line one-var
      const alert = createAlert(current.elapsedMs, undefined, watch.messageKey, {
        severity: "info",
      });
      return { ...current, pending: [...current.pending, alert], proximityWatch: undefined };
    }
    return current;
  },
  // Apply one received record atomically; ordered replay uses this identical source-clock boundary.
  // oxlint-disable-next-line max-statements
  updateStructured = (
    current: ReturnType<typeof create>,
    previous: ReturnType<typeof create>,
    event: PreparedInput,
  ): ReturnType<typeof create> => {
    /* oxlint-disable one-var -- Validate each scheduling stage before constructing its dependent state. */
    const { structured } = previous;
    if (structured === undefined) {
      return current;
    }
    const playerReset =
        event.kind === "log" &&
        event.parsed.kind === "event" &&
        event.parsed.event.kind === "player" &&
        current.cleared,
      reset =
        event.kind === "reset" ||
        event.kind === "sourceLost" ||
        current.zoneId !== previous.zoneId ||
        playerReset;
    const signals = [];
    if (
      !reset &&
      event.kind === "log" &&
      event.parsed.kind === "event" &&
      current.zoneId === current.encounter.zoneId
    ) {
      const observation = timelineInput.observation(event.parsed.event);
      if (observation !== undefined) {
        signals.push(observation);
      }
    }
    const frame = timelineRuntime.step(
      structured.frame,
      // oxlint-disable-next-line no-ternary -- Reset must not carry observation fields into its strict protocol variant.
      reset
        ? { atMs: current.elapsedMs, kind: "reset" }
        : { atMs: current.elapsedMs, kind: "advance", signals },
    );
    if (frame.diagnostics.some((item) => item.kind === "ambiguous" || item.kind === "violation")) {
      throw new Error("Ambiguous or invalid structured timeline execution");
    }
    const closed = new Map(frame.cancelledScopes.map((owner) => [owner.id, owner.atMs])),
      active = new Set(frame.scopes.map((owner) => owner.id)),
      retain = (alert: Alert) => {
        if (alert.timelineOwner === undefined) {
          return true;
        }
        if (frame.cleared) {
          return active.has(alert.timelineOwner.scopeId);
        }
        return alert.dueMs < (closed.get(alert.timelineOwner.scopeId) ?? Number.POSITIVE_INFINITY);
      },
      pending = current.pending.filter(retain);
    for (const cue of frame.cues) {
      if (cue.bindingId !== undefined) {
        const trigger = current.encounter.timelineTriggers[Number(cue.bindingId)];
        if (trigger === undefined) {
          throw new Error("Unknown structured timeline binding");
        }
        const dueMs = cue.atMs + (trigger.delayMs ?? 0);
        if (!Number.isSafeInteger(dueMs)) {
          throw new RangeError("Structured alert time is outside the safe integer range");
        }
        const alert = {
          ...createAlert(dueMs, undefined, trigger.messageKey, trigger),
          timelineOwner: { occurrenceId: cue.occurrenceId, scopeId: cue.scopeId },
        };
        if (retain(alert)) {
          pending.push(alert);
        }
      }
    }
    return {
      ...current,
      cleared: current.cleared || frame.cleared,
      pending,
      structured: { ...structured, frame },
    };
    /* oxlint-enable one-var */
  },
  step = (previous: ReturnType<typeof create>, input: unknown): ReturnType<typeof create> => {
    const parsed = inputSchema.parse(input),
      event: PreparedInput =
        // oxlint-disable-next-line no-ternary -- Parse logs once at the boundary and retain the discriminated input type.
        parsed.kind === "log" ? { ...parsed, parsed: parseLine(parsed.line) } : parsed;
    return deliver(updateStructured(advance(previous, event), previous, event), previous);
  },
  upcoming = (
    session: ReturnType<typeof create>,
    limit = Number.MAX_SAFE_INTEGER,
  ): (ReturnType<typeof timeline.upcoming>[number] & {
    values?: Record<string, string> | undefined;
  })[] => {
    if (session.structured !== undefined) {
      return timelineRuntime.upcoming(session.structured.frame, limit).map((row) => {
        if (row.active) {
          return {
            active: true,
            id: row.eventId,
            progress: row.progress,
            remainingMs: row.remainingMs,
          };
        }
        return { id: row.eventId, remainingMs: row.remainingMs };
      });
    }
    return (
      timeline
        .upcoming(
          {
            ...session.timeline,
            entries: session.timeline.entries.filter((entry) => entryAvailable(entry, session)),
          },
          session.elapsedMs,
          limit,
        )
        // Keep timeline query results immutable while adding player-specific values.
        // oxlint-disable-next-line oxc/no-map-spread
        .map((entry) => {
          if (entry.requiresPlayer === true && session.playerName !== undefined) {
            return { ...entry, values: { player: session.playerName } };
          }
          return entry;
        })
    );
  },
  setContext = (session: ReturnType<typeof create>, context: unknown) => ({
    ...session,
    context: createContext(context),
  }),
  session = { create, setContext, step, upcoming };

export default session;
