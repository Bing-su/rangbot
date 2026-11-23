import type { iconSchema } from "$src/engine/icon";
import type {
  IssuedPositionRequest,
  PositionOutcome,
  PositionRequest,
} from "$src/engine/input/position-query";
import type { Instruction } from "$src/engine/instruction";
import type { LogEvent } from "$src/engine/log/log-event";
import type { logInput } from "$src/engine/log/log-input";
import type { overlayInput } from "$src/engine/overlay/overlay-input";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { world } from "$src/engine/world/world";
import type { CombatRole } from "$src/resources/ffxiv/jobs";
import { type ContentSettings, resolveContentOptions } from "$src/settings/content-options";
import type { z } from "zod";

import {
  type ContinuationContext,
  type RuleState,
  type SharedState,
  encounterLogRule,
} from "./encounter-log-rule";
import type { SourceChange } from "./session-lifecycle";
import { sessionSchemas as schemas } from "./session-schema";

type Input = z.output<typeof schemas.inputSchema>;
interface Alert {
  icon?: z.infer<typeof iconSchema> | undefined;
  contentId?: string;
  scope?: "territory" | "encounter" | "phase";
  display?: boolean | undefined;
  dueMs: number;
  countdownMs?: number | undefined;
  durationMs?: number | undefined;
  instruction: Instruction | undefined;
  messageKey: string;
  severity?: z.infer<typeof schemas.severitySchema> | undefined;
  sound?: z.infer<typeof schemas.soundSchema> | undefined;
  speechKey?: string | undefined;
  values?: Record<string, number | string> | undefined;
  timelineOwner?: Readonly<{ scopeId: string; occurrenceId: string }> | undefined;
}
type AlertChange =
  | Readonly<{ id: string; kind: "retract" }>
  | Readonly<{
      id: string;
      kind: "upsert";
      operation: "emitted" | "updated" | "restored";
      alert: Alert;
    }>;
type PendingAlert = Alert & {
  outputId?: string | undefined;
  authorOrder?: Readonly<{ sequence: number; order: number }> | undefined;
};
type TimelineWait = {
  alert: PendingAlert & { timelineOwner: NonNullable<Alert["timelineOwner"]> };
  elapsedValueKey: string;
  startedMs?: number | undefined;
  waitMs: number;
};
type LogRuleTask = Readonly<{
  rule: z.output<typeof schemas.encounterSchema>["encounterLogRules"][number];
  event: ContinuationContext["event"];
  capture: SharedState;
  ownerId: string;
  stateKey: string;
  taskKey: string | undefined;
  dueMs: number;
  sequence: number;
  order: number;
  invocation: number;
  watch?: Readonly<{ expiresMs: number; attempt: number; lastQuery?: PositionOutcome }> | undefined;
  query?: Readonly<{ request: PositionRequest; id: string; issuedSequence: number }>;
}>;

type ContentFailure = Readonly<{
  contentId?: string;
  hook: "logRule" | "initialState" | "timelineCondition" | "timelineResolve" | "rootActor";
  messageKey: string;
  reason: "exception" | "invalidResult";
}>;

type Encounter = z.output<typeof schemas.encounterSchema>;

const createAudience = (
    input: Encounter["timelineAudience"],
    document: ReturnType<typeof timelineDocument.read>,
  ) => {
    const audience = new Map(Object.entries(input)),
      events = timelinePlan.definitions(document);
    for (const eventId of audience.keys()) {
      if (!events.some(({ id }) => id === eventId)) {
        throw new Error(`Unknown timeline audience event: ${eventId}`);
      }
    }
    return audience;
  },
  createStructured = (encounter: Encounter) => {
    if (
      encounter.initialState === undefined &&
      encounter.encounterLogRules.some((rule) => rule.updateState !== undefined)
    ) {
      throw new Error("Shared state updates require an initialState factory");
    }
    if (encounter.timeline === undefined) {
      if (
        encounter.timelineTriggers.length > 0 ||
        encounter.encounterLogRules.some(
          (rule) => rule.scope === "phase" || rule.phases !== undefined,
        ) ||
        Object.keys(encounter.timelineAudience).length > 0
      ) {
        throw new Error("Phase rules, timeline cues and timeline audience require KDL");
      }
      return undefined;
    }
    const document = timelineDocument.read(encounter.timeline),
      profile = timelineInput.inspect(document);
    if (profile.diagnostics.length > 0) {
      throw new Error(
        `Unsupported structured timeline inputs: ${JSON.stringify(profile.diagnostics)}`,
      );
    }
    for (const rule of encounter.encounterLogRules) {
      if (rule.phases?.some((phase) => !document.phases.some(({ id }) => id === phase)) === true) {
        throw new Error(`Unknown trigger phase in ${rule.id}`);
      }
    }
    return {
      audience: createAudience(encounter.timelineAudience, document),
      signalKinds: profile.signalKinds,
      chatRules: [
        ...profile.chatRules,
        ...encounter.encounterLogRules.flatMap(({ on, task }) => [
          ...encounterLogRule.chatSubscriptions(on),
          ...(task?.cancelOn === undefined || "triggerId" in task.cancelOn
            ? []
            : encounterLogRule.chatSubscriptions(task.cancelOn.on)),
        ]),
      ],
      frame: timelineRuntime.create(
        document,
        encounter.timelineTriggers.map((trigger, index) => ({
          beforeMs: trigger.beforeMs,
          id: String(index),
          on: { eventId: trigger.entryId, kind: "timelineCue" },
        })),
      ),
      waits: [] as TimelineWait[],
      cueLastAt: undefined as ReadonlyMap<string, number> | undefined,
    };
  },
  createContexts = (
    input: unknown,
    encounter: { id: string; contentSettings?: ContentSettings | undefined },
  ) => {
    const { logLanguage, options } = schemas.contextSchema.parse(input);
    return {
      context: Object.freeze({ logLanguage, options: Object.freeze(options) }),
      triggerContext: Object.freeze({
        logLanguage,
        options: resolveContentOptions(encounter.id, encounter.contentSettings, options),
      }),
    };
  },
  cancellationTriggers = (encounter: Encounter) => {
    const ids = new Set(encounter.encounterLogRules.map((rule) => rule.groupId ?? rule.id));
    const triggers = new Set<string>();
    for (const rule of encounter.encounterLogRules) {
      const cancellation = rule.task?.cancelOn;
      if (cancellation === undefined || !("triggerId" in cancellation)) {
        continue;
      }
      for (const id of [cancellation.triggerId].flat()) {
        if (!ids.has(id)) {
          throw new Error(`Unknown cancellation trigger ${id} in ${rule.id}`);
        }
        triggers.add(id);
      }
    }
    return triggers;
  },
  create = (input: unknown, inputContext: unknown = { logLanguage: "unknown" }) => {
    const encounter = schemas.encounterSchema.parse(input),
      structured = createStructured(encounter);
    return {
      alerts: [] as Alert[],
      alertChanges: [] as AlertChange[],
      outputOwners: new Map<string, { ownerId: string; active: boolean }>(),
      cleared: false,
      contentFailures: [] as ContentFailure[],
      ruleTrace: [] as {
        contentId?: string;
        ruleId: string;
        ownerId: string;
        sequence: number;
        invocation: number;
        atMs: number;
        stage: "query" | "cancel" | "resolve";
        reason: string;
      }[],
      ...createContexts(inputContext, encounter),
      elapsedMs: 0,
      sharedState: Object.freeze({}) as SharedState | undefined,
      mechanicOwner: undefined as string | undefined,
      cancellationTriggers: cancellationTriggers(encounter),
      positionRequests: [] as IssuedPositionRequest[],
      logRuleTasks: [] as LogRuleTask[],
      logRuleState: new Map<
        string,
        { localState: RuleState; suppressUntilMs: number; ownerId: string }
      >(),
      encounter,
      initialZonePending: true,
      rootActorId: undefined as string | undefined,
      defeatedActorId: undefined as string | undefined,
      encounterReset: undefined as "ended" | "replaced" | undefined,
      invocationOffset: 0,
      inputKind: undefined as Input["kind"] | undefined,
      job: undefined as number | undefined,
      logEvent: undefined as Readonly<LogEvent> | undefined,
      messages: Object.freeze([]) as ReturnType<typeof overlayInput.fromLog>,
      pending: [] as PendingAlert[],
      playerId: undefined as string | undefined,
      playerName: undefined as string | undefined,
      // Expose only this frame's source evidence; later ticks/loss/reset must not replay a stale record.
      record: undefined as ReturnType<typeof logInput.read>["record"],
      role: undefined as CombatRole | undefined,
      sequence: undefined as number | undefined,
      sourceChange: undefined as SourceChange | undefined,
      structured,
      world: world.empty,
      positionSequenceFloor: 0,
      zoneId: undefined as string | undefined,
    };
  },
  createAlert = (
    dueMs: number,
    messageKey: string,
    {
      display,
      countdownMs,
      durationMs,
      icon,
      severity,
      sound,
      speechKey,
    }: Pick<
      Alert,
      "display" | "countdownMs" | "durationMs" | "icon" | "severity" | "sound" | "speechKey"
    >,
    instruction?: Alert["instruction"],
  ): Alert => {
    if (typeof durationMs !== "undefined" && !Number.isSafeInteger(dueMs + durationMs)) {
      throw new RangeError("Alert expiration is outside the safe integer range");
    }
    if (countdownMs !== undefined && !Number.isSafeInteger(dueMs + countdownMs)) {
      throw new RangeError("Alert countdown deadline is outside the safe integer range");
    }
    // Preserve the difference between an omitted field and an explicitly hidden alert.
    const alert: Alert = { dueMs, instruction, messageKey };
    Object.assign(
      alert,
      icon !== undefined && { icon },
      display === false && { display },
      countdownMs !== undefined && { countdownMs },
      typeof durationMs !== "undefined" && { durationMs },
      typeof severity !== "undefined" && { severity },
      typeof sound !== "undefined" && { sound },
      typeof speechKey !== "undefined" && { speechKey },
    );
    return alert;
  },
  sessionState = { create, createAlert, createContexts };

export { sessionState };
