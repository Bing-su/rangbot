import examples from "$project/tests/fixtures/job-gauges.json";
import { example as encounter } from "$project/tests/fixtures/synthetic-example/encounter";
import { overlayEvent } from "$src/engine/overlay/overlay-event";
import { replay } from "$src/engine/replay";
import { world } from "$src/engine/world/world";
import { array, assert, constantFrom, integer, oneof, property } from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";

import { jobGauge as gauge } from "./job-gauge";

vi.setConfig({ testTimeout: 5000 });

const bytes = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
  decode = (Job: number, RawData = bytes) =>
    gauge.parse({ GaugeLayout: gauge.layout, Job, RawData });

describe("current native job-gauge profile", () => {
  it("covers every declared gauge, including all three newest job declarations", () => {
    expect(gauge.definitions).toHaveLength(22);
    expect(new Set(examples.map(({ Job }) => Job))).toEqual(
      new Set(gauge.definitions.map(({ Job }) => Job)),
    );
  });

  it.each(examples)(
    "reads all $name fields from independent nonzero little-endian vectors",
    ({ Job, name, fields }) => {
      expect(decode(Job)).toEqual({
        event: { GaugeLayout: gauge.layout, Job, RawData: bytes, fields, name },
        kind: "event",
      });
    },
  );

  it("preserves signed values and source bit fields instead of applying gameplay caps", () => {
    expect(decode(25, [0, 128, 253, 4, 255, 31, 0, 0])).toMatchObject({
      event: {
        fields: {
          AstralSoulStacks: 7,
          AstralStacks: 0,
          ElementStance: -3,
          EnochianActive: true,
          EnochianTimer: -32_768,
          ParadoxActive: true,
          PolyglotStacks: 255,
          UmbralStacks: 3,
        },
      },
      kind: "event",
    });
    expect(decode(33, [101, 135, 1, 0, 0, 0, 0, 0])).toMatchObject({
      event: {
        fields: {
          Card1: 5,
          Card2: 6,
          Card3: 7,
          Cards: -30_875,
          CurrentArcana: 8,
          CurrentDraw: 1,
        },
      },
    });
    expect(decode(27, [255, 255, 0, 128, 23, 0, 139, 255])).toMatchObject({
      event: {
        fields: {
          AetherFlags: 255,
          AttunementCount: 34,
          AttunementTimer: 32_768,
          AttunementType: 3,
          SummonTimer: 65_535,
        },
      },
    });
  });

  it("preserves generated Dancer step bytes and uses zero for every out-of-range index", () => {
    const steps = array(integer({ min: 0, max: 255 }), { minLength: 4, maxLength: 4 }),
      stepIndex = oneof(integer({ min: 0, max: 3 }), integer({ min: 4, max: 255 }));
    assert(
      property(steps, stepIndex, (danceSteps, index) => {
        const current = danceSteps[index] ?? 0;
        expect(decode(38, [1, 2, ...danceSteps, index, 0])).toMatchObject({
          event: { fields: { CurrentStep: current, DanceSteps: danceSteps, StepIndex: index } },
        });
      }),
      {
        numRuns: 100,
        examples: [
          [[4, 2, 1, 3], 0],
          [[4, 2, 1, 3], 1],
          [[4, 2, 1, 3], 2],
          [[4, 2, 1, 3], 3],
          [[4, 2, 1, 3], 4],
          [[4, 2, 1, 3], 255],
        ],
      },
    );
  });

  it("preserves generated captures independently of reserved tails and later producer mutation", () => {
    const byte = integer({ min: 0, max: 255 });
    assert(
      property(
        constantFrom(...gauge.definitions),
        array(byte, { minLength: bytes.length, maxLength: bytes.length }),
        array(byte, { maxLength: gauge.maximumBytes - bytes.length }),
        ({ Job }, prefix, tail) => {
          const input = prefix.concat(tail),
            before = input.slice(),
            known = decode(Job, prefix),
            extended = decode(Job, input);
          if (known.kind !== "event" || extended.kind !== "event") {
            throw new Error("Expected the pinned gauge layout to accept the fixture-sized prefix");
          }
          // Reserved tail bytes remain diagnostic evidence without changing fields from the known prefix.
          expect(extended.event.fields).toEqual(known.event.fields);
          expect(input).toEqual(before);
          input[0] = -1;
          expect(extended.event.RawData).toEqual(before);
        },
      ),
      { numRuns: 100 },
    );
  });

  it("uses current Ninja, Bard, DarkKnight and Pictomancer spelling/offsets", () => {
    const ninja = decode(30),
      bard = decode(23),
      dark = decode(32),
      pict = decode(42, [50, 0, 5, 63, 48, 0, 0, 0]);
    expect(ninja).toMatchObject({ event: { fields: { Kazematoi: 3, Ninki: 1 } } });
    expect(bard).toMatchObject({ event: { fields: { RadiantFinaleCoda: 7, SongFlags: 8 } } });
    expect(dark).toMatchObject({
      event: { fields: { DarkArtsState: 2, DeliriumStep: 2569, ShadowTimer: 1541 } },
    });
    expect(pict).toMatchObject({
      event: {
        fields: {
          LandscapeMotifDrawn: true,
          MadeenPortraitReady: true,
          MooglePortraitReady: true,
          PalleteGauge: 50,
          WeaponMotifDrawn: true,
        },
      },
    });
    if (ninja.kind !== "event" || pict.kind !== "event") {
      throw new Error("Expected decoded gauges");
    }
    expect(ninja.event.fields).not.toHaveProperty("HutonTimer");
    expect(pict.event.fields).not.toHaveProperty("PaletteGauge");
  });

  it.each([
    [32, 10],
    [41, 9],
    [43, 9],
  ])("reports insufficient capture bytes for job %s", (Job, requiredBytes) => {
    expect(decode(Job, bytes.slice(0, 8))).toEqual({
      kind: "unavailable",
      reason: "truncated",
      requiredBytes,
    });
    expect(decode(Job, bytes.slice(0, requiredBytes)).kind).toBe("event");
  });

  it("requires an identified layout and never reinterprets an opaque producer Data object", () => {
    expect(
      gauge.parse({ Data: { HutonTimer: 10_000, Ninki: 75 }, Job: 30, RawData: bytes.slice(0, 8) }),
    ).toEqual({ kind: "unavailable", reason: "unidentified-layout" });
    expect(gauge.parse({ GaugeLayout: "older-layout", Job: 30, RawData: bytes })).toEqual({
      kind: "unavailable",
      reason: "unidentified-layout",
    });
    expect(decode(0)).toEqual({ kind: "unavailable", reason: "unsupported-job" });
    expect(decode(255)).toEqual({ kind: "unavailable", reason: "unsupported-job" });
  });

  it.each([
    {},
    { Job: "19", RawData: bytes },
    { Job: 19, RawData: [256] },
    { Job: 19, RawData: [-1] },
    { Job: 19, RawData: [1.5] },
    { Job: 19, RawData: Array<number>(73).fill(0) },
  ])("rejects malformed captures", (input) => {
    expect(gauge.parse({ GaugeLayout: gauge.layout, ...input }).kind).toBe("invalid");
  });

  it("freezes exposed capture data and decoded Dancer arrays", () => {
    const input = [...bytes, 200],
      result = decode(38, input);
    if (result.kind !== "event") {
      throw new Error("Missing Dancer capture");
    }
    expect(Reflect.set(result.event.fields, "Feathers", 255)).toBe(false);
    expect(Reflect.set(result.event.RawData, "0", 255)).toBe(false);
    expect(Object.isFrozen(result.event.fields.DanceSteps)).toBe(true);
  });

  it("feeds an explicit current capture through ordered ingress while preserving Data and null state", () => {
    const payload = JSON.stringify({
        Data: null,
        GaugeLayout: gauge.layout,
        Job: 32,
        RawData: bytes,
        type: "JobGaugeChanged",
      }),
      input = {
        elapsedMs: 0,
        imported: false,
        kind: "overlayEvent",
        payload,
        sequence: 1,
        sourceId: "gauge-test",
      },
      result = replay.runOrdered(encounter, "gauge-test", [input]);
    expect(result.current.session.messages[0]?.gauge).toEqual(decode(32));
    expect(Object.isFrozen(result.current.session.messages[0]?.gauge)).toBe(true);
    expect(result.current.session.messages[0]?.event).toMatchObject({
      Data: null,
      RawData: bytes,
      type: "JobGaugeChanged",
    });
    expect(result.current.session.job).toBeUndefined();
    const decoded: unknown = JSON.parse(payload);
    expect(overlayEvent.parse(decoded).kind).toBe("event");
    expect(
      overlayEvent.parse({ Data: null, Job: 32, RawData: bytes, type: "JobGaugeChanged" }).kind,
    ).toBe("invalid");
  });

  it("retains incomplete or unidentified messages without claiming a usable current gauge", () => {
    const payload = {
        Data: { Ninki: 99 },
        Job: 32,
        RawData: bytes.slice(0, 8),
        type: "JobGaugeChanged",
      },
      event = {
        elapsedMs: 0,
        imported: false,
        kind: "overlayEvent",
        payload: JSON.stringify(payload),
        sequence: 1,
        sourceId: "gauge-test",
      },
      unidentified = replay.runOrdered(encounter, "gauge-test", [event]),
      truncated = replay.runOrdered(encounter, "gauge-test", [
        { ...event, payload: JSON.stringify({ ...payload, GaugeLayout: gauge.layout }) },
      ]);
    expect(unidentified.current.session.messages[0]?.gauge).toEqual({
      kind: "unavailable",
      reason: "unidentified-layout",
    });
    expect(truncated.current.session.messages[0]?.gauge).toEqual({
      kind: "unavailable",
      reason: "truncated",
      requiredBytes: 10,
    });
    expect(truncated.current.session.messages[0]?.event).toMatchObject(payload);
    expect(truncated.current.session.alerts).toEqual([]);
  });
});

it("retains the latest gauge layout decision after frame evidence clears", () => {
  const sourceId = "gauge-test",
    payload = { Data: null, Job: 32, RawData: bytes.slice(0, 8), type: "JobGaugeChanged" },
    observations = [{ ...payload, GaugeLayout: gauge.layout, RawData: bytes }, payload].map(
      (capture, index) => ({
        elapsedMs: index,
        imported: false,
        kind: "overlayEvent",
        payload: JSON.stringify(capture),
        sequence: index + 1,
        sourceId,
      }),
    ),
    { frames, current } = replay.runOrdered(encounter, sourceId, [
      ...observations,
      { elapsedMs: 10, kind: "tick", sequence: 3, sourceId },
      { elapsedMs: 11, kind: "jobGaugeUnavailable", sequence: 4, sourceId },
      { ...observations[0], elapsedMs: 12, sequence: 5, sourceId },
    ]),
    first = frames[0]?.state.session,
    tick = frames[2]?.state.session;
  expect(first?.world.gauge?.decoded).toEqual(decode(32));
  expect(tick?.messages).toEqual([]);
  expect(tick?.world.gauge).toMatchObject({
    decoded: { kind: "unavailable", reason: "unidentified-layout" },
    elapsedMs: 1,
    event: payload,
    sequence: 2,
  });
  expect(frames[3]?.state.session.world.gauge).toBeUndefined();
  expect(world.queries(current.session.world, 12).jobGauge()?.decoded).toEqual(decode(32));
});
