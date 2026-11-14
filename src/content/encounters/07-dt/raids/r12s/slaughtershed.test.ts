import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const action = (abilityId: string) => combatInput.action(abilityId, boss);
const beginning = [
  combatInput.zone(1, 0, "52F"),
  combatInput.log(2, 0, combatInput.cast("B4C6", boss)),
];
const marker = (markerId: string) =>
  `27|2026-10-30T12:00:00.0000000+09:00|10000001|Player|0|0|${markerId}|0|0|0|0123456789abcdef0123456789abcdef`;

it.each([
  ["B4CB", "global.rightThenLeft", "B4D1", "global.goLeft", 300, 4],
  ["B4CD", "global.leftThenRight", "B4D2", "global.goRight", 300, 4],
  ["B4CC", "slaughterKnockbackNWThenNE", "B4CF", "slaughterKnockbackNE", 1100, 5],
  ["B4CE", "slaughterKnockbackNEThenNW", "B4D0", "slaughterKnockbackNW", 1100, 5],
] as const)(
  "preserves %s collection, sequence and cleanup",
  (collect, sequence, followup, messageKey, due, deliveryFrame) => {
    const { frames, session: current } = runEncounter(registration.encounter, [
      ...beginning,
      combatInput.log(3, 100, action(collect)),
      combatInput.log(4, 200, action("B4D4").replace("21|", "22|")),
      combatInput.log(5, 300, action(followup)),
      combatInput.tick(6, due),
    ]);
    expect(frames[3]?.alerts).toMatchObject([{ messageKey: sequence, durationMs: 5500 }]);
    expect(frames[deliveryFrame]?.alerts).toMatchObject([{ messageKey }]);
    expect(current.sharedState).toMatchObject({ slaughterDodge: null });
    expect(current.contentFailures).toEqual([]);
  },
);

it.each([false, true])("schedules the optional immunity timing only when enabled=%s", (enabled) => {
  const { frames, session: current } = runEncounter(
    registration.encounter,
    [
      ...beginning,
      combatInput.log(3, 100, action("B4CC")),
      combatInput.tick(4, 11599),
      combatInput.tick(5, 11600),
    ],
    "r12s",
    { logLanguage: "unknown", options: { "dt-raid-r12s.uptimeKnockbackStrat": String(enabled) } },
  );
  expect(frames[3]?.alerts).toEqual([]);
  expect(
    current.alerts.map(({ messageKey, durationMs, dueMs }) => ({ messageKey, durationMs, dueMs })),
  ).toEqual(enabled ? [{ messageKey: "global.knockback", durationMs: 1800, dueMs: 11600 }] : []);
});

it("keeps sequence suppression per ability and clears the plan before delayed followup delivery", () => {
  const { frames, session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 100, action("B4CC")),
    combatInput.log(4, 200, action("B4D4")),
    combatInput.log(5, 400, action("B4D4")),
    combatInput.log(6, 500, action("B4D5")),
    combatInput.log(7, 600, action("B4CF")),
    combatInput.log(8, 1300, action("B4D5")),
    combatInput.tick(9, 1400),
  ]);
  expect(frames[3]?.alerts).toMatchObject([{ messageKey: "slaughterKnockbackNWThenNE" }]);
  expect(frames[4]?.alerts).toEqual([]);
  expect(frames[5]?.alerts).toMatchObject([{ messageKey: "slaughterKnockbackNWThenNE" }]);
  expect(frames[6]?.sharedState).toMatchObject({ slaughterDodge: null });
  expect(frames[7]?.alerts).toEqual([]);
  expect(current.alerts).toMatchObject([{ messageKey: "slaughterKnockbackNE", dueMs: 1400 }]);
});

it("combines self spread, observed spot and a late dodge without relying on declaration order", async () => {
  const { session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 1, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(4, 2, "261 105:Add:40000010:BNpcID:1EBF29:PosX:113:PosY:88.5"),
    combatInput.log(5, 3, "261 105:Add:40000011:BNpcID:1EBF29:PosX:110:PosY:87"),
    combatInput.log(6, 4, "261 105:Add:40000012:BNpcID:1EBF29:PosX:89:PosY:96.5"),
    combatInput.log(7, 100, marker("0177")),
    combatInput.log(8, 150, action("B4CC")),
    combatInput.tick(9, 200),
  ]);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "slaughterMarkerDirectionDodge",
      values: { action: "spread", direction: "NE", dodge: "knockbackNW" },
      durationMs: 6000,
    },
  ]);
  const i18n = await content.createI18n("ko", registration.catalogs);
  expect(
    content.translate(i18n, "slaughterMarkerDirectionDodge", { values: current.alerts[0]?.values }),
  ).toMatchObject({ text: "산개 북동 => 북서쪽에서 넉백" });
  expect(current.contentFailures).toEqual([]);
});

it("clears the used stack spot after delivering delayed marker output", () => {
  const { frames, session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 1, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(4, 2, "261 105:Add:40000010:BNpcID:1EBF29:PosX:113:PosY:88.5"),
    combatInput.log(5, 3, "261 105:Add:40000011:BNpcID:1EBF29:PosX:110:PosY:87"),
    combatInput.log(6, 4, "261 105:Add:40000012:BNpcID:1EBF29:PosX:89:PosY:96.5"),
    combatInput.log(7, 100, marker("013D")),
    combatInput.tick(8, 200),
    combatInput.tick(9, 300),
  ]);
  expect(frames[7]?.alerts).toMatchObject([
    { messageKey: "slaughterMarkerDirection", values: { action: "stackSelf", direction: "NW" } },
  ]);
  expect(current.sharedState).toMatchObject({ doorboss: { stackCorner: null } });
});

it.each([true, false])(
  "keeps personal spread independent of other markers (other first=%s)",
  (otherFirst) => {
    const personal = marker("0177");
    const other = personal.replace("10000001|Player", "10000002|Other");
    const dueMs = otherFirst ? 210 : 200;
    const { frames, session: current } = runEncounter(registration.encounter, [
      ...beginning,
      combatInput.log(3, 1, "ChangePrimaryPlayer 02:10000001:Player"),
      combatInput.log(4, 100, otherFirst ? other : personal),
      combatInput.log(5, 110, otherFirst ? personal : other),
      combatInput.log(6, 120, personal),
      combatInput.tick(7, dueMs - 1),
      combatInput.tick(8, dueMs),
    ]);
    expect(frames.slice(2, -1).flatMap((frame) => frame.alerts)).toEqual([]);
    expect(current.alerts).toMatchObject([
      { messageKey: "slaughterMarker", values: { action: "spread" }, dueMs, durationMs: 6000 },
    ]);
    expect(current.alerts).toHaveLength(1);
    expect(current.contentFailures).toEqual([]);
  },
);

it.each([
  ["13", "Tank"],
  ["18", "Party"],
  ["19", "Party"],
] as const)("keeps head baits and later spread distinct for job %s", (job, suffix) => {
  const { frames, session: current } = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(
      3,
      1,
      `AddCombatant 03:10000001:Player:${job}:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0`,
    ),
    combatInput.log(4, 100, "Director 21:80034E6C:8000000D:1E01:00:00:00"),
    combatInput.log(5, 200, action("B4AB")),
  ]);
  expect(frames[3]?.alerts).toMatchObject([
    { messageKey: `splitHeads${suffix}`, severity: "info", durationMs: 9000 },
  ]);
  expect(current.alerts).toMatchObject([
    { messageKey: `venomHeads${suffix}`, severity: "alert", durationMs: 2400 },
  ]);
});

it("rearms the same immunity and sequence rules across three Slaughtershed occurrences", () => {
  const rounds = Array.from({ length: 3 }, (_, round) => {
    const at = round * 29000;
    const sequence = round * 5 + 3;
    return [
      combatInput.log(sequence, at, combatInput.cast(round === 0 ? "B4C6" : "B4C3", boss)),
      combatInput.log(sequence + 1, at + 100, action("B4CC")),
      combatInput.log(sequence + 2, at + 7000, action("B4D5")),
      combatInput.log(sequence + 3, at + 11000, action("B4CF")),
      combatInput.tick(sequence + 4, at + 12000),
    ];
  }).flat();
  const inputs = [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    ...rounds,
  ];
  const { frames, session: current } = runEncounter(registration.encounter, inputs, "r12s", {
    logLanguage: "unknown",
    options: { "dt-raid-r12s.uptimeKnockbackStrat": "true" },
  });
  const alerts = frames.flatMap((frame) => frame.alerts);
  expect(
    alerts.filter((alert) => alert.messageKey === "global.knockback").map((alert) => alert.dueMs),
  ).toEqual([11600, 40600, 69600]);
  expect(alerts.filter((alert) => alert.messageKey === "slaughterKnockbackNWThenNE")).toHaveLength(
    3,
  );
  expect(alerts.filter((alert) => alert.messageKey === "slaughterKnockbackNE")).toHaveLength(3);
  expect(current.sharedState).toMatchObject({ slaughterDodge: null });
  expect(current.contentFailures).toEqual([]);
});

it.each(["cast", "action"])("closes Slaughtershed advice at the next phase %s", (signal) => {
  const transition = signal === "cast" ? combatInput.cast("B4DC", boss) : action("B4DC");
  const { frames, session: current } = runEncounter(
    registration.encounter,
    [
      ...beginning,
      combatInput.log(3, 100, action("B4CC")),
      combatInput.log(4, 200, transition),
      combatInput.log(5, 300, action("B4D4")),
      combatInput.tick(6, 11600),
    ],
    "r12s",
    {
      logLanguage: "unknown",
      options: { "dt-raid-r12s.uptimeKnockbackStrat": "true" },
    },
  );
  expect(frames[3]?.sharedState).toMatchObject({ phase: "replication1", slaughterDodge: null });
  expect(frames.slice(4).flatMap((frame) => frame.alerts)).toEqual([]);
  expect(current.contentFailures).toEqual([]);
});

it("discards a delayed Slaughtershed follow-up after phase recovery", () => {
  const { frames, session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 100, action("B4CC")),
    combatInput.log(4, 200, action("B4CF")),
    combatInput.log(5, 300, action("B4DC")),
    combatInput.tick(6, 1000),
  ]);
  expect(frames[3]?.sharedState).toMatchObject({ slaughterDodge: null });
  expect(current.sharedState).toMatchObject({ phase: "replication1" });
  expect(current.alerts).toEqual([]);
  expect(current.contentFailures).toEqual([]);
});

it.each(["BEC0", "B4C6"])(
  "retains the active dodge across old or duplicate phase signal %s",
  (id) => {
    const { session: current } = runEncounter(
      registration.encounter,
      [
        ...beginning,
        combatInput.log(3, 100, action("B4CC")),
        combatInput.log(4, 200, action(id)),
        combatInput.tick(5, 11600),
      ],
      "r12s",
      {
        logLanguage: "unknown",
        options: { "dt-raid-r12s.uptimeKnockbackStrat": "true" },
      },
    );
    expect(current.sharedState).toMatchObject({
      phase: "slaughtershed",
      slaughterDodge: "knockbackNW",
    });
    expect(current.alerts).toMatchObject([
      { messageKey: "global.knockback", dueMs: 11600, durationMs: 1800 },
    ]);
    expect(current.contentFailures).toEqual([]);
  },
);
