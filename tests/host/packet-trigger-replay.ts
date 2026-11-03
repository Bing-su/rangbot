/// <reference types="node" />
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

import { packetCaptures } from "$project/scripts/compare-packet-captures";
import { inputAdapter } from "$src/engine/input/input-adapter";
import { logInput } from "$src/engine/log/log-input";
import { overlayEvent } from "$src/engine/overlay/overlay-event";
import type { Rule } from "$src/engine/pilot/mechanic-pilot";
import { pilotInput } from "$src/engine/pilot/pilot-input";
import { replay } from "$src/engine/replay";
import { world as sharedWorld } from "$src/engine/world/world";
import { parse } from "smol-toml";

const root = fileURLToPath(new URL("../../", import.meta.url)),
  result = spawnSync(
    process.execPath,
    ["run", "replay:captures", "tests/fixtures/packet-trigger-replay.tsv", "ko"],
    { cwd: root, encoding: "utf8" },
  );

assert.equal(result.status, 0, result.error?.message ?? result.stderr);
assert.match(result.stderr, /Decoder output: 4 packets emitted records, 1 emitted none\./u);
assert.match(result.stderr, /No decoder output: opcode 408, packets 1\./u);

const output = result.stdout.trimEnd().split(/\r?\n/u),
  status = overlayEvent.parse(output.at(-1)),
  records = output.slice(0, -1).map(logInput.read),
  [countdown, ...positions] = records;

assert.deepEqual(status, {
  event: { rawStatus: 17, status: "AFK", target: 268_435_457, type: "OnlineStatusChanged" },
  kind: "event",
});
assert.equal(records.length, 3);
assert.equal(countdown?.parsed.kind, "event");
assert.deepEqual(countdown.parsed.event, {
  countdownTime: 5,
  id: "10000001",
  kind: "Countdown",
  lineType: "268",
  messageType: "268",
  name: "Test: NPC",
  result: "00",
  time: "[00:00:00.005]",
  worldId: "0036",
});

// Drive a KDL preparation schedule with the decoder's original record and an explicit cancellation.
const countdownSource = "countdown-fixture",
  countdownReplay = replay.runOrdered(
    {
      timeline: `timeline 1 "Countdown fixture" {
        start "Countdown" countdownTime="5" result="00"
        finish "CountdownCancel" id="10000001"
        event "ready" 5 name="Ready"
      }`,
      zoneId: "123",
    },
    countdownSource,
    [
      { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId: countdownSource, zoneId: "123" },
      {
        elapsedMs: 5,
        imported: false,
        kind: "log",
        line: output[0],
        sequence: 2,
        sourceId: countdownSource,
      },
      {
        elapsedMs: 1000,
        imported: false,
        kind: "log",
        line: "[00:00:01.000] 269 10D:10000001:0036:Test: NPC",
        sequence: 3,
        sourceId: countdownSource,
      },
      { elapsedMs: 5005, kind: "tick", sequence: 4, sourceId: countdownSource },
    ],
  );
assert.equal(countdownReplay.frames[1]?.state.session.structured?.frame.running, true);
assert.equal(countdownReplay.frames[2]?.state.session.structured?.frame.running, false);
assert.deepEqual(countdownReplay.current.session.structured?.frame.cues, []);

// Validate the decoder timestamps and pass the original lines to ordered session ingress.
const observations = positions.map(({ parsed }, index) => {
    assert.equal(parsed.kind, "event");
    assert.equal(parsed.event.kind, "ActorSetPos");
    const { time } = parsed.event;
    assert.match(time, /^\[00:00:00\.\d{3}\]$/u);
    return {
      elapsedMs: Number(time.slice(10, 13)),
      imported: false,
      kind: "log",
      line: output[index + 1],
      sequence: index + 2,
      sourceId: "packet-fixture",
    };
  }),
  rule: Rule<Record<string, never>> = {
    id: "capture-position",
    // oxlint-disable-next-line oxc/approx-constant -- Match the four-decimal value emitted by ACT.
    on: { actorId: "40000001", heading: -3.1416, kind: "ActorSetPos" },
    resolve: ({ nowMs, world }) => {
      const position = world.actorPosition("40000001", 0);
      assert.equal(position.kind, "available");
      assert.equal(position.observation.sequence, 3);
      return {
        alerts: [
          { id: "capture-position", messageKey: "position-observed", values: { atMs: nowMs } },
        ],
      };
    },
  },
  initial = pilotInput.create({ entries: [], zoneId: "123" }, "packet-fixture", {
    initial: {},
    rules: [rule],
  }),
  entered = pilotInput.step(initial, {
    elapsedMs: 0,
    imported: false,
    kind: "log",
    line: "[00:00:00.000] Territory 01:123:Fixture",
    sequence: 1,
    sourceId: "packet-fixture",
  });

let current = entered;
const frames = observations.map((observation) => {
  current = pilotInput.step(current, observation);
  return current.pilot;
});
assert.deepEqual(frames[0]?.alerts, {});
assert.deepEqual(frames[1]?.alerts, {
  "capture-position": {
    id: "capture-position",
    messageKey: "position-observed",
    values: { atMs: 42 },
  },
});
process.stdout.write("Packet capture replay reached the trigger runtime.\n");

// Feed an exact-build MapEffect batch through the decoder and the structured session.
const mapEffect = spawnSync(
  "dotnet",
  ["run", "--no-build", "--project", "tests/host/HostChecks.csproj", "--", "--map-effect-fixture"],
  { cwd: root, encoding: "utf8" },
);
assert.equal(mapEffect.status, 0, mapEffect.error?.message ?? mapEffect.stderr);
const mapSession = replay.runOrdered(
  {
    timeline: `timeline 1 "Map effect fixture" {
      start "MapEffect" flags="00030001" location="04"
      event "platform" 0 name="Platform"
    }`,
    zoneId: "123",
  },
  "map-effect",
  [
    { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId: "map-effect", zoneId: "123" },
    {
      elapsedMs: 1,
      imported: false,
      kind: "log",
      line: mapEffect.stdout.trimEnd(),
      sequence: 2,
      sourceId: "map-effect",
    },
  ],
).current.session;
assert.equal(mapSession.record?.kind, "MapEffect");
assert.deepEqual(
  mapSession.structured?.frame.cues.map((cue) => cue.eventId),
  ["platform"],
);

const memory = spawnSync(
  "dotnet",
  ["run", "--no-build", "--project", "tests/host/HostChecks.csproj", "--", "--targetable-fixture"],
  { cwd: root, encoding: "utf8" },
);
assert.equal(memory.status, 0, memory.error?.message ?? memory.stderr);
const { state } = inputAdapter.step(
  inputAdapter.create({ entries: [], zoneId: "123" }, "memory"),
  JSON.parse(memory.stdout) as unknown,
);
assert.deepEqual(state.session.message?.event, {
  TargetableEnemyList: [
    {
      CurrentHP: 500,
      EffectiveDistance: 17,
      ID: 1_073_741_825,
      IsEngaged: true,
      MaxHP: 500,
      Name: '보스 "A"',
    },
    {
      CurrentHP: 500,
      EffectiveDistance: 17,
      ID: 1_073_741_826,
      IsEngaged: false,
      MaxHP: 500,
      Name: '보스 "A"',
    },
  ],
  type: "TargetableEnemies",
});
process.stdout.write("Targetable enemy memory fixture reached ordered input.\n");

// Use the host's actual first Add record, including its measured zero fields.
const combatant = spawnSync(
  "dotnet",
  [
    "run",
    "--no-build",
    "--project",
    "tests/host/HostChecks.csproj",
    "--",
    "--combatant-position-fixture",
  ],
  { cwd: root, encoding: "utf8" },
);
assert.equal(combatant.status, 0, combatant.error?.message ?? combatant.stderr);
const combatantInputs = combatant.stdout
    .trimEnd()
    .split(/\r?\n/u)
    .map((line) => JSON.parse(line) as unknown),
  combatantSession = replay.runOrdered(
    { entries: [], zoneId: "123" },
    "combatant-position",
    combatantInputs,
  ).current.session,
  position = sharedWorld
    .queries(combatantSession.world, combatantSession.elapsedMs)
    .actorPosition("40000001", 0);
assert.equal(position.kind, "available");
assert.equal(position.observation.event.kind, "CombatantMemory");
assert.deepEqual(
  [
    position.observation.event.x,
    position.observation.event.y,
    position.observation.event.z,
    position.observation.event.heading,
  ],
  [0, -2, 3, 0],
);

// Feed the real capture writer's output into the same tooling used for Windows evidence.
const capture = spawnSync(
  "dotnet",
  [
    "run",
    "--no-build",
    "--project",
    "tests/host/HostChecks.csproj",
    "--",
    "--packet-capture-fixture",
  ],
  { cwd: root, encoding: "utf8" },
);
assert.equal(capture.status, 0, capture.error?.message ?? capture.stderr);
const profiles = parse(
    readFileSync(
      new URL("../../src/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", import.meta.url),
      "utf8",
    ),
  ),
  coverage = packetCaptures.coverage(profiles, [capture.stdout]),
  prepared = packetCaptures.prepareReplay(profiles, capture.stdout, "ko");
assert.ok(coverage.includes("Region source: packet=0, operator=1, unrecorded=0."));
assert.ok(coverage.includes("RSVData\t274\t1080\tcomplete"));
assert.equal(prepared.regionSource, "operator");
assert.deepEqual(prepared.skipped, { lengthMismatch: 1, truncated: 0, unknownOpcode: 1 });
assert.equal(prepared.request.Packets[0]?.Time, 4);
assert.equal(prepared.request.Packets.length, 1);
process.stdout.write("Native packet capture reached coverage and replay preparation.\n");
