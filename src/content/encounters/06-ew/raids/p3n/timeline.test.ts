import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p3n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const original = parseTimeline({ path: "p3n.txt", source });
const combat = { inGameCombat: "1", isGameEntering: "1" };

it.each([
  ["fight/opening", 0, 127000],
  ["fight/sunbirds", 127000, 200000],
  ["fight/rebirth", 200000, 369300],
  ["fight/rotation", 369300, Infinity],
] as const)("preserves the %s source schedule, including durations", (id, origin, end) => {
  expect(original.diagnostics).toEqual([]);
  const body = document.phases.find((phase) => phase.id === id);
  if (body === undefined) {
    throw new Error(`Missing P3N step ${id}`);
  }
  const rows = original.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.atMs >= origin && row.atMs < end && row.jump?.target !== 0)
    .flatMap((row) =>
      (origin !== 0 && row.atMs === origin) || row.jump !== undefined
        ? [{ ...row, signal: undefined }]
        : [row],
    );
  scheduleMatches(rows, body, origin);
});

it("exits a repeated Sunbird intermission on the first Flames of Undeath and supports recovery there", () => {
  const idle = timelineRuntime.create(document);
  const pull = advance(idle, 0, "InCombat", combat);
  const rain = { id: "66A2", source: "Phoinix" };
  const first = advance(pull, 127000, "Ability", rain);
  const repeat = advance(first, 135100, "Ability", rain);
  expect(repeat.serial).toBeGreaterThan(first.serial);
  const rebirth = { id: "66A3", source: "Phoinix" };
  for (const frame of [
    advance(repeat, 140000, "Ability", rebirth),
    advance(idle, 140000, "Ability", rebirth),
  ]) {
    const projection = timelineRuntime.project(frame, { horizonMs: 25000, maxRows: 20 });
    expect(projection.rows).toContainEqual(
      expect.objectContaining({ eventId: "fight/rebirth/dead-rebirth-2212", remainingMs: 21200 }),
    );
    expect(projection.rows.every(({ eventId }) => eventId.startsWith("fight/rebirth/"))).toBe(true);
  }
  expect(advance(idle, 140000, "Ability", rain).running).toBe(false);
});

it("re-enters the final rotation from Heat of Condemnation", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const rotation = advance(pull, 369300, "Ability", { id: "66B2", source: "Phoinix" });
  const repeat = advance(rotation, 529000, "Ability", { id: "66B2", source: "Phoinix" });
  expect(repeat.serial).toBeGreaterThan(rotation.serial);
  expect(timelineRuntime.project(repeat, { horizonMs: 11000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/rotation/fledgling-flight-3785", remainingMs: 9200 }),
  );
});

it("recovers at Dead Rebirth when the earlier phase change was missed", () => {
  const idle = timelineRuntime.create(document);
  const pull = advance(idle, 0, "InCombat", combat);
  const first = advance(pull, 127000, "Ability", { id: "66A2", source: "Phoinix" });
  const repeat = advance(first, 135100, "Ability", { id: "66A2", source: "Phoinix" });
  for (const frame of [idle, pull, repeat]) {
    const recovered = advance(frame, 180000, "Ability", { id: "66A9", source: "Phoinix" });
    expect(recovered.phaseId).toBe("fight/rebirth");
    expect(
      timelineRuntime.project(recovered, { horizonMs: 15000, maxRows: 10 }).rows,
    ).toContainEqual(
      expect.objectContaining({
        eventId: "fight/rebirth/left-cinderwing-right-cinderwing-2314",
        remainingMs: 10200,
      }),
    );
  }
});
