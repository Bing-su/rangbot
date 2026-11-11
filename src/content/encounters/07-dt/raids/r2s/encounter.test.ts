import { combatInput } from "$project/tests/helpers/combat-input";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r2s");
if (registration === undefined) {
  throw new Error("Missing R2S registration");
}
const { encounter } = registration;
const boss = { id: "40000001", name: "Honey B. Lovely" };
const player = { id: "10000001", name: "Player" };
const other = { id: "10000002", name: "Partner" };
const cast = (id: string, name = boss.name) => combatInput.cast(id, { id: boss.id, name });
const gain = (id: string, seconds = 10, target = player) =>
  combatInput.gain(id, boss, target, "00", seconds);
const marker = (id: string, target = player) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
function run(events: readonly (readonly [number, string | null])[]) {
  return replay.run(encounter, [
    combatInput.zone(1, 0, "4CC"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    ...events.map(([atMs, line], index) =>
      line === null ? combatInput.tick(index + 3, atMs) : combatInput.log(index + 3, atMs, line),
    ),
  ]);
}
const keys = (result: ReturnType<typeof run>) =>
  result.current.alerts.map((alert) => alert.messageKey);

it.each([
  ["9183", "global.aoe", "info", 3000],
  ["9C24", "global.aoe", "info", 3000],
  ["9C25", "global.aoe", "info", 3000],
  ["9C26", "global.aoe", "info", 3000],
  ["918F", "global.aoe", "info", 3000],
  ["91AA", "global.bigAoe", "info", 3000],
  ["9B7D", "out", "alert", 3000],
  ["91AC", "centerstage", "info", 9000],
  ["91AD", "outerstage", "info", 9000],
] as const)(
  "preserves %s severity, duration and Korean source matching",
  (id, messageKey, severity, durationMs) => {
    for (const name of [boss.name, "허니 B. 러블리"]) {
      expect(run([[100, cast(id, name)]]).current.alerts).toMatchObject([
        { messageKey, speechKey: messageKey, severity, durationMs },
      ]);
    }
    expect(keys(run([[100, cast(id, "Honey BX Lovely")]]))).toEqual([]);
  },
);

it.each([
  ["9185", "partners"],
  ["9B09", "partners"],
  ["9184", "spread"],
  ["9B08", "spread"],
] as const)("stores %s and reads it at the delayed reminder and resolution", (storeId, stored) => {
  for (const [id, direction, initial] of [
    ["9186", "middle", "sides"],
    ["9B0C", "middle", "sides"],
    ["9187", "out", "getUnder"],
    ["9B0D", "out", "getUnder"],
  ] as const) {
    const result = run([
      [100, cast(id)],
      [200, cast(storeId)],
      [1599, null],
      [1600, null],
      [5000, combatInput.action(id, boss)],
    ]);
    expect(result.frames[2]?.alerts).toMatchObject([{ messageKey: initial }]);
    expect(result.frames[4]?.alerts).toEqual([]);
    expect(result.frames[5]?.alerts).toMatchObject([
      { messageKey: `reminder.${direction}.${stored}`, severity: "info" },
    ]);
    expect(keys(result)).toEqual([`resolve.${direction}.${stored}`]);
    expect(result.current.contentFailures).toEqual([]);
  }
});

it.each([
  ["9186", "middle"],
  ["9187", "out"],
])("uses a generic followup without stored evidence for %s", (id, direction) => {
  expect(keys(run([[100, combatInput.action(id, boss)]]))).toEqual([`resolve.${direction}.none`]);
});

it("delays the first heart call and suppresses later stacks in that beat", () => {
  const result = run([
    [10, cast("9C24")],
    [100, gain("F52")],
    [1000, gain("F53")],
    [17099, null],
    [17100, null],
    [18000, gain("F54")],
  ]);
  expect(result.frames[5]?.alerts).toEqual([]);
  expect(result.frames[6]?.alerts).toMatchObject([{ messageKey: "heart.one", dueMs: 17100 }]);
  expect(keys(result)).toEqual([]);
});

it("recovers the second beat's state without consuming suppression on unknown heart stacks", () => {
  expect(
    keys(
      run([
        [100, gain("F52")],
        [1000, combatInput.action("9C25", boss)],
        [1100, gain("F53")],
      ]),
    ),
  ).toEqual(["heart.oneStart"]);
  expect(
    keys(
      run([
        [10, cast("9C26")],
        [100, gain("F53")],
      ]),
    ),
  ).toEqual([]);
});

it.each([
  ["F52", "heart.zero"],
  ["F53", "heart.oneStart"],
])("selects second-beat roles from %s", (effect, key) => {
  expect(
    keys(
      run([
        [10, cast("9C25")],
        [100, gain(effect)],
      ]),
    ),
  ).toEqual([key]);
  expect(
    keys(
      run([
        [10, cast("9C25")],
        [100, gain(effect, 10, other)],
      ]),
    ),
  ).toEqual([]);
});

it("collects both tank markers and consumes the target list before the next call", () => {
  const result = run([
    [100, marker("01D7", other)],
    [150, marker("01D7")],
    [200, null],
    [6000, marker("01D7", other)],
    [6100, null],
  ]);
  expect(result.frames[4]?.alerts).toMatchObject([{ messageKey: "cleaveOnYou" }]);
  expect(keys(result)).toEqual(["avoidCleave"]);
});

it.each([
  [true, "avoidTowers"],
  [false, "towers"],
] as const)("uses the spread markers with the one-heart role (marked=%s)", (marked, expected) => {
  const result = run([
    [10, cast("9C25")],
    [100, gain("F53")],
    [200, marker("0203", marked ? player : other)],
    [300, null],
    [1500, marker("0203", other)],
    [1600, null],
  ]);
  expect(result.frames[5]?.alerts).toMatchObject([{ messageKey: expected }]);
  expect(keys(result)).toEqual([]);
});

it("keeps puddles personal and suppresses paired stack markers", () => {
  expect(keys(run([[100, marker("00EA", other)]]))).toEqual([]);
  expect(keys(run([[100, marker("00EA")]]))).toEqual(["puddle"]);
  const result = run([
    [100, marker("0205")],
    [101, marker("0205", other)],
    [1100, marker("0205")],
  ]);
  expect(result.frames[3]?.alerts).toEqual([]);
  expect(keys(result)).toEqual(["stacks"]);
  expect(keys(run([[100, marker("0103")]]))).toEqual(["global.sharedTankBusterOnYou"]);
});

it.each([
  [26, "defamationOnYou", "avoidDefamations", 46100],
  [46, "avoidDefamations", "defamationOnYou", 26100],
] as const)(
  "schedules both poison groups and the opposite tower for %s seconds",
  (seconds, first, second, towerAt) => {
    const result = run([
      [100, gain("F5E", seconds)],
      [110, gain("F5E", seconds === 26 ? 46 : 26, other)],
      [20100, null],
      [26100, null],
      [40100, null],
      [46100, null],
    ]);
    expect(result.frames[4]?.alerts).toMatchObject([{ messageKey: first, durationMs: 6000 }]);
    expect(result.frames[6]?.alerts).toMatchObject([{ messageKey: second, durationMs: 6000 }]);
    const towers = result.frames
      .flatMap((frame) => frame.alerts)
      .filter((alert) => alert.messageKey === "towers");
    expect(towers).toMatchObject([{ dueMs: towerAt }]);
  },
);

it("uses generic defamations when only another player's poison is known", () => {
  expect(
    keys(
      run([
        [100, gain("F5E", 26, other)],
        [20100, null],
      ]),
    ),
  ).toEqual(["defamations"]);
});

it.each([12, 28, 44, 62])(
  "pairs alpha and beta by the %s-second duration after all observations arrive",
  (seconds) => {
    const result = run([
      [100, gain("F5C", seconds)],
      [200, gain("F5D", seconds, other)],
      [seconds * 1000 - 9900, null],
    ]);
    expect(result.current.alerts).toMatchObject([
      { messageKey: "mergePlayer", values: { player: "Partner" } },
    ]);
    expect(result.current.alerts).toHaveLength(1);
  },
);

it("identifies the beta player by ID and does not emit the spectator merge", () => {
  const result = run([
    [100, gain("F5C", 12, other)],
    [100, gain("F5D", 12)],
    [2100, null],
  ]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "mergePlayer", values: { player: "Partner" } },
  ]);
  expect(result.current.alerts).toHaveLength(1);
});

it("announces other pairs and keeps missing partners explicit", () => {
  const third = { id: "10000003", name: "Player" };
  const result = run([
    [100, gain("F5C", 12, other)],
    [100, gain("F5D", 12, third)],
    [2100, null],
  ]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "mergeOthers", values: { alpha: "Partner", beta: "Player" } },
  ]);
  expect(
    run([
      [100, gain("F5C", 12)],
      [2100, null],
    ]).current.alerts,
  ).toMatchObject([{ messageKey: "mergePlayer", values: { player: "???" } }]);
});

it("keeps all four merge deadlines when the eight debuffs arrive together", () => {
  const events: [number, string | null][] = [];
  for (const [index, seconds] of [12, 28, 44, 62].entries()) {
    events.push([100, gain("F5C", seconds, { id: `1000001${index}`, name: `Alpha ${index}` })]);
    events.push([100, gain("F5D", seconds, { id: `1000002${index}`, name: `Beta ${index}` })]);
  }
  for (const atMs of [2100, 18100, 34100, 52100]) {
    events.push([atMs, null]);
  }
  const result = run(events);
  const merges = result.frames
    .flatMap((frame) => frame.alerts)
    .filter((alert) => alert.messageKey === "mergeOthers");
  expect(merges.map((alert) => [alert.dueMs, alert.values])).toEqual([
    [2100, { alpha: "Alpha 0", beta: "Beta 0" }],
    [18100, { alpha: "Alpha 1", beta: "Beta 1" }],
    [34100, { alpha: "Alpha 2", beta: "Beta 2" }],
    [52100, { alpha: "Alpha 3", beta: "Beta 3" }],
  ]);
});

it("cancels delayed calls and clears stored mechanics on a wipe", () => {
  const result = run([
    [10, cast("9185")],
    [100, cast("9186")],
    [200, gain("F5E", 26)],
    [300, "Director 21:80034E6C:4000000F:4CC:00:00:00"],
    [50000, null],
    [51000, combatInput.action("9186", boss)],
  ]);
  expect(result.frames[6]?.alerts).toEqual([]);
  expect(keys(result)).toEqual(["resolve.middle.none"]);
});
