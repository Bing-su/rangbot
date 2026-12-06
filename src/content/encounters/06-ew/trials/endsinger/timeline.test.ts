import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/endsinger.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const boss = "The Endsinger";
const add = "Kakodaimon";
const project = (frame: ReturnType<typeof timelineRuntime.create>, horizonMs: number) =>
  timelineRuntime.project(frame, { horizonMs, maxRows: 20 }).rows;

it("preserves the opening and Telomania row timing from the source", () => {
  const parsed = parseTimeline({ path: "endsinger.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const rows = parsed.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0);
  const opening = document.phases.find(({ id }) => id === "opening/elegeia");
  const telomania = document.phases.find(({ id }) => id === "final/telomania");
  if (opening === undefined || telomania === undefined) {
    throw new Error("Expected the opening and Telomania steps");
  }
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 1000000),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 2099300)
      .flatMap((row) =>
        row.atMs === 2099300 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    telomania,
    2099300,
  );
});

it("switches from the add repeat to the countdown when the announcement arrives", () => {
  const addPhase = advance(timelineRuntime.create(document), 100, "Ability", {
    id: "6B58",
    source: boss,
  });
  const first = advance(addPhase, 67900, "Ability", { id: "665B", source: add });
  const repeat = advance(first, 79000, "Ability", { id: "665B", source: add });
  expect(repeat.serial).toBeGreaterThan(first.serial);
  const countdown = advance(repeat, 80000, "BattleTalk2", { instanceContentTextId: "7552" });
  const rows = project(countdown, 20000);
  expect(rows).toContainEqual(
    expect.objectContaining({
      eventId: "intermission/ultimate-fate/ultimate-fate-12122",
      remainingMs: 12200,
    }),
  );
  expect(rows.some(({ eventId }) => eventId.includes("katastrophe"))).toBe(false);
  const final = advance(countdown, 100000, "Ability", { id: "6B5B", source: boss });
  expect(project(final, 90000)).toContainEqual(
    expect.objectContaining({
      eventId: "final/fatalism/telos-20861",
      remainingMs: 86100,
    }),
  );
});

it("recovers the end of the intermission when its countdown was missed", () => {
  const addPhase = advance(timelineRuntime.create(document), 100, "Ability", {
    id: "6B58",
    source: boss,
  });
  const fate = advance(addPhase, 10000, "Ability", { id: "6B59", source: boss });
  expect(project(fate, 7000)).toContainEqual(
    expect.objectContaining({
      eventId: "intermission/ultimate-fate/targetable-12189",
      remainingMs: 6700,
    }),
  );
});

it.each([
  ["BattleTalk2", { instanceContentTextId: "7552" }, 18900],
  ["Ability", { id: "6B59", source: boss }, 6700],
] as const)(
  "recovers from the opening on %s when Planetes was missed",
  (kind, fields, remainingMs) => {
    const pull = advance(timelineRuntime.create(document), 100, "InCombat", {
      inGameCombat: "1",
      isGameEntering: "1",
    });
    const fate = advance(pull, 300000, kind, fields);
    expect(fate.phaseId).toBe("intermission/ultimate-fate");
    expect(project(fate, 20000)).toContainEqual(
      expect.objectContaining({
        eventId: "intermission/ultimate-fate/targetable-12189",
        remainingMs,
      }),
    );
  },
);
