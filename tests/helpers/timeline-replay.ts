import type { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";

type Sync = ReturnType<typeof timelinePlan.definitions>[number]["syncs"][number];
type SyncSignature = Pick<Sync, "kind" | "beforeMs" | "afterMs"> & {
  atMs: number | undefined;
  fields: Record<string, readonly string[]>;
};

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

export function signature(signal: Sync): SyncSignature {
  return {
    kind: signal.kind,
    atMs: signal.atMs,
    beforeMs: signal.beforeMs,
    afterMs: signal.afterMs,
    fields: Object.fromEntries(
      Object.entries(signal.fields).map(([key, value]) => [key, value.values]),
    ),
  };
}
