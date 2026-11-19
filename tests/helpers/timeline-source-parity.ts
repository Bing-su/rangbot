import type { TimelineEvent } from "$project/scripts/cactbot/timeline-parser";
import type { timelineDocument } from "$src/engine/timeline/timeline-document";
import type { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { expect } from "vite-plus/test";

type Phase = ReturnType<typeof timelineDocument.read>["phases"][number];
type Signal = ReturnType<typeof timelinePlan.definitions>[number]["syncs"][number];
type ComparedSignal = Pick<Signal, "kind" | "atMs" | "beforeMs" | "afterMs"> & {
  fields: Record<string, readonly string[]>;
};

export function authoredSignal({ kind, fields, atMs, beforeMs, afterMs }: Signal): ComparedSignal {
  return {
    kind,
    fields: Object.fromEntries(Object.entries(fields).map(([name, field]) => [name, field.values])),
    atMs,
    beforeMs,
    afterMs,
  };
}

function sourceSignals(row: TimelineEvent, origin: number) {
  return row.signal === undefined
    ? []
    : [{ ...row.signal, atMs: row.atMs - origin, beforeMs: row.beforeMs, afterMs: row.afterMs }];
}

export function scheduleMatches(
  sourceRows: TimelineEvent[],
  body: Pick<Phase["loops"][number], "events" | "syncs">,
  offset: number,
): void {
  expect(
    body.events.map(({ name, atMs, durationMs, syncs }) => ({
      name,
      atMs,
      durationMs,
      syncs: syncs.map(authoredSignal),
    })),
  ).toEqual(
    sourceRows
      .filter(({ visible }) => visible)
      .map((row) => ({
        name: row.name,
        atMs: row.atMs - offset,
        durationMs: row.durationMs,
        syncs: sourceSignals(row, offset),
      })),
  );
  expect(body.syncs.map(({ signal }) => authoredSignal(signal))).toEqual(
    sourceRows.filter(({ visible }) => !visible).flatMap((row) => sourceSignals(row, offset)),
  );
}

export function repeatingStepMatches(
  sourceRows: TimelineEvent[],
  phases: readonly Phase[],
  bounds: { opening: string; rotation: string; origin: number; start: number; end: number },
): void {
  const { opening: openingId, rotation: rotationId, origin, start, end } = bounds;
  const opening = phases.find(({ id }) => id === openingId);
  const rotation = phases.find(({ id }) => id === rotationId);
  const first = sourceRows.find(({ atMs }) => atMs === start);
  const closing = sourceRows.find(({ atMs }) => atMs === end);
  if (
    opening === undefined ||
    rotation === undefined ||
    first === undefined ||
    closing === undefined
  ) {
    throw new Error("Missing repeating schedule or anchors for " + rotationId);
  }

  scheduleMatches(
    sourceRows.filter(({ atMs }) => atMs > origin && atMs < start),
    opening,
    origin,
  );
  const body = [
    { ...first, signal: undefined },
    ...sourceRows.filter((row) => row !== first && row.atMs >= start && row.atMs < end),
  ];
  scheduleMatches(body, rotation, start);
  expect(rotation.enter.map(({ from }) => from)).toEqual([openingId, rotationId]);
  expect(rotation.enter.map(authoredSignal)).toEqual([
    ...sourceSignals(first, origin),
    ...sourceSignals(closing, start),
  ]);
  expect(rotation.after).toEqual([
    { from: openingId, atMs: start - origin },
    { from: rotationId, atMs: end - start },
  ]);
}
