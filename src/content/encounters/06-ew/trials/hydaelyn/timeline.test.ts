import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/hydaelyn.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const boss = "Hydaelyn";
const enterAbility = (frame: ReturnType<typeof timelineRuntime.create>, time: number, id: string) =>
  advance(frame, time, "Ability", { id, source: boss });
const project = (frame: ReturnType<typeof timelineRuntime.create>, horizonMs: number) =>
  timelineRuntime.project(frame, { horizonMs, maxRows: 30 }).rows;

it("resumes Exodus at the second hit after missing the first", () => {
  const crystals = enterAbility(timelineRuntime.create(document), 165000, "65D3");
  const exodus = enterAbility(crystals, 271800, "65D2");
  expect(exodus.phaseId).toBe("final/exodus");
  expect(project(exodus, 6000)).toContainEqual(
    expect.objectContaining({ eventId: "final/exodus/targetable-10200", remainingMs: 5200 }),
  );
});

it.each([
  ["StartsUsing", 4000],
  ["Ability", 0],
] as const)("recovers Lightwave from crystals on %s after missing Exodus", (kind, remainingMs) => {
  const crystals = enterAbility(timelineRuntime.create(document), 165000, "65D3");
  const lightwave = advance(crystals, 430000, kind, { id: "6693", source: boss });
  expect(lightwave.phaseId).toBe("final/lightwave");
  expect(project(lightwave, 4500)).toContainEqual(
    expect.objectContaining({ eventId: "final/lightwave/lightwave-31958", remainingMs }),
  );
});

it.each(["unobserved", "65C7", "65C8"])(
  "recovers the shared Lightwave schedule after the %s final branch without a join signal",
  (branch) => {
    const exodus = enterAbility(timelineRuntime.create(document), 1000, "65BB");
    const waiting = branch === "unobserved" ? exodus : enterAbility(exodus, 50100, branch);
    const lightwave = advance(waiting, 192900, "StartsUsing", { id: "6693", source: boss });
    expect(lightwave.phaseId).toBe("final/lightwave");
    expect(project(lightwave, 13000)).toContainEqual(
      expect.objectContaining({
        eventId: "final/lightwave/echoes-32039",
        remainingMs: 12100,
      }),
    );
  },
);

it("aligns the source intermission and common final-phase clocks to real observations", () => {
  const parsed = parseTimeline({ path: "hydaelyn.txt", source });
  expect(parsed.diagnostics).toEqual([]);
  const rows = parsed.rows.filter((row) => row.kind === "event");
  const crystals = document.phases.find(({ id }) => id === "intermission/crystals");
  const convergence = document.phases.find(({ id }) => id === "final/convergence");
  if (crystals === undefined || convergence === undefined) {
    throw new Error("Expected the intermission and final-phase convergence");
  }
  scheduleMatches(
    rows.filter(({ atMs }) => atMs > 804400 && atMs < 1000000),
    crystals,
    804400,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 3147200 && atMs < 3191800)
      .flatMap((row) => (row.atMs === 3147200 ? [{ ...row, signal: undefined }] : [row])),
    convergence,
    3147200,
  );
});

it.each([
  ["65C8", "mousa-s-scorn-2295", "magos-s-radiance-3295"],
  ["65C7", "magos-s-radiance-3295", "mousa-s-scorn-2295"],
])(
  "projects the selected opening after %s and lets Adds override it",
  (ability, selected, unselected) => {
    const pull = advance(timelineRuntime.create(document), 0, "InCombat", {
      inGameCombat: "1",
      isGameEntering: "1",
    });
    const choice = enterAbility(pull, 120400, ability);
    const visible = project(choice, 13000);
    expect(visible.some(({ eventId }) => eventId.endsWith(selected))).toBe(true);
    expect(visible.some(({ eventId }) => eventId.endsWith(unselected))).toBe(false);
    const crystals = enterAbility(choice, 145000, "65D3");
    expect(project(crystals, 9000)).toContainEqual(
      expect.objectContaining({
        eventId: "intermission/crystals/targetable-8124",
        remainingMs: 8000,
      }),
    );
  },
);

it.each([
  ["65C7", "659E", 98200],
  ["65C8", "659C", 98100],
])(
  "joins the %s final route at crystallize and repeats Lightwave after the source cast",
  (ability, join, elapsed) => {
    const exodus = enterAbility(timelineRuntime.create(document), 1000, "65BB");
    const choice = enterAbility(exodus, 50100, ability);
    const commonAt = 50100 + elapsed;
    const common = enterAbility(choice, commonAt, join);
    expect(project(common, 9000)).toContainEqual(
      expect.objectContaining({
        eventId: "final/convergence/dawn-mantle-31552",
        remainingMs: 8000,
      }),
    );
    const lightwave = { id: "6693", source: boss };
    const firstCast = advance(common, commonAt + 44600, "StartsUsing", lightwave);
    const second = advance(firstCast, commonAt + 100000, "StartsUsing", lightwave);
    expect(project(second, 4500)).toContainEqual(
      expect.objectContaining({
        eventId: "final/lightwave/lightwave-31958",
        remainingMs: 4000,
      }),
    );
  },
);

it("keeps the final order unresolved if no distinguishing branch is seen", () => {
  const exodus = enterAbility(timelineRuntime.create(document), 1000, "65BB");
  const unresolved = advance(exodus, 49000);
  const possible = timelineRuntime.project(unresolved, { horizonMs: 35000, maxRows: 30 });
  expect(possible.alternatives).toHaveLength(2);
  expect(possible.alternatives.flatMap(({ rows }) => rows).map(({ eventId }) => eventId)).toEqual(
    expect.arrayContaining([
      "final/exodus/order/circle-first/highest-holy-20491",
      "final/exodus/order/parhelion-first/anthelion-30491",
    ]),
  );
  const wiped = advance(unresolved, 50000, "ActorControl", { command: "4000000F" });
  expect(wiped.running).toBe(false);
  expect(project(wiped, 35000)).toEqual([]);
});
