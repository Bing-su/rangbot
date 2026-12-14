import { castDraft, freeze, produce } from "immer";
import type { Draft, Immutable } from "immer";
import { z } from "zod";

import { completion, historyMs } from "./timeline-completions";
import { timelinePlan } from "./timeline-plan";
import { compileSignalPattern, sameSignalLiteral } from "./timeline-signal";
import { timelineState } from "./timeline-state";
import type {
  Branch,
  BranchExecution,
  Budget,
  Document,
  Event,
  Frame,
  Loop,
  LoopExecution,
  Scope,
  Signal,
  SyncDestination,
  Transaction,
} from "./timeline-state";
import { inWindow, windowBounds } from "./timeline-time";
import { timelineUpcoming } from "./timeline-upcoming";

type Observation = z.infer<typeof observationSchema>;
type RegexField = Extract<Immutable<Signal>["fields"][string], { kind: "regex" }>;

const { clock, scope, dueTime } = timelineState,
  { upcoming } = timelineUpcoming,
  time = z.number().finite().nonnegative().max(Number.MAX_SAFE_INTEGER),
  observationSchema = z.strictObject({
    fields: z.record(z.string().nonempty(), z.string()),
    kind: z.string().nonempty(),
  }),
  inputSchema = z.discriminatedUnion("kind", [
    z.strictObject({
      atMs: time,
      sequence: z.number().int().nonnegative().optional(),
      kind: z.literal("advance"),
      signals: z.array(observationSchema),
    }),
    z.strictObject({
      atMs: time,
      sequence: z.number().int().nonnegative().optional(),
      kind: z.enum(["reset", "sourceLost"]),
    }),
  ]),
  trace = (
    frame: Transaction,
    kind: Frame["trace"][number]["kind"],
    id: string,
    atMs = frame.atMs,
  ) => {
    if (frame.traceEnabled) {
      frame.trace.push({ kind, id, atMs, inputSequence: frame.inputSequence });
    }
  },
  compiledFields = new WeakMap<object, readonly RegExp[]>(),
  matchesPattern = (field: RegexField, value: string): boolean => {
    let compiled = compiledFields.get(field);
    if (compiled === undefined) {
      compiled = field.values.map((source) =>
        compileSignalPattern(source, field.ignoreCase === true),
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
      if (value === undefined) {
        return false;
      }
      return field.kind === "literal"
        ? field.values.some((term) => sameSignalLiteral(signal.kind, key, term, value))
        : matchesPattern(field, value);
    }),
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
        openingSyncs: castDraft(
          [
            ...definition.syncs.map(({ signal }) => signal),
            ...definition.events.flatMap(({ syncs }) => syncs),
          ].filter((signal) => signal.atMs === 0 && signal.beforeMs > 0),
        ),
        scopeId: id,
        status: "waiting",
      });
    }
    return owner;
  },
  cancel = (frame: Transaction, id: string) => {
    trace(frame, "cancel", id);
    const removed = new Set([id]);
    for (const owner of frame.scopes) {
      if (owner.parentId !== undefined && removed.has(owner.parentId)) {
        removed.add(owner.id);
      }
    }
    frame.cancelledScopes.push(
      ...[...removed].map((scopeId) => ({ atMs: frame.atMs, id: scopeId })),
    );
    const retained: Transaction["occurrences"] = [];
    for (const occurrence of frame.occurrences) {
      if (!removed.has(occurrence.scopeId)) {
        retained.push(occurrence);
        continue;
      }
      const item = completion(frame, occurrence);
      if (item !== undefined) {
        frame.closedCompletions.push(item);
      }
    }
    frame.occurrences = retained;
    frame.scopes = frame.scopes.filter((owner) => !removed.has(owner.id));
    frame.branches = frame.branches.filter((item) => !removed.has(item.scopeId));
    frame.loops = frame.loops.filter((item) => !removed.has(item.scopeId));
    const used = new Set(frame.scopes.map((owner) => owner.clockId));
    frame.clocks = frame.clocks.filter((item) => used.has(item.id));
  },
  clear = (frame: Transaction) => {
    for (const owner of frame.scopes) {
      trace(frame, "cancel", owner.id);
    }
    frame.cancelledScopes.push(
      ...frame.scopes.map((owner) => ({ atMs: frame.atMs, id: owner.id })),
    );
    frame.cleared = true;
    frame.closedCompletions = [];
    frame.clocks = [];
    frame.scopes = [];
    frame.occurrences = [];
    frame.branches = [];
    frame.history = [];
    frame.loops = [];
    frame.phaseId = undefined;
    frame.running = false;
    frame.awaitingSync = false;
    frame.timelineError = undefined;
  },
  start = (frame: Transaction) => {
    clear(frame);
    frame.generation += 1;
    frame.running = true;
    frame.clocks.push({ id: "fight", originMs: frame.atMs, originBasis: "observed" });
    const owner = addScope(
      frame,
      fightScopeId(frame),
      "fight",
      0,
      undefined,
      frame.document.events,
    );
    owner.phaseSyncs = castDraft(frame.document.syncs);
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
          trace(frame, "skip", occurrence.definition.id);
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
    joinedChoiceId: string | undefined,
    entrySyncs: readonly Immutable<Signal>[] = [],
    originBasis: "observed" | "scheduled" = "observed",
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
    trace(
      frame,
      "transition",
      phase.id,
      originBasis === "scheduled" ? frame.atMs - resumeAtMs : frame.atMs,
    );
    frame.clocks.push({ id, originMs: frame.atMs - resumeAtMs, originBasis });
    const owner = addScope(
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
    if (joinedChoiceId !== undefined) {
      owner.joinedChoiceId = joinedChoiceId;
    }
    owner.entrySyncs = castDraft(entrySyncs);
    owner.phaseSyncs = castDraft(phase.syncs);
    if (resumeAtMs > 0) {
      skipPast(frame, id);
    }
  },
  phaseDeadline = (frame: Immutable<Frame>) => {
    const owner = frame.scopes.find((value) => value.parentId === fightScopeId(frame));
    if (owner === undefined || frame.phaseId === undefined) {
      return undefined;
    }
    const next = timelineState.scheduledPhase(frame.document, frame.phaseId);
    if (next !== undefined) {
      return { ...next, dueMs: clock(frame, owner.clockId).originMs + next.afterMs };
    }
    return undefined;
  },
  advancePhase = (frame: Transaction, budget: Budget) => {
    let deadline = phaseDeadline(frame);
    while (deadline !== undefined && deadline.dueMs <= frame.atMs) {
      spend(budget);
      // Sparse ticks enter at the logical deadline; forward syncs skip crossed work in the next phase.
      // Retain the late half of the observed jump window, e.g. a cast received after its timer.
      enter(
        frame,
        deadline.phase,
        frame.atMs - deadline.dueMs,
        deadline.joinedChoiceId,
        deadline.entrySyncs,
        "scheduled",
      );
      deadline = phaseDeadline(frame);
    }
  },
  canResume = (frame: Transaction) => {
    const active = frame.document.phases.find((phase) => phase.id === frame.phaseId);
    if (active === undefined) {
      return true;
    }
    // A control-only waiting step has no schedule or timed progression to interrupt.
    return (
      active.events.length === 0 &&
      active.syncs.length === 0 &&
      active.sequences.length === 0 &&
      active.branches.length === 0 &&
      active.loops.length === 0 &&
      !frame.document.choices.some((choice) => choice.stepId === active.id) &&
      timelineState.scheduledPhase(frame.document, active.id) === undefined
    );
  },
  phaseCandidates = (
    frame: Transaction,
    observation: Observation,
    previous: Draft<Scope> | undefined,
  ) => {
    const resumable = canResume(frame),
      activeChoice = frame.document.choices.find((choice) => choice.stepId === frame.phaseId),
      closedThrough =
        previous === undefined
          ? undefined
          : clock(frame, previous.clockId).elapsedBeforeCorrectionMs;
    return frame.document.phases.flatMap((phase) => {
      const choiceOption = activeChoice?.options.some((option) => option.id === phase.id) === true;
      const matchesForPhase = phase.enter.filter(
        (signal) =>
          matches(signal, observation) &&
          (phase.id !== frame.phaseId || (signal.from === phase.id && signal.atMs !== undefined)) &&
          (signal.resumeAtMs === undefined || signal.from !== undefined || resumable) &&
          (signal.from === undefined || signal.from === frame.phaseId) &&
          (!choiceOption ||
            closedThrough === undefined ||
            closedThrough < windowBounds(signal).endMs) &&
          (signal.atMs === undefined ||
            (previous !== undefined && inWindow(signal, localTime(frame, previous)))),
      );
      const offsets = new Set(matchesForPhase.map((signal) => signal.resumeAtMs ?? 0));
      const joinedChoiceId = matchesForPhase.find(
        (signal) => signal.joinedChoiceId !== undefined,
      )?.joinedChoiceId;
      return [...offsets].map((resumeAtMs) => ({ phase, resumeAtMs, joinedChoiceId }));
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
      enter(frame, candidate.phase, candidate.resumeAtMs, candidate.joinedChoiceId);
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
    if (!frame.running && observation.kind === "InCombat") {
      frame.awaitingSync =
        observation.fields.inGameCombat === "1" &&
        frame.document.lifecycle.start?.some(
          (signal) => signal.kind === "InCombat" && signal.fields.isGameEntering !== undefined,
        ) === true;
    }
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
      frame.diagnostics = [];
      return true;
    }
    if (frame.timelineError !== undefined) {
      return true;
    }
    const resumes =
      lifecycle === undefined &&
      !frame.running &&
      frame.document.phases.some((phase) =>
        phase.enter.some(
          (signal) =>
            signal.resumeAtMs !== undefined &&
            signal.from === undefined &&
            matches(signal, observation),
        ),
      );
    if (!frame.running && (lifecycle === "start" || resumes)) {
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
              const selected = timelineState.latestOptionId(frame, branchId);
              return selected === undefined ? undefined : selected === optionId;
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
    trace(
      frame,
      "transition",
      option === undefined
        ? `${branch.definition.id}/merge`
        : `${branch.definition.id}/${option.id}`,
    );
    const choice = frame.history.find((item) => item.id === branch.id);
    if (choice !== undefined && option !== undefined) {
      choice.optionId = option.id;
    }
    const child = addScope(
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
    child.phaseSyncs = castDraft(option?.syncs ?? branch.definition.merge?.syncs ?? []);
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
      trace(frame, "transition", sequence.id);
      // Each execution owns its clock so a restart or sync cannot move its siblings.
      frame.clocks.push({ id, originMs: frame.atMs, originBasis: "observed" });
      const owner = addScope(frame, id, id, 0, parent.id, sequence.events);
      owner.sequenceId = sequence.id;
      owner.phaseSyncs = [...sequence.syncs];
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
    const sources = [
      ...frame.scopes.flatMap((owner) =>
        (owner.phaseSyncs ?? []).map((sync) => ({
          definitionId: owner.sequenceId ?? frame.phaseId ?? "fight",
          scopeId: owner.id,
          sourceOffset: sync.sourceOffset,
          syncs: [sync.signal],
        })),
      ),
      ...frame.occurrences.map((occurrence) => ({
        definitionId: occurrence.definition.id,
        scopeId: occurrence.scopeId,
        sourceOffset: occurrence.definition.sourceOffset,
        syncs: occurrence.definition.syncs,
      })),
      ...frame.scopes
        .filter((owner) => owner.entrySyncs !== undefined)
        .map((owner) => ({
          definitionId: frame.phaseId ?? "fight",
          scopeId: owner.id,
          sourceOffset: 0,
          syncs: owner.entrySyncs ?? [],
        })),
    ];
    for (const source of sources) {
      const owner = scope(frame, source.scopeId),
        eligible =
          owner.sequenceId === undefined || (!started.has(owner.id) && pending.has(owner.id));
      for (const [signalOrder, signal] of source.syncs.entries()) {
        if (
          eligible &&
          signal.atMs !== undefined &&
          matches(signal, observation) &&
          inWindow(signal, localTime(frame, owner) - owner.offsetMs)
        ) {
          const originMs = frame.atMs - owner.offsetMs - signal.atMs,
            key = JSON.stringify([owner.clockId, originMs]),
            candidate = {
              definitionId: source.definitionId,
              clockId: owner.clockId,
              originMs,
              endMs:
                clock(frame, owner.clockId).originMs + owner.offsetMs + windowBounds(signal).endMs,
              sourceOffset: source.sourceOffset,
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
  consumeEntrySyncs = (
    frame: Transaction,
    clockId: string,
    observation: Observation,
    clockMoved: boolean,
  ) => {
    for (const owner of frame.scopes) {
      if (
        owner.clockId === clockId &&
        owner.entrySyncs !== undefined &&
        (clockMoved ||
          owner.entrySyncs.some((signal) => {
            const localMs = localTime(frame, owner) - owner.offsetMs;
            // A matching anchor contributes to a no-op only at its target time.
            return (
              signal.atMs === localMs && inWindow(signal, localMs) && matches(signal, observation)
            );
          }))
      ) {
        delete owner.entrySyncs;
      }
    }
  },
  skipCrossedCues = (frame: Transaction, clockId: string, beforeMs: number, afterMs: number) => {
    for (const occurrence of frame.occurrences) {
      const owner = scope(frame, occurrence.scopeId);
      for (const point of occurrence.points) {
        const dueMs = owner.offsetMs + occurrence.definition.atMs - point.beforeMs;
        if (
          owner.clockId === clockId &&
          point.status === "pending" &&
          dueMs >= beforeMs &&
          dueMs < afterMs
        ) {
          point.status = "skipped";
          trace(frame, "skip", occurrence.definition.id);
          frame.diagnostics.push({
            id: JSON.stringify([occurrence.id, point.bindingId]),
            kind: "skipped",
          });
        }
      }
    }
  },
  synchronize = (frame: Transaction, observation: Observation, started: ReadonlySet<string>) => {
    const destinations = syncDestinations(frame, observation, started);
    if (new Set([...destinations.values()].map((item) => item.clockId)).size > 1) {
      frame.diagnostics.push({ id: "sync", kind: "ambiguous" });
      return true;
    }
    const destination = selectSyncDestination(destinations);
    if (destination === undefined) {
      return false;
    }
    const current = frame.clocks.find((item) => item.id === destination.clockId);
    if (current === undefined) {
      throw new Error("Missing synchronization clock");
    }
    const beforeMs = frame.atMs - current.originMs,
      afterMs = frame.atMs - destination.originMs;
    if (frame.traceEnabled) {
      frame.trace.push({
        kind: "sync",
        id: destination.definitionId,
        atMs: frame.atMs,
        inputSequence: frame.inputSequence,
        previousOriginMs: current.originMs,
        originMs: destination.originMs,
      });
    }
    consumeEntrySyncs(frame, current.id, observation, beforeMs !== afterMs);
    if (afterMs < beforeMs) {
      // A correction can move the clock but cannot undo a choice window's expiry.
      current.elapsedBeforeCorrectionMs = Math.max(
        current.elapsedBeforeCorrectionMs ?? 0,
        beforeMs,
      );
    }
    current.originMs = destination.originMs;
    current.originBasis = "observed";
    skipCrossedCues(frame, current.id, beforeMs, afterMs);
    return true;
  },
  beginIteration = (
    frame: Transaction,
    execution: Draft<LoopExecution>,
    originMs: number,
    originBasis: "scheduled" | "observed" = "scheduled",
  ) => {
    trace(frame, "transition", execution.definition.id, originMs);
    const id = JSON.stringify([execution.id, execution.iteration]);
    execution.bodyId = id;
    execution.status = "running";
    frame.clocks.push({ id, originMs, originBasis });
    const owner = addScope(
      frame,
      id,
      id,
      0,
      execution.scopeId,
      execution.definition.events,
      execution.definition.branches,
    );
    owner.phaseSyncs = castDraft(execution.definition.syncs);
    skipPast(frame, id);
    updateBranches(frame);
  },
  matchesEarlyLoopStart = (frame: Transaction, loop: LoopExecution, observation: Observation) => {
    if (
      loop.openingSyncs.length === 0 ||
      (loop.status !== "waiting" && loop.status !== "running")
    ) {
      return false;
    }
    const { definition, bodyId } = loop;
    if (bodyId !== undefined && loop.iteration + 1 === definition.count) {
      return false;
    }
    const owner = scope(frame, loop.scopeId);
    const origin =
      bodyId === undefined
        ? clock(frame, owner.clockId).originMs + owner.offsetMs + definition.startMs
        : clock(frame, bodyId).originMs + definition.everyMs;
    const relativeMs = frame.atMs - origin;
    return (
      relativeMs < 0 &&
      loop.openingSyncs.some(
        (signal) => inWindow(signal, relativeMs) && matches(signal, observation),
      )
    );
  },
  earlyLoopStart = (frame: Transaction, observation: Observation, budget: Budget) => {
    if (frame.loops.length === 0) {
      return;
    }
    const running = frame.loops.find((loop) => loop.status === "running");
    const candidates = (running === undefined ? frame.loops : [running]).filter((loop) =>
      matchesEarlyLoopStart(frame, loop, observation),
    );
    const [loop] = candidates;
    if (candidates.length > 1) {
      frame.diagnostics.push({ id: "sync", kind: "ambiguous" });
    } else if (loop !== undefined) {
      spend(budget);
      if (loop.bodyId !== undefined) {
        cancel(frame, loop.bodyId);
        loop.iteration += 1;
      }
      beginIteration(frame, loop, frame.atMs, "observed");
    }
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
            localMs >= windowBounds(signal).endMs,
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
  pendingDeadlines = (frame: Immutable<Frame>) => {
    const deadlines = frame.occurrences.flatMap((occurrence) =>
      occurrence.points
        .filter((point) => point.status === "pending")
        .map((point) => dueTime(frame, occurrence) - point.beforeMs),
    );
    const transition = phaseDeadline(frame);
    if (transition !== undefined) {
      deadlines.push(transition.dueMs);
    }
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
    return deadlines;
  },
  settleBefore = (frame: Transaction, targetMs: number, budget: Budget) => {
    while (budget.remaining >= 0) {
      const nextMs = Math.min(...pendingDeadlines(frame));
      if (nextMs >= targetMs || !Number.isFinite(nextMs)) {
        break;
      }
      spend(budget);
      frame.atMs = Math.max(frame.atMs, nextMs);
      advancePhase(frame, budget);
      prepareLoops(frame, budget, true);
      updateBranches(frame);
      deliver(frame);
    }
    frame.atMs = targetMs;
    const cutoff = targetMs - historyMs;
    if (frame.closedCompletions.some((item) => item.atMs <= cutoff)) {
      frame.closedCompletions = frame.closedCompletions.filter((item) => item.atMs > cutoff);
    }
    updateBranches(frame);
  },
  create = (
    document: Document,
    bindings: readonly unknown[] = [],
    options: { trace?: boolean } = {},
  ): Immutable<Frame> =>
    freeze(
      {
        traceEnabled: options.trace === true,
        trace: [],
        inputSequence: undefined,
        atMs: 0,
        bindings: timelinePlan.read(document, bindings),
        branches: [],
        cancelledScopes: [],
        cleared: false,
        closedCompletions: [],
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
        awaitingSync: false,
        timelineError: undefined,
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
        const deadline = phaseDeadline(frame);
        const canOpenIterations = deadline === undefined || deadline.dueMs > frame.atMs;
        if (canOpenIterations) {
          // New scopes wait for this timestamp's parent syncs before starting zero-offset loops.
          prepareLoops(frame, budget, false);
          updateBranches(frame);
        }
        // A sync can keep the current step active. Let settlement decide which loops to open.
        if (!choose(frame, signal) && !synchronize(frame, signal, started) && canOpenIterations) {
          earlyLoopStart(frame, signal, budget);
        }
      }
    }
    updateBranches(frame);
  },
  suspendOnFault = (frame: Transaction) => {
    if (frame.timelineError !== undefined) {
      return;
    }
    const fault = frame.diagnostics.find(
      (item) => (item.kind === "ambiguous" && item.id !== "sync") || item.kind === "violation",
    );
    if (fault?.kind !== "ambiguous" && fault?.kind !== "violation") {
      return;
    }
    const root = frame.scopes.find((owner) => owner.parentId === undefined);
    for (const child of frame.scopes.filter((owner) => owner.parentId === root?.id)) {
      cancel(frame, child.id);
    }
    frame.occurrences = [];
    frame.phaseId = undefined;
    frame.timelineError = { kind: fault.kind, id: fault.id };
    // Encounter triggers keep their lifecycle owner; only timeline work is suspended.
    frame.cues = [];
  },
  step = (
    previous: Immutable<Frame>,
    // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Validate observations before advancing the runtime clock.
    input: unknown,
    options: { deferSettlement?: boolean; resetBeforeSignals?: boolean } = {},
  ): Immutable<Frame> => {
    const event = inputSchema.parse(input);
    if (event.atMs < previous.atMs) {
      throw new Error("Timeline clock must not regress");
    }
    const reset = event.kind !== "advance" || options.resetBeforeSignals === true;
    return produce(previous, (frame) => {
      Object.assign(frame, {
        trace: [],
        inputSequence: event.sequence,
        cues: [],
        diagnostics: [],
        cancelledScopes: [],
        cleared: false,
      });
      if (reset) {
        frame.atMs = event.atMs;
        clear(frame);
      }
      if (event.kind !== "advance") {
        return;
      }
      // Earlier deadlines precede this observation; equal-time work waits for control and sync.
      const budget = { remaining: 10_000 };
      if (!reset) {
        settleBefore(frame, event.atMs, budget);
      }
      suspendOnFault(frame);
      for (const signal of event.signals) {
        processSignal(frame, signal, budget);
        suspendOnFault(frame);
      }
      if (options.deferSettlement === true) {
        return;
      }
      advancePhase(frame, budget);
      prepareLoops(frame, budget, true);
      updateBranches(frame);
      suspendOnFault(frame);
      deliver(frame);
    });
  },
  timelineRuntime = { create, step, upcoming, project: timelineUpcoming.project };

export { timelineRuntime };
