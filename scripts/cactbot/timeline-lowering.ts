import { z } from "zod";

import type {
  ParsedTimeline,
  TimelineDiagnostic,
  TimelineEvent,
  TimelineRow,
} from "./timeline-parser";
import { triggerMessageSchema } from "./trigger-messages";

const timelineRecipeSchema = z.strictObject({
  title: z.string().min(1),
  start: z.string().min(1),
  wipe: z.string().min(1).optional(),
  triggerMessages: z
    .record(z.string().regex(/^[A-Za-z][A-Za-z0-9]*$/), triggerMessageSchema)
    .default({}),
});
type TimelineRecipe = z.input<typeof timelineRecipeSchema>;
type RepeatingSection = {
  startMs: number;
  everyMs: number;
  events: TimelineEvent[];
  terminal: TimelineEvent;
  head: TimelineEvent;
};
type LoweredTimeline = {
  rows: TimelineRow[];
  start: TimelineEvent;
  wipe: TimelineEvent | undefined;
  opening: TimelineEvent[];
  loop: RepeatingSection | undefined;
};
type LoweringResult = { timeline: LoweredTimeline | undefined; diagnostics: TimelineDiagnostic[] };
type LoopResult = { loop: RepeatingSection | undefined; diagnostics: TimelineDiagnostic[] };

const diagnose = (
  row: TimelineRow,
  reason: string,
  implementation: string,
): TimelineDiagnostic => ({ path: row.path, line: row.line, reason, implementation });

const sameBoundary = (left: TimelineEvent, right: TimelineEvent): boolean => {
  const leftFields = left.signal?.fields ?? {},
    rightFields = right.signal?.fields ?? {};
  return (
    left.name === right.name &&
    left.durationMs === right.durationMs &&
    left.visible === right.visible &&
    left.beforeMs === right.beforeMs &&
    left.afterMs === right.afterMs &&
    left.signal?.kind === right.signal?.kind &&
    Object.keys(leftFields).length === Object.keys(rightFields).length &&
    Object.entries(leftFields).every(
      ([key, values]) => JSON.stringify(values) === JSON.stringify(rightFields[key]),
    )
  );
};

const lifecycleEvent = (
  events: TimelineEvent[],
  id: string | undefined,
  wipe: boolean,
): TimelineEvent | undefined => {
  if (id === undefined) {
    return undefined;
  }
  const event = events.find((row) => row.id === id);
  if (
    event === undefined ||
    event.atMs !== 0 ||
    event.signal === undefined ||
    event.visible ||
    event.durationMs !== 0
  ) {
    return undefined;
  }
  if (wipe) {
    return event.jump?.kind === "jump" && event.jump.target === 0 ? event : undefined;
  }
  return event.jump === undefined ? event : undefined;
};

const signalEnd = (event: TimelineEvent): number =>
  Math.max(
    event.atMs + event.durationMs,
    event.signal === undefined ? event.atMs : event.atMs + event.afterMs,
  );

const lowerLoop = (
  rows: TimelineRow[],
  events: TimelineEvent[],
  terminal: TimelineEvent,
): LoopResult => {
  const target = terminal.jump?.target,
    labels = rows.filter((row) => row.kind === "label" && row.name === target),
    label = labels[0],
    labelTime = label?.kind === "label" ? label.atMs : undefined,
    destination = typeof target === "number" ? target : labelTime,
    candidates = events.filter((row) => row.atMs === destination && sameBoundary(row, terminal));
  if (
    terminal.jump?.kind !== "forcejump" ||
    terminal !== events.at(-1) ||
    destination === undefined ||
    candidates.length !== 1 ||
    (typeof target === "string" && labels.length !== 1)
  ) {
    return {
      loop: undefined,
      diagnostics: [
        diagnose(
          terminal,
          "Only a terminal forced backward jump with one equivalent destination event can become a loop.",
          "Build explicit branch/merge or phase decisions for conditional/nonterminal jumps; preserve both timed fallback and observed jump behavior. Do not flatten arbitrary control flow.",
        ),
      ],
    };
  }
  const head = candidates[0];
  if (head === undefined || destination >= terminal.atMs) {
    return {
      loop: undefined,
      diagnostics: [
        diagnose(
          terminal,
          "The forced jump must move backward to an existing event.",
          "Provide a reviewed phase/branch representation for a forward or unresolved destination.",
        ),
      ],
    };
  }
  // Activate the iteration one authored tick before its head's window so the scope is already ready.
  const paddingMs = head.signal === undefined ? 100 : head.beforeMs + 100,
    startMs = destination - paddingMs,
    everyMs = terminal.atMs - destination,
    opening = events.filter((row) => row.atMs < destination),
    body = events.filter((row) => row.atMs >= destination && row !== terminal),
    unsafe =
      opening.find((row) => signalEnd(row) >= startMs) ??
      body.find(
        (row) =>
          signalEnd(row) >= startMs + everyMs ||
          (row.signal !== undefined && row.atMs - row.beforeMs < startMs),
      );
  if (startMs < 0 || unsafe !== undefined) {
    return {
      loop: undefined,
      diagnostics: [
        diagnose(
          unsafe ?? terminal,
          "No quiet iteration seam preserves all event durations and sync windows.",
          "Choose a different reviewed boundary or extend portable loop synchronization across iterations with regression tests. Never truncate a sync window or duration to force a loop to fit.",
        ),
      ],
    };
  }
  return { loop: { startMs, everyMs, events: body, terminal, head }, diagnostics: [] };
};

const lowerTimeline = (parsed: ParsedTimeline, recipe: TimelineRecipe): LoweringResult => {
  if (parsed.diagnostics.length > 0) {
    return { timeline: undefined, diagnostics: parsed.diagnostics };
  }
  const events = parsed.rows.filter((row) => row.kind === "event"),
    start = lifecycleEvent(events, recipe.start, false),
    wipe = lifecycleEvent(events, recipe.wipe, true),
    location = parsed.rows[0] ?? {
      path: "timeline",
      line: 1,
      kind: "hide" as const,
      name: "",
      original: "",
    };
  if (start === undefined || (recipe.wipe !== undefined && wipe === undefined)) {
    return {
      timeline: undefined,
      diagnostics: [
        diagnose(
          location,
          "Lifecycle decisions must identify hidden zero-time syncs; wipe must be a normal jump to zero.",
          "Select reviewed start/wipe event IDs in the import recipe. Unusual lifecycle behavior requires an explicit supported contract; do not infer it from ability names.",
        ),
      ],
    };
  }
  const active = events.filter((row) => row !== wipe),
    jumps = active.filter((row) => row.jump !== undefined);
  if (jumps.length === 0) {
    return {
      timeline: { rows: parsed.rows, start, wipe, opening: active, loop: undefined },
      diagnostics: [],
    };
  }
  const terminal = jumps[0];
  if (jumps.length !== 1 || terminal === undefined) {
    return {
      timeline: undefined,
      diagnostics: [
        diagnose(
          terminal ?? location,
          "Multiple control-flow jumps require a reviewed graph transformation.",
          "Represent choices and shared follow-ups with KDL branches/merges and evidence-backed discriminators; add separate route replays before extending lowering.",
        ),
      ],
    };
  }
  const lowered = lowerLoop(parsed.rows, active, terminal);
  const loop = lowered.loop;
  if (loop !== undefined) {
    return {
      timeline: {
        rows: parsed.rows,
        start,
        wipe,
        opening: active.filter((row) => row.atMs < loop.head.atMs),
        loop,
      },
      diagnostics: [],
    };
  }
  return { timeline: undefined, diagnostics: lowered.diagnostics };
};

export { lowerTimeline, timelineRecipeSchema };
export type { LoweredTimeline, LoweringResult, TimelineRecipe };
