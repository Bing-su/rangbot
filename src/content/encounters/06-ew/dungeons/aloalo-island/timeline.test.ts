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

function project(frame: ReturnType<typeof seal>) {
  return timelineRuntime.project(frame, { horizonMs: 20000, maxRows: 20 });
}

it.each([
  { id: "8B8C", path: "sunny", first: "arcane-armaments-12576", deadline: 235300 },
  { id: "8B90", path: "rainy", first: "arcane-armaments-16576", deadline: 233100 },
])(
  "selects Quaqua's $path route and repeats even without the Made Magic row",
  ({ id, path, first, deadline }) => {
    const initial = seal("1128");
    expect(project(advance(initial, 45000)).alternatives).toHaveLength(2);
    const route = advance(initial, 52600, "StartsUsing", { id, source: "Quaqua" });
    expect(route.phaseId).toBe("quaqua-left/opening/route/" + path);
    expect(project(route).rows[0]).toMatchObject({
      eventId: "quaqua-left/opening/route/" + path + "/" + first,
      remainingMs: 5000,
    });
    const continued = advance(route, deadline);
    expect(continued.phaseId).toBe("quaqua-left/quaqua-left-" + path + "-loop");
    expect(project(continued).rows[1]).toMatchObject({ remainingMs: 10100 });
  },
);

it("uses Ketuduke's branch clock before converging on the common rotation", () => {
  const path = advance(seal("112B"), 137000, "StartsUsing", { id: "8D11", source: "Ketuduke" });
  expect(path.phaseId).toBe("ketuduke/opening/route/path-two");
  expect(project(path).rows[0]).toMatchObject({
    eventId: "ketuduke/opening/route/path-two/tidal-wave-cast-23392",
    remainingMs: 2200,
  });
  const continued = advance(path, 208200);
  expect(continued.phaseId).toBe("ketuduke/ketuduke-loop");
  expect(project(continued).rows[1]).toMatchObject({
    eventId: "ketuduke/ketuduke-loop/bubble-net-28100",
    remainingMs: 10000,
  });
  const wipe = advance(continued, 208201, "SystemLogMessage", { id: "7DE" });
  expect(project(wipe).rows).toEqual([]);
});
