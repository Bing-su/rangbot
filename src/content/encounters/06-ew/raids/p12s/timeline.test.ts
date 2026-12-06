import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p12s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const begin = () =>
  advance(timelineRuntime.create(document), 100, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
const ultima = (state: ReturnType<typeof begin>) =>
  timelineRuntime
    .project(state, { horizonMs: 15000, maxRows: 20 })
    .rows.find(({ eventId }) => eventId.endsWith("ultima-1-10121"))?.remainingMs;

it("preserves both source schedules and synchronization windows", () => {
  const { rows, diagnostics } = parseTimeline({ path: "p12s.txt", source });
  expect(diagnostics).toEqual([]);
  const events = rows.filter((row) => row.kind === "event");
  const opening = document.phases.find(({ id }) => id === "athena/main");
  const checkpoint = document.phases.find(({ id }) => id === "pallas/main");
  if (opening === undefined || checkpoint === undefined) {
    throw new Error("Expected Athena and Pallas Athena schedules");
  }
  scheduleMatches(
    events.filter(({ atMs, jump }) => atMs < 1000000 && jump === undefined),
    opening,
    0,
  );
  scheduleMatches(
    events.filter(({ atMs }) => atMs >= 1000000),
    checkpoint,
    1000000,
  );
});

it("enters the Pallas checkpoint only on the exact early spawn or Pallas's first cast", () => {
  const initial = begin();
  const spawn = {
    npcNameId: "12383",
    name: "Hemitheos",
    job: "00",
    level: "5A",
    ownerId: "0000",
    worldId: "00",
  };
  const checkpoint = advance(initial, 1500, "AddedCombatant", spawn);
  expect(checkpoint.phaseId).toBe("pallas/main");
  expect(ultima(checkpoint)).toBe(11600);
  expect(advance(initial, 1500, "AddedCombatant", { ...spawn, ownerId: "A000" }).phaseId).toBe(
    "athena/main",
  );
  expect(advance(initial, 4101, "AddedCombatant", spawn).phaseId).toBe("athena/main");

  const transition = advance(initial, 459000, "Ability", { id: "834C", source: "Athena" });
  expect(transition.phaseId).toBe("athena/transition");
  const pallas = advance(transition, 527400, "StartsUsing", {
    id: "8682",
    source: "Pallas Athena",
  });
  expect(pallas.phaseId).toBe("pallas/main");
  expect(ultima(pallas)).toBe(5000);
});
