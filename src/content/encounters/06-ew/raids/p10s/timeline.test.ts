import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p10s.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);

it("preserves the original rows and sync windows with literal Unicode combatant names", () => {
  const { rows, diagnostics } = parseTimeline({ path: "p10s.txt", source });
  expect(diagnostics).toEqual([]);
  const [main] = document.phases;
  if (main === undefined) {
    throw new Error("Missing P10S timeline step");
  }
  const events = rows
    .filter((row) => row.kind === "event")
    .filter(({ jump }) => jump === undefined);
  for (const { signal } of events) {
    if (signal?.fields.source !== undefined) {
      signal.fields.source = signal.fields.source.map((name) => name.replaceAll("\\u00e6", "æ"));
    }
  }
  scheduleMatches(events, main, 0);
});

it("corrects the clock from the observed Ultima cast", () => {
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", {
    inGameCombat: "1",
    isGameEntering: "1",
  });
  const corrected = advance(pull, 14000, "StartsUsing", {
    id: "82A5",
    source: "Pandæmonium",
  });
  expect(timelineRuntime.project(corrected, { horizonMs: 6000, maxRows: 10 }).rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/main/ultima-141", remainingMs: 5000 }),
  );
});
