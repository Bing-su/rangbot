import timeline from "$project/tests/fixtures/status-timeline.kdl?raw";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineInput } from "./timeline-input";

vi.setConfig({ testTimeout: 5000 });

const encounter = {
    timeline,
    timelineTriggers: [{ beforeMs: 0, entryId: "opening", messageKey: "openingWarning" }],
    zoneId: "123",
  },
  sourceId = "status-test",
  record = (sequence: number, elapsedMs: number, line: string) => ({
    elapsedMs,
    imported: false,
    kind: "log",
    line,
    sequence,
    sourceId,
  }),
  zone = record(1, 0, "[12:00:00.000] Territory 01:123:Fixture"),
  tick = { elapsedMs: 2500, kind: "tick", sequence: 3, sourceId };

describe("status observations through the ordered session", () => {
  it("declares status fields without claiming snapshots or numeric duration predicates", () => {
    expect(timelineInput.inspect(timelineDocument.read(timeline)).diagnostics).toEqual([]);
    const unsupported = timelineDocument.read(
      'timeline 1 "Input" { start "GainsEffect" durationMs="5000"; event "event" 0 name="Event"; }',
    );
    expect(timelineInput.inspect(unsupported).diagnostics).toContainEqual({
      field: "durationMs",
      kind: "GainsEffect",
      reason: "unsupported-field",
    });
  });

  it.each([
    "[12:00:00.000] StatusAdd 1A:d71:Effect:5.00:40000001:Boss:10000001:Player:0a:50000:60000",
    "26|2026-11-03T12:00:00+09:00|d71|Effect|5.00|40000001|Boss|10000001|Player|0a|50000|60000|0123456789abcdef",
  ])("starts a structured timeline and delivers its alert from either log form", (line) => {
    const begun = replay.runOrdered(encounter, sourceId, [zone, record(2, 0, line)]),
      delivered = replay.runOrdered(encounter, sourceId, [zone, record(2, 0, line), tick]);
    expect(session.upcoming(begun.current.session)).toMatchObject([{ id: "opening" }]);
    expect(delivered.current.session.alerts).toMatchObject([{ messageKey: "openingWarning" }]);
  });

  it("cancels predictions on removal without inferring the rest of the target's effects", () => {
    const result = replay.runOrdered(encounter, sourceId, [
      zone,
      record(
        2,
        0,
        "[12:00:00.000] StatusAdd 1A:D71:Effect:5.00:40000001:Boss:10000001:Player:00:50000:60000",
      ),
      record(
        3,
        1000,
        "[12:00:01.000] StatusRemove 1E:D71:Effect:opaque:40000001:Boss:10000001:Player:00",
      ),
      { ...tick, sequence: 4 },
    ]);
    expect(result.current.session.alerts).toEqual([]);
    expect(session.upcoming(result.current.session)).toEqual([]);
  });
});
