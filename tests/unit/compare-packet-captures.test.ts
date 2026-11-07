import { packetCaptures } from "$project/scripts/compare-packet-captures";
import { expect, test, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const build = "2026.10.06.0000.0000";
const row = (
  time: number,
  opcode: number,
  size: number,
  captured = size,
  payload = Array<string>(captured).fill("ab").join("-"),
) => {
  const bytes = new Uint8Array(32),
    header = new DataView(bytes.buffer);
  header.setUint32(0, 32 + size, true);
  header.setUint16(18, opcode, true);
  return {
    elapsed_ms: time,
    opcode,
    payload_bytes: size,
    header_hex: Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("-"),
    payload_prefix_hex: payload,
  };
};
const document = (...packets: ReturnType<typeof row>[]) => ({
  format_version: 1,
  kind: "packet_capture",
  source: { region: "Korean", build, plugin_version: "3.0.0.0", region_source: "operator" },
  payload_prefix_bytes: 128,
  packets,
});
const capture = (...packets: ReturnType<typeof row>[]) => JSON.stringify(document(...packets));
const profile = {
  Korean: { build, packets: { Countdown: { opcode: 420, minimum_payload_bytes: 48 } } },
};

test("finds only pairs recurring across independent actions and absent from baseline", () => {
  const baseline = capture(row(0, 535, 0), row(3, 420, 64)),
    action1 = capture(row(1, 535, 0), row(50, 420, 48), row(51, 420, 48), row(70, 371, 40)),
    action2 = capture(row(2, 535, 0), row(60_000, 420, 48)),
    report = packetCaptures.compareCaptures(baseline, [action1, action2]);
  expect(report.kind).toBe("capture_comparison");
  expect(report.packets).toEqual([
    { opcode: 420, payload_bytes: 48, action_counts: [2, 1], first_seen_ms: [50, 60_000] },
  ]);
  expect(JSON.parse(JSON.stringify(report))).toEqual(report);
});

test("requires two nonempty independent actions with matching source metadata", () => {
  const baseline = capture(row(0, 535, 0)),
    action = capture(row(1, 420, 48)),
    other = document(row(2, 420, 48, 48, Array<string>(48).fill("cd").join("-")));
  expect(() => packetCaptures.compareCaptures(baseline, [action])).toThrow("at least two");
  expect(() => packetCaptures.compareCaptures(capture(), [action, JSON.stringify(other)])).toThrow(
    "nonempty",
  );
  other.source.region = "Chinese";
  expect(() => packetCaptures.compareCaptures(baseline, [action, JSON.stringify(other)])).toThrow(
    "must match",
  );
});

test.each(["reformatted", "retimed", "longer-prefix"])("rejects reused evidence: %s", (mode) => {
  const baseline = capture(row(0, 535, 0)),
    shortPacket = row(5, 274, 1080, 128),
    short = document(shortPacket),
    longer = document(row(10, 274, 1080));
  longer.payload_prefix_bytes = 1080;
  let action = JSON.stringify(short);
  if (mode === "reformatted") {
    action = JSON.stringify(short, null, 2).replaceAll("ab-ab", "AB-AB");
  }
  if (mode === "retimed") {
    shortPacket.elapsed_ms = 20;
    action = JSON.stringify(short);
  }
  if (mode === "longer-prefix") {
    action = JSON.stringify(longer);
  }
  expect(() =>
    packetCaptures.compareCaptures(baseline, [capture(row(5, 274, 1080, 128)), action]),
  ).toThrow("distinct baseline");
});

test("compares full RSVData evidence with different prefix bounds", () => {
  const first = document(row(20, 274, 1080)),
    second = document(row(30, 274, 1080, 1080, Array<string>(1080).fill("cd").join("-")));
  first.payload_prefix_bytes = 1080;
  second.payload_prefix_bytes = 1080;
  expect(
    packetCaptures.compareCaptures(capture(row(0, 535, 0)), [
      JSON.stringify(first),
      JSON.stringify(second),
    ]).packets,
  ).toEqual([{ opcode: 274, payload_bytes: 1080, action_counts: [1, 1], first_seen_ms: [20, 30] }]);
});

test("preserves equal-time packet order and rejects time regressions", () => {
  const equal = capture(
      row(5, 420, 48),
      row(5, 420, 48, 48, Array<string>(48).fill("cd").join("-")),
    ),
    prepared = packetCaptures.prepareReplay(profile, equal, "ko");
  expect(prepared.request.Packets.map(({ Hex, Time }) => [Hex.slice(-2), Time])).toEqual([
    ["ab", 5],
    ["cd", 5],
  ]);
  expect(() =>
    packetCaptures.prepareReplay(profile, capture(row(5, 420, 48), row(4, 420, 48)), "ko"),
  ).toThrow("regresses at packet 2");
});

test.each([
  "version",
  "kind",
  "unknown",
  "missing",
  "null",
  "type",
  "fraction",
  "opcode",
  "payload",
  "clock",
  "prefix",
  "header",
  "count",
  "region",
  "build",
  "plugin",
  "provenance",
])("rejects invalid JSON contract: %s", (mutation) => {
  const packet = row(1, 420, 48),
    sample = document(packet);
  const value: Record<string, unknown> = sample;
  switch (mutation) {
    case "version":
      sample.format_version = 2;
      break;
    case "kind":
      sample.kind = "opcode_inventory";
      break;
    case "unknown":
      value.extra = true;
      break;
    case "missing":
      delete value.source;
      break;
    case "null":
      value.packets = null;
      break;
    case "type":
      value.format_version = "1";
      break;
    case "fraction":
      packet.elapsed_ms = 0.5;
      break;
    case "opcode":
      packet.opcode = 65536;
      break;
    case "payload":
      packet.payload_bytes = -1;
      break;
    case "clock":
      packet.elapsed_ms = 253_402_300_800_000;
      break;
    case "prefix":
      sample.payload_prefix_bytes = 42;
      break;
    case "header":
      packet.header_hex = "00";
      break;
    case "count":
      sample.packets = Array.from({ length: 2049 }, () => row(1, 420, 48));
      break;
    case "region":
      sample.source.region = "KR";
      break;
    case "build":
      sample.source.build = "invalid";
      break;
    case "plugin":
      sample.source.plugin_version = "invalid";
      break;
    case "provenance":
      sample.source.region_source = "unknown";
      break;
    default:
      throw new Error("Unknown test mutation");
  }
  expect(() => packetCaptures.prepareReplay(profile, JSON.stringify(sample), "ko")).toThrow(/./u);
});

test("rejects TSV, inconsistent packet headers and incomplete prefixes", () => {
  expect(() =>
    packetCaptures.prepareReplay(profile, "# rangbot packet capture v1\n", "ko"),
  ).toThrow(/JSON/u);
  const packet = row(0, 420, 48),
    inconsistent = document(packet);
  packet.opcode = 421;
  expect(() => packetCaptures.prepareReplay(profile, JSON.stringify(inconsistent), "ko")).toThrow(
    "Inconsistent packet header",
  );
  expect(() => packetCaptures.prepareReplay(profile, capture(row(0, 420, 48, 47)), "ko")).toThrow(
    "payload prefix",
  );
});

test("keeps per-region, build and plugin coverage separate", () => {
  const profiles = {
      ...profile,
      Chinese: { build, packets: { Countdown: { opcode: 420, minimum_payload_bytes: 64 } } },
    },
    korean = document(row(1, 420, 48)),
    chinese = document(row(1, 420, 48)),
    older = document(row(1, 420, 48)),
    newer = document(row(1, 420, 48));
  chinese.source.region = "Chinese";
  older.source.plugin_version = "2.9.0.0";
  newer.source.build = "2099.01.01.0000.0000";
  const report = packetCaptures.coverage(
    profiles,
    [korean, chinese, older, newer].map((sample) => JSON.stringify(sample)),
  );
  expect(report.groups).toHaveLength(4);
  expect(report.groups[0]?.packets[0]?.coverage).toEqual({
    status: "length_mismatch",
    mismatched_bytes: [48],
  });
  expect(report.groups[1]?.packets[0]?.coverage.status).toBe("complete");
  expect(report.groups[3]).toMatchObject({
    profile_matched: false,
    configured_build: build,
    packets: [],
  });
});

test("reports empty, truncated and conflicting coverage without hiding mismatches", () => {
  expect(packetCaptures.coverage(profile, [capture()]).groups[0]?.packets[0]?.coverage.status).toBe(
    "unobserved",
  );
  const report = packetCaptures.coverage(profile, [
    capture(row(0, 420, 64)),
    capture(row(0, 420, 48), row(1, 420, 16)),
  ]);
  expect(report.groups[0]?.packets[0]?.coverage).toEqual({
    status: "complete",
    mismatched_bytes: [16],
  });
  const rsv = {
    Korean: { build, packets: { RSVData: { opcode: 274, minimum_payload_bytes: 1080 } } },
  };
  expect(
    packetCaptures.coverage(rsv, [capture(row(0, 274, 1080, 128))]).groups[0]?.packets[0]?.coverage
      .status,
  ).toBe("truncated");
});

test("keeps packet-confirmed coverage distinct from inferred or operator evidence", () => {
  const confirmed = document(row(1, 420, 64)),
    inferred = document(row(2, 420, 48));
  confirmed.source.region_source = "packet";
  inferred.source.region_source = "profile";
  const group = packetCaptures.coverage(profile, [
    JSON.stringify(confirmed),
    JSON.stringify(inferred),
  ]).groups[0];
  expect(group?.region_sources).toEqual({ packet: 1, profile: 1, operator: 0 });
  expect(group?.packets[0]?.coverage).toEqual({ status: "complete", mismatched_bytes: [] });
  expect(group?.packets[0]?.packet_confirmed_coverage).toEqual({
    status: "complete",
    mismatched_bytes: [],
  });
});

test("rejects duplicate profile opcodes in coverage and replay", () => {
  const ambiguous = {
      Korean: {
        build,
        packets: {
          First: { opcode: 420, minimum_payload_bytes: 48 },
          Second: { opcode: 420, minimum_payload_bytes: 64 },
        },
      },
    },
    sample = capture(row(0, 420, 48));
  expect(() => packetCaptures.coverage(ambiguous, [sample])).toThrow("Duplicate opcode");
  expect(() => packetCaptures.prepareReplay(ambiguous, sample, "ko")).toThrow("Duplicate opcode");
});

test("replays readable profile packets, including unused tails, and reports missing fields", () => {
  const profiles = {
      Korean: {
        build,
        packets: {
          Countdown: { opcode: 420, minimum_payload_bytes: 48 },
          RSVData: { opcode: 274, minimum_payload_bytes: 1080 },
        },
      },
    },
    sample = capture(
      row(1, 420, 47),
      row(2, 420, 256, 128),
      row(5, 420, 48),
      row(9, 274, 1080, 128),
      row(10, 535, 16),
      row(11, 420, 48),
    ),
    prepared = packetCaptures.prepareReplay(profiles, sample, "ko");
  expect(prepared.skipped).toEqual({ lengthMismatch: 1, truncated: 1, unknownOpcode: 1 });
  expect(prepared.request.Packets.map(({ Time }) => Time)).toEqual([2, 5, 11]);
  expect(prepared.request.Packets[0]?.Hex).toHaveLength(320);
  expect(prepared.regionSource).toBe("operator");
  expect(() =>
    packetCaptures.prepareReplay(profiles, sample.replace(build, "2099.01.01.0000.0000"), "ko"),
  ).toThrow("No exact replay profile");
});

test("projects readable MapEffect fields without requiring an exact total length", () => {
  const sample = capture(
    row(8, 422, 8),
    row(10, 422, 16, 16, "78-56-34-12-01-00-03-00-04-FF-FF-FF-FF-FF-FF-FF"),
    row(12, 422, 20),
  );
  expect(packetCaptures.inspectSingleMapEffect(sample, 422).packets).toEqual([
    { elapsed_ms: 8, payload_bytes: 8, instance: null, flags: null, location: null },
    { elapsed_ms: 10, payload_bytes: 16, instance: 0x12345678, flags: 0x30001, location: 4 },
    { elapsed_ms: 12, payload_bytes: 20, instance: 0xabababab, flags: 0xabababab, location: 0xab },
  ]);
});

test("shows both ActorCast heading interpretations and nonfinite floats as null", () => {
  const bytes = Buffer.alloc(32);
  bytes.writeUInt16LE(0x1234);
  bytes.writeFloatLE(1.5, 16);
  bytes.writeUInt16LE(28, 24);
  bytes.writeUInt16LE(65535, 26);
  bytes.writeUInt16LE(32768, 28);
  const hex = () => Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("-"),
    report = packetCaptures.inspectActorCast(
      capture(row(9, 769, 28), row(10, 769, 32, 32, hex())),
      769,
    );
  expect(report.packets[0]?.fields).toBeNull();
  expect(report.packets[1]?.fields).toEqual({
    action: 0x1234,
    heading_hex: "0000C03F",
    packed_rad: Number((-Math.PI).toFixed(6)),
    float_rad: 1.5,
    x: -999.146,
    y: 0.015,
    z: 1000,
  });
  bytes.writeFloatLE(Number.NaN, 16);
  expect(
    packetCaptures.inspectActorCast(capture(row(0, 769, 32, 32, hex())), 769).packets[0]?.fields
      ?.float_rad,
  ).toBeNull();
});

test.each([8, 16, 24, 32] as const)(
  "inspects AoE position window for %s slots with explicit truncation",
  (slots) => {
    const offset = 48 + 72 * slots,
      payload = Array<string>(offset + 6).fill("00");
    payload.splice(offset, 6, "1C", "00", "FF", "FF", "00", "80");
    const sample = document(row(10, 319, offset + 6, offset + 6, payload.join("-")));
    sample.payload_prefix_bytes = 2364;
    const report = packetCaptures.inspectAbilityExtraAoe(JSON.stringify(sample), 319, slots);
    expect(report.payload_offset).toBe(offset);
    expect(report.reader_minimum_bytes).toBe(offset + 6);
    expect(report.packets[0]).toMatchObject({
      window_hex: "1C00FFFF0080",
      x_candidate: -999.146,
      y_candidate: 0.015,
      z_candidate: 1000,
    });
    expect(
      packetCaptures.inspectAbilityExtraAoe(capture(row(0, 319, offset + 12, 128)), 319, slots)
        .packets[0]?.window_hex,
    ).toBeNull();
  },
);
