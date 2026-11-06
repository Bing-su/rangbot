import { castDraft, freeze, produce } from "immer";
import type { Draft, Immutable } from "immer";
import { z } from "zod";

import type { timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";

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
interface SyncDestination {
  clockId: string;
  originMs: number;
  endMs: number;
  sourceOffset: number;
  signalOrder: number;
}
interface UpcomingRow {
  active: boolean;
  durationMs: number;
  eventId: string;
  occurrenceId: string;
  progress: number;
  remainingMs: number;
  scopeId: string;
}
interface Scope {
  id: string;
  clockId: string;
  offsetMs: number;
  activatedAtMs: number;
  parentId: string | undefined;
  resumeAtMs: number;
  sequenceId?: string;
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
  compiledFields = new WeakMap<object, readonly RegExp[]>(),
  matchesField = (field: Immutable<Signal>["fields"][string], value: string): boolean => {
    if (field.kind === "literal") {
      return field.values.includes(value);
    }
    let compiled = compiledFields.get(field);
    if (compiled === undefined) {
      compiled = field.values.map((source) =>
        RegExp(`^(?:${source})(?![\\s\\S])`, field.ignoreCase === true ? "i" : ""),
      );
      compiledFields.set(field, compiled);
    }
    return compiled.some((pattern) => pattern.test(value));
  },
  matches = (signal: Immutable<Signal>, observation: Observation) =>
    signal.kind === observation.kind &&
    Object.entries(signal.fields).every(([key, field]) => {
      if (!Object.hasOwn(observation.fields, key)) {
        return false;
      }
      const value = observation.fields[key];
      return value !== undefined && matchesField(field, value);
    }),
  inWindow = (signal: Immutable<Signal>, localMs: number) =>
    signal.atMs === undefined ||
    (localMs >= signal.atMs - signal.beforeMs &&
      (signal.afterMs === undefined || localMs < signal.atMs + signal.afterMs)),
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
    frame.atMs - clock(frame, owner.clockId).originMs,
  activationPoint = (frame: Immutable<Frame>, owner: Immutable<Scope>, offsetMs: number) =>
    owner.activatedAtMs === frame.atMs &&
    offsetMs === owner.resumeAtMs &&
    localTime(frame, owner) === owner.offsetMs + owner.resumeAtMs,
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
    resumeAtMs = 0,
  ) => {
    const owner: Scope = { activatedAtMs: frame.atMs, clockId, id, offsetMs, parentId, resumeAtMs };
    frame.scopes.push(owner);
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
    return owner;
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
  enter = (
    frame: Transaction,
    phase: Immutable<Document["phases"][number]>,
    resumeAtMs: number,
  ) => {
    if (frame.phaseId !== undefined) {
      const previous = frame.scopes.find((owner) => owner.parentId === fightScopeId(frame));
      if (previous !== undefined) {
        cancel(frame, previous.id);
      }
    }
    frame.serial += 1;
    const id = JSON.stringify(["phase", phase.id, frame.serial]);
    frame.phaseId = phase.id;
    frame.clocks.push({ id, originMs: frame.atMs - resumeAtMs });
    addScope(
      frame,
      id,
      id,
      0,
      fightScopeId(frame),
      phase.events,
      phase.branches,
      phase.loops,
      resumeAtMs,
    );
    if (resumeAtMs > 0) {
      skipPast(frame, id);
    }
  },
  phaseCandidates = (
    frame: Transaction,
    observation: Observation,
    previous: Draft<Scope> | undefined,
  ) => {
    return frame.document.phases.flatMap((phase) => {
      if (phase.id === frame.phaseId) {
        return [];
      }
      const offsets = new Set(
        phase.enter
          .filter(
            (signal) =>
              matches(signal, observation) &&
              (signal.resumeAtMs === undefined || frame.phaseId === undefined) &&
              (signal.from === undefined || signal.from === frame.phaseId) &&
              (signal.atMs === undefined ||
                (previous !== undefined && inWindow(signal, localTime(frame, previous)))),
          )
          .map((signal) => signal.resumeAtMs ?? 0),
      );
      return [...offsets].map((resumeAtMs) => ({ phase, resumeAtMs }));
    });
  },
  routePhase = (
    frame: Transaction,
    observation: Observation,
    lifecycle: string | undefined,
  ): boolean => {
    const previous = frame.scopes.find((owner) => owner.parentId === fightScopeId(frame));
    const candidates = phaseCandidates(frame, observation, previous);
    if (candidates.length > 1) {
      frame.diagnostics.push({ id: "phase", kind: "ambiguous" });
      return true;
    }
    const [candidate] = candidates;
    if (candidate !== undefined) {
      enter(frame, candidate.phase, candidate.resumeAtMs);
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
  control = (frame: Transaction, observation: Observation) => {
    const alreadyRunning = frame.running,
      lifecycle = ["zone-exit", "wipe", "finish", "boss-complete", "start"].find(
        (role) =>
          frame.document.lifecycle[role]?.some(
            (signal) =>
              (signal.from === undefined || signal.from === frame.phaseId) &&
              matches(signal, observation),
          ) === true,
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
    return routePhase(
      frame,
      observation,
      lifecycle === "start" && alreadyRunning ? undefined : lifecycle,
    );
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
  canSelectBranch = (branch: Draft<BranchExecution>, localMs: number): boolean =>
    (branch.status === "open" || branch.status === "selected") &&
    localMs >= branch.definition.openMs &&
    localMs < branch.definition.closeMs,
  branchActions = (
    frame: Transaction,
    observation: Observation,
    unresolved = new Set<string>(),
  ) => {
    const actions: {
      branch: Draft<BranchExecution>;
      option: Immutable<Branch["options"][number]> | undefined;
      resumeAtMs: number | undefined;
    }[] = [];
    for (const branch of frame.branches) {
      const owner = scope(frame, branch.scopeId),
        localMs = localTime(frame, owner) - owner.offsetMs;
      if (canSelectBranch(branch, localMs)) {
        for (const option of branch.definition.options) {
          if (
            branch.status === "selected" &&
            (option.fallback ||
              frame.history.find((item) => item.id === branch.id)?.optionId === option.id)
          ) {
            continue;
          }
          const offsets = new Set(
              option.when
                .filter(
                  (signal) =>
                    (branch.status !== "selected" || signal.resumeAtMs === undefined) &&
                    matches(signal, observation) &&
                    inWindow(signal, localMs),
                )
                .map((signal) => signal.resumeAtMs),
            ),
            prerequisites = option.requires.map(([branchId, optionId]) => {
              for (let index = frame.history.length - 1; index >= 0; index -= 1) {
                const choice = frame.history[index];
                if (choice?.branchId === branchId) {
                  return choice.optionId === undefined ? undefined : choice.optionId === optionId;
                }
              }
              return undefined;
            });
          if (
            offsets.size > 0 &&
            prerequisites.includes(undefined) &&
            !prerequisites.includes(false)
          ) {
            unresolved.add(branch.id);
          }
          if (prerequisites.every((result) => result === true)) {
            actions.push(...[...offsets].map((resumeAtMs) => ({ branch, option, resumeAtMs })));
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
        actions.push({ branch, option: undefined, resumeAtMs: undefined });
      }
    }
    return actions;
  },
  applyBranchAction = (
    frame: Transaction,
    action: ReturnType<typeof branchActions>[number],
  ): boolean => {
    const { branch, option, resumeAtMs } = action,
      owner = scope(frame, branch.scopeId),
      offset = resumeAtMs ?? 0;
    if (branch.status === "selected" && option !== undefined) {
      frame.diagnostics.push({ id: branch.id, kind: "ambiguous" });
      return true;
    }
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
      localTime(frame, owner) - offset,
      owner.id,
      option === undefined
        ? (branch.definition.merge?.events ?? [])
        : option.events.filter((event) => resumeAtMs === undefined || event.atMs > offset),
      [],
      option?.loops ?? [],
      offset,
    );
    if (resumeAtMs !== undefined) {
      skipPast(frame, childId);
    }
    return true;
  },
  choose = (frame: Transaction, observation: Observation) => {
    const unresolved = new Set<string>(),
      actions = branchActions(frame, observation, unresolved);
    if (actions.length > 1) {
      frame.diagnostics.push({ id: "branch", kind: "ambiguous" });
      return true;
    }
    const [action] = actions;
    if (action === undefined) {
      for (const id of unresolved) {
        frame.diagnostics.push({ id, kind: "unresolved" });
      }
      return unresolved.size > 0;
    }
    return applyBranchAction(frame, action);
  },
  startSequences = (frame: Transaction, observation: Observation) => {
    const started = new Set<string>(),
      phase = frame.document.phases.find((item) => item.id === frame.phaseId),
      parent = frame.scopes.find((owner) => owner.parentId === fightScopeId(frame));
    if (phase === undefined || parent === undefined) {
      return started;
    }
    const matchesOn = phase.sequences.filter((sequence) =>
      sequence.on.some((signal) => matches(signal, observation)),
    );
    for (const sequence of matchesOn) {
      const previous = frame.scopes.find(
        (owner) => owner.parentId === parent.id && owner.sequenceId === sequence.id,
      );
      if (previous !== undefined) {
        cancel(frame, previous.id);
      }
      frame.serial += 1;
      const id = JSON.stringify(["sequence", sequence.id, frame.serial]);
      // Each execution owns its clock so a restart or sync cannot move its siblings.
      frame.clocks.push({ id, originMs: frame.atMs });
      addScope(frame, id, id, 0, parent.id, sequence.events).sequenceId = sequence.id;
      started.add(id);
    }
    return started;
  },
  compareSyncDestinations = (left: SyncDestination, right: SyncDestination) => {
    if (left.endMs !== right.endMs) {
      return left.endMs - right.endMs;
    }
    return left.sourceOffset - right.sourceOffset || left.signalOrder - right.signalOrder;
  },
  syncDestinations = (
    frame: Transaction,
    observation: Observation,
    started: ReadonlySet<string>,
  ) => {
    const destinations = new Map<string, SyncDestination>();
    // Retain completed rows for display duration, but stop listening once their schedule ends.
    const pending = new Set(
      frame.occurrences
        .filter((item) => item.points.some((point) => point.status === "pending"))
        .map((item) => item.scopeId),
    );
    for (const occurrence of frame.occurrences) {
      const owner = scope(frame, occurrence.scopeId),
        eligible =
          owner.sequenceId === undefined || (!started.has(owner.id) && pending.has(owner.id));
      for (const [signalOrder, signal] of occurrence.definition.syncs.entries()) {
        if (
          eligible &&
          signal.atMs !== undefined &&
          matches(signal, observation) &&
          inWindow(signal, localTime(frame, owner) - owner.offsetMs)
        ) {
          const originMs = frame.atMs - owner.offsetMs - signal.atMs,
            key = JSON.stringify([owner.clockId, originMs]),
            candidate = {
              clockId: owner.clockId,
              originMs,
              endMs:
                clock(frame, owner.clockId).originMs +
                owner.offsetMs +
                signal.atMs +
                (signal.afterMs ?? Number.POSITIVE_INFINITY),
              sourceOffset: occurrence.definition.sourceOffset,
              signalOrder,
            },
            previous = destinations.get(key);
          if (previous === undefined || compareSyncDestinations(candidate, previous) < 0) {
            destinations.set(key, candidate);
          }
        }
      }
    }
    return destinations;
  },
  selectSyncDestination = (destinations: Map<string, SyncDestination>) => {
    // The source policy is earliest window end, then declaration order, within one clock.
    let destination: SyncDestination | undefined;
    for (const candidate of destinations.values()) {
      if (destination === undefined || compareSyncDestinations(candidate, destination) < 0) {
        destination = candidate;
      }
    }
    return destination;
  },
  synchronize = (frame: Transaction, observation: Observation, started: ReadonlySet<string>) => {
    const destinations = syncDestinations(frame, observation, started);
    if (new Set([...destinations.values()].map((item) => item.clockId)).size > 1) {
      frame.diagnostics.push({ id: "sync", kind: "ambiguous" });
      return;
    }
    const destination = selectSyncDestination(destinations);
    if (destination === undefined) {
      return;
    }
    const current = frame.clocks.find((item) => item.id === destination.clockId);
    if (current === undefined) {
      throw new Error("Missing synchronization clock");
    }
    const beforeMs = frame.atMs - current.originMs,
      afterMs = frame.atMs - destination.originMs;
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
  advanceIterations = (
    frame: Transaction,
    execution: Draft<LoopExecution>,
    budget: Budget,
  ): void => {
    const { definition } = execution;
    while (execution.status === "running" && execution.bodyId !== undefined) {
      const current = clock(frame, execution.bodyId),
        nextOriginMs = current.originMs + definition.everyMs;
      if (frame.atMs < nextOriginMs) {
        break;
      }
      spend(budget);
      cancel(frame, execution.bodyId);
      execution.iteration += 1;
      if (execution.iteration === definition.count) {
        execution.status = "exited";
        execution.bodyId = undefined;
      } else {
        beginIteration(frame, execution, nextOriginMs);
      }
    }
  },
  prepareLoops = (frame: Transaction, budget: Budget, activateNewScopes: boolean) => {
    // A forward correction can cross several starts. Settle an active body first.
    // Then evaluate the crossed starts in clock order.
    const nominalStart = (execution: LoopExecution) => {
        const owner = scope(frame, execution.scopeId);
        return clock(frame, owner.clockId).originMs + owner.offsetMs + execution.definition.startMs;
      },
      ordered = frame.loops
        .filter((execution) => execution.status === "waiting" || execution.status === "running")
        // oxlint-disable-next-line unicorn/no-array-sort
        .sort(
          (left, right) =>
            Number(right.status === "running") - Number(left.status === "running") ||
            nominalStart(left) - nominalStart(right) ||
            left.definition.sourceOffset - right.definition.sourceOffset,
        );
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
            localMs >= signal.atMs + signal.afterMs,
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
      advanceIterations(frame, execution, budget);
    }
  },
  exitLoop = (frame: Transaction, observation: Observation) => {
    const candidates = frame.loops.filter((execution) => {
      if (execution.status !== "waiting" && execution.status !== "running") {
        return false;
      }
      if (
        execution.bodyId !== undefined &&
        execution.iteration + 1 === execution.definition.count &&
        frame.atMs >= clock(frame, execution.bodyId).originMs + execution.definition.everyMs
      ) {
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
    if (execution.bodyId !== undefined) {
      cancel(frame, execution.bodyId);
    }
    execution.status = "exited";
    execution.bodyId = undefined;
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
  processSignal = (frame: Transaction, signal: Observation, budget: Budget): void => {
    updateBranches(frame);
    if (!control(frame, signal)) {
      const started = startSequences(frame, signal);
      if (!exitLoop(frame, signal)) {
        // New scopes wait for this timestamp's parent syncs before starting zero-offset loops.
        prepareLoops(frame, budget, false);
        updateBranches(frame);
        if (!choose(frame, signal)) {
          synchronize(frame, signal, started);
        }
      }
    }
    updateBranches(frame);
  },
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
        processSignal(frame, signal, budget);
      }
      prepareLoops(frame, budget, true);
      updateBranches(frame);
      deliver(frame);
    });
  },
  previewLoop = (
    frame: Immutable<Frame>,
    execution: Immutable<LoopExecution>,
    includes?: (eventId: string) => boolean,
  ): UpcomingRow[] => {
    if (execution.status !== "waiting" && execution.status !== "running") {
      return [];
    }
    const running = execution.status === "running" && execution.bodyId !== undefined,
      iteration = running ? execution.iteration + 1 : 0;
    if (execution.definition.count !== undefined && iteration >= execution.definition.count) {
      return [];
    }
    const parent = scope(frame, execution.scopeId),
      originMs = running
        ? clock(frame, execution.bodyId).originMs + execution.definition.everyMs
        : clock(frame, parent.clockId).originMs + parent.offsetMs + execution.definition.startMs,
      scopeId = JSON.stringify([execution.id, iteration]);
    // shortcut: Preview one pending iteration; expand by horizon if short cycles need more rows.
    return execution.definition.events.flatMap((event) => {
      const dueMs = originMs + event.atMs,
        remainingMs = dueMs - frame.atMs;
      if (
        !event.visible ||
        includes?.(event.id) === false ||
        remainingMs < 0 ||
        Math.abs(dueMs) > Number.MAX_SAFE_INTEGER
      ) {
        return [];
      }
      return [
        {
          active: false,
          durationMs: event.durationMs,
          eventId: event.id,
          occurrenceId: JSON.stringify([frame.generation, scopeId, event.id]),
          progress: 0,
          remainingMs,
          scopeId,
        },
      ];
    });
  },
  upcoming = (frame: Immutable<Frame>, limit: number, includes?: (eventId: string) => boolean) => {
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
          includes?.(event.id) === false ||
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
    if (count === 0) {
      return [];
    }
    rows.push(...frame.loops.flatMap((execution) => previewLoop(frame, execution, includes)));
    // Sort only the projection; rendering never changes branch, clock or cue state.
    // oxlint-disable-next-line unicorn/no-array-sort
    return rows.sort((left, right) => left.remainingMs - right.remainingMs).slice(0, count);
  },
  timelineRuntime = { create, step, upcoming };

export { timelineRuntime };
