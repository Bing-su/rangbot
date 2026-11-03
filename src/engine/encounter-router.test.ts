// Explicit checkpoints demonstrate encounter changes.
import { describe, expect, it, vi } from "vite-plus/test";

import { router } from "./encounter-router";

vi.setConfig({ testTimeout: 5000 });

const definitions = [
    {
      encounter: {
        chatTriggers: [{ code: "0038", delayMs: 0, messageKey: "alertA", text: "test" }],
        entries: [],
        zoneId: "86",
      },
      id: "a",
    },
    {
      encounter: {
        chatTriggers: [{ code: "0038", delayMs: 0, messageKey: "alertB", text: "test" }],
        entries: [],
        zoneId: "353",
      },
      id: "b",
    },
  ],
  sourceId = "host",
  log = (sequence: number, line: string) => ({
    elapsedMs: sequence,
    imported: false,
    kind: "log",
    line,
    sequence,
    sourceId,
  });

describe("encounter routing", () => {
  it("selects content by territory without carrying encounter state across zones", () => {
    const initial = router.create(definitions, sourceId, { logLanguage: "ko" }),
      first = router.step(initial, log(1, "[12:00:00.000] Territory 01:86:Example")),
      alertA = router.step(first.state, log(2, "[12:00:00.000] ChatLog 00:0038::test")),
      second = router.step(alertA.state, log(3, "[12:00:00.000] Territory 01:353:Example")),
      alertB = router.step(second.state, log(4, "[12:00:00.000] ChatLog 00:0038::test")),
      unknown = router.step(alertB.state, log(5, "[12:00:00.000] Territory 01:123:Other")),
      noAlert = router.step(unknown.state, log(6, "[12:00:00.000] ChatLog 00:0038::test"));
    expect(first.state.selectedId).toBe("a");
    expect(alertA.state.session.alerts).toMatchObject([{ messageKey: "alertA" }]);
    expect(second.state.selectedId).toBe("b");
    expect(alertB.state.session.alerts).toMatchObject([{ messageKey: "alertB" }]);
    expect(unknown.state.selectedId).toBeUndefined();
    expect(noAlert.state.session.alerts).toEqual([]);
    expect(noAlert.state.session.context.logLanguage).toBe("ko");
  });

  it("waits for a new territory record after a gap and ignores stale snapshots", () => {
    const initial = router.create(definitions, sourceId),
      first = router.step(initial, {
        elapsedMs: 1,
        kind: "zoneSnapshot",
        sequence: 1,
        sourceId,
        zoneId: "86",
      }),
      gap = router.step(first.state, log(3, "[12:00:00.000] Territory 01:353:Example")),
      stale = router.step(gap.state, {
        elapsedMs: 4,
        kind: "zoneSnapshot",
        sequence: 4,
        sourceId,
        zoneId: "353",
      }),
      recovered = router.step(stale.state, log(5, "[12:00:00.000] Territory 01:353:Example"));
    expect(gap.outcome).toBe("discontinuity");
    expect(gap.state.session.encounter.zoneId).toBe("0");
    expect(gap.state.session.sequence).toBe(3);
    expect(stale.state.selectedId).toBeUndefined();
    expect(stale.state.session.encounter.zoneId).toBe("0");
    expect(recovered.state.selectedId).toBe("b");
  });

  it("drops the selected encounter on explicit source loss", () => {
    const selected = router.step(
        router.create(definitions, sourceId),
        log(1, "[12:00:00.000] Territory 01:86:Example"),
      ),
      lost = router.step(selected.state, {
        elapsedMs: 2,
        kind: "sourceLost",
        sequence: 2,
        sourceId,
      });
    expect(lost.state.selectedId).toBeUndefined();
    expect(lost.state.session.encounter.zoneId).toBe("0");
    expect(lost.state.session.initialZonePending).toBe(false);
  });

  it("rejects ambiguous territory or encounter IDs", () => {
    expect(() => router.create([definitions[0], definitions[0]], sourceId)).toThrow(
      "Encounter IDs and territory IDs must be unique and nonzero",
    );
    expect(() =>
      router.create([{ encounter: { entries: [], zoneId: "0" }, id: "a" }], sourceId),
    ).toThrow("Encounter IDs and territory IDs must be unique and nonzero");
  });

  it("owns the validated definitions after registration", () => {
    const encounter = { entries: [{ id: "one", offsetMs: 1 }], zoneId: "86" },
      initial = router.create([{ encounter, id: "a" }], sourceId);
    encounter.zoneId = "353";
    encounter.entries[0] = { id: "changed", offsetMs: 2 };
    // Verify that later caller mutations do not change the registered encounter.
    const selected = router.step(initial, log(1, "[12:00:00.000] Territory 01:86:Example"));
    expect(selected.state.selectedId).toBe("a");
    expect(selected.state.session.timeline.entries[0]?.id).toBe("one");
  });

  it("uses one validated input when selecting and initializing an encounter", () => {
    let reads = 0;
    const event = {
        elapsedMs: 1,
        kind: "zoneSnapshot",
        sequence: 1,
        sourceId,
        get zoneId() {
          reads += 1;
          if (reads === 1) {
            return "86";
          }
          return "353";
        },
      },
      result = router.step(router.create(definitions, sourceId), event);
    expect(result.state.selectedId).toBe("a");
    expect(result.state.session.zoneId).toBe("86");
    expect(reads).toBe(1);
  });
});
