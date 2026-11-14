import { positionQuery } from "$src/engine/input/position-query";

import { sessionSchemas } from "./session-schema";
import type { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type Task = Session["logRuleTasks"][number];
type Rule = Task["rule"];

const keySchema = sessionSchemas.valuesSchema.keyType;

// Calculate deadlines and retries from logical time; the session owns task delivery.
const prepareSchedule = (
  rule: Rule,
  continuation: Parameters<NonNullable<Rule["guard"]>>[0],
  elapsedMs: number,
) => {
  const delayMs =
      typeof rule.delayMs === "function" ? rule.delayMs(continuation) : (rule.delayMs ?? 0),
    dueMs = elapsedMs + delayMs,
    taskKey = rule.task?.key?.(continuation);
  if (
    !Number.isSafeInteger(delayMs) ||
    delayMs < 0 ||
    !Number.isSafeInteger(dueMs) ||
    (rule.task?.key !== undefined && !keySchema.safeParse(taskKey).success)
  ) {
    return "invalidResult";
  }
  return { taskKey, dueMs };
};

const suppressionDeadline = (
  rule: Rule,
  context: Parameters<NonNullable<Rule["condition"]>>[0],
  atMs: number,
) => {
  const duration =
      typeof rule.suppressMs === "function" ? rule.suppressMs(context) : (rule.suppressMs ?? 0),
    deadline = atMs + duration;
  return Number.isSafeInteger(duration) && duration >= 0 && Number.isSafeInteger(deadline)
    ? deadline
    : "invalidResult";
};

const requestPositions = (
  task: Task,
  context: Parameters<NonNullable<Rule["request"]>>[0],
  elapsedMs: number,
  issuedSequence: number,
) => {
  const watch =
    task.watch ??
    (task.rule.watch === undefined
      ? undefined
      : { expiresMs: task.dueMs + task.rule.watch.timeoutMs, attempt: 0 });
  if (watch !== undefined && !Number.isSafeInteger(watch.expiresMs)) {
    return "invalidResult";
  }
  if (watch !== undefined && elapsedMs >= watch.expiresMs) {
    return task.dueMs < watch.expiresMs
      ? { retry: { ...task, dueMs: watch.expiresMs, watch } }
      : { expiredAtMs: watch.expiresMs };
  }
  const request = task.rule.request?.(context);
  if (request === undefined) {
    return watch === undefined ? undefined : "invalidResult";
  }
  const parsed = positionQuery.request.safeParse(request);
  if (!parsed.success || !Number.isSafeInteger(elapsedMs + parsed.data.timeoutMs)) {
    return "invalidResult";
  }
  return {
    ...task,
    dueMs: Math.min(elapsedMs + parsed.data.timeoutMs, watch?.expiresMs ?? Infinity),
    watch,
    query: {
      // A late reply from a previous attempt cannot satisfy a retry.
      id: `${task.sequence}:${task.invocation}${watch === undefined ? "" : `:${watch.attempt}`}`,
      request: Object.freeze(parsed.data),
      issuedSequence,
    },
  };
};

const continueWatch = (
  task: Task,
  context: Parameters<NonNullable<Rule["guard"]>>[0],
  elapsedMs: number,
) => {
  const { watch, rule } = task;
  if (watch === undefined || rule.watch === undefined) {
    return undefined;
  }
  const matched =
    (context.query?.kind === "positions" || context.query?.kind === "distance") &&
    rule.watch.until(context);
  if (typeof matched !== "boolean") {
    return "invalidResult";
  }
  if (matched) {
    return undefined;
  }
  if (task.dueMs >= watch.expiresMs) {
    return { expiredAtMs: watch.expiresMs };
  }
  const dueMs = Math.min(elapsedMs + rule.watch.intervalMs, watch.expiresMs);
  const { query: _query, ...scheduled } = task;
  return {
    retry: {
      ...scheduled,
      dueMs,
      watch: {
        ...watch,
        attempt: watch.attempt + 1,
        ...(context.query === undefined ? {} : { lastQuery: context.query }),
      },
    },
  };
};

const ruleScheduling = { prepareSchedule, suppressionDeadline, requestPositions, continueWatch };
export { ruleScheduling };
