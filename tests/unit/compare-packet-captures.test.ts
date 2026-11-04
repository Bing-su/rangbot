import { packetCaptures } from "$project/scripts/compare-packet-captures";
import { expect, test, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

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
    const hex = Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("-");
    return [time, opcode, size, hex, payload].join("\t");
  },
  capture = (...rows: string[]) =>
    [
      "# rangbot packet capture v1",
      "# region=KR",
      "# build=2026.10.06.0000.0000",
      "# plugin=3.0.0.0",
      "# payload_prefix_bytes=128",
      "elapsed_ms\topcode\tpayload_bytes\theader_hex\tpayload_prefix_hex",
      ...rows,
      "",
    ].join("\r\n");

test("finds only opcode and length pairs recurring across actions and absent from baseline", () => {
  const baseline = capture(row(0, 535, 0), row(3, 420, 64)),
    action1 = capture(row(1, 535, 0), row(50, 420, 48), row(51, 420, 48), row(70, 371, 40)),
    action2 = capture(row(2, 535, 0), row(60_000, 420, 48)),
    report = packetCaptures.compareCaptures(baseline, [action1, action2]);
  expect(report.slice(2)).toEqual([
    "opcode\tpayload_bytes\taction_counts\tfirst_seen_ms",
    "420\t48\t2,1\t50,60000",
  ]);
});

test("inspects only the single MapEffect hypothesis and retains conflicting lengths", () => {
  const single = row(10, 422, 16, 16, "78-56-34-12-01-00-03-00-04-FF-FF-FF-FF-FF-FF-FF"),
    zeroInstance = row(11, 422, 16, 16, "00-00-00-00-00-00-10-00-01-00-00-00-00-00-00-00"),
    report = packetCaptures.inspectSingleMapEffect(
      capture(row(0, 535, 16), row(8, 422, 11), single, zeroInstance, row(12, 422, 20)),
      422,
    );
  expect(report).toEqual([
    "region=KR build=2026.10.06.0000.0000 plugin=3.0.0.0 region_source=unrecorded",
    "16-byte MapEffect hypothesis for opcode 422, observed packets: 4.",
    "elapsed_ms\tpayload_bytes\tinstance\tflags\tlocation",
    "8\t11\t-\t-\t-",
    "10\t16\t12345678\t00030001\t04",
    "11\t16\t-\t00100000\t01",
    "12\t20\t-\t-\t-",
  ]);
});

test("rejects captures from different regions and inconsistent packet rows", () => {
  const baseline = capture(row(0, 535, 0)),
    action = capture(row(50, 420, 48));
  expect(() =>
    packetCaptures.compareCaptures(baseline, [action, action.replace("region=KR", "region=CN")]),
  ).toThrow("Capture region, game build and plugin version must match.");
  expect(() =>
    packetCaptures.compareCaptures(baseline, [action, action.replace("\t420\t", "\t421\t")]),
  ).toThrow("Inconsistent packet header or payload prefix at line 7.");
});

test("shows both ActorCast heading interpretations without hiding other lengths", () => {
  const bytes = Buffer.alloc(32);
  bytes.writeUInt16LE(0x1234, 0);
  bytes.writeFloatLE(1.5, 16);
  bytes.writeUInt16LE(28, 24);
  bytes.writeUInt16LE(65_535, 26);
  bytes.writeUInt16LE(32_768, 28);
  const hex = Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("-"),
    cast = row(10, 769, 32, 32, hex);
  const report = packetCaptures.inspectActorCast(
    capture(row(1, 535, 32), row(9, 769, 28), cast).replace("region=KR", "region=CN"),
    769,
  );
  expect(report).toEqual([
    "region=CN build=2026.10.06.0000.0000 plugin=3.0.0.0 region_source=unrecorded",
    "32-byte ActorCast hypothesis for opcode 769, observed packets: 2.",
    "elapsed_ms\tpayload_bytes\taction_hex\theading_bytes\tpacked_rad\tfloat_rad\tx\ty\tz",
    "9\t28\t-\t-\t-\t-\t-\t-\t-",
    "10\t32\t1234\t0000C03F\t-3.141593\t1.5000000\t-999.146\t0.015\t1000.000",
  ]);
});

test("compares AoE position candidates and reports insufficient capture prefixes", () => {
  const payload = [
    ...Array<string>(624).fill("00"),
    "1C",
    "00",
    "FF",
    "FF",
    "00",
    "80",
    "00",
    "00",
  ];
  const sample = capture(row(10, 319, 632, 632, payload.join("-")), row(11, 319, 636)).replace(
    "payload_prefix_bytes=128",
    "payload_prefix_bytes=1080",
  );
  expect(packetCaptures.inspectAbilityExtraAoe(sample, 319, 8).slice(2)).toEqual([
    "Payload offset 624; Chinese reader minimum: 632 bytes; Machina size: 636 bytes.",
    "elapsed_ms\tpayload_bytes\tcaptured_bytes\twindow_hex\tx_candidate\ty_candidate\tz_candidate",
    "10\t632\t632\t1C00FFFF0080\t-999.146\t0.015\t1000.000",
    "11\t636\t636\tABABABABABAB\t341.176\t341.176\t341.176",
  ]);
  expect(
    packetCaptures.inspectAbilityExtraAoe(capture(row(10, 319, 632, 128)), 319, 8).at(-1),
  ).toBe("10\t632\t128\t-\t-\t-\t-");
});

test("inspects the 32-slot position window at the current capture limit", () => {
  const opcode = 630,
    size = 2364,
    sample = capture(row(12, opcode, size)).replace(
      "payload_prefix_bytes=128",
      "payload_prefix_bytes=2364",
    ),
    report = packetCaptures.inspectAbilityExtraAoe(sample, opcode, 32);
  expect(report[2]).toBe(
    "Payload offset 2352; Chinese reader minimum: 2360 bytes; Machina size: 2364 bytes.",
  );
  expect(report.at(-1)).toBe("12\t2364\t2364\tABABABABABAB\t341.176\t341.176\t341.176");
});

test("rejects a second action capture that only retains a longer prefix", () => {
  const baseline = capture(row(0, 535, 0)),
    short = capture(row(5, 274, 1080, 128)),
    long = capture(row(10, 274, 1080)).replace(
      "payload_prefix_bytes=128",
      "payload_prefix_bytes=1080",
    );
  expect(() => packetCaptures.compareCaptures(baseline, [short, long])).toThrow(
    "Candidate comparison requires distinct baseline and action packet captures.",
  );
});

test("compares full RSVData captures against a legacy baseline", () => {
  const baseline = capture(row(0, 535, 0)),
    action1 = capture(row(20, 274, 1080)).replace(
      "payload_prefix_bytes=128",
      "payload_prefix_bytes=1080",
    ),
    action2 = capture(row(30, 274, 1080).replace(/ab$/u, "cd")).replace(
      "payload_prefix_bytes=128",
      "payload_prefix_bytes=1080",
    );
  expect(packetCaptures.compareCaptures(baseline, [action1, action2]).at(-1)).toBe(
    "274\t1080\t1,1\t20,30",
  );
});

test("rejects reused packet evidence even when the capture has been reformatted", () => {
  const baseline = capture(row(0, 535, 0)),
    action = capture(row(50, 420, 48)),
    reformatted = action.replaceAll("\r\n", "\n").replaceAll("ab-ab", "AB-AB"),
    retimed = action.replace("50\t420\t", "60\t420\t");
  expect(() => packetCaptures.compareCaptures(baseline, [action, reformatted])).toThrow(
    "Candidate comparison requires distinct baseline and action packet captures.",
  );
  expect(() => packetCaptures.compareCaptures(baseline, [action, baseline])).toThrow(
    "Candidate comparison requires distinct baseline and action packet captures.",
  );
  expect(() => packetCaptures.compareCaptures(baseline, [action, retimed])).toThrow(
    "Candidate comparison requires distinct baseline and action packet captures.",
  );
});

test("rejects regressing capture times while preserving equal-time packet order", () => {
  const build = "2026.10.06.0000.0000",
    profiles = { Korean: { build, packets: { Countdown: { opcode: 420, payload_bytes: 48 } } } },
    equalTime = capture(row(5, 420, 48), row(5, 420, 48).replace(/ab$/u, "cd")),
    regressing = capture(row(5, 420, 48), row(4, 420, 48));
  expect(
    packetCaptures
      .prepareReplay(profiles, equalTime, "ko")
      .request.Packets.map(({ Hex, Time }) => ({
        lastByte: Hex.slice(-2),
        time: Time,
      })),
  ).toEqual([
    { lastByte: "ab", time: 5 },
    { lastByte: "cd", time: 5 },
  ]);
  expect(() => packetCaptures.prepareReplay(profiles, regressing, "ko")).toThrow(
    "Capture time regresses at line 8.",
  );
});

test("reports coverage per region, exact build and plugin version", () => {
  const build = "2026.10.06.0000.0000",
    profiles = {
      Chinese: { build, packets: { Countdown: { opcode: 420, payload_bytes: 64 } } },
      Korean: {
        build,
        packets: {
          ActorMove: { opcode: 535, payload_bytes: 16 },
          Countdown: { opcode: 420, payload_bytes: 48 },
          NpcYell: { opcode: 101, payload_bytes: 32 },
          RSVData: { opcode: 274, payload_bytes: 1080 },
        },
      },
    },
    korean = capture(row(1, 420, 48), row(2, 535, 24)),
    chinese = korean.replace("region=KR", "region=CN"),
    legacy = capture(row(0, 274, 1080, 128)).replace("plugin=3.0.0.0", "plugin=2.9.0.0"),
    newer = korean.replace(build, "2099.01.01.0000.0000"),
    report = packetCaptures.coverage(profiles, [korean, chinese, legacy, newer]);
  expect(report).toEqual([
    "region=CN build=2026.10.06.0000.0000 plugin=3.0.0.0 captures=1",
    "packet\topcode\texpected_bytes\tstatus",
    "Countdown\t420\t64\tlength-mismatch (48 B)",
    "region=KR build=2026.10.06.0000.0000 plugin=3.0.0.0 captures=1",
    "packet\topcode\texpected_bytes\tstatus",
    "ActorMove\t535\t16\tlength-mismatch (24 B)",
    "Countdown\t420\t48\tcomplete",
    "NpcYell\t101\t32\tunobserved",
    "RSVData\t274\t1080\tunobserved",
    "region=KR build=2026.10.06.0000.0000 plugin=2.9.0.0 captures=1",
    "packet\topcode\texpected_bytes\tstatus",
    "ActorMove\t535\t16\tunobserved",
    "Countdown\t420\t48\tunobserved",
    "NpcYell\t101\t32\tunobserved",
    "RSVData\t274\t1080\ttruncated",
    "region=KR build=2099.01.01.0000.0000 plugin=3.0.0.0 captures=1",
    "No exact profile. Configured build: 2026.10.06.0000.0000.",
  ]);
});

test("reports unobserved packets for an empty capture", () => {
  const profile = {
    Korean: {
      build: "2026.10.06.0000.0000",
      packets: { Countdown: { opcode: 420, payload_bytes: 48 } },
    },
  };
  expect(packetCaptures.coverage(profile, [capture()]).at(-1)).toBe(
    "Countdown\t420\t48\tunobserved",
  );
});

test("rejects profiles that the ACT decoder cannot select unambiguously", () => {
  const profile = {
      Korean: {
        build: "2026.10.06.0000.0000",
        packets: {
          ActorMove: { opcode: 420, payload_bytes: 16 },
          Countdown: { opcode: 420, payload_bytes: 48 },
        },
      },
    },
    sample = capture(row(0, 420, 48));
  expect(() => packetCaptures.coverage(profile, [sample])).toThrow("Duplicate opcode");
  expect(() => packetCaptures.prepareReplay(profile, sample, "ko")).toThrow("Duplicate opcode");
});

test("reports conflicting lengths even when a complete sample matches the profile", () => {
  const profile = {
      Korean: {
        build: "2026.10.06.0000.0000",
        packets: { Countdown: { opcode: 420, payload_bytes: 48 } },
      },
    },
    mismatched = capture(row(0, 420, 64)),
    mixed = capture(row(0, 420, 48), row(1, 420, 16)),
    report = packetCaptures.coverage(profile, [mismatched, mixed]);
  expect(report.at(-1)).toBe("Countdown\t420\t48\tcomplete; also length-mismatch (16, 64 B)");
});

test("replays complete regional layouts in capture order", () => {
  const build = "2026.10.06.0000.0000",
    profiles = {
      Korean: {
        build,
        packets: {
          Countdown: { opcode: 420, payload_bytes: 48 },
          RSVData: { opcode: 274, payload_bytes: 1080 },
        },
      },
    },
    sample = capture(
      row(2, 420, 64),
      row(5, 420, 48),
      row(9, 274, 1080, 128),
      row(10, 535, 16),
      row(11, 420, 48),
    ),
    replay = packetCaptures.prepareReplay(profiles, sample, "ko");
  expect(replay.skipped).toEqual({ lengthMismatch: 1, truncated: 1, unknownOpcode: 1 });
  expect(replay.request.Packets.map(({ Time }) => Time)).toEqual([5, 11]);
  expect(replay.request.Packets.at(0)?.Hex).toHaveLength((32 + 48) * 2);
  expect(() =>
    packetCaptures.prepareReplay(profiles, sample.replace(build, "2099.01.01.0000.0000"), "ko"),
  ).toThrow("No exact replay profile");
});

test("distinguishes region confirmation from operator labels and legacy metadata", () => {
  const profile = {
      Korean: {
        build: "2026.10.06.0000.0000",
        packets: { Countdown: { opcode: 420, payload_bytes: 48 } },
      },
    },
    legacy = capture(row(1, 420, 48)),
    confirmed = legacy.replace("elapsed_ms", "# region_source=packet\r\nelapsed_ms"),
    labeled = legacy.replace("elapsed_ms", "# region_source=operator\r\nelapsed_ms");
  expect(packetCaptures.coverage(profile, [legacy, confirmed, labeled])).toContain(
    "Region source: packet=1, operator=1, unrecorded=1.",
  );
  expect(packetCaptures.prepareReplay(profile, confirmed, "ko").request.Packets).toHaveLength(1);
  expect(packetCaptures.prepareReplay(profile, confirmed, "ko").regionSource).toBe("packet");
  expect(packetCaptures.prepareReplay(profile, legacy, "ko").regionSource).toBe("unrecorded");
});

test("separates mixed coverage from packets whose region was confirmed", () => {
  const profile = {
      Korean: {
        build: "2026.10.06.0000.0000",
        packets: { Countdown: { opcode: 420, payload_bytes: 48 } },
      },
    },
    confirmed = capture(row(1, 420, 64)).replace(
      "elapsed_ms",
      "# region_source=packet\r\nelapsed_ms",
    ),
    labeled = capture(row(2, 420, 48)).replace(
      "elapsed_ms",
      "# region_source=operator\r\nelapsed_ms",
    ),
    report = packetCaptures.coverage(profile, [confirmed, labeled]);
  expect(report).toContain("packet\topcode\texpected_bytes\tstatus\tpacket-confirmed status");
  expect(report).toContain(
    "Countdown\t420\t48\tcomplete; also length-mismatch (64 B)\tlength-mismatch (64 B)",
  );
});

test("reports each capture's region source alongside discovery candidates", () => {
  const baseline = capture(row(0, 535, 0)),
    confirmed = capture(row(2, 420, 48)).replace(
      "elapsed_ms",
      "# region_source=packet\r\nelapsed_ms",
    ),
    labeled = confirmed
      .replace("region_source=packet", "region_source=operator")
      .replace(/ab\r\n$/u, "cd\r\n");
  expect(packetCaptures.compareCaptures(baseline, [confirmed, labeled])).toContain(
    "Region source: baseline=unrecorded; actions=packet, operator.",
  );
});
