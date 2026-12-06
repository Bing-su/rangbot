import { advance } from "$project/tests/helpers/timeline-replay";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const doc = timelineDocument.read(authored);

function seal(param1: string) {
  return advance(timelineRuntime.create(doc), 0, "SystemLogMessage", { id: "7DC", param1 });
}

function withCast(frame: ReturnType<typeof seal>, at: number, id: string) {
  return advance(frame, at, "StartsUsing", { id, source: "Geryon the Steer" });
}

function project(frame: ReturnType<typeof seal>) {
  return timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 20 });
}

it.each([
  { at: 19700, id: "74C7", route: "pump", next: "exploding-catapult-12247" },
  { at: 14700, id: "74D2", route: "no-pump", next: "subterranean-shudder-20197" },
])("selects the left-door $route route at the observed cast", ({ at, id, route, next }) => {
  const pending = seal("1068");
  expect(project(pending).alternatives.map((p) => p.optionId)).toHaveLength(2);
  const chosen = withCast(pending, at, id);
  expect(chosen.phaseId).toBe("geryon-left/opening/route/" + route);
  expect(project(chosen).rows[0]).toMatchObject({
    eventId: chosen.phaseId + "/" + next,
    remainingMs: 5000,
  });
  expect(project(chosen).alternatives).toHaveLength(0);
});

it.each([
  { at: 76200, id: "74D9", fallback: "intake", next: "explosion-32806", remainingMs: 4400 },
  { at: 78200, id: "74DA", fallback: "boulder", next: "explosion-40817", remainingMs: 3500 },
])(
  "recovers a missing middle-door map effect with $fallback",
  ({ at, id, fallback, next, remainingMs }) => {
    const chosen = advance(seal("1070"), at, "Ability", { id, source: "Geryon the Steer" });
    expect(chosen.phaseId).toBe("geryon-middle/fallback-" + fallback);
    expect(project(chosen).rows[1]).toMatchObject({
      eventId: chosen.phaseId + "/" + next,
      remainingMs,
    });
  },
);

it("repeats only on the observed pump-route raidwide", () => {
  const chosen = withCast(seal("1068"), 19700, "74C7");
  const tail = advance(chosen, 330001);
  expect(tail.phaseId).toBe("geryon-left/opening/route/pump");
  expect(project(tail).rows[0]).toMatchObject({
    eventId: "geryon-left/opening/route/pump/runaway-runoff-15411",
  });
  const repeat = advance(chosen, 330000, "Ability", { id: "74D2", source: "Geryon the Steer" });
  expect(repeat.phaseId).toBe("geryon-left/repeat-pump");
  expect(project(repeat).rows[1]).toMatchObject({
    eventId: "geryon-left/repeat-pump/runaway-runoff-14009",
    remainingMs: 11100,
  });
});

it.each([
  { cast: "74A2", route: "gale", at: 19700, next: "infern-gale-100237" },
  { cast: "7491", route: "brand", at: 23800, next: "infern-brand-110278" },
  { cast: "74A7", route: "well", at: 19700, next: "infern-well-120237" },
])("selects Shadowcaster's $route route", ({ cast, route, at, next }) => {
  const chosen = advance(seal("106E"), at, "StartsUsing", {
    id: cast,
    source: "Shadowcaster Zeless Gah",
  });
  expect(chosen.phaseId).toBe("zeless-gah/opening/route/" + route);
  expect(project(chosen).rows[0]).toMatchObject({
    eventId: chosen.phaseId + "/" + next,
    remainingMs: 4000,
  });
  const wiped = advance(chosen, 50000, "SystemLogMessage", { id: "7DE" });
  expect(project(wiped).rows).toEqual([]);
});
