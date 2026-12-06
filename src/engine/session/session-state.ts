import type { hostChatRuleSchema } from "$src/engine/chat/chat-rules-schema";
import type { iconSchema } from "$src/engine/icon";
import type {
  IssuedPositionRequest,
  PositionOutcome,
  PositionRequest,
} from "$src/engine/input/position-query";
import type { Instruction } from "$src/engine/instruction";
import type { ActionExecution, ExecutionHistory } from "$src/engine/log/action-execution";
import { hexKey } from "$src/engine/log/hex-field";
import type { LogEvent } from "$src/engine/log/log-event";
import type { logInput } from "$src/engine/log/log-input";
import type { overlayInput } from "$src/engine/overlay/overlay-input";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { world } from "$src/engine/world/world";
import type { CombatRole } from "$src/resources/ffxiv/jobs";
import { type ContentSettings, resolveContentOptions } from "$src/settings/content-options";
import { z } from "zod";

import {
  type ContinuationContext,
  type RuleState,
  type SharedState,
  encounterLogRule,
} from "./encounter-log-rule";
import { mechanicRounds } from "./mechanic-rounds";
import type { SourceChange } from "./session-lifecycle";
import { type SessionContextInput, sessionSchemas as schemas } from "./session-schema";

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
  roundGroup: string | undefined;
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
type ActionObservation = Readonly<
  | { execution: ActionExecution; skipTimelineAbility?: never }
  | { execution?: never; skipTimelineAbility: true }
>;

interface StructuredState {
  signalKinds: ReturnType<typeof timelineInput.inspect>["signalKinds"];
  abilityExecutionFilter: ReturnType<typeof timelineInput.inspect>["abilityExecutionFilter"];
  chatRules: z.output<typeof hostChatRuleSchema>[];
  frame: ReturnType<typeof timelineRuntime.create>;
  waits: TimelineWait[];
  cueLastAt: ReadonlyMap<string, number> | undefined;
}

interface SessionState extends ReturnType<typeof createContexts> {
  alerts: Alert[];
  alertChanges: AlertChange[];
  outputOwners: Map<string, { ownerId: string; active: boolean }>;
  cleared: boolean;
  contentFailures: ContentFailure[];
  ruleTrace: {
    contentId?: string;
    ruleId: string;
    ownerId: string;
    sequence: number;
    invocation: number;
    atMs: number;
    stage: "query" | "cancel" | "resolve";
    reason: string;
  }[];
  elapsedMs: number;
  sharedState: SharedState | undefined;
  mechanicOwner: string | undefined;
  rounds: ReturnType<typeof mechanicRounds.create>;
  cancellationTriggers: ReadonlySet<string>;
  positionRequests: IssuedPositionRequest[];
  logRuleTasks: LogRuleTask[];
  logRuleState: Map<
    string,
    {
      localState: RuleState;
      suppressUntilMs: number;
      ownerId: string;
      roundGroup?: string | undefined;
    }
  >;
  encounter: Encounter;
  initialZonePending: boolean;
  rootActorId: string | undefined;
  defeatedActorId: string | undefined;
  encounterReset: "ended" | "replaced" | "combat-entered" | undefined;
  invocationOffset: number;
  inputKind: Input["kind"] | undefined;
  job: number | undefined;
  logEvent: Readonly<LogEvent> | undefined;
  actionObservation: ActionObservation | undefined;
  actionExecutions: ExecutionHistory;
  executionAbilityIds: ReadonlySet<string> | undefined;
  messages: ReturnType<typeof overlayInput.fromLog>;
  pending: PendingAlert[];
  playerId: string | undefined;
  playerName: string | undefined;
  record: ReturnType<typeof logInput.read>["record"];
  role: CombatRole | undefined;
  sequence: number | undefined;
  sourceChange: SourceChange | undefined;
  structured: StructuredState | undefined;
  world: typeof world.empty;
  positionSequenceFloor: number;
  zoneId: string | undefined;
}

const createStructured = (encounter: Encounter): StructuredState | undefined => {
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
        )
      ) {
        throw new Error("Phase rules and timeline cues require KDL");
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
      signalKinds: profile.signalKinds,
      abilityExecutionFilter: profile.abilityExecutionFilter,
      chatRules: [
        ...profile.chatRules,
        ...encounter.encounterLogRules.flatMap(({ on, task }) => [
          ...encounterLogRule.chatSubscriptions(on),
          ...(task?.cancelOn === undefined || !("on" in task.cancelOn)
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
      waits: [],
      cueLastAt: undefined,
    };
  },
  createContexts = (
    input: SessionContextInput,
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
      for (const id of cancellation.triggerId) {
        if (!ids.has(id)) {
          throw new Error(`Unknown cancellation trigger ${id} in ${rule.id}`);
        }
        triggers.add(id);
      }
    }
    return triggers;
  },
  executionAbilityIds = (encounter: Encounter) => {
    const matchers = encounter.resetOn.flatMap((reset) =>
      "combatTransition" in reset ? [] : [reset],
    );
    for (const rule of encounter.encounterLogRules) {
      matchers.push(rule.on);
      const cancelOn = rule.task?.cancelOn;
      if (cancelOn !== undefined && "on" in cancelOn) {
        matchers.push(cancelOn.on);
      }
    }
    const ids = new Set<string>();
    for (const { eventKind, match } of matchers) {
      if (eventKind !== "ActionExecution") {
        continue;
      }
      const values = z.array(z.string()).safeParse([match.abilityId].flat());
      if (!values.success) {
        return undefined;
      }
      for (const id of values.data) {
        ids.add(hexKey(id));
      }
    }
    return ids;
  },
  create = (
    // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Validate discovered and directly authored encounter definitions here.
    input: unknown,
    inputContext: SessionContextInput = { logLanguage: "unknown" },
  ): SessionState => {
    const encounter = schemas.encounterSchema.parse(input),
      structured = createStructured(encounter);
    return {
      alerts: [],
      alertChanges: [],
      outputOwners: new Map(),
      cleared: false,
      contentFailures: [],
      ruleTrace: [],
      ...createContexts(inputContext, encounter),
      elapsedMs: 0,
      sharedState: Object.freeze({}),
      mechanicOwner: undefined,
      rounds: mechanicRounds.create(encounter.mechanicRounds),
      cancellationTriggers: cancellationTriggers(encounter),
      positionRequests: [],
      logRuleTasks: [],
      logRuleState: new Map(),
      encounter,
      initialZonePending: true,
      rootActorId: undefined,
      defeatedActorId: undefined,
      encounterReset: undefined,
      invocationOffset: 0,
      inputKind: undefined,
      job: undefined,
      logEvent: undefined,
      actionObservation: undefined,
      actionExecutions: new Map(),
      executionAbilityIds: executionAbilityIds(encounter),
      messages: Object.freeze([]),
      pending: [],
      playerId: undefined,
      playerName: undefined,
      // Expose only this frame's source evidence; later ticks/loss/reset must not replay a stale record.
      record: undefined,
      role: undefined,
      sequence: undefined,
      sourceChange: undefined,
      structured,
      world: world.empty,
      positionSequenceFloor: 0,
      zoneId: undefined,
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
    if (durationMs !== undefined && !Number.isSafeInteger(dueMs + durationMs)) {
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
      durationMs !== undefined && { durationMs },
      severity !== undefined && { severity },
      sound !== undefined && { sound },
      speechKey !== undefined && { speechKey },
    );
    return alert;
  },
  sessionState = { create, createAlert, createContexts };

export { sessionState };
