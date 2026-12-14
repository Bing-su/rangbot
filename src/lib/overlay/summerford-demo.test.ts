import { router } from "$src/engine/encounter-router";
import { createI18n } from "$src/i18n";
import { expect, it, vi } from "vite-plus/test";

import { summerfordDemo } from "./summerford-demo";
import { timelineStatus } from "./timeline-status";

vi.setConfig({ testTimeout: 5000 });

it("reports actual branch and loop transitions independently of the predicted rows", async () => {
  const ui = await createI18n("en");
  const demo = summerfordDemo.create("loop");
  const signals = (at: number) => {
    const { state } = demo.advance(at);
    return timelineStatus(
      router.timeline(state),
      ui.getFixedT("en"),
      (_id, name) => name,
      "en",
      (item) => item.name,
    ).timelineStatus?.signals.map(({ label }) => label);
  };
  expect(signals(4500)).toContain("Left route confirmed");
  expect(signals(7000)).toContain("Merge");
  expect(signals(11_000)).toEqual(expect.arrayContaining(["Repeat 1 / 3"]));
  expect(signals(12_000)).toContain("Repeat 2 / 3");
  expect(signals(14_000)).toContain("Repeat ended");
});

it("expires missed branch previews while retaining the shared fight timeline", () => {
  const demo = summerfordDemo.create("unselected"),
    before = demo.advance(3000),
    after = demo.advance(9500);
  expect(router.timeline(before.state).display.some((row) => row.kind === "choice")).toBe(true);
  expect(router.timeline(after.state).display.filter((row) => row.kind !== "event")).toEqual([]);
  expect(
    router
      .timeline(after.state)
      .display.some((row) => row.kind === "event" && row.eventId === "trainingRaidwide"),
  ).toBe(true);
  expect(after.state.sessions[0]?.session.structured?.frame.branches[0]?.status).toBe("unresolved");
});

it("finishes loops and produces consecutive speech through real encounter triggers", () => {
  const demo = summerfordDemo.create("speech"),
    speech = demo.advance(3000),
    loop = demo.advance(11_000),
    after = demo.advance(17_000);
  expect(
    speech.announcements
      .filter((alert) => alert.speechKey !== undefined)
      .map((alert) => alert.speechKey),
  ).toEqual(expect.arrayContaining(["stackSpeech", "spreadSpeech"]));
  expect(router.timeline(loop.state).display.some((row) => row.kind === "loop")).toBe(true);
  expect(router.timeline(after.state).display.some((row) => row.kind === "loop")).toBe(false);
  expect(demo.advance(17_000).announcements).toEqual([]);
});

it("replaces each diagram with the next one in the training sequence", () => {
  const demo = summerfordDemo.create("diagrams");
  const grid = demo.advance(summerfordDemo.checkpoints.diagrams);
  expect(grid.alerts).toMatchObject([
    {
      messageKey: "gridDiagram",
      instruction: { reference: { kind: "arena", north: "right" } },
    },
  ]);
  expect(grid.alerts[0]?.instruction?.elements).toHaveLength(12);
  expect(demo.advance(22_000).alerts).toMatchObject([
    {
      messageKey: "sectorDiagram",
      instruction: {
        reference: { kind: "arena", north: "top" },
        elements: [
          { kind: "sector", role: "danger" },
          { kind: "marker", role: "safe" },
        ],
      },
    },
  ]);
  expect(demo.advance(26_000).alerts).toMatchObject([
    {
      messageKey: "pathDiagram",
      instruction: {
        reference: { kind: "screen" },
        elements: [{ kind: "marker" }, { kind: "path" }, { kind: "marker", label: "A" }],
      },
    },
  ]);
});

it.each(summerfordDemo.scenes)(
  "finishes %s training and clears its pending engine work",
  (scene) => {
    const demo = summerfordDemo.create(scene),
      completion = demo.advance(28_000),
      finished = demo.advance(summerfordDemo.durationMs);
    expect(completion.announcements).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ messageKey: "trainingComplete", sound: "powerUp" }),
      ]),
    );
    expect(finished.state.session.structured?.frame.running).toBe(false);
    expect(router.timeline(finished.state).display).toEqual([]);
    expect(finished.alerts).toEqual([]);
    expect(finished.state.session.logRuleTasks).toEqual([]);
    expect(demo.advance(summerfordDemo.durationMs).announcements).toEqual([]);
  },
);
