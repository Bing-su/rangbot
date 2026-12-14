import type { Immutable } from "immer";

import { recentCompletions } from "./timeline-completions";
import type { Frame } from "./timeline-state";

type Transition =
  | { kind: "selected"; id: string; optionId: string; number: number; name: string | undefined }
  | { kind: "merged" | "unresolved" | "exited"; id: string }
  | { kind: "running"; id: string; count: number; total: number | undefined };

function selected(
  id: string,
  options: readonly { id: string; name: string | undefined }[],
  optionId: string,
): Transition {
  const index = options.findIndex((option) => option.id === optionId);
  const option = options[index];
  if (option === undefined) {
    throw new Error("Missing selected option");
  }
  return { kind: "selected", id, optionId, number: index + 1, name: option.name };
}

function transitions(frame: Immutable<Frame>): Transition[] {
  const result: Transition[] = [];
  for (const branch of frame.branches) {
    if (branch.status === "merged" || branch.status === "unresolved") {
      result.push({ kind: branch.status, id: branch.id });
    } else if (branch.status === "selected") {
      const option = frame.history.find((item) => item.id === branch.id)?.optionId;
      if (option !== undefined) {
        result.push(selected(branch.id, branch.definition.options, option));
      }
    }
  }
  for (const loop of frame.loops) {
    if (loop.status === "exited") {
      result.push({ kind: "exited", id: loop.id });
    }
    if (loop.status === "running") {
      result.push({
        kind: "running",
        id: loop.id,
        count: loop.iteration + 1,
        total: loop.definition.count,
      });
    }
  }
  return result;
}

interface Status {
  generation: number;
  phaseName: string | undefined;
  clockId: string | undefined;
  originMs: number | undefined;
  signals: Transition[];
  completed: ReturnType<typeof recentCompletions>;
}
function projectStatus(frame: Immutable<Frame>, includeHistory = false): Status | undefined {
  if (!frame.running || frame.timelineError !== undefined) {
    return undefined;
  }
  const root = frame.scopes.find((owner) => owner.parentId === undefined);
  const phase = frame.scopes.find((owner) => root !== undefined && owner.parentId === root.id);
  const clock = frame.clocks.find((item) => item.id === (phase?.clockId ?? root?.clockId));
  const signals = transitions(frame);
  if (phase?.joinedChoiceId !== undefined) {
    signals.unshift({ kind: "merged", id: phase.joinedChoiceId });
  }
  const phaseId = frame.phaseId;
  for (const choice of frame.document.choices) {
    if (phaseId !== undefined && choice.options.some((option) => option.id === phaseId)) {
      signals.push(selected(choice.id, choice.options, phaseId));
    }
    // Selection windows close even when the display traversal exhausts its budget.
    if (
      choice.stepId === phaseId &&
      clock !== undefined &&
      Math.max(frame.atMs - clock.originMs, clock.elapsedBeforeCorrectionMs ?? 0) >= choice.closeMs
    ) {
      signals.push({ kind: "unresolved", id: choice.id });
    }
  }
  return {
    generation: frame.generation,
    phaseName: frame.document.phases.find((item) => item.id === phaseId)?.name,
    clockId: clock?.id,
    originMs: clock?.originMs,
    signals,
    completed: includeHistory ? recentCompletions(frame) : [],
  };
}
export { projectStatus };
export type { Transition };
