import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r8s");
if (registration === undefined) {
  throw new Error("Missing r8s");
}
const entry = registration;
const player = { id: "10FF0001", name: "Player" };
function driver(job = 24) {
  const run = encounterDriver(entry, "r8s");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EF" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

const boss = { id: "40000001", name: "Howling Blade" };

const position = (id: string, x: number, y: number) => `271 10F:${id}:0:00:00:${x}:${y}:0`;

it("starts platform cues from the observed phase-two transition", () => {
  const run = driver();
  run.log(100, combatInput.action("A82D", boss));
  expect(run.tick(49399).alerts).toEqual([]);
  expect(run.tick(49400).alerts).toMatchObject([{ messageKey: "platform", dueMs: 49400 }]);
  expect(run.tick(60400).alerts).toMatchObject([{ messageKey: "uvPositions", dueMs: 60400 }]);
});

const fangs = ["40000010", "40000011", "40000012", "40000013", "40000014"] as const;

it.each([
  { name: "latest observation", atMs: 300, wipe: false, newX: 75, keys: ["global.goLeft"] },
  {
    name: "freshness deadline",
    atMs: 1100,
    wipe: false,
    newX: undefined,
    keys: ["global.goRight"],
  },
  { name: "expired observation", atMs: 1101, wipe: false, newX: undefined, keys: [] },
  { name: "pre-wipe observation", atMs: 300, wipe: true, newX: undefined, keys: [] },
  { name: "post-wipe observation", atMs: 300, wipe: true, newX: 75, keys: ["global.goLeft"] },
])("uses actual platform guidance for $name", ({ atMs, wipe, newX, keys }) => {
  const run = driver();
  run.log(0, combatInput.action("A82D", boss));
  run.log(100, position(player.id, 100, 117));
  if (wipe) {
    run.log(200, "Director 21:80034E6C:4000000F:4EF:00:00:00");
    run.log(200, combatInput.action("A82D", boss));
  }
  if (newX !== undefined) {
    run.log(250, position(player.id, newX, 117));
  }
  for (const [index, id] of fangs.entries()) {
    run.log(atMs, position(id, index === 0 ? 96 : 76, index === 0 ? 126.5 : 112));
  }
  for (const id of fangs) {
    run.log(atMs, `273 111:${id}:0197:11D3:0:0:0`);
  }
  expect(run.alerts.map(({ messageKey }) => messageKey)).toEqual(keys);
  expect(run.failures).toEqual([]);
});

it.each([
  { newerPlayerPosition: false, messageKey: "global.goRight" },
  { newerPlayerPosition: true, messageKey: "global.goLeft" },
])(
  "refreshes the platform snapshot and selects the newest position ($messageKey)",
  ({ newerPlayerPosition, messageKey }) => {
    const run = driver();
    run.log(100, combatInput.action("A82D", boss));
    run.log(200, position(player.id, 100, 117));
    for (const [index, id] of fangs.entries()) {
      run.log(1100 + index, `273 111:${id}:0197:11D3:0:0:0`);
    }
    const request = run.request();
    expect(request).toMatchObject({ actorIds: [player.id, ...fangs] });
    const points = [
      [fangs[0], 96, 126.5],
      [fangs[1], 76, 112],
      [fangs[2], 82, 80],
      [fangs[3], 118, 80],
      [fangs[4], 124, 112],
    ] as const;
    if (newerPlayerPosition) {
      run.log(1297, position(player.id, 75, 110));
    }
    const result = run.reply(1300, request, {
      kind: "positions",
      positions: [
        { actorId: player.id, sampledAtMs: 1295, x: 100, y: 117 },
        ...points.map(([actorId, x, y]) => ({ actorId, sampledAtMs: 1295, x, y })),
      ],
    });
    expect(result.alerts).toMatchObject([{ messageKey }]);
  },
);

it("announces the Twofold tether direction with only the target's position", () => {
  const run = driver();
  run.log(100, combatInput.action("A82D", boss));
  run.log(200, combatInput.cast("A471", boss));
  const target = "10FF0002";
  run.log(300, `Tether 23:${boss.id}:${boss.name}:${target}:Other:0000:0000:0054:0000:0000:0000`);
  const request = run.request();
  expect(request).toMatchObject({ actorIds: [target] });
  const result = run.reply(400, request, {
    kind: "positions",
    positions: [{ actorId: target, sampledAtMs: 350, x: 96, y: 90 }],
  });
  expect(result.alerts).toMatchObject([{ messageKey: "tetherDirection", values: { dir: "SW" } }]);
});

it("ignores Circuit's shared signal and resolves both subsequent Ultraviolent Ray waves", () => {
  const run = driver();
  run.log(100, combatInput.action("A82D", boss));
  run.log(200, combatInput.cast("A477", boss));
  for (const [index, id] of fangs.entries()) {
    const frame = run.log(300 + index, `273 111:${id}:0197:11D3:0:0:0`);
    expect(frame.positionRequests).toEqual([]);
  }
  run.log(1000, combatInput.action("A45A", boss));

  for (const [time, x, messageKey] of [
    [2000, 96, "global.goRight"],
    [4000, 104, "global.goLeft"],
  ] as const) {
    run.log(time, position(player.id, 100, 117));
    for (const [index, id] of fangs.entries()) {
      run.log(time + index + 1, position(id, index === 0 ? x : 80, 126.5));
    }
    for (const [index, id] of fangs.entries()) {
      const frame = run.log(time + 10 + index, `273 111:${id}:0197:11D3:0:0:0`);
      expect(frame.positionRequests).toEqual([]);
      expect(frame.alerts).toMatchObject(index === 4 ? [{ messageKey }] : []);
    }
  }
});

it("announces the observed Circuit rotation and orders the local platform's mechanics", () => {
  const run = driver();
  run.log(100, combatInput.cast("A477", boss));
  run.log(200, "TargetIcon 1B:40000001:Howling Blade:0000:0000:01F5:0000:0000:0000");
  run.log(300, position(player.id, 100, 117.5));
  run.log(400, "263 107:40000010:A47A:100:117.5:0:0");
  expect(run.tick(500).alerts).toMatchObject([
    {
      messageKey: "circuit",
      values: { clock: "CW", m1: "Donut", m2: "In", m3: "Out", m4: "In", m5: "Sides" },
    },
  ]);
});

it("includes the Fang instruction observed during the Hero's Blow delay", () => {
  const run = driver();
  run.log(100, combatInput.cast("A45F", boss));
  run.log(200, combatInput.cast("A463", { id: "40000010", name: "Gleaming Fang" }));
  run.log(300, position(boss.id, 100, 117.5));
  expect(run.tick(399).alerts).toEqual([]);
  expect(run.tick(400).alerts).toMatchObject([
    { messageKey: "hero", values: { move: "Out", dir: "E" } },
  ]);
});

it.each([
  [false, "E"],
  [true, "N"],
])("warns at 300 ms with a near-cast direction, preferring a new turn: %s", (turn, dir) => {
  const run = driver();
  run.log(100, position(boss.id, 100, 117.5));
  run.log(200, combatInput.cast("A45F", boss));
  if (turn) {
    run.log(300, `271 10F:${boss.id}:1.570796:00:00:100:117.5:0`);
  }
  expect(run.tick(499).alerts).toEqual([]);
  const frame = run.tick(500);
  expect(frame.positionRequests).toEqual([]);
  expect(frame.alerts).toMatchObject([{ messageKey: "hero", dueMs: 500, values: { dir } }]);
});

it.each([
  [99, []],
  [520, [{ messageKey: "hero", dueMs: 530, values: { dir: "N" } }]],
] as const)(
  "queries instead of using the pre-cast heading at 101 ms and checks reply time %i",
  (sampledAtMs, alerts) => {
    const run = driver();
    run.log(99, position(boss.id, 100, 117.5));
    run.log(200, combatInput.cast("A45F", boss));
    const pending = run.tick(500);
    expect(pending.alerts).toEqual([]);
    const request = run.request();
    expect(request).toMatchObject({ actorIds: [boss.id] });
    const resolved = run.reply(530, request, {
      kind: "positions",
      positions: [{ actorId: boss.id, sampledAtMs, x: 100, y: 117.5, heading: Math.PI / 2 }],
    });
    expect(resolved.alerts).toMatchObject(alerts);
  },
);
