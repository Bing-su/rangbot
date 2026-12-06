import { advance } from "$project/tests/helpers/timeline-replay";
import savage from "$src/content/encounters/06-ew/dungeons/another-aloalo-island-savage/timeline.kdl?raw";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import normal from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

it.each([
  { mode: "normal", authored: normal },
  { mode: "savage", authored: savage },
])("forecasts the three $mode bosses from their own seal", ({ authored }) => {
  const timeline = timelineDocument.read(authored);
  const initial = timelineRuntime.create(timeline);
  const seal = (frame: typeof initial, at: number, param1: string) =>
    advance(frame, at, "SystemLogMessage", { id: "7DC", param1 });
  let frame = seal(initial, 1000, "1146");
  const next = () => timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 10 }).rows[0];
  expect(next()).toMatchObject({
    eventId: "ketuduke/opening/tidal-roar-10152",
    remainingMs: 15200,
  });
  frame = seal(frame, 30000, "1147");
  expect(next()).toMatchObject({
    eventId: "lala/opening/inferno-theorem-20111",
    remainingMs: 11100,
  });
  frame = seal(frame, 60000, "1148");
  expect(next()).toMatchObject({ eventId: "statice/opening/aero-iv-30138", remainingMs: 13800 });
  frame = advance(frame, 61000, "SystemLogMessage", { id: "7DE" });
  expect(next()).toBeUndefined();
});
