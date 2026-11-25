import statusTimeline from "$project/tests/fixtures/status-timeline.kdl?raw";
import { example as encounter } from "$project/tests/fixtures/synthetic-example/encounter";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import type { RuleContext } from "$src/content/authoring";
import { compileEncounter } from "$src/content/compile-encounter";
import { sameActor } from "$src/engine/actor-id";
import { router } from "$src/engine/encounter-router";
import { inputAdapter as adapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const sourceId = "identity-source",
  time = "2026-11-03T12:00:00+09:00",
  hash = "0123456789abcdef",
  log = (sequence: number, elapsedMs: number, line: string) => ({
    elapsedMs,
    imported: false,
    kind: "log",
    line,
    sequence,
    sourceId,
  }),
  message = (sequence: number, elapsedMs: number, payload: InputFixture) => ({
    elapsedMs,
    imported: false,
    kind: "overlayEvent",
    payload: JSON.stringify(payload),
    sequence,
    sourceId,
  }),
  zone = { type: "ChangeZone", zoneID: 0x1_23, zoneName: "Example" },
  player = { charID: 0x10_00_00_01, charName: "Player", type: "ChangePrimaryPlayer" },
  zoneLog = `01|${time}|123|Example|${hash}`,
  playerLog = `02|${time}|10000001|Player|${hash}`,
  cast = `20|${time}|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|${hash}`,
  marker = `27|${time}|10000001|Player|0|0|00A9|0|0|0|${hash}`,
  beginning = [message(1, 0, zone), message(2, 0, player), log(3, 100, cast)],
  markerEncounter = compileEncounter(
    {
      id: "marker-identity",
      zoneId: "123",

      triggers: [
        {
          id: "self",
          scope: "encounter",
          eventKind: "headMarker",
          match: { markerId: "00A9" },
          condition: ({ event, world }: RuleContext<"headMarker">) =>
            sameActor(event.targetId, world.player.id),
          alert: { messageKey: "self" },
        },
        { id: "move", on: { kind: "timelineCue", eventId: "move" }, alert: { messageKey: "move" } },
      ],
    },
    `timeline 2 "Marker identity" {
    start "StartsUsing" id="ABCD"
    event "move" 1 name="Move"
}
`,
    { en: '[messages]\nself="Self"\nmove="Move"', ko: '[messages]\nself="Self"\nmove="Move"' },
  ).encounter;

describe("identity observations from built-in messages", () => {
  it("shares log/event identity, self targeting, scheduling and replay behavior", () => {
    const tail = [log(4, 200, marker), { elapsedMs: 1100, kind: "tick", sequence: 5, sourceId }],
      direct = replay.runOrdered(markerEncounter, sourceId, [
        log(1, 0, zoneLog),
        log(2, 0, playerLog),
        log(3, 100, cast),
        ...tail,
      ]),
      received = replay.runOrdered(markerEncounter, sourceId, [...beginning, ...tail]);
    expect(received.current).toEqual(direct.current);
    expect(received.frames[3]?.state.session.alerts).toMatchObject([{ messageKey: "self" }]);
    expect(received.current.session.alerts).toMatchObject([{ dueMs: 1100, messageKey: "move" }]);
    expect(received.current.session.zoneId).toBe("123");
    expect(received.current.session.playerId).toBe("10000001");
  });

  it("selects and changes encounters from numeric zone IDs while preserving the original message", () => {
    const initial = router.create(
        [
          { encounter, id: "one" },
          { encounter: { ...encounter, zoneId: "456" }, id: "two" },
        ],
        sourceId,
      ),
      first = router.step(initial, message(1, 0, zone)),
      active = router.step(first.state, log(2, 100, cast)),
      changed = router.step(active.state, message(3, 200, { ...zone, zoneID: 0x4_56 }));
    expect(first.state.selectedId).toBe("one");
    expect(first.state.session.messages[0]?.event).toEqual(zone);
    expect(first.state.session.record).toBeUndefined();
    expect(active.state.session.logRuleTasks).toHaveLength(1);
    expect(changed.state.selectedId).toBe("two");
    expect(changed.state.session.logRuleTasks).toEqual([]);
    expect(changed.state.session.initialZonePending).toBe(false);
  });

  it.each([0, 3_758_096_384, 0x10_00_00_02])(
    "cancels pending work on missing or replaced player %s",
    (charID) => {
      const before = replay.runOrdered(encounter, sourceId, beginning).current,
        after = adapter.step(before, message(4, 200, { ...player, charID }));
      expect(after.state.session.cleared).toBe(true);
      expect(after.state.session.logRuleTasks).toEqual([]);
      expect(before.session.logRuleTasks).toHaveLength(1);
      const expectedId = charID === 0x10_00_00_02 ? "10000002" : undefined;
      expect(after.state.session.playerId).toBe(expectedId);
      expect(after.state.session.playerName).toBe(
        expectedId === undefined ? undefined : player.charName,
      );
    },
  );

  it("keeps a nullable name unknown and uses eight-digit actor IDs for small numeric values", () => {
    const result = replay.runOrdered(markerEncounter, sourceId, [
      message(1, 0, { ...zone, zoneName: null }),
      message(2, 0, { ...player, charID: 1, charName: null }),
      log(3, 100, marker.replace("10000001", "00000001")),
    ]);
    expect(result.current.session.playerId).toBe("00000001");
    expect(result.current.session.playerName).toBeUndefined();
    expect(result.current.session.alerts).toMatchObject([{ messageKey: "self" }]);
  });

  it("cancels scoped structured cues when an event message replaces the player", () => {
    const definition = {
        timeline: statusTimeline,
        timelineTriggers: [
          { beforeMs: 2000, delayMs: 3000, entryId: "opening", messageKey: "openingWarning" },
        ],
        zoneId: "123",
      },
      active = replay.runOrdered(definition, sourceId, [
        message(1, 0, zone),
        message(2, 0, player),
        log(
          3,
          0,
          `26|${time}|D71|Effect|5.00|40000001|Boss|10000001|Player|00|50000|60000|${hash}`,
        ),
      ]).current,
      changed = adapter.step(active, message(4, 1000, { ...player, charID: 0x10_00_00_02 })),
      ticked = adapter.step(changed.state, {
        elapsedMs: 3500,
        kind: "tick",
        sequence: 5,
        sourceId,
      });
    expect(active.session.pending).toMatchObject([{ dueMs: 3000, messageKey: "openingWarning" }]);
    expect(session.upcoming(active.session)).not.toEqual([]);
    expect(changed.state.session.cleared).toBe(true);
    expect(session.upcoming(changed.state.session)).toEqual([]);
    expect(ticked.state.session.alerts).toEqual([]);
  });

  it("retains same-territory reentry invalidation and rejects a stale initial snapshot", () => {
    const active = replay.runOrdered(encounter, sourceId, beginning).current,
      repeated = adapter.step(active, message(4, 200, zone)),
      snapshot = adapter.step(repeated.state, {
        elapsedMs: 200,
        kind: "zoneSnapshot",
        sequence: 5,
        sourceId,
        zoneId: "456",
      });
    expect(repeated.state.session.cleared).toBe(true);
    expect(repeated.state.session.playerId).toBeUndefined();
    expect(active.session.structured?.frame.clocks[0]?.originMs).toBe(100);
    expect(repeated.state.session.structured?.frame.clocks[0]?.originMs).toBe(100);
    expect(snapshot.state.session.zoneId).toBe("123");
  });

  it("does not apply imported or discontinuous identity snapshots", () => {
    const initial = router.create([{ encounter, id: "one" }], sourceId),
      skipped = router.step(initial, { ...message(1, 0, zone), imported: true }),
      lost = router.step(skipped.state, message(3, 100, zone)),
      recovered = router.step(lost.state, message(4, 200, zone));
    expect(skipped.outcome).toBe("skippedImport");
    expect(skipped.state.selectedId).toBeUndefined();
    expect(lost.outcome).toBe("discontinuity");
    expect(lost.state.selectedId).toBeUndefined();
    expect(recovered.state.selectedId).toBe("one");
  });

  it("does not treat a map ID as a territory or accept a string-valued numeric player ID", () => {
    const active = replay.runOrdered(encounter, sourceId, beginning).current,
      mapped = adapter.step(
        active,
        message(4, 200, {
          mapID: 0x4_56,
          placeName: "Place",
          placeNameSub: "Sub",
          regionName: "Region",
          type: "ChangeMap",
        }),
      );
    expect(mapped.state.session.zoneId).toBe("123");
    expect(mapped.state.session.playerId).toBe("10000001");
    expect(() => adapter.step(active, message(4, 200, { ...player, charID: "10000001" }))).toThrow(
      "Invalid supported OverlayPlugin event:",
    );
    expect(active.session.logRuleTasks).toHaveLength(1);
  });
});
