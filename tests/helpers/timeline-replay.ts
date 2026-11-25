import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";

export function advance(
  frame: ReturnType<typeof timelineRuntime.create>,
  atMs: number,
  kind?: string,
  fields: Record<string, string> = {},
): ReturnType<typeof timelineRuntime.step> {
  return timelineRuntime.step(frame, {
    kind: "advance",
    atMs,
    signals: kind === undefined ? [] : [{ kind, fields }],
  });
}
