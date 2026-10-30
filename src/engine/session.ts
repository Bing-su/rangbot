import { z } from "zod";

import instructionSchema from "./instruction";
import parseLine from "./parsed-log";
import timeline from "./timeline";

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

const identifier = z
    .string()
    .regex(/^[0-9a-f]+$/i)
    .transform((value) => value.toUpperCase()),
  milliseconds = z.number().int().nonnegative(),
  resolvedAlertSchema = z.strictObject({
    instruction: instructionSchema.optional(),
    messageKey: z.string().nonempty(),
  }),
  triggerSchema = z
    .strictObject({
      abilityId: identifier,
      condition: z
        .custom<(event: CastEvent) => boolean>((value) => typeof value === "function")
        .optional(),
      delayMs: milliseconds,
      instruction: instructionSchema.optional(),
      messageKey: z.string().nonempty(),
      messageKeys: z.array(z.string().nonempty()).default([]),
      resolve: z
        .custom<(event: CastEvent) => unknown>((value) => typeof value === "function")
        .optional(),
    })
    .refine((trigger) => trigger.resolve === undefined || trigger.instruction === undefined, {
      message: "A trigger must use either a fixed instruction or a resolver",
    }),
  resyncSchema = z.strictObject({
    abilityId: identifier,
    offsetMs: milliseconds,
    windowMs: milliseconds,
  }),
  headMarkerSchema = z.strictObject({
    delayMs: milliseconds,
    markerId: identifier,
    messageKey: z.string().nonempty(),
    target: z.enum(["self", "any"]),
  }),
  chatMatch = { code: identifier, text: z.string().nonempty() },
  chatSyncSchema = z.strictObject({ ...chatMatch, offsetMs: milliseconds }),
  chatTriggerSchema = z.strictObject({
    ...chatMatch,
    delayMs: milliseconds,
    messageKey: z.string().nonempty(),
  }),
  encounterSchema = z.strictObject({
    chatSync: z.array(chatSyncSchema).default([]),
    chatTriggers: z.array(chatTriggerSchema).default([]),
    entries: z.unknown(),
    headMarkers: z.array(headMarkerSchema).default([]),
    resyncs: z.array(resyncSchema).default([]),
    syncAbilityId: identifier.optional(),
    // No cast anchor implies no synchronization offset.
    // oxlint-disable-next-line no-magic-numbers
    syncOffsetMs: milliseconds.default(0),
    triggers: z.array(triggerSchema).default([]),
    zoneId: identifier,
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
      kind: z.literal("sourceLost"),
      sequence: milliseconds,
    }),
    z.strictObject({ elapsedMs: milliseconds, kind: z.literal("tick"), sequence: milliseconds }),
    z.strictObject({ elapsedMs: milliseconds, kind: z.literal("reset"), sequence: milliseconds }),
  ]),
  create = (input: unknown) => {
    const encounter = encounterSchema.parse(input);
    return {
      alerts: [] as {
        dueMs: number;
        instruction: z.infer<typeof instructionSchema> | undefined;
        messageKey: string;
      }[],
      elapsedMs: 0,
      encounter,
      pending: [] as {
        dueMs: number;
        instruction: z.infer<typeof instructionSchema> | undefined;
        messageKey: string;
      }[],
      playerId: undefined as string | undefined,
      sequence: undefined as number | undefined,
      timeline: timeline.create(encounter.entries),
      zoneId: undefined as string | undefined,
    };
  },
  matchResync = (session: ReturnType<typeof create>, abilityId: string, origin: number) => {
    const matches = session.encounter.resyncs.filter((anchor) => {
        if (anchor.abilityId !== abilityId) {
          return false;
        }
        const difference = anchor.offsetMs - session.elapsedMs + origin;
        if (!Number.isSafeInteger(difference)) {
          throw new RangeError("Synchronization time is outside the safe integer range");
        }
        return Math.abs(difference) <= anchor.windowMs;
      }),
      [anchor, second] = matches;
    if (second !== undefined) {
      throw new Error("Ambiguous timeline synchronization");
    }
    if (anchor !== undefined) {
      return timeline.synchronize(session.timeline, anchor.offsetMs, session.elapsedMs);
    }
    return session.timeline;
  },
  resynchronize = (session: ReturnType<typeof create>, abilityId: string) => {
    const origin = session.timeline.originMs;
    if (origin === undefined) {
      return session.timeline;
    }
    return matchResync(session, abilityId, origin);
  },
  resolveTrigger = (trigger: z.output<typeof triggerSchema>, event: CastEvent) => {
    if (trigger.resolve === undefined) {
      return { instruction: trigger.instruction, messageKey: trigger.messageKey };
    }
    const result = trigger.resolve(event);
    if (result === undefined) {
      return { instruction: undefined, messageKey: trigger.messageKey };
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
    return { instruction: resolved.instruction, messageKey: resolved.messageKey };
  },
  applyCast = (session: ReturnType<typeof create>, cast: CastEvent): ReturnType<typeof create> => {
    const abilityId = cast.abilityId.toUpperCase(),
      immutableCast = Object.freeze(cast),
      pending = session.encounter.triggers
        .filter(
          (trigger) =>
            trigger.abilityId === abilityId &&
            (trigger.condition === undefined ||
              z.boolean().parse(trigger.condition(immutableCast))),
        )
        .map((trigger) => {
          const dueMs = session.elapsedMs + trigger.delayMs;
          if (!Number.isSafeInteger(dueMs)) {
            throw new RangeError("Alert time is outside the safe integer range");
          }
          // Resolve only after the delivery time has been validated.
          // oxlint-disable-next-line one-var
          const { instruction, messageKey } = resolveTrigger(trigger, immutableCast);
          return { dueMs, instruction, messageKey };
        }),
      updated = { ...session, pending: [...session.pending, ...pending] };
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
    return { ...updated, timeline: resynchronize(session, abilityId) };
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
      .map((trigger) => {
        const dueMs = session.elapsedMs + trigger.delayMs;
        if (!Number.isSafeInteger(dueMs)) {
          throw new RangeError("Alert time is outside the safe integer range");
        }
        return { dueMs, instruction: undefined, messageKey: trigger.messageKey };
      });
    return { ...session, pending: [...session.pending, ...pending] };
  },
  applyGameLog = (
    session: ReturnType<typeof create>,
    log: GameLogEvent,
  ): ReturnType<typeof create> => {
    const matches = (entry: { code: string; text: string }) =>
        entry.code === log.code.toUpperCase() && entry.text === log.text,
      [sync, secondSync] = session.encounter.chatSync.filter(matches),
      pending = session.encounter.chatTriggers.filter(matches).map((trigger) => {
        const dueMs = session.elapsedMs + trigger.delayMs;
        if (!Number.isSafeInteger(dueMs)) {
          throw new RangeError("Alert time is outside the safe integer range");
        }
        return { dueMs, instruction: undefined, messageKey: trigger.messageKey };
      });
    let nextTimeline = session.timeline;
    if (secondSync !== undefined) {
      throw new Error("Ambiguous game log synchronization");
    }
    if (sync !== undefined) {
      nextTimeline = timeline.synchronize(session.timeline, sync.offsetMs, session.elapsedMs);
    }
    return { ...session, pending: [...session.pending, ...pending], timeline: nextTimeline };
  },
  // Each supported input kind has different session effects.
  // oxlint-disable-next-line max-statements
  applyLog = (session: ReturnType<typeof create>, line: string): ReturnType<typeof create> => {
    const parsed = parseLine(line);
    if (parsed.kind === "invalid") {
      throw new Error("Invalid supported ACT log line");
    }
    if (parsed.kind === "event" && parsed.event.kind === "zone") {
      const zoneId = parsed.event.zoneId.toUpperCase();
      if (zoneId !== session.zoneId) {
        return {
          ...session,
          pending: [],
          playerId: undefined,
          timeline: timeline.reset(session.timeline),
          zoneId,
        };
      }
    }
    if (parsed.kind === "event" && parsed.event.kind === "player") {
      return { ...session, playerId: parsed.event.playerId.toUpperCase() };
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
    return session;
  },
  deliver = (session: ReturnType<typeof create>): ReturnType<typeof create> => {
    const due = session.pending.filter((alert) => alert.dueMs <= session.elapsedMs);
    // The filtered array is new, so sorting does not change the prior session.
    due.sort((left, right) => left.dueMs - right.dueMs);
    return {
      ...session,
      alerts: due,
      pending: session.pending.filter((alert) => alert.dueMs > session.elapsedMs),
    };
  },
  step = (session: ReturnType<typeof create>, input: unknown): ReturnType<typeof create> => {
    const event = inputSchema.parse(input),
      current = { ...session, alerts: [], elapsedMs: event.elapsedMs, sequence: event.sequence };
    if (
      event.elapsedMs < session.elapsedMs ||
      (session.sequence !== undefined && event.sequence <= session.sequence)
    ) {
      throw new RangeError("Session input is out of order");
    }
    if (event.kind === "sourceLost") {
      return {
        ...current,
        pending: [],
        playerId: undefined,
        timeline: timeline.reset(session.timeline),
        zoneId: undefined,
      };
    }
    if (event.kind === "reset") {
      return { ...current, pending: [], timeline: timeline.reset(session.timeline) };
    }
    if (event.kind === "log") {
      return deliver(applyLog(current, event.line));
    }
    return deliver(current);
  },
  upcoming = (session: ReturnType<typeof create>, limit: number) =>
    timeline.upcoming(session.timeline, session.elapsedMs, limit),
  session = { create, step, upcoming };

export default session;
