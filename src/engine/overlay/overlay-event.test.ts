import examples from "$project/tests/fixtures/overlay-events.json";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { describe, expect, it, vi } from "vite-plus/test";

import { overlayEvent } from "./overlay-event";

vi.setConfig({ testTimeout: 5000 });

const target = {
    AggressionStatus: 3,
    BNpcID: 1,
    BNpcNameID: 1,
    CastBuffID: 0,
    CastDurationCurrent: 0,
    CastDurationMax: 0,
    CastGroundTargetX: 0,
    CastGroundTargetY: 0,
    CastGroundTargetZ: 0,
    CastTargetID: 0,
    CurrentCP: 0,
    CurrentGP: 0,
    CurrentHP: 200,
    CurrentMP: 0,
    CurrentWorldID: 0,
    Distance: "10.00",
    EffectiveDistance: "5.00",
    Effects: [{ ActorID: 1, BuffID: 291, Stack: 1, Timer: -0.1, isOwner: false }],
    Heading: -1.5,
    ID: 1,
    IsCasting1: 0,
    IsCasting2: 0,
    IsTargetable: true,
    Job: 0,
    Level: 100,
    MaxCP: 0,
    MaxGP: 0,
    MaxHP: 200,
    MaxMP: 0,
    ModelStatus: 0,
    MonsterType: 4,
    NPCTargetID: 0,
    Name: "Boss",
    OwnerID: 0,
    PCTargetID: 0,
    PosX: 100,
    PosY: 100,
    PosZ: 0,
    Radius: 5,
    Status: 191,
    TargetID: 0,
    TransformationId: 0,
    Type: 2,
    WeaponId: 0,
    WorldID: 0,
  },
  party = examples.find((entry) => entry.type === "PartyChanged");

describe("OverlayPlugin producer messages", () => {
  it("covers all fifteen pinned built-in registrations", () => {
    expect(overlayEvent.schemas).toHaveLength(15);
    expect(new Set(examples.map((entry) => entry.type))).toEqual(
      // oxlint-disable-next-line anti-slop/no-shape-in-symbol-names -- Compare fixture coverage against the schema discriminators.
      new Set(overlayEvent.schemas.map((schema) => schema.shape.type.value)),
    );
  });

  it.each(examples)("preserves the $type payload for both object and JSON inputs", (input) => {
    expect(overlayEvent.parse(input)).toEqual({ event: input, kind: "event" });
    expect(overlayEvent.parse(JSON.stringify(input))).toEqual({ event: input, kind: "event" });
  });

  it("validates nested combatant/effect data and retains explicit null target state", () => {
    const input = {
      Entries: null,
      Focus: null,
      Hover: null,
      Target: target,
      TargetOfTarget: null,
      type: "EnmityTargetData",
    };
    expect(overlayEvent.parse(input)).toEqual({ event: input, kind: "event" });
    expect(
      overlayEvent.parse({
        ...input,
        Target: { ...target, Effects: [{ ...target.Effects[0], Stack: "1" }] },
      }),
    ).toMatchObject({ kind: "invalid" });
    expect(overlayEvent.parse({ ...input, Target: { ...target, ID: "00000001" } })).toMatchObject({
      kind: "invalid",
    });
  });

  it("keeps source strings, booleans and nullable data distinct", () => {
    expect(
      overlayEvent.parse({ inACTCombat: true, inGameCombat: "false", type: "InCombat" }),
    ).toMatchObject({ kind: "invalid" });
    expect(
      overlayEvent.parse({ Combatant: {}, Encounter: {}, isActive: false, type: "CombatData" }),
    ).toMatchObject({ kind: "invalid" });
    expect(overlayEvent.parse({ type: "GameVersion" })).toMatchObject({ kind: "invalid" });
  });

  it("preserves an unknown online status code without accepting an invented label", () => {
    const payload = {
      rawStatus: 255,
      status: "Unknown",
      target: 268_435_457,
      type: "OnlineStatusChanged",
    };
    expect(overlayEvent.parse(payload)).toEqual({ event: payload, kind: "event" });
    expect(overlayEvent.parse({ ...payload, status: "AFK" })).toMatchObject({ kind: "invalid" });
    expect(overlayEvent.parse({ ...payload, rawStatus: 17 })).toMatchObject({ kind: "invalid" });
  });

  it("retains extensions and opaque version-specific gauge data without inventing job fields", () => {
    const input = {
      BaseObject: { version: "debug" },
      Data: { FutureField: [1, 2], OathGauge: 50 },
      Job: 19,
      RawData: Array<number>(8).fill(0),
      future: "preserved",
      type: "JobGaugeChanged",
    };
    expect(overlayEvent.parse(input)).toEqual({ event: input, kind: "event" });
    expect(overlayEvent.parse({ ...input, RawData: [256] })).toMatchObject({ kind: "invalid" });
    expect(overlayEvent.parse({ ...input, Data: [50] })).toMatchObject({ kind: "invalid" });
  });

  it("preserves signed 64-bit identifiers from JSON source tokens", () => {
    const input = JSON.stringify(party)
        .replace('"partyId":0', '"partyId":9223372036854775807')
        .replace('"contentId":0', '"contentId":-9223372036854775808'),
      result = overlayEvent.parse(input);
    expect(result).toMatchObject({
      event: {
        party: [{ contentId: "-9223372036854775808" }],
        partyInfo: { partyId: "9223372036854775807" },
      },
      kind: "event",
    });
  });

  it("rejects party members that cannot come from the pinned party reader", () => {
    const member = party?.party?.[0];
    if (member === undefined) {
      throw new Error("Missing party member fixture");
    }
    for (const fields of [
      { id: "10000002" },
      { flags: 254 },
      { job: -1 },
      { level: 256 },
      { partyType: "AllianceG" },
      { worldId: 65_536 },
    ]) {
      expect(overlayEvent.parse({ ...party, party: [{ ...member, ...fields }] })).toMatchObject({
        kind: "invalid",
      });
    }
    expect(overlayEvent.parse({ ...party, party: [{ ...member, flags: 255 }] })).toMatchObject({
      event: { party: [{ flags: 255 }] },
      kind: "event",
    });
  });

  it("rejects unrecoverably rounded objects and out-of-range source integers", () => {
    if (party?.partyInfo === undefined) {
      throw new Error("Missing party fixture");
    }
    expect(
      overlayEvent.parse({
        ...party,
        partyInfo: { ...party.partyInfo, partyId: Number.MAX_SAFE_INTEGER + 1 },
      }),
    ).toMatchObject({ kind: "invalid" });
    expect(
      overlayEvent.parse({
        ...party,
        partyInfo: { ...party.partyInfo, partyId: "9223372036854775808" },
      }),
    ).toMatchObject({ kind: "invalid" });
    expect(
      overlayEvent.parse({
        ...party,
        partyInfo: { ...party.partyInfo, partyId: "not-an-integer" },
      }),
    ).toMatchObject({ kind: "invalid" });
  });

  it("does not relabel an explicit floating-point token as a 64-bit integer", () => {
    expect(
      overlayEvent.parse('{"type":"BroadcastMessage","source":"fixture","msg":1e20}'),
    ).toMatchObject({
      event: { msg: 1e20 },
      kind: "event",
    });
  });

  it("rejects non-JSON extension values without mutating the input", () => {
    const input = { inACTCombat: true, inGameCombat: false, invalid: Number.NaN, type: "InCombat" };
    expect(overlayEvent.parse(input)).toMatchObject({ kind: "invalid" });
    expect(input.invalid).toBeNaN();
    expect(input.inACTCombat).toBe(true);
  });

  it("reports cyclic object payloads as invalid instead of throwing", () => {
    const msg: Record<string, InputFixture> = {},
      shared = { value: 1 };
    msg.self = msg;
    expect(overlayEvent.parse({ msg, source: "fixture", type: "BroadcastMessage" })).toMatchObject({
      kind: "invalid",
    });
    expect(
      overlayEvent.parse({ msg: [shared, shared], source: "fixture", type: "BroadcastMessage" }),
    ).toMatchObject({
      kind: "event",
    });
  });

  it("rejects a key Zod would silently discard instead of reporting lossless parsing", () => {
    const input = '{"type":"BroadcastMessage","source":"fixture","msg":{"__proto__":{"value":1}}}';
    expect(overlayEvent.parse(input)).toEqual({
      kind: "invalid",
      reason: "Cyclic payload or unsupported __proto__ key",
    });
  });

  it("distinguishes unknown events from malformed known payloads", () => {
    expect(overlayEvent.parse({ type: "FutureEvent", value: 1 })).toEqual({ kind: "ignored" });
    expect(overlayEvent.parse({ msg: null, source: null, type: "BroadcastMessage" })).toMatchObject(
      {
        kind: "invalid",
      },
    );
    expect(overlayEvent.parse({ inACTCombat: true, type: "InCombat" })).toMatchObject({
      kind: "invalid",
    });
    expect(overlayEvent.parse("{bad json")).toMatchObject({ kind: "invalid" });
    expect(overlayEvent.parse({})).toMatchObject({ kind: "invalid" });
  });
});
