import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/the_tower_of_zot.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const original = parseTimeline({ path: "the_tower_of_zot.txt", source });

it.each([
  ["minduruva/opening", 0, 160100],
  ["minduruva/rotation", 160100, 1000000],
  ["sanduruva/opening", 1000000, 1055800],
  ["sanduruva/rotation", 1055800, 2000000],
  ["magus-sisters/opening", 2000000, 2075100],
  ["magus-sisters/rotation", 2075100, Infinity],
] as const)(
  "preserves the %s schedule after removing the source clock offset",
  (id, origin, end) => {
    expect(original.diagnostics).toEqual([]);
    const body = document.phases.find((phase) => phase.id === id);
    if (body === undefined) {
      throw new Error(`Missing Zot step ${id}`);
    }
    const rows = original.rows
      .filter((row) => row.kind === "event")
      .filter((row) => row.atMs >= origin && row.atMs < end);
    scheduleMatches(
      rows.flatMap((row) => {
        // Arena starts and rotation boundaries are step entries rather than clock corrections.
        if (row.atMs === origin || row.jump !== undefined) {
          return row.visible ? [{ ...row, signal: undefined }] : [];
        }
        if (row.signal?.fields["id"]?.[0] === "6(29A|31[BCD])") {
          return [
            {
              ...row,
              signal: {
                ...row.signal,
                fields: { ...row.signal.fields, id: ["629A", "631B", "631C", "631D"] },
              },
            },
          ];
        }
        if (row.signal?.fields["id"]?.[0] === "62A[CDE]") {
          return [
            {
              ...row,
              signal: {
                ...row.signal,
                fields: { ...row.signal.fields, id: ["62AC", "62AD", "62AE"] },
              },
            },
          ];
        }
        return [row];
      }),
      body,
      origin,
    );
  },
);

function seal(frame: ReturnType<typeof timelineRuntime.create>, atMs: number, param1: string) {
  return advance(frame, atMs, "SystemLogMessage", { id: "7DC", param1 });
}

it("clears the first boss on an early kill and starts or restarts the next arena on its own seal", () => {
  const first = seal(timelineRuntime.create(document), 1000, "E95");
  expect(timelineRuntime.project(first, { horizonMs: 10000, maxRows: 5 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "minduruva/opening/manusya-bio-89", remainingMs: 8900 }),
  );
  const unsealed = advance(first, 30000, "SystemLogMessage", { id: "7DE" });
  expect(unsealed.running).toBe(false);
  expect(timelineRuntime.project(unsealed, { horizonMs: 40000, maxRows: 15 }).rows).toEqual([]);
  const second = seal(unsealed, 90000, "E96");
  const wipe = advance(second, 96000, "SystemLogMessage", { id: "7DE" });
  for (const frame of [second, seal(wipe, 101000, "E96")]) {
    expect(timelineRuntime.project(frame, { horizonMs: 10000, maxRows: 5 }).rows).toContainEqual(
      expect.objectContaining({
        eventId: "sanduruva/opening/isitva-siddhi-10093",
        remainingMs: 9300,
      }),
    );
  }
});

it.each([
  ["62AA", "Sanduruva", 134700, 9100],
  ["62AB", "Cinduruva", 134800, 9000],
  ["62AE", "Minduruva", 135600, 8200],
] as const)(
  "uses %s as the sole surviving sister's repeat signal",
  (id, sourceName, time, remainingMs) => {
    const opening = seal(timelineRuntime.create(document), 0, "E97");
    const rotation = advance(opening, 75100);
    const repeat = advance(rotation, time, "Ability", { id, source: sourceName });
    expect(repeat.serial).toBeGreaterThan(rotation.serial);
    expect(timelineRuntime.project(repeat, { horizonMs: 15000, maxRows: 10 }).rows).toContainEqual(
      expect.objectContaining({
        eventId: "magus-sisters/rotation/delta-blizzard-fire-thunder-iii-20894",
        remainingMs,
        durationMs: 10000,
      }),
    );
  },
);
