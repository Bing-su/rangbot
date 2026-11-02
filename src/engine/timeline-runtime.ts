/* oxlint-disable max-statements, one-var, max-params, no-ternary -- Keep ordered clock transactions together without mutating previous frames. */
import { castDraft, freeze, produce } from "immer";
import type { Draft, Immutable } from "immer";
import { z } from "zod";

import type timelineDocument from "./timeline-document";
import timelinePlan from "./timeline-plan";

type Document = ReturnType<typeof timelineDocument.read>;
type Event = Document["events"][number];
type Signal = Event["syncs"][number];
type Branch = Document["phases"][number]["branches"][number];
type Loop = Document["phases"][number]["loops"][number];
type Observation = z.infer<typeof observationSchema>;
interface Clock {
  id: string;
  originMs: number;
}
interface Scope {
  id: string;
  clockId: string;
  offsetMs: number;
  activatedAtMs: number;
  parentId: string | undefined;
}
interface Occurrence {
  id: string;
  scopeId: string;
  definition: Immutable<Event>;
  points: {
    bindingId: string | undefined;
    beforeMs: number;
    status: "pending" | "emitted" | "skipped";
  }[];
}
interface BranchExecution {
  id: string;
  scopeId: string;
  definition: Immutable<Branch>;
  status: "waiting" | "open" | "selected" | "unresolved" | "merged";
  childId: string | undefined;
}
interface Choice {
  id: string;
  branchId: string;
  optionId: string | undefined;
}
interface LoopExecution {
  id: string;
  scopeId: string;
  definition: Immutable<Loop>;
  status: "waiting" | "running" | "exited" | "blocked";
  iteration: number;
  bodyId: string | undefined;
  missedExit: boolean;
}
interface Budget {
  remaining: number;
}
interface Frame {
  document: Immutable<Document>;
  bindings: Immutable<ReturnType<typeof timelinePlan.read>>;
  atMs: number;
  generation: number;
  serial: number;
  running: boolean;
  cleared: boolean;
  phaseId: string | undefined;
  clocks: Clock[];
  scopes: Scope[];
  occurrences: Occurrence[];
  branches: BranchExecution[];
  history: Choice[];
  loops: LoopExecution[];
  cues: {
    eventId: string;
    occurrenceId: string;
    scopeId: string;
    atMs: number;
    dueMs: number;
    eventDueMs: number;
    bindingId: string | undefined;
    beforeMs: number;
  }[];
  diagnostics: { kind: "ambiguous" | "skipped" | "unresolved" | "violation"; id: string }[];
  cancelledScopes: { id: string; atMs: number }[];
}
type Transaction = Draft<Frame>;

const time = z.number().finite().nonnegative().max(Number.MAX_SAFE_INTEGER),
  observationSchema = z.strictObject({
    fields: z.record(z.string().nonempty(), z.string()),
    kind: z.string().nonempty(),
  }),
  inputSchema = z.discriminatedUnion("kind", [
    z.strictObject({ atMs: time, kind: z.literal("advance"), signals: z.array(observationSchema) }),
    z.strictObject({ atMs: time, kind: z.enum(["reset", "sourceLost"]) }),
  ]),
  rounded = (value: number) => Math.round(value / 100) * 100,
  matches = (signal: Immutable<Signal>, observation: Observation) =>
    signal.kind === observation.kind &&
    Object.entries(signal.fields).every(([key, field]) => {
      if (!Object.hasOwn(observation.fields, key)) {
        return false;
      }
      const value = observation.fields[key];
      return (
        value !== undefined &&
        field.values.some((expected) =>
          field.kind === "literal"
            ? expected === value
            : RegExp(`^(?:${expected})(?![\\s\\S])`).test(value),
        )
      );
    }),
  inWindow = (signal: Immutable<Signal>, localMs: number) =>
    signal.atMs === undefined ||
    (localMs >= signal.atMs - signal.beforeMs &&
      (signal.afterMs === undefined || localMs <= signal.atMs + signal.afterMs)),
  clock = (frame: Immutable<Frame>, id: string) => {
    const found = frame.clocks.find((item) => item.id === id);
    if (found === undefined) {
      throw new Error(`Missing clock: ${id}`);
    }
    return found;
  },
  scope = (frame: Immutable<Frame>, id: string) => {
    const found = frame.scopes.find((item) => item.id === id);
    if (found === undefined) {
      throw new Error(`Missing scope: ${id}`);
    }
    return found;
  },
  localTime = (frame: Immutable<Frame>, owner: Immutable<Scope>) =>
    rounded(frame.atMs - clock(frame, owner.clockId).originMs),
  activationPoint = (frame: Immutable<Frame>, owner: Immutable<Scope>, offsetMs: number) =>
    owner.activatedAtMs === frame.atMs &&
    offsetMs === 0 &&
    localTime(frame, owner) === owner.offsetMs,
  // Scope ownership must distinguish pulls, e.g. a same-batch wipe cannot cancel the new root.
  fightScopeId = (frame: Immutable<Frame>) => JSON.stringify(["fight", frame.generation]),
  addScope = (
    frame: Transaction,
    id: string,
    clockId: string,
    offsetMs: number,
    parentId: string | undefined,
    events: readonly Immutable<Event>[],
    branches: readonly Immutable<Branch>[] = [],
    loops: readonly Immutable<Loop>[] = [],
  ) => {
    frame.scopes.push({ activatedAtMs: frame.atMs, clockId, id, offsetMs, parentId });
    for (const definition of events) {
      frame.occurrences.push({
        definition: castDraft(definition),
        id: JSON.stringify([frame.generation, id, definition.id]),
        points: [
          { beforeMs: 0, bindingId: undefined, status: "pending" },
          ...frame.bindings
            .filter((binding) => binding.on.eventId.includes(definition.id))
            .map((binding) => ({
              beforeMs: binding.beforeMs,
              bindingId: binding.id,
              status: "pending" as const,
            })),
        ],
        scopeId: id,
      });
    }
    for (const definition of branches) {
      frame.branches.push({
        childId: undefined,
        definition: castDraft(definition),
        id: JSON.stringify([id, definition.id]),
        scopeId: id,
        status: "waiting",
      });
    }
    for (const definition of loops) {
      frame.loops.push({
        bodyId: undefined,
        definition: castDraft(definition),
        id: JSON.stringify([id, definition.id]),
        iteration: 0,
        missedExit: false,
        scopeId: id,
        status: "waiting",
      });
    }
  },
  cancel = (frame: Transaction, id: string) => {
    const removed = new Set([id]);
    for (const owner of frame.scopes) {
      if (owner.parentId !== undefined && removed.has(owner.parentId)) {
        removed.add(owner.id);
      }
    }
    frame.cancelledScopes.push(
      ...[...removed].map((scopeId) => ({ atMs: frame.atMs, id: scopeId })),
    );
    frame.scopes = frame.scopes.filter((owner) => !removed.has(owner.id));
    frame.occurrences = frame.occurrences.filter((item) => !removed.has(item.scopeId));
    frame.branches = frame.branches.filter((item) => !removed.has(item.scopeId));
    frame.loops = frame.loops.filter((item) => !removed.has(item.scopeId));
    const used = new Set(frame.scopes.map((owner) => owner.clockId));
    frame.clocks = frame.clocks.filter((item) => used.has(item.id));
  },
  clear = (frame: Transaction) => {
    frame.cancelledScopes.push(
      ...frame.scopes.map((owner) => ({ atMs: frame.atMs, id: owner.id })),
    );
    frame.cleared = true;
    frame.clocks = [];
    frame.scopes = [];
    frame.occurrences = [];
    frame.branches = [];
    frame.history = [];
    frame.loops = [];
    frame.phaseId = undefined;
    frame.running = false;
  },
  start = (frame: Transaction) => {
    clear(frame);
    frame.generation += 1;
    frame.running = true;
    frame.clocks.push({ id: "fight", originMs: frame.atMs });
    addScope(frame, fightScopeId(frame), "fight", 0, undefined, frame.document.events);
  },
  enter = (frame: Transaction, phase: Immutable<Document["phases"][number]>) => {
    if (frame.phaseId !== undefined) {
      const previous = frame.scopes.find((owner) => owner.parentId === fightScopeId(frame));
      if (previous !== undefined) {
        cancel(frame, previous.id);
      }
    }
    frame.serial += 1;
    const id = JSON.stringify(["phase", phase.id, frame.serial]);
    frame.phaseId = phase.id;
    frame.clocks.push({ id, originMs: frame.atMs });
    addScope(frame, id, id, 0, fightScopeId(frame), phase.events, phase.branches, phase.loops);
  },
  control = (frame: Transaction, observation: Observation) => {
    const lifecycle = ["zone-exit", "wipe", "finish", "boss-complete", "start"].find(
      (role) =>
        frame.document.lifecycle[role]?.some((signal) => matches(signal, observation)) === true,
    );
    if (lifecycle === "zone-exit" || lifecycle === "wipe" || lifecycle === "finish") {
      clear(frame);
      return true;
    }
    if (lifecycle === "start" && !frame.running) {
      start(frame);
    }
    if (!frame.running) {
      return lifecycle !== undefined;
    }
    const previous = frame.scopes.find((owner) => owner.parentId === fightScopeId(frame)),
      candidates = frame.document.phases.filter(
        (phase) =>
          phase.id !== frame.phaseId &&
          phase.enter.some(
            (signal) =>
              matches(signal, observation) &&
              (signal.from === undefined || signal.from === frame.phaseId) &&
              (signal.atMs === undefined ||
                (previous !== undefined && inWindow(signal, localTime(frame, previous)))),
          ),
      );
    if (candidates.length > 1) {
      frame.diagnostics.push({ id: "phase", kind: "ambiguous" });
      return true;
    }
    const [candidate] = candidates;
    if (candidate !== undefined) {
      enter(frame, candidate);
      return true;
    }
    if (lifecycle === "boss-complete") {
      // Evaluate the next phase's from/window against the old phase before closing it.
      if (previous !== undefined) {
        cancel(frame, previous.id);
      }
      frame.phaseId = undefined;
      return true;
    }
    return lifecycle !== undefined;
  },
  updateBranches = (frame: Transaction) => {
    for (const branch of frame.branches) {
      const owner = scope(frame, branch.scopeId),
        localMs = localTime(frame, owner) - owner.offsetMs;
      if (branch.status === "waiting" && localMs >= branch.definition.openMs) {
        branch.status = "open";
        frame.history.push({ branchId: branch.definition.id, id: branch.id, optionId: undefined });
      }
      if (branch.status === "open" && localMs >= branch.definition.closeMs) {
        branch.status = "unresolved";
        frame.diagnostics.push({ id: branch.id, kind: "unresolved" });
      }
    }
  },
  branchActions = (frame: Transaction, observation: Observation) => {
    const actions: {
      branch: Draft<BranchExecution>;
      option: Immutable<Branch["options"][number]> | undefined;
    }[] = [];
    for (const branch of frame.branches) {
      const owner = scope(frame, branch.scopeId),
        localMs = localTime(frame, owner) - owner.offsetMs;
      if (branch.status === "open" && localMs >= branch.definition.openMs) {
        for (const option of branch.definition.options) {
          if (
            option.when.some((signal) => matches(signal, observation)) &&
            option.requires.every(
              ([branchId, optionId]) =>
                frame.history.reduce<string | undefined>(
                  (latest, choice) => (choice.branchId === branchId ? choice.optionId : latest),
                  undefined,
                ) === optionId,
            )
          ) {
            actions.push({ branch, option });
          }
        }
      }
      if (
        branch.status !== "waiting" &&
        branch.status !== "merged" &&
        localMs >= branch.definition.openMs &&
        branch.definition.merge?.when.some(
          (signal) => matches(signal, observation) && inWindow(signal, localMs),
        ) === true
      ) {
        actions.push({ branch, option: undefined });
      }
    }
    return actions;
  },
  choose = (frame: Transaction, observation: Observation) => {
    const actions = branchActions(frame, observation);
    if (actions.length > 1) {
      frame.diagnostics.push({ id: "branch", kind: "ambiguous" });
      return true;
    }
    const [action] = actions;
    if (action === undefined) {
      return false;
    }
    const { branch, option } = action,
      owner = scope(frame, branch.scopeId);
    if (branch.childId !== undefined) {
      cancel(frame, branch.childId);
    }
    frame.serial += 1;
    const childId = JSON.stringify([branch.id, frame.serial]);
    branch.childId = childId;
    branch.status = option === undefined ? "merged" : "selected";
    const choice = frame.history.find((item) => item.id === branch.id);
    if (choice !== undefined && option !== undefined) {
      choice.optionId = option.id;
    }
    addScope(
      frame,
      childId,
      owner.clockId,
      localTime(frame, owner),
      owner.id,
      option === undefined ? (branch.definition.merge?.events ?? []) : option.events,
      [],
      option?.loops ?? [],
    );
    return true;
  },
  synchronize = (frame: Transaction, observation: Observation) => {
    const destinations = new Map<string, { clockId: string; originMs: number }>();
    for (const occurrence of frame.occurrences) {
      const owner = scope(frame, occurrence.scopeId),
        current = clock(frame, owner.clockId);
      for (const signal of occurrence.definition.syncs) {
        if (
          signal.atMs !== undefined &&
          matches(signal, observation) &&
          inWindow(signal, localTime(frame, owner) - owner.offsetMs)
        ) {
          const originMs = frame.atMs - owner.offsetMs - signal.atMs;
          destinations.set(JSON.stringify([current.id, originMs]), {
            clockId: current.id,
            originMs,
          });
        }
      }
    }
    if (destinations.size > 1) {
      frame.diagnostics.push({ id: "sync", kind: "ambiguous" });
      return;
    }
    const [destination] = destinations.values();
    if (destination === undefined) {
      return;
    }
    const current = frame.clocks.find((item) => item.id === destination.clockId);
    if (current === undefined) {
      throw new Error("Missing synchronization clock");
    }
    const beforeMs = rounded(frame.atMs - current.originMs),
      afterMs = rounded(frame.atMs - destination.originMs);
    current.originMs = destination.originMs;
    for (const occurrence of frame.occurrences) {
      const owner = scope(frame, occurrence.scopeId);
      for (const point of occurrence.points) {
        const dueMs = owner.offsetMs + occurrence.definition.atMs - point.beforeMs;
        if (
          owner.clockId === current.id &&
          point.status === "pending" &&
          dueMs >= beforeMs &&
          dueMs < afterMs
        ) {
          point.status = "skipped";
          frame.diagnostics.push({
            id: JSON.stringify([occurrence.id, point.bindingId]),
            kind: "skipped",
          });
        }
      }
    }
  },
  dueTime = (frame: Immutable<Frame>, occurrence: Immutable<Occurrence>) => {
    const owner = scope(frame, occurrence.scopeId),
      dueMs = clock(frame, owner.clockId).originMs + owner.offsetMs + occurrence.definition.atMs;
    if (Math.abs(dueMs) > Number.MAX_SAFE_INTEGER) {
      throw new RangeError("Predicted timeline time is outside the safe range");
    }
    return dueMs;
  },
  spend = (budget: Budget) => {
    budget.remaining -= 1;
    if (budget.remaining < 0) {
      throw new Error("Timeline advance exceeds 10000 transitions; split the replay interval");
    }
  },
  skipPast = (frame: Transaction, scopeId: string) => {
    for (const occurrence of frame.occurrences) {
      for (const point of occurrence.points) {
        if (
          occurrence.scopeId === scopeId &&
          point.status === "pending" &&
          dueTime(frame, occurrence) - point.beforeMs < frame.atMs &&
          !activationPoint(
            frame,
            scope(frame, scopeId),
            occurrence.definition.atMs - point.beforeMs,
          )
        ) {
          point.status = "skipped";
          frame.diagnostics.push({
            id: JSON.stringify([occurrence.id, point.bindingId]),
            kind: "skipped",
          });
        }
      }
    }
  },
  beginIteration = (frame: Transaction, execution: Draft<LoopExecution>, originMs: number) => {
    const id = JSON.stringify([execution.id, execution.iteration]);
    execution.bodyId = id;
    execution.status = "running";
    frame.clocks.push({ id, originMs });
    addScope(
      frame,
      id,
      id,
      0,
      execution.scopeId,
      execution.definition.events,
      execution.definition.branches,
    );
    skipPast(frame, id);
    updateBranches(frame);
  },
  prepareLoops = (frame: Transaction, budget: Budget, activateNewScopes: boolean) => {
    // Source order matters only when simultaneous loop starts violate the one-body contract.
    const ordered = frame.loops
      .filter((execution) => execution.status === "waiting" || execution.status === "running")
      // oxlint-disable-next-line unicorn/no-array-sort
      .sort((left, right) => left.definition.sourceOffset - right.definition.sourceOffset);
    for (const execution of ordered) {
      const { definition } = execution,
        owner = scope(frame, execution.scopeId),
        localMs = localTime(frame, owner) - owner.offsetMs,
        elapsedMs = frame.atMs - clock(frame, owner.clockId).originMs - owner.offsetMs;
      if (
        !execution.missedExit &&
        definition.until.length > 0 &&
        definition.until.every(
          (signal) =>
            signal.atMs !== undefined &&
            signal.afterMs !== undefined &&
            localMs > signal.atMs + signal.afterMs,
        )
      ) {
        execution.missedExit = true;
        frame.diagnostics.push({ id: execution.id, kind: "unresolved" });
      }
      if (
        execution.status === "waiting" &&
        (activateNewScopes || owner.activatedAtMs < frame.atMs) &&
        (definition.startMs === 0 ? localMs >= 0 : elapsedMs >= definition.startMs)
      ) {
        spend(budget);
        if (frame.loops.some((other) => other.status === "running")) {
          execution.status = "blocked";
          frame.diagnostics.push({ id: execution.id, kind: "violation" });
        } else {
          beginIteration(
            frame,
            execution,
            clock(frame, owner.clockId).originMs + owner.offsetMs + definition.startMs,
          );
        }
      }
      while (execution.status === "running" && execution.bodyId !== undefined) {
        const current = clock(frame, execution.bodyId),
          nextOriginMs = current.originMs + definition.everyMs;
        if (frame.atMs < nextOriginMs) {
          break;
        }
        spend(budget);
        cancel(frame, execution.bodyId);
        execution.iteration += 1;
        beginIteration(frame, execution, nextOriginMs);
      }
    }
  },
  exitLoop = (frame: Transaction, observation: Observation) => {
    const candidates = frame.loops.filter((execution) => {
      if (execution.status !== "waiting" && execution.status !== "running") {
        return false;
      }
      const owner = scope(frame, execution.scopeId),
        localMs = localTime(frame, owner) - owner.offsetMs;
      return execution.definition.until.some(
        (signal) => matches(signal, observation) && inWindow(signal, localMs),
      );
    });
    if (
      candidates.length > 1 ||
      (candidates.length > 0 && branchActions(frame, observation).length > 0)
    ) {
      frame.diagnostics.push({ id: "loop-exit", kind: "ambiguous" });
      return true;
    }
    const [execution] = candidates;
    if (execution === undefined) {
      return false;
    }
    const owner = scope(frame, execution.scopeId);
    if (execution.bodyId !== undefined) {
      cancel(frame, execution.bodyId);
    }
    execution.status = "exited";
    execution.bodyId = undefined;
    addScope(
      frame,
      JSON.stringify([execution.id, "exit"]),
      owner.clockId,
      localTime(frame, owner),
      owner.id,
      execution.definition.onExit,
    );
    return true;
  },
  deliver = (frame: Transaction) => {
    // Sort a fresh list so sparse replay ticks preserve chronological cue order.
    const ordered = frame.occurrences
      .flatMap((occurrence) => occurrence.points.map((point) => ({ occurrence, point })))
      // oxlint-disable-next-line unicorn/no-array-sort
      .sort(
        (left, right) =>
          dueTime(frame, left.occurrence) -
            left.point.beforeMs -
            dueTime(frame, right.occurrence) +
            right.point.beforeMs ||
          left.occurrence.definition.sourceOffset - right.occurrence.definition.sourceOffset,
      );
    for (const { occurrence, point } of ordered) {
      const owner = scope(frame, occurrence.scopeId),
        eventDueMs = dueTime(frame, occurrence),
        dueMs = eventDueMs - point.beforeMs;
      const activatedZero = activationPoint(
        frame,
        owner,
        occurrence.definition.atMs - point.beforeMs,
      );
      if (point.status === "pending" && (dueMs <= frame.atMs || activatedZero)) {
        point.status = "emitted";
        frame.cues.push({
          atMs: frame.atMs,
          beforeMs: point.beforeMs,
          bindingId: point.bindingId,
          dueMs,
          eventDueMs,
          eventId: occurrence.definition.id,
          occurrenceId: occurrence.id,
          scopeId: owner.id,
        });
      }
    }
  },
  settleBefore = (frame: Transaction, targetMs: number, budget: Budget) => {
    while (budget.remaining >= 0) {
      const deadlines = frame.occurrences.flatMap((occurrence) =>
        occurrence.points
          .filter((point) => point.status === "pending")
          .map((point) => dueTime(frame, occurrence) - point.beforeMs),
      );
      for (const execution of frame.loops) {
        if (execution.status === "waiting") {
          const owner = scope(frame, execution.scopeId);
          deadlines.push(
            clock(frame, owner.clockId).originMs + owner.offsetMs + execution.definition.startMs,
          );
        } else if (execution.status === "running" && execution.bodyId !== undefined) {
          deadlines.push(clock(frame, execution.bodyId).originMs + execution.definition.everyMs);
        }
      }
      const nextMs = Math.min(...deadlines);
      if (nextMs >= targetMs || !Number.isFinite(nextMs)) {
        break;
      }
      spend(budget);
      frame.atMs = Math.max(frame.atMs, nextMs);
      prepareLoops(frame, budget, true);
      updateBranches(frame);
      deliver(frame);
    }
    frame.atMs = targetMs;
    updateBranches(frame);
  },
  create = (document: Document, bindings: unknown = []): Immutable<Frame> =>
    freeze(
      {
        atMs: 0,
        bindings: timelinePlan.read(document, bindings),
        branches: [],
        cancelledScopes: [],
        cleared: false,
        clocks: [],
        cues: [],
        diagnostics: [],
        document,
        generation: 0,
        history: [],
        loops: [],
        occurrences: [],
        phaseId: undefined,
        running: false,
        scopes: [],
        serial: 0,
      },
      true,
    ),
  step = (previous: Immutable<Frame>, input: unknown): Immutable<Frame> => {
    const event = inputSchema.parse(input);
    if (event.atMs < previous.atMs) {
      throw new Error("Timeline clock must not regress");
    }
    return produce(previous, (frame) => {
      frame.cues = [];
      frame.diagnostics = [];
      frame.cancelledScopes = [];
      frame.cleared = false;
      if (event.kind !== "advance") {
        frame.atMs = event.atMs;
        clear(frame);
        return;
      }
      // Earlier deadlines precede this observation; equal-time work waits for control and sync.
      const budget = { remaining: 10_000 };
      settleBefore(frame, event.atMs, budget);
      for (const signal of event.signals) {
        updateBranches(frame);
        if (!control(frame, signal) && !exitLoop(frame, signal)) {
          // New scopes wait for this timestamp's parent syncs before starting zero-offset loops.
          prepareLoops(frame, budget, false);
          updateBranches(frame);
          if (!choose(frame, signal)) {
            synchronize(frame, signal);
          }
        }
        updateBranches(frame);
      }
      prepareLoops(frame, budget, true);
      updateBranches(frame);
      deliver(frame);
    });
  },
  upcoming = (frame: Immutable<Frame>, limit: number) => {
    const count = z.number().int().nonnegative().parse(limit),
      rows = frame.occurrences.flatMap((occurrence) => {
        const event = occurrence.definition,
          remainingMs = dueTime(frame, occurrence) - frame.atMs,
          active = remainingMs <= 0 && event.durationMs > 0,
          eligible = occurrence.points.some(
            (point) =>
              point.bindingId === undefined &&
              (point.status === "pending" || (point.status === "emitted" && remainingMs <= 0)),
          );
        if (
          !event.visible ||
          !eligible ||
          (remainingMs < 0 && !active) ||
          (active && remainingMs + event.durationMs <= 0)
        ) {
          return [];
        }
        return [
          {
            active,
            durationMs: event.durationMs,
            eventId: event.id,
            occurrenceId: occurrence.id,
            progress: active ? -remainingMs / event.durationMs : 0,
            remainingMs: active ? remainingMs + event.durationMs : remainingMs,
            scopeId: occurrence.scopeId,
          },
        ];
      });
    // Sort only the projection; rendering never changes branch, clock or cue state.
    // oxlint-disable-next-line unicorn/no-array-sort
    return rows.sort((left, right) => left.remainingMs - right.remainingMs).slice(0, count);
  },
  timelineRuntime = { create, step, upcoming };

export default timelineRuntime;
