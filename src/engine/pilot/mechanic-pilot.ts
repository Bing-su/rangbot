import type { LogEvent } from "$src/engine/log/log-event";
import { world } from "$src/engine/world/world";
/* oxlint-disable oxc/no-accumulating-spread, unicorn/no-array-sort -- Keep transaction stages explicit, preserve prior frames, and sort only fresh arrays on ES2022. */
import { freeze, produce } from "immer";
import type { Draft } from "immer";
import { z } from "zod";

import { pilotLogEvent } from "./pilot-log-event";

// This boundary describes normalized replay evidence, not additional supported host packets.
const actorIdSchema = z
    .string()
    .min(1)
    .refine(
      (value) => !Object.hasOwn(Object.prototype, value),
      "Actor IDs must not shadow Object.prototype",
    ),
  eventFields = z.strictObject({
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
  }),
  inputSchema = z.strictObject({
    atMs: z.number().finite().nonnegative().max(Number.MAX_SAFE_INTEGER),
    event: eventSchema,
    sequence: z.number().int().nonnegative(),
    sourceId: z.string().min(1),
  }),
  captureSchema = z
    .record(z.string(), z.union([z.string(), z.number().finite(), z.boolean()]))
    .readonly(),
  messageValuesSchema = z.record(z.string(), z.union([z.string(), z.number().finite()])).readonly(),
  alertSchema = z.strictObject({
    id: actorIdSchema,
    messageKey: z.string().min(1),
    severity: z.enum(["info", "alert", "alarm"]).optional(),
    values: messageValuesSchema.optional(),
  }),
  resolutionSchema = z
    .strictObject({
      alerts: z.array(alertSchema).optional(),
      diagnostic: z.string().optional(),
      retract: z.array(actorIdSchema).optional(),
    })
    .optional();

type Event = Readonly<z.infer<typeof eventFields>>;
type Input = z.infer<typeof inputSchema>;
type AcceptedFrame = Readonly<{
  observations: typeof world.empty;
  cues: readonly (Event & { readonly atMs?: number })[];
  closedScopes: readonly Readonly<{ id: string; atMs: number }>[];
}>;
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
type Task = Readonly<{
  capture: Capture;
  dueMs: number;
  event: Event;
  id: string;
  order: number;
  ruleId: string;
}>;
type Trace = Readonly<{ atMs: number; detail?: string; ruleId: string; stage: string }>;
type Change =
  | Readonly<{ alert: Alert; dueMs: number; id: string; kind: "upsert"; sound: boolean }>
  | Readonly<{ alert?: never; id: string; kind: "retract"; sound: false }>;
type Frame<Data> = Readonly<{
  alertScopes: Readonly<Partial<Record<string, string>>>;
  alerts: Readonly<Record<string, Alert>>;
  changes: readonly Change[];
  data: Data;
  generation: number;
  halted: boolean;
  nowMs: number;
  observations: typeof world.empty;
  order: number;
  sequence: number;
  sounded: readonly string[];
  sourceId: string;
  suppressed: Readonly<Record<string, number>>;
  tasks: readonly Task[];
  trace: readonly Trace[];
}>;

const isClauses = (match: Rule<unknown>["on"]): match is readonly [Match, ...Match[]] =>
    Array.isArray(match),
  matches = (event: Event, match: Rule<unknown>["on"]): boolean => {
    if (isClauses(match)) {
      return match.some((clause) => matches(event, clause));
    }
    return Object.entries(match).every(([field, expected]) => {
      const actual = Object.entries(event).find(([key]) => key === field)?.[1];
      return Array.isArray(expected) ? expected.includes(actual) : actual === expected;
    });
  },
  create = <Data>(data: Data, sourceId = "fixture"): Frame<Data> =>
    freeze(
      {
        alertScopes: {},
        alerts: {},
        changes: [],
        data: structuredClone(data),
        generation: 1,
        halted: false,
        nowMs: 0,
        observations: world.empty,
        order: 0,
        sequence: 0,
        sounded: [],
        sourceId,
        suppressed: {},
        tasks: [],
        trace: [],
      },
      true,
    ),
  context = <Data>(frame: Frame<Data>, event: Event, capture: Capture = {}): Context<Data> => ({
    capture,
    data: frame.data,
    event,
    nowMs: frame.nowMs,
    world: world.queries(frame.observations, frame.nowMs),
  }),
  note = <Data>(
    frame: Frame<Data>,
    ruleId: string,
    stage: string,
    detail?: string,
  ): Frame<Data> => ({
    ...frame,
    trace: [
      ...frame.trace,
      { atMs: frame.nowMs, ruleId, stage, ...(detail === undefined ? {} : { detail }) },
    ],
  }),
  output = <Data>(
    frame: Frame<Data>,
    alerts: readonly Alert[],
    retract: readonly string[],
    scopeId?: string,
  ): Frame<Data> => {
    const active = { ...frame.alerts },
      alertScopes = { ...frame.alertScopes },
      changes = [...frame.changes],
      sounded = [...frame.sounded];
    for (const id of retract) {
      if (active[id] !== undefined) {
        Reflect.deleteProperty(active, id);
        Reflect.deleteProperty(alertScopes, id);
        changes.push({ id, kind: "retract", sound: false });
      }
    }
    for (const alert of alerts) {
      const sound = !sounded.includes(alert.id);
      active[alert.id] = alert;
      // Ownership follows the latest upsert, including an unscoped replacement.
      if (scopeId === undefined) {
        Reflect.deleteProperty(alertScopes, alert.id);
      } else {
        alertScopes[alert.id] = scopeId;
      }
      // A late input can deliver multiple deadlines in one frame. Keep each output's own clock.
      changes.push({ alert, dueMs: frame.nowMs, id: alert.id, kind: "upsert", sound });
      if (sound) {
        sounded.push(alert.id);
      }
    }
    return { ...frame, alertScopes, alerts: active, changes, sounded };
  },
  execute = <Data>(frame: Frame<Data>, rule: Rule<Data>, task: Task): Frame<Data> => {
    try {
      const current = context(frame, task.event, task.capture);
      if (rule.guard !== undefined && !z.boolean().parse(rule.guard(current))) {
        return note(frame, rule.id, "guard-false");
      }
      const resolution = resolutionSchema.parse(rule.resolve?.(current)),
        data = produce(frame.data, (draft) => {
          rule.postRun?.(draft, current);
        }),
        committed = output(
          { ...frame, data },
          resolution?.alerts ?? [],
          resolution?.retract ?? [],
          task.event.scopeId,
        );
      return note(committed, rule.id, "committed", resolution?.diagnostic);
    } catch (error) {
      // Resolve and postRun commit together; an exception must not leak partial output or state.
      return note(frame, rule.id, "error", String(error));
    }
  },
  advance = <Data>(
    frame: Frame<Data>,
    rules: readonly Rule<Data>[],
    untilMs: number,
    inclusive: boolean,
  ): Frame<Data> => {
    let next = frame;
    for (;;) {
      const [task] = [...next.tasks].sort(
        (left, right) =>
          left.dueMs - right.dueMs ||
          rules.findIndex((rule) => rule.id === left.ruleId) -
            rules.findIndex((rule) => rule.id === right.ruleId) ||
          left.order - right.order,
      );
      if (task === undefined || task.dueMs > untilMs || (!inclusive && task.dueMs === untilMs)) {
        break;
      }
      next = {
        ...next,
        nowMs: task.dueMs,
        tasks: next.tasks.filter((candidate) => candidate.id !== task.id),
      };
      const rule = rules.find((candidate) => candidate.id === task.ruleId);
      if (rule !== undefined) {
        next = execute(next, rule, task);
      }
    }
    return { ...next, nowMs: untilMs };
  },
  advanceAcrossClosures = <Data>(
    frame: Frame<Data>,
    rules: readonly Rule<Data>[],
    untilMs: number,
    closed: ReadonlyMap<string, number>,
  ): Frame<Data> => {
    let next = frame;
    const deadlines = [...new Set(closed.values())]
      .filter((deadline) => deadline >= frame.nowMs && deadline <= untilMs)
      .sort((left, right) => left - right);
    for (const deadline of deadlines) {
      // At equal time, retire the old scope before an unrelated timer can replace its output.
      next = advance(next, rules, Math.max(next.nowMs, deadline), false);
      const retract = Object.keys(next.alertScopes).filter(
        (id) => closed.get(next.alertScopes[id] ?? "") === deadline,
      );
      if (retract.length > 0) {
        next = output(next, [], retract);
      }
    }
    return advance(next, rules, untilMs, false);
  },
  scheduleCollected = <Data>(
    collected: Frame<Data>,
    rule: Rule<Data>,
    event: Event,
    capture: Capture,
  ): Frame<Data> => {
    const current = context(collected, event, capture),
      key = rule.key === undefined ? "default" : z.string().parse(rule.key(current)),
      // Rule IDs and keys can contain delimiters, so preserve their tuple boundaries.
      id = JSON.stringify([rule.id, event.occurrenceId, key]),
      delay = typeof rule.delayMs === "function" ? rule.delayMs(current) : (rule.delayMs ?? 0),
      dueMs = collected.nowMs + delay;
    if (!Number.isFinite(delay) || delay < 0 || dueMs > Number.MAX_SAFE_INTEGER) {
      return note(collected, rule.id, "error", "Invalid delayMs");
    }
    if (rule.policy === "once" && collected.tasks.some((task) => task.id === id)) {
      return note(collected, rule.id, "coalesced");
    }
    const task: Task = {
        capture,
        dueMs,
        event,
        id,
        order: collected.order + 1,
        ruleId: rule.id,
      },
      scheduled = note(
        {
          ...collected,
          order: task.order,
          tasks: [...collected.tasks.filter((pending) => pending.id !== id), task],
        },
        rule.id,
        "scheduled",
        id,
      );
    // Zero-delay rules commit before the following rule sees this same observation.
    return delay === 0
      ? execute(
          { ...scheduled, tasks: scheduled.tasks.filter((pending) => pending.id !== id) },
          rule,
          task,
        )
      : scheduled;
  },
  admit = <Data>(frame: Frame<Data>, rule: Rule<Data>, event: Event): Frame<Data> => {
    if (!matches(event, rule.on)) {
      return note(frame, rule.id, "unmatched");
    }
    if ((frame.suppressed[rule.id] ?? -1) > frame.nowMs) {
      return note(frame, rule.id, "suppressed");
    }
    let committed = frame;
    try {
      const suppressMs = rule.suppressMs ?? 0,
        suppressUntil = frame.nowMs + suppressMs;
      if (
        !Number.isFinite(suppressMs) ||
        suppressMs < 0 ||
        suppressUntil > Number.MAX_SAFE_INTEGER
      ) {
        return note(frame, rule.id, "error", "Invalid suppressMs");
      }
      if (
        rule.condition !== undefined &&
        !z.boolean().parse(rule.condition(context(frame, event)))
      ) {
        return note(frame, rule.id, "condition-false");
      }
      let capture: Capture = {};
      const data = produce(frame.data, (draft) => {
          capture = captureSchema.parse(rule.preRun?.(draft, context(frame, event)) ?? {});
        }),
        collected = note(
          {
            ...frame,
            data,
            suppressed: { ...frame.suppressed, [rule.id]: suppressUntil },
          },
          rule.id,
          "preRun",
        );
      // Collection commits independently of the later continuation scheduling.
      committed = collected;
      return scheduleCollected(collected, rule, event, capture);
    } catch (error) {
      return note(committed, rule.id, "error", String(error));
    }
  },
  invalidate = <Data>(frame: Frame<Data>, initial: Data, halted: boolean): Frame<Data> => ({
    ...output(frame, [], Object.keys(frame.alerts)),
    data: structuredClone(initial),
    generation: frame.generation + 1,
    halted,
    observations: halted ? world.empty : frame.observations,
    sounded: [],
    suppressed: {},
    tasks: [],
  }),
  observe = <Data>(frame: Frame<Data>, rules: readonly Rule<Data>[], event: Event): Frame<Data> => {
    if (event.kind === "unmapped") {
      return frame;
    }
    let current = frame;
    for (const rule of rules) {
      current = admit(current, rule, event);
    }
    return current;
  },
  processAccepted = <Data>(
    clean: Frame<Data>,
    rules: readonly Rule<Data>[],
    input: Input,
    accepted: AcceptedFrame,
  ): Frame<Data> => {
    // Equal-time observations precede timers; a tick explicitly closes that instant in replay.
    const closed = new Map(accepted.closedScopes.map(({ id, atMs }) => [id, atMs])),
      beforeClosure = ({ dueMs, event }: Task) =>
        event.scopeId === undefined ||
        dueMs < (closed.get(event.scopeId) ?? Number.POSITIVE_INFINITY),
      tasks = clean.tasks.filter(beforeClosure);
    let next: Frame<Data> = { ...clean, sequence: input.sequence, tasks };
    for (const cue of accepted.cues) {
      if (cue.atMs !== undefined && cue.atMs < input.atMs) {
        // Earlier cues see the previous world, just like earlier timers in a sparse frame.
        next = observe(advanceAcrossClosures(next, rules, cue.atMs, closed), rules, cue);
        // A historical cue can enqueue new work for a scope that closes in this frame.
        if (cue.scopeId !== undefined && closed.has(cue.scopeId)) {
          next = { ...next, tasks: next.tasks.filter(beforeClosure) };
        }
      }
    }
    next = advanceAcrossClosures(next, rules, input.atMs, closed);
    // Overdue timers saw the previous frame; equal-time work can now see the received observation.
    next = { ...next, observations: accepted.observations };
    next = observe(next, rules, input.event);
    for (const cue of accepted.cues) {
      if (cue.atMs === undefined || cue.atMs === input.atMs) {
        next = observe(next, rules, cue);
      }
    }
    return advance(next, rules, input.atMs, input.event.kind === "tick");
  },
  stepInternal = <Data>(
    frame: Frame<Data>,
    rules: readonly Rule<Data>[],
    initial: Data,
    raw: unknown,
    accepted: AcceptedFrame,
  ): Frame<Data> => {
    const parsed = inputSchema.safeParse(raw),
      clean = { ...frame, changes: [], trace: [] };
    if (!parsed.success) {
      return note(invalidate(clean, initial, true), "input", "invalid", parsed.error.message);
    }
    const input = parsed.data;
    if (
      input.sourceId !== frame.sourceId ||
      input.sequence !== frame.sequence + 1 ||
      input.atMs < frame.nowMs
    ) {
      return note(
        invalidate({ ...clean, sequence: input.sequence }, initial, true),
        "input",
        "discontinuity",
      );
    }
    const received = {
      ...clean,
      nowMs: input.atMs,
      observations: accepted.observations,
      sequence: input.sequence,
    };
    if (input.event.kind === "reset" || input.event.kind === "sourceLost") {
      return note(
        invalidate(received, initial, input.event.kind === "sourceLost"),
        "input",
        "cancelled",
        input.event.kind,
      );
    }
    if (frame.halted) {
      return note(received, "input", "halted");
    }
    return processAccepted(clean, rules, input, accepted);
  },
  step = <Data>(
    frame: Frame<Data>,
    rules: readonly Rule<Data>[],
    initial: Data,
    raw: unknown,
    accepted: AcceptedFrame = { closedScopes: [], cues: [], observations: frame.observations },
  ): Frame<Data> => {
    // Pending work resolves by rule ID. Ambiguous declarations cannot safely admit work.
    const ids = new Set<string>();
    for (const rule of rules) {
      actorIdSchema.parse(rule.id);
      if (ids.has(rule.id)) {
        throw new Error(`Duplicate pilot rule ID: ${rule.id}`);
      }
      ids.add(rule.id);
    }
    return freeze(stepInternal(frame, rules, initial, raw, accepted), true);
  },
  stepLog = <Data>(
    frame: Frame<Data>,
    module: { initial: Data; rules: readonly Rule<Data>[] },
    input: Omit<Input, "event"> & { event: LogEvent },
  ): Frame<Data> =>
    // Keep sequence and elapsed time for unmapped records without closing equal-time timers.
    step(frame, module.rules, module.initial, {
      ...input,
      event: pilotLogEvent(input.event) ?? { kind: "unmapped" },
    }),
  // Replays use the same step boundary as streamed input; each run starts with private state.
  run = <Data>(
    module: { initial: Data; rules: readonly Rule<Data>[] },
    observations: readonly Omit<Input, "sequence" | "sourceId">[],
    sourceId = "fixture",
  ): readonly Frame<Data>[] => {
    let current = create(module.initial, sourceId);
    const frames = [current];
    for (const [index, observation] of observations.entries()) {
      current = step(current, module.rules, module.initial, {
        ...observation,
        sequence: index + 1,
        sourceId,
      });
      frames.push(current);
    }
    return frames;
  },
  assignments = (
    players: readonly string[],
    rows: readonly Readonly<{ player: string; slot: string }>[],
    capacity: Readonly<Record<string, number>>,
  ): readonly string[] => {
    const errors: string[] = [];
    for (const player of players) {
      const count = rows.filter((row) => row.player === player).length;
      if (count !== 1) {
        errors.push(`${player}: expected one assignment, got ${count}`);
      }
    }
    for (const row of rows) {
      if (!players.includes(row.player)) {
        errors.push(`${row.player}: outside roster`);
      }
      if (capacity[row.slot] === undefined) {
        errors.push(`${row.slot}: unknown slot`);
      }
    }
    for (const [slot, limit] of Object.entries(capacity)) {
      if (rows.filter((row) => row.slot === slot).length !== limit) {
        errors.push(`${slot}: expected ${limit} occupants`);
      }
    }
    return errors;
  };

const mechanicPilot = { actorIdSchema, assignments, create, matches, run, step, stepLog };
export type { Alert, Context, Event, Frame, Input, Match, Rule };
export { mechanicPilot };
