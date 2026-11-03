import type { instructionSchema } from "$src/engine/instruction";
import type { jobRole } from "$src/engine/job-role";
import type { LogEvent } from "$src/engine/log/log-event";
import type { logInput } from "$src/engine/log/log-input";
import type { overlayInput } from "$src/engine/overlay/overlay-input";
import { timeline } from "$src/engine/timeline/timeline";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { world } from "$src/engine/world/world";
import type { z } from "zod";

import { sessionSchemas as schemas } from "./session-schema";

type Input = z.output<typeof schemas.inputSchema>;
type CastPredicate = NonNullable<z.output<typeof schemas.triggerSchema>["guard"]>;
interface Alert {
  display?: boolean | undefined;
  dueMs: number;
  durationMs?: number | undefined;
  instruction: z.infer<typeof instructionSchema> | undefined;
  messageKey: string;
  severity?: z.infer<typeof schemas.severitySchema> | undefined;
  sound?: z.infer<typeof schemas.soundSchema> | undefined;
  speechKey?: string | undefined;
  values?: Record<string, number | string> | undefined;
  timelineOwner?: Readonly<{ scopeId: string; occurrenceId: string }> | undefined;
}
type PendingAlert = Alert & {
  castGuard?: Readonly<{ event: Parameters<CastPredicate>[0]; test: CastPredicate }>;
};
type ContentFailure = Readonly<{
  hook: "castCondition" | "castGuard" | "castResolve" | "chatResolve";
  messageKey: string;
  reason: "exception" | "invalidResult";
}>;

// Keep unsupported legacy execution options explicit until the trigger executor owns their scopes.
const createStructured = (encounter: z.output<typeof schemas.encounterSchema>) => {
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
  createContext = (input: unknown) => {
    const parsed = schemas.contextSchema.parse(input);
    return Object.freeze({ ...parsed, options: Object.freeze(parsed.options) });
  },
  create = (input: unknown, inputContext: unknown = { logLanguage: "unknown" }) => {
    const encounter = schemas.encounterSchema.parse(input),
      structured = createStructured(encounter),
      currentTimeline = timeline.create(structured === undefined ? encounter.entries : []);
    for (const trigger of encounter.timelineTriggers.filter(() => structured === undefined)) {
      const entries = currentTimeline.entries.filter((entry) => entry.id === trigger.entryId);
      if (entries.length === 0 || entries.some((entry) => entry.offsetMs < trigger.beforeMs)) {
        throw new Error("Timeline trigger references an invalid entry or lead time");
      }
    }
    return {
      alerts: [] as Alert[],
      cleared: false,
      contentFailures: [] as ContentFailure[],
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
      inputKind: undefined as Input["kind"] | undefined,
      job: undefined as number | undefined,
      logEvent: undefined as Readonly<LogEvent> | undefined,
      message: undefined as ReturnType<typeof overlayInput.read>,
      pending: [] as PendingAlert[],
      playerId: undefined as string | undefined,
      playerInvalidated: false,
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
      // Expose only this frame's source evidence; later ticks/loss/reset must not replay a stale record.
      record: undefined as ReturnType<typeof logInput.read>["record"],
      role: undefined as ReturnType<typeof jobRole>,
      sequence: undefined as number | undefined,
      structured,
      suppression: new Map<string, number>(),
      timeline: currentTimeline,
      timelineFired: [] as string[],
      world: world.empty,
      zoneChanged: false,
      zoneId: undefined as string | undefined,
    };
  },
  createAlert = (
    dueMs: number,
    messageKey: string,
    {
      display,
      durationMs,
      severity,
      sound,
      speechKey,
    }: Pick<Alert, "display" | "durationMs" | "severity" | "sound" | "speechKey">,
    instruction?: Alert["instruction"],
  ): Alert => {
    if (typeof durationMs !== "undefined" && !Number.isSafeInteger(dueMs + durationMs)) {
      throw new RangeError("Alert expiration is outside the safe integer range");
    }
    // Preserve the difference between an omitted field and an explicitly hidden alert.
    const alert: Alert = { dueMs, instruction, messageKey };
    Object.assign(
      alert,
      display === false && { display },
      typeof durationMs !== "undefined" && { durationMs },
      typeof severity !== "undefined" && { severity },
      typeof sound !== "undefined" && { sound },
      typeof speechKey !== "undefined" && { speechKey },
    );
    return alert;
  },
  sessionState = { create, createAlert, createContext };

export { sessionState };
