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

const dueTime = (frame: Immutable<Frame>, occurrence: Immutable<Occurrence>) => {
  const owner = scope(frame, occurrence.scopeId),
    dueMs = clock(frame, owner.clockId).originMs + owner.offsetMs + occurrence.definition.atMs;
  if (Math.abs(dueMs) > Number.MAX_SAFE_INTEGER) {
    throw new RangeError("Predicted timeline time is outside the safe range");
  }
  return dueMs;
};

const timelineState = { clock, scope, dueTime };
export { timelineState };
export type {
  Branch,
  Loop,
  Document,
  Event,
  Signal,
  SyncDestination,
  Scope,
  Occurrence,
  BranchExecution,
  LoopExecution,
  Budget,
  Frame,
  Transaction,
  UpcomingRow,
};
