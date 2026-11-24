/// <reference types="node" />
import assert from "node:assert/strict";
import { Buffer } from "node:buffer";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

import { packetCaptures } from "$project/scripts/packet-captures";
import type { EncounterDefinition } from "$src/content/authoring";
import { compileEncounter } from "$src/content/compile-encounter";
import { inputAdapter } from "$src/engine/input/input-adapter";
import { logInput } from "$src/engine/log/log-input";
import { overlayEvent } from "$src/engine/overlay/overlay-event";
import { replay } from "$src/engine/replay";
import { world as sharedWorld } from "$src/engine/world/world";
import { parse } from "smol-toml";
import { z } from "zod";

const root = fileURLToPath(new URL("../../", import.meta.url)),
  result = spawnSync(
    process.execPath,
    ["run", "captures", "--replay", "tests/fixtures/packet-trigger-replay.json", "ko"],
    { cwd: root, encoding: "utf8" },
  );

assert.equal(result.status, 0, result.error?.message ?? result.stderr);
assert.match(
  result.stderr,
  /Decoder output: 4 records from 4 packets, 1 emitted none, 1 rejected\./u,
);
assert.match(result.stderr, /No decoder output: opcode 735, packets 1\./u);
assert.match(result.stderr, /Decoder rejected payload or frame: opcode 583, packets 1\./u);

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
      timeline: `timeline 2 "Countdown fixture" {
    start "Countdown" countdownTime="5" result="00"
    finish "CountdownCancel" id="10000001"
    event "ready" 5 name="Ready"
}
`,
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
  positionDefinition = {
    id: "capture-position",
    zoneId: "123",

    triggers: [
      {
        id: "capture-position",
        scope: "encounter",
        eventKind: "ActorSetPos",
        // oxlint-disable-next-line oxc/approx-constant -- Match the four-decimal value emitted by ACT.
        match: { id: "40000001", heading: -3.1416 },
        alert: { messageKey: "position-observed" },
        resolve: ({ nowMs, world }) => {
          const position = world.actorPosition("40000001", { maxAgeMs: 0 });
          assert.equal(position.kind, "available");
          assert.equal(position.observation.sequence, 3);
          return { atMs: nowMs };
        },
      },
    ],
  } satisfies EncounterDefinition,
  positionCatalog = '[messages]\nposition-observed = "{{atMs}}"',
  { encounter: positionEncounter } = compileEncounter(
    positionDefinition,
    'timeline 2 "Position fixture" { start "Countdown" result="00";}',
    { en: positionCatalog, ko: positionCatalog },
  ),
  { frames } = replay.runOrdered(positionEncounter, "packet-fixture", [
    { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, sourceId: "packet-fixture", zoneId: "123" },
    ...observations,
  ]);

assert.deepEqual(frames[1]?.state.session.alerts, []);
assert.deepEqual(
  frames[2]?.state.session.alerts.map(({ messageKey, values }) => ({ messageKey, values })),
  [{ messageKey: "position-observed", values: { atMs: 42 } }],
);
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
    timeline: `timeline 2 "Map effect fixture" {
    start "MapEffect" flags="00030001" location="04"
    event "platform" 0 name="Platform"
}
`,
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
  inputAdapter.create({ zoneId: "123" }, "memory"),
  JSON.parse(memory.stdout) as unknown,
);
assert.deepEqual(state.session.messages[0]?.event, {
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

// Confirm that the Korean single-entry decoder preserves the same MapEffect contract as batches.
const singleMapEffect = spawnSync(
  "dotnet",
  [
    "run",
    "--no-build",
    "--project",
    "tests/host/HostChecks.csproj",
    "--",
    "--single-map-effect-fixture",
  ],
  { cwd: root, encoding: "utf8" },
);
assert.equal(singleMapEffect.status, 0, singleMapEffect.error?.message ?? singleMapEffect.stderr);
const singleMapRecord = logInput.read(singleMapEffect.stdout.trimEnd());
assert.equal(singleMapRecord.parsed.kind, "event");
assert.equal(singleMapRecord.parsed.event.kind, "MapEffect");
assert.equal(singleMapRecord.parsed.event.flags, "80010020");
assert.equal(singleMapRecord.parsed.event.location, "FE");
assert.equal(singleMapRecord.parsed.event.instance, "80000001");

// Exercise the host's null withdrawals through the same schemas and ordered ingress as live polls.
const targetSnapshots = spawnSync(
  "dotnet",
  [
    "run",
    "--no-build",
    "--project",
    "tests/host/HostChecks.csproj",
    "--",
    "--target-snapshots-fixture",
  ],
  { cwd: root, encoding: "utf8" },
);
assert.equal(targetSnapshots.status, 0, targetSnapshots.error?.message ?? targetSnapshots.stderr);
const targetInputs = targetSnapshots.stdout
    .trimEnd()
    .split(/\r?\n/u)
    .map((line) => JSON.parse(line) as unknown),
  targetReplay = replay.runOrdered({ zoneId: "123" }, "targets", targetInputs),
  targetMessages = targetReplay.frames.map((frame) => frame.state.session.messages[0]?.event);
assert.equal(targetMessages.length, 9);
assert.deepEqual(targetMessages[2], { type: "TargetableEnemies", TargetableEnemyList: [] });
assert.deepEqual(targetMessages[3], {
  type: "EnmityAggroList",
  AggroList: null,
  EnmityHudList: null,
});
assert.deepEqual(targetMessages[4], {
  type: "EnmityTargetData",
  Target: null,
  Focus: null,
  Hover: null,
  TargetOfTarget: null,
  Entries: null,
});
assert.deepEqual(targetMessages[5], { type: "TargetableEnemies", TargetableEnemyList: null });
assert.deepEqual(targetMessages[8], targetMessages[2]);
process.stdout.write("Target snapshots, withdrawal and recovery reached ordered input.\n");

// Replay the host's numbered combat states and its separate unavailable control in receipt order.
const combat = spawnSync(
  "dotnet",
  [
    "run",
    "--no-build",
    "--project",
    "tests/host/HostChecks.csproj",
    "--",
    "--combat-state-fixture",
  ],
  { cwd: root, encoding: "utf8" },
);
assert.equal(combat.status, 0, combat.error?.message ?? combat.stderr);
const combatInputs = combat.stdout
    .trimEnd()
    .split(/\r?\n/u)
    .map((line) => JSON.parse(line) as unknown),
  combatReplay = replay.runOrdered({ zoneId: "123" }, "combat", combatInputs);
assert.deepEqual(
  combatReplay.frames.map(({ state: { session } }) => {
    const observation = session.world.combat;
    if (observation === undefined) {
      assert.equal(session.messages[0], undefined);
      return null;
    }
    const {
      sequence,
      event: { inACTCombat, inGameCombat },
    } = observation;
    return [sequence, inACTCombat, inGameCombat];
  }),
  [[1, true, false], [2, true, true], [3, false, true], null, [5, false, true]],
);
const withdrawal = combatReplay.frames[3];
assert.equal(withdrawal?.outcome, "processed");
assert.equal(withdrawal.state.session.sequence, 4);
assert.equal(withdrawal.state.session.cleared, false);
process.stdout.write("Native combat flags and withdrawal reached ordered input.\n");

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
  combatantSession = replay.runOrdered({ zoneId: "123" }, "combatant-position", combatantInputs)
    .current.session,
  position = sharedWorld
    .queries(combatantSession.world, combatantSession.elapsedMs)
    .actorPosition("40000001", { maxAgeMs: 0 });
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
      new URL("../../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", import.meta.url),
      "utf8",
    ),
  ),
  coverage = packetCaptures.coverage(profiles, [capture.stdout]);
assert.deepEqual(coverage.groups[0]?.region_sources, { packet: 0, operator: 1, profile: 0 });
assert.equal(
  coverage.groups[0].packets.find(({ name }) => name === "RSVData")?.coverage.status,
  "complete",
);
const replayCapture = (input: string) =>
  spawnSync(
    "dotnet",
    ["run", "--no-build", "--project", "scripts/packet-replay/PacketReplay.csproj", "--", "ko"],
    { cwd: root, encoding: "utf8", input },
  );
const capturedReplay = replayCapture(capture.stdout);
assert.equal(capturedReplay.status, 0, capturedReplay.error?.message ?? capturedReplay.stderr);
assert.match(
  capturedReplay.stderr,
  /Read 3 packets; skipped 1 unknown opcode, 1 length mismatch, 0 truncated. Region source: operator\./u,
);
// A readable prefix may produce several records, while unknown and short prefixes are distinct.
const hex = (bytes: Buffer) =>
  Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("-");
const capturedPacket = (opcode: number, size: number, prefix: Buffer) => {
  const header = Buffer.alloc(32);
  header.writeUInt32LE(32 + size);
  header.writeUInt16LE(opcode, 18);
  return {
    elapsed_ms: 0,
    opcode,
    payload_bytes: size,
    header_hex: hex(header),
    payload_prefix_hex: hex(prefix),
  };
};
const mapBatch = Buffer.alloc(128);
mapBatch.writeUInt16LE(2);
mapBatch.writeUInt16LE(1, 2);
mapBatch.writeUInt16LE(2, 4);
mapBatch[18] = 4;
mapBatch[19] = 5;
const shortPrefixes = z
  .object({ source: z.looseObject({ plugin_version: z.string() }) })
  .parse(JSON.parse(capture.stdout));
const batchPacket = capturedPacket(583, 256, mapBatch);
const batchCapture = {
  format_version: 1,
  kind: "packet_capture",
  source: shortPrefixes.source,
  payload_prefix_bytes: 128,
  packets: [
    batchPacket,
    capturedPacket(65535, 256, Buffer.alloc(128)),
    capturedPacket(374, 256, Buffer.alloc(128)),
  ],
};
const batchReplay = replayCapture(JSON.stringify(batchCapture));
assert.equal(batchReplay.status, 0, batchReplay.error?.message ?? batchReplay.stderr);
assert.match(batchReplay.stderr, /2 records from 1 packets/u);
assert.match(batchReplay.stderr, /skipped 1 unknown opcode, 0 length mismatch, 1 truncated/u);
assert.deepEqual(
  batchReplay.stdout
    .trimEnd()
    .split(/\r?\n/u)
    .map((line) => line.split(":").slice(-3)[0]),
  ["04", "05"],
);
const alternateNumberCapture =
  "\uFEFF" +
  JSON.stringify(batchCapture)
    .replace('"format_version":1', '"format_version":1.0')
    .replace('"payload_prefix_bytes":128', '"payload_prefix_bytes":128.0')
    .replaceAll('"elapsed_ms":0', '"elapsed_ms":0e0')
    .replace('"opcode":583', '"opcode":5.83e2')
    .replace('"payload_bytes":256', '"payload_bytes":256.0');
assert.deepEqual(
  packetCaptures.coverage(profiles, [alternateNumberCapture]),
  packetCaptures.coverage(profiles, [JSON.stringify(batchCapture)]),
);
const alternateReplay = replayCapture(alternateNumberCapture);
assert.equal(alternateReplay.status, 0, alternateReplay.stderr);
assert.equal(alternateReplay.stdout, batchReplay.stdout);
assert.equal(alternateReplay.stderr, batchReplay.stderr);

const overflowVersionCapture = JSON.stringify({
  ...batchCapture,
  source: { ...batchCapture.source, plugin_version: "2147483648.0" },
});
assert.throws(() => packetCaptures.coverage(profiles, [overflowVersionCapture]), /plugin_version/u);
const overflowVersionReplay = replayCapture(overflowVersionCapture);
assert.equal(overflowVersionReplay.status, 1);
assert.match(overflowVersionReplay.stderr, /Invalid capture metadata/u);

for (const field of ["header_hex", "payload_prefix_hex"] as const) {
  // A NUL in the last pair used to let the decoder parse a single zero digit as a byte.
  const invalidPacket = { ...batchPacket, [field]: `${batchPacket[field].slice(0, -1)}\u0000` };
  const invalidCapture = JSON.stringify({ ...batchCapture, packets: [batchPacket, invalidPacket] });
  assert.throws(
    () => packetCaptures.coverage(profiles, [invalidCapture]),
    (error: unknown) =>
      error instanceof z.ZodError &&
      error.issues.some(({ path }) => path.join(".") === `packets.1.${field}`),
  );
  const invalidReplay = replayCapture(invalidCapture);
  assert.equal(invalidReplay.status, 1, invalidReplay.stderr);
  assert.equal(invalidReplay.stdout, "");
  assert.match(invalidReplay.stderr, /Invalid capture hex\./u);
}
// A long capture must preserve elapsed milliseconds across capture and decoder JSON.
const longElapsed = 2_147_483_648,
  longCapture = z
    .object({ packets: z.array(z.looseObject({ elapsed_ms: z.int() })) })
    .passthrough()
    .parse(JSON.parse(capture.stdout));
for (const packet of longCapture.packets) {
  packet.elapsed_ms += longElapsed;
}
const longResult = replayCapture(JSON.stringify(longCapture));
assert.equal(longResult.status, 0, longResult.error?.message ?? longResult.stderr);
const longRecord = logInput.read(longResult.stdout.trimEnd()).parsed,
  localClock = new Date(new Date(2000, 0, 1).getTime() + longElapsed + 4),
  expectedTime = `[${localClock.toTimeString().slice(0, 8)}.${String(localClock.getMilliseconds()).padStart(3, "0")}]`;
assert.equal(longRecord.kind, "event");
assert.equal(longRecord.event.kind, "RSVData");
assert.equal(longRecord.event.time, expectedTime);
// Reject the entire replay when a later packet would overflow the synthetic clock.
const lastPacket = longCapture.packets.at(-1);
assert.ok(lastPacket);
lastPacket.elapsed_ms = 253_402_300_799_999;
const outOfRange = replayCapture(JSON.stringify(longCapture));
assert.equal(outOfRange.status, 1);
assert.equal(outOfRange.stdout, "");
assert.match(outOfRange.stderr, /outside the replay clock range/u);
process.stdout.write("Native packet capture reached coverage and replay.\n");
