import expectedGuidance from "$project/tests/fixtures/r12s-tether-guidance.json";
import { combatInput } from "$project/tests/helpers/combat-input";
import { directions8 } from "$src/content/api";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const slots = [
  { x: 100, y: 80, ability: "0176" },
  { x: 120, y: 80, ability: "016F" },
  { x: 120, y: 100, ability: "0171" },
  { x: 120, y: 120, ability: "0170" },
  { x: 100, y: 120, ability: null },
  { x: 80, y: 120, ability: "0170" },
  { x: 80, y: 100, ability: "0171" },
  { x: 80, y: 80, ability: "016F" },
].map((slot, index) => ({
  x: slot.x,
  y: slot.y,
  ability: slot.ability,
  cloneId: (0x40000010 + index).toString(16).toUpperCase(),
  playerId: (0x10000001 + index).toString(16).toUpperCase(),
}));
const add = (id: string, name: string, x: number, y: number) =>
  `AddCombatant 03:${id}:${name}:0:64:0000:0::0:0:1:1:0:0:0:0:${x}:${y}:0:0`;
const tether = (id: string, sourceId: string, targetId: string) =>
  `Tether 23:${sourceId}:Clone:${targetId}:Player:0000:0000:${id}:0000:0000:0000`;

function observations(
  omittedPlayer?: string,
  strategy: "dn" | "banana" | "nukemaru" = "dn",
  playerIndex = 4,
) {
  const abilityPatterns = {
    dn: ["0176", "016F", "0171", "0170", null, "0170", "0171", "016F"],
    banana: ["016F", "0170", null, "0170", "016F", "0171", "0176", "0171"],
    nukemaru: ["016F", "0171", "0176", "0171", "016F", "0170", null, "0170"],
  };
  const scenarioSlots = slots.map((slot, index) => ({
    ...slot,
    ability: abilityPatterns[strategy][index] ?? null,
  }));
  const lines = [
    `ChangePrimaryPlayer 02:${slots[playerIndex]?.playerId ?? "10000005"}:Player`,
    combatInput.cast("B4D8", boss),
    ...scenarioSlots.map((slot) => add(slot.cloneId, "Understudy", slot.x, slot.y)),
    combatInput.cast("B4E1", boss),
    ...scenarioSlots.flatMap((slot) =>
      slot.playerId === omittedPlayer ? [] : [tether("0175", slot.cloneId, slot.playerId)],
    ),
    combatInput.cast("B4D8", boss),
    ...scenarioSlots.flatMap((slot) =>
      slot.ability === null
        ? []
        : [tether(slot.ability, slot.ability === "0176" ? boss.id : slot.cloneId, boss.id)],
    ),
    ...scenarioSlots.flatMap((slot) =>
      slot.ability === null
        ? []
        : [tether("0175", slot.ability === "0176" ? boss.id : slot.cloneId, slot.playerId)],
    ),
  ];
  return [
    combatInput.zone(1, 0, "52F"),
    ...lines.map((line, index) => combatInput.log(index + 2, index * 100, line)),
  ];
}

it("collects real protocol input before a sparse tick assigns the observed no-tether player", () => {
  const inputs = observations();
  const { current } = replay.run(registration.encounter, [...inputs, combatInput.tick(100, 10000)]);
  expect(current.contentFailures).toEqual([]);
  expect(current.alerts).toMatchObject([{ messageKey: "replicationAssignednone" }]);
  expect(current.sharedState).toMatchObject({
    replicationCounter: 2,
    replication2: { plan: { detectedStrategy: "dn" } },
  });
});

it.each(["en", "ko"] as const)(
  "preserves all initial tether instructions in %s",
  async (language) => {
    const i18n = await content.createI18n(language, registration.catalogs);
    for (const strategy of ["none", "dn", "banana", "nukemaru"] as const) {
      for (const [index, direction] of directions8.entries()) {
        const { frames } = replay.run(
          registration.encounter,
          [...observations(undefined, "dn", index), combatInput.tick(100, 10000)],
          { logLanguage: "unknown", options: { "dt-raid-r12s.replication2Strategy": strategy } },
        );
        const alerts = frames.flatMap((frame) => frame.alerts);
        const clone = alerts.find((alert) => alert.messageKey.startsWith("replicationClone"));
        const guidance = alerts.find((alert) => alert.messageKey.startsWith("replicationGet"));
        expect(clone).toBeDefined();
        expect(guidance).toBeDefined();
        for (const [alert, text] of [
          [clone, expectedGuidance[language].clones[direction]],
          [guidance, expectedGuidance[language].guidance[strategy][direction]],
        ] as const) {
          expect(alert).toMatchObject({ severity: "info", durationMs: 3000 });
          expect(
            content.translate(i18n, alert?.messageKey ?? "", { language, values: alert?.values })
              .text,
          ).toBe(text);
        }
      }
    }
  },
);

it.each(["banana", "nukemaru"] as const)(
  "detects and replays every %s assignment from protocol evidence",
  async (strategy) => {
    const i18n = await content.createI18n("ko", registration.catalogs);
    for (let playerIndex = 0; playerIndex < 8; playerIndex += 1) {
      const { current, frames } = replay.run(
        registration.encounter,
        [
          ...observations(undefined, strategy, playerIndex),
          combatInput.tick(100, 10000),
          combatInput.log(101, 10100, combatInput.action("B4E7", boss)),
          combatInput.log(102, 11000, combatInput.cast("B4EC", boss)),
          combatInput.log(103, 12000, combatInput.cast("B52E", boss)),
          combatInput.log(104, 13000, combatInput.cast("B52F", boss)),
          combatInput.log(105, 14000, combatInput.action("B922", boss)),
          combatInput.log(106, 15000, combatInput.action("BE5D", boss)),
          combatInput.log(107, 16000, combatInput.action("B8E1", boss)),
        ],
        { logLanguage: "unknown", options: { "dt-raid-r12s.replication2Strategy": strategy } },
      );
      expect(current.contentFailures).toEqual([]);
      expect(current.sharedState).toMatchObject({
        replication2: { plan: { detectedStrategy: strategy } },
      });
      const alerts = frames.flatMap((frame) => frame.alerts);
      const placement = alerts.find((alert) => alert.messageKey.startsWith("replicationPlacement"));
      expect(placement).toBeDefined();
      const expectedPositions =
        strategy === "banana"
          ? ["WSW", "NNE", "E", "SSE", "WNW", "W", "W", "W"]
          : ["ENE", "E", "E", "E", "ESE", "SSW", "W", "NNW"];
      expect(placement?.values?.position).toBe(expectedPositions[playerIndex]);
      const proteans = (strategy === "banana" ? [0, 4, 5, 7] : [0, 1, 3, 4]).includes(playerIndex);
      const messages = alerts.map((alert) => alert.messageKey);
      expect(messages).toContain(`replicationReplay${strategy}${proteans ? "Bait" : "Hitbox"}Near`);
      expect(messages).toContain(`replicationReplay${strategy}${proteans ? "Bait" : "Hitbox"}Far`);
      for (const step of ["second", "third", "fourth"] as const) {
        const key = `replicationFollowup${strategy}${step}${proteans ? "Protean" : "Stack"}`;
        expect(messages).toContain(key);
        expect(alerts.find((alert) => alert.messageKey === key)?.severity).toBe(
          (step === "third" ? proteans : !proteans) ? "alert" : "info",
        );
      }
      for (const alert of alerts) {
        expect(content.translate(i18n, alert.messageKey, { values: alert.values }).kind).toBe(
          "translated",
        );
      }
    }
  },
);

it.each(["10000005", "10000002"])(
  "keeps an observed personal cone warning when staging ownership %s is missing",
  (omitted) => {
    const { current, frames } = replay.run(registration.encounter, [
      ...observations(omitted, "dn", 1),
      combatInput.tick(100, 10000),
      combatInput.log(101, 10100, combatInput.action("B4E7", boss)),
    ]);
    expect(current.sharedState).toMatchObject({ replication2: { plan: null } });
    const key =
      omitted === "10000002" ? "replicationAssignedprojection" : "replicationPlacementDirection";
    expect(
      frames.flatMap((frame) => frame.alerts).filter((alert) => alert.messageKey === key),
    ).toHaveLength(1);
    expect(current.alerts).toMatchObject([{ messageKey: "replicationHeavySlamLookAway" }]);
    expect(current.contentFailures).toEqual([]);
  },
);

it("replays the stored assignment after clone positions have been removed", async () => {
  const { current } = replay.run(
    registration.encounter,
    [
      ...observations(),
      combatInput.tick(100, 10000),
      ...slots.map((slot, index) =>
        combatInput.log(101 + index, 10100 + index, `261 105:Remove:${slot.cloneId}`),
      ),
      combatInput.log(110, 11000, combatInput.cast("B4EC", boss)),
      combatInput.log(111, 12000, combatInput.cast("B52E", boss)),
    ],
    { logLanguage: "unknown", options: { "dt-raid-r12s.replication2Strategy": "dn" } },
  );
  expect(current.contentFailures).toEqual([]);
  expect(current.alerts).toMatchObject([{ messageKey: "replicationReplayNearStacks" }]);
  const instance = await content.createI18n("ko", registration.catalogs);
  expect(
    content.translate(instance, "replicationReplayNearOrder", {
      values: { first: "boss", second: "none", third: "projection", fourth: "defamation" },
    }),
  ).toMatchObject({
    kind: "translated",
    text: "가까운 유도 + 부채꼴 북 + 광역징 남 => 부채꼴 북동 + 광역징 남서",
  });
});

it("does not infer no-tether from seven locked tethers when staging ownership is missing", () => {
  const { current } = replay.run(registration.encounter, [
    ...observations("10000005"),
    combatInput.tick(100, 10000),
  ]);
  expect(current.alerts).toEqual([]);
  expect(current.sharedState).toMatchObject({ replication2: { plan: null } });
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});
