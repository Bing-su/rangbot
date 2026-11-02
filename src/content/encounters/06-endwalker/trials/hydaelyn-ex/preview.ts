/* oxlint-disable no-ternary -- Synthetic observations select display checkpoints; the shared executor owns time. */
import timelineDocument from "../../../../../engine/timeline-document";
import timelinePlan from "../../../../../engine/timeline-plan";
import runtime from "../../../../../engine/timeline-runtime";
import source from "./timeline.kdl?raw";

const document = timelineDocument.read(source),
  opening = document.phases.find((phase) => phase.id === "opening"),
  branch = opening?.branches.find((item) => item.id === "crystallize-order");
if (opening === undefined || branch?.merge === undefined) {
  throw new Error("Hydaelyn preview requires the opening branch and merge");
}

// Read dependent fields after checking the authored document's required shape.
// oxlint-disable-next-line one-var
const phaseEvents = opening.events,
  { merge, options } = branch,
  selectedAtMs = 44_800,
  rowLimit = timelinePlan.definitions(document).length,
  relative = (events: readonly (typeof phaseEvents)[number][]) =>
    events
      .filter((event) => event.visible)
      .map((event) => ({ id: event.id, relativeMs: event.atMs })),
  observe = (signal: (typeof document.events)[number]["syncs"][number] | undefined) => {
    if (signal === undefined) {
      throw new Error("Missing synthetic preview signal");
    }
    const fields = Object.fromEntries(
      Object.entries(signal.fields).map(([key, condition]) => {
        if (condition.kind !== "literal") {
          throw new Error("Synthetic preview requires literal signal fields");
        }
        return [key, condition.values[0]];
      }),
    );
    return { fields, kind: signal.kind };
  },
  // Keep fixture validation and the three display states together.
  // oxlint-disable-next-line max-statements
  frame = (elapsedMs: number, optionId?: string, merged = false) => {
    const selected = options.find((option) => option.id === optionId),
      optionIndex = options.findIndex((option) => option.id === optionId),
      mergeAtMs = merge.when[optionIndex]?.atMs,
      started = runtime.step(runtime.create(document), {
        atMs: 0,
        kind: "advance",
        signals: [observe(document.lifecycle.start?.[0])],
      });
    if (optionId !== undefined && selected === undefined) {
      throw new Error("Unknown Hydaelyn preview choice");
    }
    if (merged && mergeAtMs === undefined) {
      throw new Error("A merge preview requires a selected route");
    }
    let current = started;
    if (selected !== undefined) {
      current = runtime.step(current, {
        atMs: selectedAtMs,
        kind: "advance",
        signals: [observe(selected.when[0])],
      });
    }
    if (merged && mergeAtMs !== undefined) {
      current = runtime.step(current, {
        atMs: mergeAtMs,
        kind: "advance",
        signals: [observe(merge.when[optionIndex])],
      });
    }
    current = runtime.step(current, { atMs: elapsedMs, kind: "advance", signals: [] });
    return {
      afterMerge: merged ? [] : relative(merge.events),
      alternatives:
        selected === undefined
          ? options.map((option) => ({ entries: relative(option.events), id: option.id }))
          : [],
      confirmed: runtime.upcoming(current, rowLimit).map((event) => ({
        id: event.eventId,
        remainingMs: event.remainingMs,
      })),
      mergeAtMs,
    };
  },
  hydaelynPreview = { frame, options, selectedAtMs };

export default hydaelynPreview;
