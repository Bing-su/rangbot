import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { world } from "$src/engine/world/world";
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

function moonlightPair(run: ReturnType<typeof driver>, atMs: number) {
  run.log(atMs, position("40000010", 100, 85));
  run.log(atMs, position("40000011", 115, 100));
  run.log(atMs + 10, combatInput.action("A3E0", { id: "40000010", name: "Moonlit Shadow" }));
  run.log(atMs + 20, combatInput.action("A3E0", { id: "40000011", name: "Moonlit Shadow" }));
  return run.tick(atMs + 120);
}

it.each(["unknown", "snapshot", "pull", "cast"])(
  "requires established Moonlight order: %s",
  (start) => {
    const run = driver();
    if (start === "pull") {
      run.log(0, "260 104:1:0:1:1");
    }
    if (start === "pull" || start === "snapshot") {
      run.log(10, "260 104:1:1:1:1");
    }
    if (start === "cast") {
      run.log(50, combatInput.cast("A3C1", boss));
    }
    const known = start === "pull" || start === "cast";
    expect(moonlightPair(run, 100).alerts).toMatchObject(
      known
        ? [{ messageKey: "direction", dueMs: 220, durationMs: 10000, values: { dir: "SE" } }]
        : [],
    );
    for (const atMs of [1000, 1100, 1200, 1300]) {
      run.log(atMs, combatInput.cast("A3C2", { id: "40000010", name: "Moonlit Shadow" }));
    }
    expect(run.tick(3800).alerts).toMatchObject(
      known ? [{ messageKey: "cardinals", dueMs: 3800 }] : [],
    );
    run.log(4000, "Director 21:80034E6C:4000000F:4EF:00:00:00");
    expect(moonlightPair(run, 4100).alerts).toEqual([]);
    expect(run.frames.flatMap((frame) => frame.positionRequests)).toEqual([]);
  },
);

it("starts a fresh Moonlight sequence after unknown clone observations", () => {
  const run = driver();
  run.log(100, combatInput.action("A3E0", { id: "40000010", name: "Moonlit Shadow" }));
  run.log(200, combatInput.cast("A3C2", { id: "40000010", name: "Moonlit Shadow" }));
  expect(run.tick(300).positionRequests).toEqual([]);
  run.log(1000, combatInput.cast("A3C1", boss));
  expect(moonlightPair(run, 1100).alerts).toMatchObject([
    { messageKey: "direction", dueMs: 1220, values: { dir: "SE" } },
  ]);
});

it("cancels pending Moonlight acquisition at the phase-two transition", () => {
  const run = driver();
  run.log(100, combatInput.cast("A3C1", boss));
  run.log(200, combatInput.action("A3E0", { id: "40000010", name: "Moonlit Shadow" }));
  run.tick(300);
  const request = run.request();
  run.log(350, combatInput.action("A82D", boss));
  expect(
    run.reply(400, request, {
      kind: "positions",
      positions: [{ actorId: "40000010", sampledAtMs: 390, x: 100, y: 85 }],
    }).alerts,
  ).toEqual([]);
  expect(run.session.sharedState?.["cleaves"]).toEqual({});
  expect(run.session.logRuleTasks).toEqual([]);
});

function crossing() {
  const run = driver();
  run.log(100, "263 107:40000030:A3C5:93:100:0:-0.785398");
  run.log(110, "261 105:Add:40000010:PosX:100:PosY:92:PosZ:0");
  run.log(120, "261 105:Add:40000011:PosX:100:PosY:108:PosZ:0");
  run.log(200, "273 111:40000010:0197:11D1:0:0:0");
  return run;
}

it.each([true, false])("requires fang headings despite cached coordinates: %s", (complete) => {
  const run = crossing();
  const view = world.queries(run.session.world, 200);
  expect(view.actorPosition("40000010", { maxAgeMs: 2000 })).toMatchObject({
    kind: "available",
    observation: { event: { x: 100, y: 92 } },
  });
  expect(view.actorPosition("40000011", { maxAgeMs: 2000 })).toMatchObject({
    kind: "available",
    observation: { event: { x: 100, y: 108 } },
  });
  const pending = run.log(300, "273 111:40000011:0197:11D1:0:0:0");
  expect(pending.alerts).toEqual([]);
  const request = run.request(pending);
  expect(request).toMatchObject({ actorIds: ["40000010", "40000011"], required: ["heading"] });
  expect(
    run.reply(500, request, {
      kind: "positions",
      positions: [
        {
          actorId: "40000010",
          sampledAtMs: 490,
          x: 100,
          y: 92,
          heading: complete ? Math.PI / 4 : undefined,
        },
        {
          actorId: "40000011",
          sampledAtMs: 490,
          x: 100,
          y: 108,
          heading: complete ? 0 : undefined,
        },
      ],
    }).alerts,
  ).toMatchObject(complete ? [{ messageKey: "direction", dueMs: 500, values: { dir: "NW" } }] : []);
});

it("keeps immediate Crossing guidance when complete headings are cached", () => {
  const run = crossing();
  run.log(210, "271 10F:40000010:0.785398:00:00:100:92:0");
  run.log(220, "271 10F:40000011:0:00:00:100:108:0");
  const frame = run.log(300, "273 111:40000011:0197:11D1:0:0:0");
  expect(frame.positionRequests).toEqual([]);
  expect(frame.alerts).toMatchObject([
    { messageKey: "direction", dueMs: 300, values: { dir: "NW" } },
  ]);
});

it.each([
  combatInput.cast("A3C8", boss),
  "261 105:Add:40000010:Name:Gleaming Fang",
  "Director 21:80034E6C:4000000F:4EF:00:00:00",
])("rejects an obsolete Crossing answer after %s", (boundary) => {
  const run = crossing();
  run.log(300, "273 111:40000011:0197:11D1:0:0:0");
  const request = run.request();
  run.log(400, boundary);
  expect(
    run.reply(500, request, {
      kind: "positions",
      positions: [
        { actorId: "40000010", sampledAtMs: 490, x: 100, y: 92, heading: Math.PI / 4 },
        { actorId: "40000011", sampledAtMs: 490, x: 100, y: 108, heading: 0 },
      ],
    }).alerts,
  ).toEqual([]);
});

it("recovers from the map log and preserves subsequent cast guidance", () => {
  const run = driver();
  run.log(1000, "257 101:800375A9:00080004:01:F3:0000");
  expect(run.upcoming().find((row) => row.id.endsWith("/ravenous-saber-1-3568"))?.remainingMs).toBe(
    13000,
  );
  expect(run.session.alerts).toEqual([]);
  expect(run.log(1100, combatInput.cast("A749", boss)).alerts).toMatchObject([
    {
      messageKey: "global.bigAoe",
      speechKey: "global.bigAoe",
      severity: "info",
      dueMs: 1100,
      durationMs: 7000,
    },
  ]);
});

it.each([
  ["A3DA", 3000],
  ["A3B2", 3000],
  ["A749", 7000],
] as const)("preserves the source duration for heavy raidwide %s", (ability, durationMs) => {
  const run = driver();
  expect(run.log(100, combatInput.cast(ability, boss)).alerts).toMatchObject([
    {
      messageKey: "global.bigAoe",
      speechKey: "global.bigAoe",
      severity: "info",
      dueMs: 100,
      durationMs,
    },
  ]);
});

it("ignores other map changes and does not rewind phase two", () => {
  const run = driver();
  run.log(100, "257 101:800375A9:00080004:02:F3:0000");
  run.log(200, "257 101:800375A9:00020001:01:F3:0000");
  expect(run.upcoming()).toEqual([]);
  run.log(1000, combatInput.action("A82D", boss));
  run.tick(1100);
  const before = run.upcoming();
  run.log(1100, "257 101:800375A9:00080004:01:F3:0000");
  expect(run.upcoming()).toEqual(before);
  expect(run.session.sharedState).toMatchObject({ phase: "two" });
});

it.each([
  { startAt: 0, label: "accepted next start", shadowCount: 0, cleaves: {} },
  { startAt: 1000, label: "suppressed duplicate start", shadowCount: 1, cleaves: { "1": "W" } },
])("isolates Moonlight work according to an $label", ({ startAt, shadowCount, cleaves }) => {
  const run = driver();
  run.log(startAt, combatInput.cast("A3C1", boss));
  run.log(1050, position("40000010", 100, 85));
  run.log(1100, combatInput.action("A3E0", { id: "40000010", name: "Moonlit Shadow" }));
  run.log(1150, combatInput.cast("A3C1", boss));
  expect(run.tick(1200).positionRequests).toEqual([]);
  expect(run.session.sharedState).toMatchObject({ shadowCount, cleaves });
  expect(run.session.sharedState?.["cleaves"]).toEqual(cleaves);
  expect(run.session.logRuleTasks).toEqual([]);
  expect(run.alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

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

it.each(["none", "end", "restart", "wipe"])(
  "keeps a pending Circuit barrage within its mechanic: %s",
  (boundary) => {
    const run = driver();
    run.log(100, combatInput.cast("A477", boss));
    run.log(200, "TargetIcon 1B:40000001:Howling Blade:0000:0000:01F5:0000:0000:0000");
    run.log(300, position(player.id, 100, 117.5));
    run.log(400, "263 107:40000010:A47A:100:117.5:0:0");
    run.tick(500);
    for (const [index, id] of fangs.entries()) {
      run.log(2000 + index, combatInput.cast("A476", { id, name: "Gleaming Fang" }));
    }
    const request = run.request();
    if (boundary === "end") {
      run.log(2100, combatInput.action("A45A", boss));
    } else if (boundary === "restart") {
      run.log(2100, combatInput.cast("A477", boss));
    } else if (boundary === "wipe") {
      run.log(2100, "Director 21:80034E6C:4000000F:4EF:00:00:00");
    }
    const resolved = run.reply(2200, request, {
      kind: "positions",
      positions: [
        { actorId: player.id, sampledAtMs: 2190, x: 100, y: 117.5 },
        ...fangs.map((actorId, index) => ({
          actorId,
          sampledAtMs: 2190,
          x: index === 0 ? 96 : 80,
          y: 126.5,
        })),
      ],
    });
    expect(resolved.alerts).toMatchObject(
      boundary === "none"
        ? [{ messageKey: "circuitStep", dueMs: 2200, values: { side: "Right", mechanic: "Donut" } }]
        : [],
    );
    expect(run.failures).toEqual([]);
  },
);

it("cancels the previous Circuit order timer and accepts a new order", () => {
  const run = driver();
  run.log(100, combatInput.cast("A477", boss));
  run.log(200, "TargetIcon 1B:40000001:Howling Blade:0000:0000:01F5:0000:0000:0000");
  run.log(1900, position(player.id, 100, 117.5));
  run.log(2000, "263 107:40000010:A47A:100:117.5:0:0");
  run.log(2050, combatInput.cast("A477", boss));
  expect(run.session.sharedState).toMatchObject({
    barrage: [],
    circuitStart: null,
    circuitPlatform: null,
    circuitWave: 0,
  });
  expect(run.tick(2100).alerts).toEqual([]);
  run.log(2200, "263 107:40000010:A47A:100:117.5:0:0");
  expect(run.tick(2300).alerts).toMatchObject([
    {
      messageKey: "circuit",
      dueMs: 2300,
      values: { clock: "CW", m1: "Donut", m2: "In", m3: "Out", m4: "In", m5: "Sides" },
    },
  ]);
});

it("does not collect Circuit barrage actors after Quake ends the mechanic", () => {
  const run = driver();
  run.log(100, combatInput.cast("A477", boss));
  run.log(200, combatInput.cast("A476", { id: fangs[0], name: "Gleaming Fang" }));
  run.log(300, combatInput.action("A45A", boss));
  for (const id of fangs) {
    const frame = run.log(400, combatInput.cast("A476", { id, name: "Gleaming Fang" }));
    expect(frame.positionRequests).toEqual([]);
  }
  expect(run.session.sharedState).toMatchObject({ phase: "two", barrage: [] });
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
    expect(request).toMatchObject({ actorIds: [boss.id], notBeforeMs: 100, required: ["heading"] });
    const resolved = run.reply(530, request, {
      kind: "positions",
      positions: [{ actorId: boss.id, sampledAtMs, x: 100, y: 117.5, heading: Math.PI / 2 }],
    });
    expect(resolved.alerts).toMatchObject(alerts);
  },
);

it("keeps Hero's Blow acquisition open after a pre-cast reply", () => {
  const run = driver();
  run.log(200, combatInput.cast("A45F", boss));
  run.tick(500);
  const request = run.request();
  const stale = run.reply(530, request, {
    kind: "positions",
    positions: [{ actorId: boss.id, sampledAtMs: 99, x: 100, y: 117.5, heading: 0 }],
  });
  expect(stale.alerts).toEqual([]);
  expect(stale.ruleTrace).toMatchObject([{ stage: "query", reason: "stale" }]);
  expect(
    run.reply(600, request, {
      kind: "positions",
      positions: [{ actorId: boss.id, sampledAtMs: 590, x: 100, y: 117.5, heading: Math.PI / 2 }],
    }).alerts,
  ).toMatchObject([{ messageKey: "hero", dueMs: 600, values: { dir: "N" } }]);
  expect(run.failures).toEqual([]);
});

it.each([0, 50, 100])("requests a valid heading window for a cast at %i ms", (atMs) => {
  const run = driver();
  run.log(atMs, combatInput.cast("A45F", boss));
  run.tick(atMs + 300);
  expect(run.request()).toMatchObject({
    actorIds: [boss.id],
    notBeforeMs: 0,
    required: ["heading"],
    expiresAtMs: atMs + 1300,
  });
  expect(run.failures).toEqual([]);
});
