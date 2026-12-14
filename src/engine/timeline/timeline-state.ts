import type { Draft, Immutable } from "immer";

import type { timelineDocument } from "./timeline-document";
import type { timelinePlan } from "./timeline-plan";

type Document = ReturnType<typeof timelineDocument.read>;
type Event = Document["events"][number];
type Signal = Event["syncs"][number];
type Branch = Document["phases"][number]["branches"][number];
type Loop = Document["phases"][number]["loops"][number];
interface Clock {
  id: string;
  originMs: number;
  originBasis: "observed" | "scheduled";
  elapsedBeforeCorrectionMs?: number;
}
interface SyncDestination {
  definitionId: string;
  clockId: string;
  originMs: number;
  endMs: number;
  sourceOffset: number;
  signalOrder: number;
}
interface UpcomingRow {
  loop?: { id: string; iteration: number; total: number | undefined; scheduled: boolean };
  previewPhaseScopeId?: string;
  originBasis: "observed" | "scheduled" | "unknown";
  route: "common" | "selected" | "unresolved";
  active: boolean;
  durationMs: number;
  eventId: string;
  occurrenceId: string;
  progress: number;
  remainingMs: number;
  scopeId: string;
}
interface Scope {
  joinedChoiceId?: string;
  id: string;
  clockId: string;
  offsetMs: number;
  activatedAtMs: number;
  parentId: string | undefined;
  resumeAtMs: number;
  sequenceId?: string;
  entrySyncs?: Signal[];
  phaseSyncs?: { sourceOffset: number; signal: Signal }[];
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
  openingSyncs: readonly Signal[];
  status: "waiting" | "running" | "exited" | "blocked";
  iteration: number;
  bodyId: string | undefined;
  missedExit: boolean;
}
interface Budget {
  remaining: number;
}
interface Frame {
  traceEnabled: boolean;
  trace: {
    atMs: number;
    inputSequence: number | undefined;
    kind: "transition" | "sync" | "cancel" | "skip";
    id: string;
    previousOriginMs?: number;
    originMs?: number;
  }[];
  inputSequence: number | undefined;
  document: Immutable<Document>;
  bindings: Immutable<ReturnType<typeof timelinePlan.read>>;
  atMs: number;
  generation: number;
  serial: number;
  running: boolean;
  awaitingSync: boolean;
  timelineError: { kind: "ambiguous" | "violation"; id: string } | undefined;
  cleared: boolean;
  phaseId: string | undefined;
  clocks: Clock[];
  scopes: Scope[];
  occurrences: Occurrence[];
  closedCompletions: { id: string; eventId: string; atMs: number }[];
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

const clock = (frame: Immutable<Frame>, id: string) => {
  const found = frame.clocks.find((item) => item.id === id);
  if (found === undefined) {
    throw new Error(`Missing clock: ${id}`);
  }
  return found;
};

const scope = (frame: Immutable<Frame>, id: string) => {
  const found = frame.scopes.find((item) => item.id === id);
  if (found === undefined) {
    throw new Error(`Missing scope: ${id}`);
  }
  return found;
};

function latestOptionId(frame: Immutable<Frame>, branchId: string): string | undefined {
  for (let index = frame.history.length - 1; index >= 0; index -= 1) {
    const choice = frame.history[index];
    if (choice?.branchId === branchId) {
      // An unresolved execution supersedes any earlier selection for this branch.
      return choice.optionId;
    }
  }
  return undefined;
}

const dueTime = (frame: Immutable<Frame>, occurrence: Immutable<Occurrence>) => {
  const owner = scope(frame, occurrence.scopeId),
    dueMs = clock(frame, owner.clockId).originMs + owner.offsetMs + occurrence.definition.atMs;
  if (Math.abs(dueMs) > Number.MAX_SAFE_INTEGER) {
    throw new RangeError("Predicted timeline time is outside the safe range");
  }
  return dueMs;
};

const scheduledPhase = (document: Immutable<Document>, from: string | undefined) => {
  if (from === undefined || !Object.hasOwn(document.scheduledPhases, from)) {
    return undefined;
  }
  const transition = document.scheduledPhases[from];
  const phase = transition === undefined ? undefined : document.phases[transition.phaseIndex];
  if (transition === undefined || phase === undefined) {
    throw new Error(`Missing scheduled phase for ${from}`);
  }
  return {
    phase,
    joinedChoiceId: transition.joinedChoiceId,
    afterMs: transition.afterMs,
    entrySyncs: transition.entrySyncs,
  };
};

const timelineState = { clock, scope, dueTime, scheduledPhase, latestOptionId };
export { timelineState };
export type {
  Branch,
  Loop,
  Document,
  Event,
  Signal,
  SyncDestination,
  Scope,
  BranchExecution,
  LoopExecution,
  Budget,
  Frame,
  Transaction,
  UpcomingRow,
};
