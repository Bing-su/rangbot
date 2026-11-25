// Explicit checkpoints demonstrate encounter changes.
import { describe, expect, it, vi } from "vite-plus/test";

import { router } from "./encounter-router";

vi.setConfig({ testTimeout: 5000 });

const definition = (id: string, zoneId: string, messageKey: string) => ({
    id,
    encounter: {
      zoneId,
      timeline: 'timeline 2 "Routing probe" {}',

      encounterLogRules: [
        {
          id: "alert",
          scope: "encounter",
          on: { eventKind: "gameLog", match: { code: "0038", text: "test" } },
          alert: { messageKey },
        },
      ],
    },
  }),
  definitions = [definition("a", "86", "alertA"), definition("b", "353", "alertB")],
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
  it("creates independent sources from one detached preparation with fresh contexts", () => {
    const authoredEntry = definition("a", "86", "alertA"),
      authored = [authoredEntry],
      prepared = router.prepare(authored);
    authoredEntry.id = "changed";
    const first = router.createPrepared(prepared, "first", { logLanguage: "en" }),
      second = router.createPrepared(prepared, "second", { logLanguage: "ko" });
    expect(first.entries).toBe(second.entries);
    expect(first.entries[0]?.id).toBe("a");
    expect(first.sourceSession).not.toBe(second.sourceSession);
    expect(second.sourceSession.context.logLanguage).toBe("ko");
    expect(first.sourceSession.context.logLanguage).toBe("en");
  });

  it("reuses the prepared timeline on territory entry without retaining previous combat state", () => {
    const initial = router.create([definition("a", "86", "alertA")], sourceId),
      prepared = initial.entries[0]?.initialSession.structured?.frame,
      enter = (state: typeof initial, sequence: number, zoneId: string) =>
        router.step(state, {
          kind: "zoneSnapshot",
          sourceId,
          sequence,
          elapsedMs: sequence,
          zoneId,
        }).state,
      entered = enter(initial, 1, "86"),
      alerted = router.step(entered, log(2, "[12:00:00.000] ChatLog 00:0038::test")).state,
      left = enter(alerted, 3, "353"),
      returned = enter(left, 4, "86");
    expect(prepared).toBeDefined();
    expect(entered.sessions[0]?.session.structured?.frame.document).toBe(prepared?.document);
    expect(alerted.session.alerts).toHaveLength(1);
    expect(returned.sessions[0]?.session.structured?.frame.document).toBe(prepared?.document);
    expect(returned.session.alerts).toEqual([]);
    expect(initial.entries[0]?.initialSession.logRuleState.size).toBe(0);
  });

  it("projects authored timeline names while keeping event IDs and alerts independent", () => {
    const initial = router.create(
        [
          {
            id: "named",
            encounter: {
              zoneId: "86",
              timeline:
                'timeline 2 "Names" { start "GameLog" code="0038" line="test"; event "event-id" 2 name="English name";}',
              timelineTriggers: [{ entryId: "event-id", beforeMs: 0, messageKey: "alert-id" }],
            },
          },
        ],
        sourceId,
      ),
      entered = router.step(initial, log(1, "[12:00:00.000] Territory 01:86:Example")),
      started = router.step(entered.state, log(2, "[12:00:00.000] ChatLog 00:0038::test"));
    expect(router.timeline(started.state).upcoming).toMatchObject([
      { id: "event-id", name: "English name" },
    ]);
  });
  it("runs two definitions in one region with the same observed world and distinct content attribution", () => {
    const initial = router.create(
        [definition("a", "86", "alertA"), definition("b", "86", "alertB")],
        sourceId,
      ),
      entered = router.step(initial, log(1, "[12:00:00.000] Territory 01:86:Example")),
      result = router.step(entered.state, log(2, "[12:00:00.000] ChatLog 00:0038::test"));
    expect(result.state.sessions.map((entry) => entry.id)).toEqual(["a", "b"]);
    expect(
      result.state.session.alerts.map(({ contentId, messageKey }) => [contentId, messageKey]),
    ).toEqual([
      ["a", "alertA"],
      ["b", "alertB"],
    ]);
    expect(result.state.sessions[0]?.session.world).toBe(result.state.sessions[1]?.session.world);
    expect(result.state.sessions[0]?.session.world).toBe(result.state.sourceSession.world);
  });

  it("binds one definition to the actual selected region from its normalized list", () => {
    const initial = router.create(
        [{ ...definition("a", "86", "alertA"), zoneIds: ["86", "353"] }],
        sourceId,
      ),
      entered = router.step(initial, log(1, "[12:00:00.000] Territory 01:353:Example")),
      result = router.step(entered.state, log(2, "[12:00:00.000] ChatLog 00:0038::test"));
    expect(result.state.selectedId).toBe("a");
    expect(result.state.sessions[0]?.session.encounter.zoneId).toBe("353");
    expect(result.state.session.alerts).toMatchObject([{ messageKey: "alertA" }]);
  });

  it("updates resolver context in every active definition and the source without resetting work", () => {
    const initial = router.create(
        [definition("a", "86", "alertA"), definition("b", "86", "alertB")],
        sourceId,
      ),
      entered = router.step(initial, log(1, "[12:00:00.000] Territory 01:86:Example")),
      updated = router.setContext(entered.state, {
        logLanguage: "ko",
        options: { strategy: "left" },
      }),
      result = router.step(updated, log(2, "[12:00:00.000] ChatLog 00:0038::test"));
    expect(result.state.sourceSession.context.logLanguage).toBe("ko");
    expect(result.state.sessions.map((entry) => entry.session.context)).toEqual([
      { logLanguage: "ko", options: { strategy: "left" } },
      { logLanguage: "ko", options: { strategy: "left" } },
    ]);
  });

  it("keeps host query correlation unique across definitions and settles only the owning request", () => {
    const entries = ["a", "b"].map((id) => ({
        id,
        encounter: {
          zoneId: "86",
          encounterLogRules: [
            {
              id: "query",
              scope: "encounter",
              on: { eventKind: "gameLog", match: { code: "0038", text: "query" } },
              request: () => ({ actorIds: ["40000001"], maxAgeMs: 100, timeoutMs: 1000 }),
              alert: { messageKey: id },
            },
          ],
        },
      })),
      entered = router.step(
        router.create(entries, sourceId),
        log(1, "[12:00:00.000] Territory 01:86:Example"),
      ),
      requested = router.step(entered.state, log(2, "[12:00:00.000] ChatLog 00:0038::query")),
      ids = requested.state.session.positionRequests.map((request) => request.requestId),
      reply = router.step(requested.state, {
        sourceId,
        kind: "positionQueryResult",
        sequence: 3,
        elapsedMs: 3,
        requestId: ids[1],
        result: {
          kind: "positions",
          positions: [{ actorId: "40000001", sampledAtMs: 2, x: 1, y: 2 }],
        },
      });
    expect(new Set(ids).size).toBe(2);
    expect(ids.every((id) => /^2:\d+$/.test(id))).toBe(true);
    expect(reply.state.session.alerts).toMatchObject([{ contentId: "b", messageKey: "b" }]);
    expect(reply.state.sessions[0]?.session.logRuleTasks).toHaveLength(1);
    expect(reply.state.sessions[1]?.session.logRuleTasks).toEqual([]);
  });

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

  it("rejects duplicate encounter IDs and zero territory IDs", () => {
    const duplicate = definition("duplicate", "86", "alertA");
    expect(() => router.create([duplicate, duplicate], sourceId)).toThrow(
      "Encounter IDs must be unique and territory IDs nonzero",
    );
    expect(() => router.create([{ encounter: { zoneId: "0" }, id: "a" }], sourceId)).toThrow(
      "Encounter IDs must be unique and territory IDs nonzero",
    );
  });

  it("owns the validated definitions after registration", () => {
    const encounter = {
        timeline: 'timeline 2 "Ownership" { event "one" 1 name="One";}',
        zoneId: "86",
      },
      initial = router.create([{ encounter, id: "a" }], sourceId);
    encounter.zoneId = "353";
    encounter.timeline = 'timeline 2 "Changed" {}';
    // Verify that later caller mutations do not change the registered encounter.
    const selected = router.step(initial, log(1, "[12:00:00.000] Territory 01:86:Example"));
    expect(selected.state.selectedId).toBe("a");
    expect(selected.state.session.structured?.frame.document.events[0]?.id).toBe("one");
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
