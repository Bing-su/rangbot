import type { replay } from "$src/engine/replay";

type Frame = ReturnType<typeof replay.runRouted>["frames"][number];
type Session = Frame["state"]["session"];
type Alert = Session["alerts"][number];
type TimelineFault = NonNullable<NonNullable<Session["structured"]>["frame"]["timelineError"]> & {
  contentId: string;
};
type Guidance =
  | { time: number; kind: "emitted" | "updated" | "restored"; alert: Alert }
  | { time: number; kind: "withdrawn" };
type Problem = {
  time: number;
  sequence: number | undefined;
  gap: boolean;
  sourceLost: boolean;
  failures: Session["contentFailures"];
  timelineFaults: TimelineFault[];
  before: Guidance[];
  after: Guidance[];
};

type Report = {
  processed: number;
  failures: number;
  gaps: number;
  sourceLosses: number;
  timelineFaultCount: number;
  totalRows: number;
  rows: Guidance[];
  firstProblem: Problem | undefined;
};

function emptyInspection(): Report {
  return {
    processed: 0,
    failures: 0,
    gaps: 0,
    sourceLosses: 0,
    timelineFaultCount: 0,
    totalRows: 0,
    rows: [],
    firstProblem: undefined,
  };
}

type ReplayInspection = {
  append: (frame: Frame, sourceLost: boolean) => void;
  snapshot: () => Report;
};

function createReplayInspection(): ReplayInspection {
  const result = emptyInspection();
  let suspended = new Set<string>();

  function newSuspensions(frame: Frame) {
    const current = new Set<string>();
    const timelineFaults: TimelineFault[] = [];
    for (const { id, session } of frame.state.sessions) {
      const error = session.structured?.frame.timelineError;
      if (error !== undefined) {
        current.add(id);
        if (!suspended.has(id)) {
          timelineFaults.push({ ...error, contentId: id });
        }
      }
    }
    suspended = current;
    return timelineFaults;
  }

  function append(frame: Frame, sourceLost: boolean) {
    const timelineFaults = newSuspensions(frame);
    const session = frame.state.session;
    const gap = frame.outcome === "discontinuity";
    const time = session.elapsedMs;
    const added: Guidance[] = [
      ...session.alerts.map((alert): Guidance => ({ kind: "emitted", time, alert })),
      ...session.alertChanges.map((change): Guidance =>
        change.kind === "retract"
          ? { kind: "withdrawn", time }
          : { kind: change.operation, time, alert: change.alert },
      ),
    ];

    if (
      result.firstProblem === undefined &&
      (gap || sourceLost || session.contentFailures.length > 0 || timelineFaults.length > 0)
    ) {
      result.firstProblem = {
        time,
        sequence: session.sequence,
        gap,
        sourceLost,
        failures: [...session.contentFailures],
        timelineFaults,
        before: result.rows.slice(-3),
        after: [],
      };
    }
    const first = result.firstProblem;
    if (first !== undefined && first.after.length < 3 && added.length > 0) {
      result.firstProblem = { ...first, after: [...first.after, ...added].slice(0, 3) };
    }
    if (added.length > 0) {
      result.rows = [...result.rows, ...added].slice(-100);
    }
    result.processed += 1;
    result.totalRows += added.length;
    result.failures += session.contentFailures.length;
    result.timelineFaultCount += timelineFaults.length;
    result.gaps += Number(gap);
    result.sourceLosses += Number(sourceLost);
  }

  return { append, snapshot: () => ({ ...result }) };
}

export { createReplayInspection, emptyInspection };
export type { Guidance };
