import examples from "$project/tests/fixtures/overlay-events.json";
import wire from "$project/tests/fixtures/overlay-input.json";
import statusTimeline from "$project/tests/fixtures/status-timeline.kdl?raw";
import { example as encounter } from "$project/tests/fixtures/synthetic-example/encounter";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { router } from "$src/engine/encounter-router";
import { inputAdapter as adapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
import { world } from "$src/engine/world/world";
import { describe, expect, it, vi } from "vite-plus/test";

import { overlayInput } from "./overlay-input";

vi.setConfig({ testTimeout: 5000 });

const sourceId = "overlay-fixture",
  message = (payload: InputFixture, sequence = 1) => ({
    elapsedMs: sequence,
    imported: false,
    kind: "overlayEvent",
    payload: JSON.stringify(payload),
    sequence,
    sourceId,
  }),
  control = (kind: "tick" | "reset" | "sourceLost", sequence: number) => ({
    elapsedMs: sequence,
    kind,
    sequence,
    sourceId,
  });

it("reads a party member ID with leading zeros and still validates its numeric objectId", () => {
  const roster = examples.find((example) => example.type === "PartyChanged");
  const member = roster?.party?.[0];
  if (roster === undefined || member === undefined) {
    throw new Error("Missing party fixture");
  }
  const raw = (id: string) => JSON.stringify({ ...roster, party: [{ ...member, id }] });
  expect(overlayInput.read(raw("0010000001"))?.event).toMatchObject({
    party: [{ id: "0010000001", objectId: 0x10000001 }],
  });
  expect(() => overlayInput.read(raw("0010000002"))).toThrow(
    "Party member id does not match objectId",
  );
});

describe("ordered OverlayPlugin event input", () => {
  it.each(examples)("preserves $type in the same live and replay frame", (payload) => {
    const event = message(payload),
      live = adapter.step(adapter.create(encounter, sourceId), event),
      replayed = replay.runOrdered(encounter, sourceId, [event]);
    expect(live).toEqual(replayed.frames[0]);
    expect(live.state.session.messages[0]?.event).toEqual(payload);
    expect(live.state.session.messages[0]?.raw).toBe(event.payload);
    const expectedZone = payload.type === "ChangeZone" ? payload.zoneID?.toString(16) : undefined;
    expect(live.state.session.zoneId).toBe(expectedZone);
    expect(live.state.session.alerts).toEqual([]);
  });

  it("shares C# serialization, exact IDs and wrapped-cast execution", () => {
    const result = replay.runOrdered(encounter, sourceId, wire),
      first = result.frames[0]?.state.session.messages[0];
    expect(first?.event).toMatchObject({
      partyInfo: { partyId: "9223372036854775807", partyId_2: "-9223372036854775808" },
      type: "PartyChanged",
    });
    expect(first?.raw).toBe(wire[0]?.payload);
    expect(result.frames[1]?.state.session.messages[0]?.event.type).toBe("ChangeZone");
    expect(result.frames[2]?.state.session.record?.kind).toBe("StartsUsing");
    expect(result.frames[2]?.state.session.messages[0]?.event.type).toBe("LogLine");
    expect(result.current.session.alerts).toMatchObject([{ dueMs: 1100, messageKey: "move" }]);
    expect(result.current.session.messages[0]).toBeUndefined();
    expect(result.current.session.record).toBeUndefined();
  });

  it("routes a wrapped zone through encounter selection without changing source sequence", () => {
    const rawLine = wire[1]?.line;
    if (rawLine === undefined) {
      throw new Error("Missing zone fixture");
    }
    const state = router.create([{ encounter, id: "example" }], sourceId),
      event = message({ line: rawLine.split("|"), rawLine, type: "LogLine" }),
      next = router.step(state, event);
    expect(next.state.selectedId).toBe("example");
    expect(next.state.session.sequence).toBe(event.sequence);
    expect(next.state.session.record?.kind).toBe("ChangeZone");
    expect(next.state.session.messages[0]?.event.type).toBe("LogLine");
  });

  it("retains a direct network cast as LogLine and schedules its alert once", () => {
    const wrapped = wire[2]?.payload;
    if (wrapped === undefined) {
      throw new Error("Missing cast fixture");
    }
    const expected = overlayInput.read(wrapped)?.event;
    if (expected?.type !== "LogLine") {
      throw new Error("Missing LogLine envelope");
    }
    const direct = {
      elapsedMs: 100,
      imported: false,
      kind: "log",
      line: expected.rawLine,
      sequence: 3,
      sourceId,
    };
    const result = replay.runOrdered(encounter, sourceId, [...wire.slice(0, 2), direct]);
    expect(result.current.session.messages[0]?.event).toEqual(expected);
    expect(result.current.session.logRuleTasks).toMatchObject([
      { dueMs: 1100, rule: { alert: { messageKey: "move" } } },
    ]);
  });

  it("feeds wrapped status observations into the same structured timeline executor", () => {
    const definition = {
        timeline: statusTimeline,
        timelineTriggers: [{ beforeMs: 0, entryId: "opening", messageKey: "openingWarning" }],
        zoneId: "123",
      },
      logs = [
        "01|2026-11-03T12:00:00+09:00|123|Example|0123456789abcdef",
        "26|2026-11-03T12:00:00+09:00|D71|Effect|5.00|40000001|Boss|10000001|Player|0A|50000|60000|0123456789abcdef",
      ].map((line, index) => ({
        elapsedMs: 0,
        imported: false,
        kind: "log",
        line,
        sequence: index + 1,
        sourceId,
      })),
      wrapped = logs.map(({ line, ...metadata }) => ({
        ...metadata,
        kind: "overlayEvent",
        payload: JSON.stringify({ line: line.split("|"), rawLine: line, type: "LogLine" }),
      })),
      tick = { ...control("tick", 3), elapsedMs: 2500 },
      direct = replay.runOrdered(definition, sourceId, [...logs, tick]),
      received = replay.runOrdered(definition, sourceId, [...wrapped, tick]);
    expect(received.current).toEqual(direct.current);
    expect(received.current.session.alerts).toMatchObject([{ messageKey: "openingWarning" }]);
  });

  it.each(["tick", "reset", "sourceLost"] as const)("clears frame evidence on %s", (kind) => {
    const initial = adapter.create(encounter, sourceId),
      received = adapter.step(
        initial,
        message({ inACTCombat: true, inGameCombat: false, type: "InCombat" }),
      ),
      next = adapter.step(received.state, control(kind, 2));
    expect(next.state.session.messages[0]).toBeUndefined();
    expect(received.state.session.messages[0]?.event.type).toBe("InCombat");
    expect(initial.session.messages[0]).toBeUndefined();
  });

  it("skips imports and discards a gapped message before parsing its payload", () => {
    const initial = adapter.create(encounter, sourceId),
      event = { ...message({}, 1), payload: "malformed" },
      imported = adapter.step(initial, { ...event, imported: true }),
      gap = adapter.step(imported.state, { ...event, elapsedMs: 3, sequence: 3 });
    expect(imported.outcome).toBe("skippedImport");
    expect(gap.outcome).toBe("discontinuity");
    expect(gap.state.session.sequence).toBe(3);
    expect(gap.state.session.messages[0]).toBeUndefined();
  });

  it("never executes ImportedLogLines as live numbered input", () => {
    const result = adapter.step(
      adapter.create(encounter, sourceId),
      message({ logLines: [wire[1]?.line], type: "ImportedLogLines" }),
    );
    expect(result.state.session.zoneId).toBeUndefined();
    expect(result.state.session.record).toBeUndefined();
    expect(result.state.session.messages[0]?.event.type).toBe("ImportedLogLines");
  });

  it("rejects malformed envelopes and inner logs without changing the prior frame", () => {
    const initial = replay.runOrdered(encounter, sourceId, wire.slice(0, 3)).current,
      invalid = [
        { ...message({ inACTCombat: true, type: "InCombat" }), payload: "bad JSON" },
        message({ inACTCombat: "true", inGameCombat: false, type: "InCombat" }),
        message({ line: ["20", "broken"], rawLine: "20|broken", type: "LogLine" }),
        message({ line: ["different"], rawLine: "20|broken", type: "LogLine" }),
        // Joining the merged slots would match rawLine, but the producer never merges them.
        message({
          line: [wire[1]?.line],
          rawLine: wire[1]?.line,
          type: "LogLine",
        }),
        { ...message({}), payload: { gameVersion: "fixture", type: "GameVersion" } },
      ];
    for (const event of invalid) {
      expect(() => adapter.step(initial, { ...event, elapsedMs: 1100, sequence: 4 })).toThrow(
        /(Invalid supported (ACT log line|OverlayPlugin event)|Invalid input)/,
      );
    }
    expect(initial.session.sequence).toBe(3);
    expect(initial.session.messages[0]?.event.type).toBe("LogLine");
    expect(initial.session.logRuleTasks).toMatchObject([
      { dueMs: 1100, rule: { alert: { messageKey: "move" } } },
    ]);
    expect(initial.session.alerts).toEqual([]);
  });

  it("retains extensions as immutable JSON evidence", () => {
    const snapshot = overlayInput.read(
      JSON.stringify({ msg: { values: [1, 2] }, source: "fixture", type: "BroadcastMessage" }),
    );
    if (snapshot?.event.type !== "BroadcastMessage") {
      throw new Error("Missing broadcast fixture");
    }
    const { msg } = snapshot.event;
    if (!(msg instanceof Object)) {
      throw new Error("Missing nested object");
    }
    const values: unknown = Object.getOwnPropertyDescriptor(msg, "values")?.value;
    if (!Array.isArray(values)) {
      throw new Error("Missing nested values");
    }
    expect(Object.isFrozen(snapshot)).toBe(true);
    expect(Object.isFrozen(msg)).toBe(true);
    expect(Object.isFrozen(values)).toBe(true);
    expect(Reflect.set(msg, "values", [])).toBe(false);
  });

  it("ignores unknown types while advancing the ordered source clock", () => {
    const result = adapter.step(
      adapter.create(encounter, sourceId),
      message({ type: "FutureEvent", value: 1 }),
    );
    expect(result.state.session.sequence).toBe(1);
    expect(result.state.session.messages[0]).toBeUndefined();
    expect(result.state.session.record).toBeUndefined();
  });
});

describe("shared world observations", () => {
  it("keeps numbered membership and the callback roster as independent evidence", () => {
    const roster = examples.find((example) => example.type === "PartyChanged"),
      [, zone] = wire;
    if (roster === undefined || zone === undefined) {
      throw new Error("Missing party or zone fixture");
    }
    const initial = adapter.create(encounter, sourceId),
      entered = adapter.step(initial, { ...zone, elapsedMs: 1, sequence: 1, sourceId }).state,
      listed = adapter.step(entered, {
        elapsedMs: 2,
        imported: false,
        kind: "log",
        line: "[12:00:00.000] PartyList 0B:0",
        sequence: 2,
        sourceId,
      }).state,
      received = adapter.step(listed, message(roster, 3)).state,
      queries = world.queries(received.session.world, received.session.elapsedMs),
      unavailable = adapter.step(received, {
        elapsedMs: 4,
        kind: "partyRosterUnavailable",
        sequence: 4,
        sourceId,
      }).state,
      afterLoss = world.queries(unavailable.session.world, 4),
      recovered = adapter.step(unavailable, message(roster, 5)).state;
    expect(queries.partyMembership()).toEqual({
      elapsedMs: 2,
      members: [],
      partyCount: 0,
      sequence: 2,
    });
    expect(queries.partyRoster()).toMatchObject({
      elapsedMs: 3,
      event: { party: [{ id: "10000001", inParty: true }], type: "PartyChanged" },
      kind: "overlayEvent",
      sequence: 3,
    });
    expect(afterLoss.partyRoster()).toBeUndefined();
    expect(afterLoss.partyMembership()).toEqual(queries.partyMembership());
    expect(world.queries(recovered.session.world, 5).partyRoster()?.sequence).toBe(5);
  });

  it("preserves empty party evidence and invalidates player snapshots on replacement", () => {
    const player = { charID: 268_435_457, charName: "Player", type: "ChangePrimaryPlayer" },
      map = { mapID: 0, placeName: "", placeNameSub: "", regionName: "", type: "ChangeMap" },
      party = {
        party: [],
        partyInfo: {
          allianceFlags: 0,
          currentPartyFlags: 0,
          memberCount: 0,
          partyId: 0,
          partyId_2: 0,
          partyLeaderIndex: 0,
        },
        type: "PartyChanged",
      },
      gauge = {
        Data: { OathGauge: 0 },
        Job: 19,
        RawData: [0, 0, 0, 0, 0, 0, 0, 0],
        type: "JobGaugeChanged",
      },
      { frames } = replay.runOrdered(encounter, sourceId, [
        message(player),
        message(map, 2),
        message(party, 3),
        message(gauge, 4),
        message({ ...player, charName: "Renamed" }, 5),
        message({ ...player, charID: player.charID + 1 }, 6),
      ]);
    const before = frames[3]?.state.session.world,
      renamed = frames[4]?.state.session.world,
      replaced = frames[5]?.state.session.world;
    expect(before?.party?.event.party).toEqual([]);
    expect(before?.gauge?.event).toEqual(gauge);
    expect(renamed).toBe(before);
    expect(replaced?.party).toBeUndefined();
    expect(replaced?.gauge).toBeUndefined();
    expect(replaced?.map).toBe(before?.map);
  });

  it("retains numbered combat evidence identically through wrapped and direct logs", () => {
    const line = "260|2026-11-03T12:00:00+09:00|0|1|0|1|0123456789abcdef",
      wrapped = message({ line: line.split("|"), rawLine: line, type: "LogLine" }),
      direct = { ...control("tick", 1), imported: false, kind: "log", line },
      tick = control("tick", 2),
      fromLog = replay.runOrdered(encounter, sourceId, [direct, tick]).current.session,
      fromWrapper = replay.runOrdered(encounter, sourceId, [wrapped, tick]).current.session;
    expect(fromWrapper.world).toEqual(fromLog.world);
    expect(fromLog.world.combat).toEqual({
      elapsedMs: 1,
      event: { inACTCombat: false, inGameCombat: true, type: "InCombat" },
      kind: "log",
      sequence: 1,
    });
  });

  it("retains facts on pull reset and invalidates them on territory reentry or source loss", () => {
    const zone = { type: "ChangeZone", zoneID: 291, zoneName: "Area" },
      map = { mapID: 0, placeName: "", placeNameSub: "", regionName: "", type: "ChangeMap" },
      { frames } = replay.runOrdered(encounter, sourceId, [
        message(zone),
        message(map, 2),
        control("reset", 3),
        message(zone, 4),
        message(map, 5),
        control("sourceLost", 6),
      ]);
    expect(frames[2]?.state.session.world).toBe(frames[1]?.state.session.world);
    expect(frames[2]?.state.session.world.map?.event).toEqual(map);
    expect(frames[3]?.state.session.world).toEqual({});
    expect(frames[4]?.state.session.world.map?.sequence).toBe(5);
    expect(frames[5]?.state.session.world).toEqual({});
  });
});

it.each([
  ["[12:00:00.000] Territory 01:123:Area", { type: "ChangeZone", zoneID: 291, zoneName: "Area" }],
  [
    "01|2026-11-03T12:00:00+09:00|123|Area|0",
    { type: "ChangeZone", zoneID: 291, zoneName: "Area" },
  ],
  [
    "[12:00:00.000] ChangeMap 28:578:Region:Place:Sub",
    {
      mapID: 578,
      placeName: "Place",
      placeNameSub: "Sub",
      regionName: "Region",
      type: "ChangeMap",
    },
  ],
  [
    "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player",
    {
      charID: 268_435_457,
      charName: "Player",
      type: "ChangePrimaryPlayer",
    },
  ],
  ["[12:00:00.000] 260 104:1:0:1:0", { inACTCombat: true, inGameCombat: false, type: "InCombat" }],
  [
    "260|2026-11-03T12:00:00+09:00|0|1|0|1|0123456789abcdef",
    { inACTCombat: false, inGameCombat: true, type: "InCombat" },
  ],
] as const)("retains the derived event alongside its ACT record: %s", (line, event) => {
  const result = replay.runOrdered(encounter, sourceId, [
    {
      elapsedMs: 0,
      imported: false,
      kind: "log",
      line,
      sequence: 1,
      sourceId,
    },
  ]);
  expect(result.current.session.record?.raw).toBe(line);
  const logLine = { line: line.split("|"), rawLine: line, type: "LogLine" },
    expectedMessages = [event, logLine];
  if (line.startsWith("[")) {
    expectedMessages.pop();
  } else if (event.type === "InCombat") {
    expectedMessages.reverse();
  }
  expect(result.current.session.messages.map((entry) => entry.event)).toEqual(expectedMessages);
  expect(Object.isFrozen(result.current.session.messages)).toBe(true);
  expect(result.current.session.sequence).toBe(1);
});
