import input from "$project/tests/fixtures/timeline-contract/flow-sequence.json";
import source from "$project/tests/fixtures/timeline-contract/flow-sequence.kdl?raw";
import { expect, it, vi } from "vite-plus/test";

import { timelineInspection } from "./timeline-inspection";

vi.setConfig({ testTimeout: 5000 });

it("links original option declarations without synthetic preview definitions", () => {
  const model = timelineInspection.inspect(source);
  expect(
    model.rows.find((row) => row.id === "fight/opening/choice/left/left-hit")?.authored,
  ).toMatchObject({
    relativeMs: 1000,
    path: "fight / opening / choice / left",
  });
  expect(
    model.rows.find((row) => row.id === "fight/opening/choice/left/left-hit")?.authored.line,
  ).toBeGreaterThan(0);
  expect(model.rows.find((row) => row.id === "fight/opening/choice/left/left-hit")?.exits).toEqual([
    { target: "fight/continuation", atMs: 3000 },
  ]);
});

it("uses no future observations and retains correction/cancellation evidence", () => {
  const early = timelineInspection.replay(source, input, 5200);
  expect(early.frame.phaseId).toBe("fight/opening/choice/left");
  expect(early.trace).toHaveLength(2);
  expect(early.trace[1]?.cancelled.length).toBeGreaterThan(0);
  const late = timelineInspection.replay(
    source,
    {
      ...input,
      observations: input.observations.map((row, index) => ({ ...row, source_event_index: index })),
    },
    8500,
  );
  expect(late.frame.phaseId).toBe("fight/continuation");
  expect(late.trace.at(-1)?.sourceEventIndex).toBe(2);
  expect(late.trace.at(-1)?.changedPhase).toBe(true);
  expect(late.frame.clocks.some((clock) => clock.originMs === 8500)).toBe(true);
  expect(() => timelineInspection.replay(source, input, 12001)).toThrow(
    "Cutoff is outside recording",
  );
});
