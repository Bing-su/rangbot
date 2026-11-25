import { compareOpcodes } from "$project/scripts/compare-opcodes";
import { expect, test, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

test("rejects two local packet layouts with the same regional opcode", () => {
  const packet = { opcode: 42, minimum_payload_bytes: 12 };
  const current = {
    build: "2026.10.06.0000.0000",
    packets: { ActorMove: packet, ActorSetPos: packet },
  };
  const upstream = {
    [current.build]: { ActorMove: { opcode: 42, size: 12 }, ActorSetPos: { opcode: 42, size: 12 } },
  };
  expect(() => compareOpcodes({ Chinese: current }, { Chinese: upstream })).toThrow(
    /Duplicate opcode in regional profile/u,
  );
});

test("reports changed builds, opcodes and known sizes without guessing unspecified sizes", () => {
  const current = {
      build: "2026.09.14.0000.0000",
      packets: {
        ActorMove: { opcode: 553, minimum_payload_bytes: 16 },
        Countdown: { opcode: 336, minimum_payload_bytes: 48 },
        NpcYell: { opcode: 845, minimum_payload_bytes: 32 },
      },
    },
    next = {
      "2026.10.06.0000.0000": {
        ActorMove: { opcode: 535, size: 0 },
        Countdown: { opcode: 336, size: 40 },
        MapEffect: { opcode: 422, size: 11 },
      },
    },
    report = compareOpcodes(
      { Chinese: current, Global: current, Korean: current, TC: current },
      { Chinese: next, Global: next, Korean: next, TraditionalChinese: next },
    );
  expect(report.slice(-5)).toEqual([
    "TC: 2026.09.14.0000.0000 → 2026.10.06.0000.0000",
    "  ActorMove: opcode 553 → 535",
    "  Countdown: decoder minimum 48 B exceeds upstream table 40 B",
    "  NpcYell: missing upstream",
    "  MapEffect: upstream only (opcode 422, table size 11 B)",
  ]);
});

test("uses the exact local build when the upstream snapshot lists several builds", () => {
  const current = {
      build: "2026.10.06.0000.0000",
      packets: { ActorMove: { opcode: 535, minimum_payload_bytes: 16 } },
    },
    next = {
      "2026.10.06.0000.0000": { ActorMove: { opcode: 535, size: 16 } },
      "2026.11.01.0000.0000": { ActorMove: { opcode: 789, size: 16 } },
    },
    local = { Chinese: current, Global: current, Korean: current, TC: current },
    upstream = { Chinese: next, Global: next, Korean: next, TraditionalChinese: next };
  expect(compareOpcodes(local, upstream)).toEqual([
    "Chinese: 2026.10.06.0000.0000 → 2026.10.06.0000.0000",
    "Global: 2026.10.06.0000.0000 → 2026.10.06.0000.0000",
    "Korean: 2026.10.06.0000.0000 → 2026.10.06.0000.0000",
    "TC: 2026.10.06.0000.0000 → 2026.10.06.0000.0000",
  ]);
  expect(() =>
    compareOpcodes({ ...local, Chinese: { ...current, build: "2026.09.14.0000.0000" } }, upstream),
  ).toThrow(/No unambiguous upstream build for Chinese.*2026\.10\.06.*2026\.11\.01/u);
});
