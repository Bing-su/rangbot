/* oxlint-disable max-statements, one-var, no-ternary, max-params, oxc/no-accumulating-spread, unicorn/no-array-sort -- Keep transaction stages explicit, preserve prior frames, and sort only fresh arrays on ES2022. */
import { freeze, produce } from "immer";
import type { Draft } from "immer";
import { z } from "zod";

// This boundary describes normalized replay evidence, not additional supported host packets.
const actorIdSchema = z
    .string()
    .min(1)
    .refine(
      (value) => !Object.hasOwn(Object.prototype, value),
      "Actor IDs must not shadow Object.prototype",
    ),
  eventFields = z.strictObject({
    actorId: actorIdSchema.optional(),
    count: z.string().min(1).optional(),
    durationMs: z.number().finite().nonnegative().optional(),
    eventId: z.string().min(1).optional(),
    heading: z.number().finite().optional(),
    id: z.string().min(1).optional(),
    kind: z.enum([
      "GainsEffect",
      "LosesEffect",
      "StartsUsing",
      "Ability",
      "AddedCombatant",
      "ActorSetPos",
      "ActorControlExtra",
      "SpawnNpcExtra",
      "Tether",
      "timelineCue",
      "tick",
      "reset",
      "sourceLost",
    ]),
    name: z.string().min(1).optional(),
    param1: z.string().min(1).optional(),
    sourceId: actorIdSchema.optional(),
    targetId: actorIdSchema.optional(),
    visible: z.boolean().optional(),
    // oxlint-disable-next-line id-length -- Preserve the normalized position field names.
    x: z.number().finite().optional(),
    // oxlint-disable-next-line id-length -- Preserve the normalized position field names.
    y: z.number().finite().optional(),
  }),
  eventSchema = eventFields.superRefine((event, context) => {
    const required: Partial<Record<Event["kind"], readonly (keyof Event)[]>> = {
      Ability: ["id", "sourceId"],
      ActorControlExtra: ["id", "actorId", "param1"],
      ActorSetPos: ["actorId", "heading"],
      AddedCombatant: ["actorId", "name", "x", "y"],
      GainsEffect: ["id", "targetId", "durationMs"],
      LosesEffect: ["id", "targetId"],
      SpawnNpcExtra: ["id", "actorId"],
      StartsUsing: ["id", "sourceId", "durationMs"],
      Tether: ["id", "sourceId"],
    };
    for (const field of required[event.kind] ?? []) {
      if (event[field] === undefined) {
        context.addIssue({ code: "custom", message: `Required for ${event.kind}`, path: [field] });
      }
    }
    if (event.kind === "GainsEffect" && event.id === "808" && event.count === undefined) {
      context.addIssue({ code: "custom", message: "808 requires count", path: ["count"] });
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
    atMs: z.number().finite().nonnegative(),
    event: eventSchema,
    sequence: z.number().int().positive(),
    sourceId: z.string().min(1),
  });

type Event = Readonly<z.infer<typeof eventFields>>;
type Input = z.infer<typeof inputSchema>;
type Match = {
  readonly [Key in keyof Event]?:
    | Exclude<Event[Key], undefined>
    | readonly [Exclude<Event[Key], undefined>, ...Exclude<Event[Key], undefined>[]];
};
type Capture = Readonly<Record<string, string | number | boolean>>;
type Alert = Readonly<{
  id: string;
  messageKey: string;
  values?: Readonly<Record<string, string | number>>;
  severity?: "info" | "alert" | "alarm";
}>;
type Context<Data> = Readonly<{ capture: Capture; data: Data; event: Event; nowMs: number }>;
type Rule<Data> = Readonly<{
  condition?: (context: Context<Data>) => boolean;
  delayMs?: number | ((context: Context<Data>) => number);
  guard?: (context: Context<Data>) => boolean;
  id: string;
  key?: (context: Context<Data>) => string;
  on: Match | readonly [Match, ...Match[]];
  policy?: "once" | "replace";
  postRun?: (data: Draft<Data>, context: Context<Data>) => void;
  preRun?: (data: Draft<Data>, context: Context<Data>) => Capture | void;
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
type Change = Readonly<{ alert?: Alert; id: string; kind: "upsert" | "retract"; sound: boolean }>;
type Frame<Data> = Readonly<{
  alerts: Readonly<Record<string, Alert>>;
  changes: readonly Change[];
  data: Data;
  generation: number;
  halted: boolean;
  nowMs: number;
  order: number;
  sequence: number;
  sounded: readonly string[];
  sourceId: string;
  suppressed: Readonly<Record<string, number>>;
  tasks: readonly Task[];
  trace: readonly Trace[];
}>;

const matches = (event: Event, match: Rule<unknown>["on"]): boolean => {
    if (isClauses(match)) {
      return match.some((clause) => matches(event, clause));
    }
    return Object.entries(match).every(([field, expected]) => {
      const actual = Object.entries(event).find(([key]) => key === field)?.[1];
      return Array.isArray(expected) ? expected.includes(actual) : actual === expected;
    });
  },
  isClauses = (match: Rule<unknown>["on"]): match is readonly [Match, ...Match[]] =>
    Array.isArray(match),
  create = <Data>(data: Data, sourceId = "fixture"): Frame<Data> =>
    freeze(
      {
        alerts: {},
        changes: [],
        data: structuredClone(data),
        generation: 1,
        halted: false,
        nowMs: 0,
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
  ): Frame<Data> => {
    const active = { ...frame.alerts },
      changes = [...frame.changes],
      sounded = [...frame.sounded];
    for (const id of retract) {
      if (active[id] !== undefined) {
        delete active[id];
        changes.push({ id, kind: "retract", sound: false });
      }
    }
    for (const alert of alerts) {
      const sound = !sounded.includes(alert.id);
      active[alert.id] = alert;
      changes.push({ alert, id: alert.id, kind: "upsert", sound });
      if (sound) {
        sounded.push(alert.id);
      }
    }
    return { ...frame, alerts: active, changes, sounded };
  },
  execute = <Data>(frame: Frame<Data>, rule: Rule<Data>, task: Task): Frame<Data> => {
    try {
      const current = context(frame, task.event, task.capture);
      if (rule.guard !== undefined && !rule.guard(current)) {
        return note(frame, rule.id, "guard-false");
      }
      const resolution = rule.resolve?.(current),
        data = produce(frame.data, (draft) => {
          rule.postRun?.(draft, current);
        }),
        committed = output({ ...frame, data }, resolution?.alerts ?? [], resolution?.retract ?? []);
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
  admit = <Data>(frame: Frame<Data>, rule: Rule<Data>, event: Event): Frame<Data> => {
    if (!matches(event, rule.on)) {
      return note(frame, rule.id, "unmatched");
    }
    if ((frame.suppressed[rule.id] ?? -1) > frame.nowMs) {
      return note(frame, rule.id, "suppressed");
    }
    try {
      if (rule.condition !== undefined && !rule.condition(context(frame, event))) {
        return note(frame, rule.id, "condition-false");
      }
      let capture: Capture = {};
      const data = produce(frame.data, (draft) => {
          capture = rule.preRun?.(draft, context(frame, event)) ?? {};
        }),
        collected = note(
          {
            ...frame,
            data,
            suppressed: { ...frame.suppressed, [rule.id]: frame.nowMs + (rule.suppressMs ?? 0) },
          },
          rule.id,
          "preRun",
        ),
        current = context(collected, event, capture),
        id = `${rule.id}/${rule.key?.(current) ?? "default"}`,
        delay = typeof rule.delayMs === "function" ? rule.delayMs(current) : (rule.delayMs ?? 0);
      if (!Number.isFinite(delay) || delay < 0) {
        return note(collected, rule.id, "error", "Invalid delayMs");
      }
      if (rule.policy === "once" && collected.tasks.some((task) => task.id === id)) {
        return note(collected, rule.id, "coalesced");
      }
      const task: Task = {
          capture,
          dueMs: frame.nowMs + delay,
          event,
          id,
          order: frame.order + 1,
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
    } catch (error) {
      return note(frame, rule.id, "error", String(error));
    }
  },
  invalidate = <Data>(frame: Frame<Data>, initial: Data, halted: boolean): Frame<Data> => ({
    ...output(frame, [], Object.keys(frame.alerts)),
    data: structuredClone(initial),
    generation: frame.generation + 1,
    halted,
    sounded: [],
    suppressed: {},
    tasks: [],
  }),
  stepInternal = <Data>(
    frame: Frame<Data>,
    rules: readonly Rule<Data>[],
    initial: Data,
    raw: unknown,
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
    const received = { ...clean, nowMs: input.atMs, sequence: input.sequence };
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
    // Equal-time observations precede timers; a tick explicitly closes that instant in replay.
    let next = advance({ ...clean, sequence: input.sequence }, rules, input.atMs, false);
    for (const rule of rules) {
      next = admit(next, rule, input.event);
    }
    return advance(next, rules, input.atMs, input.event.kind === "tick");
  },
  step = <Data>(
    frame: Frame<Data>,
    rules: readonly Rule<Data>[],
    initial: Data,
    raw: unknown,
  ): Frame<Data> => freeze(stepInternal(frame, rules, initial, raw), true),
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

const mechanicPilot = { actorIdSchema, assignments, create, matches, run, step };
// oxlint-disable-next-line import/no-named-export -- Content authors and replay callers share these public contracts.
export type { Alert, Context, Event, Frame, Input, Match, Rule };
export default mechanicPilot;
