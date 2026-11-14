import expectedGuidance from "$project/tests/fixtures/r12s-tether-guidance.json";
import { combatInput } from "$project/tests/helpers/combat-input";
import { type Driver, runEncounter } from "$project/tests/helpers/encounter-driver";
import { directions8 } from "$src/content/api";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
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
    combatInput.action("B4DC", boss),
    ...scenarioSlots.map((slot) => add(slot.cloneId, "Understudy", slot.x, slot.y)),
    combatInput.cast("B4E1", boss),
    ...scenarioSlots.flatMap((slot) =>
      slot.playerId === omittedPlayer ? [] : [tether("0175", slot.cloneId, slot.playerId)],
    ),
    combatInput.action("B4D8", boss),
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
  const run = runEncounter(registration.encounter, observations());
  const current = run.tick(10000);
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
        const run = runEncounter(
          registration.encounter,
          observations(undefined, "dn", index),
          "r12s",
          { logLanguage: "unknown", options: { "dt-raid-r12s.replication2Strategy": strategy } },
        );
        run.tick(10000);
        const { alerts } = run;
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

it.each([
  { playerIndex: 0, personalAt: 3000, messageKey: "replicationAssignedboss" },
  { playerIndex: 7, personalAt: 3150, messageKey: "replicationPlacementDirection" },
])(
  "announces a personal lock at $personalAt plus 100 ms independently of the collection window",
  ({ playerIndex, personalAt, messageKey }) => {
    const run = runEncounter(
      registration.encounter,
      observations(undefined, "dn", playerIndex).slice(0, -7),
    );
    for (const [index, slot] of slots.entries()) {
      if (slot.ability !== null && index !== playerIndex) {
        run.log(
          3000,
          tether("0175", slot.ability === "0176" ? boss.id : slot.cloneId, slot.playerId),
        );
      }
    }
    const personal = slots[playerIndex];
    if (personal === undefined) {
      throw new Error("Missing personal slot");
    }
    run.log(
      personalAt,
      tether("0175", playerIndex === 0 ? boss.id : personal.cloneId, personal.playerId),
    );
    expect(run.tick(personalAt + 99).alerts).toEqual([]);
    expect(run.tick(personalAt + 100).alerts).toMatchObject([
      { messageKey, dueMs: personalAt + 100, durationMs: 3000, severity: "info" },
    ]);
    run.tick(4000);
    expect(run.alerts.filter((alert) => alert.messageKey === messageKey)).toHaveLength(1);
    expect(run.session.sharedState).toMatchObject({
      replication2: { plan: { detectedStrategy: "dn" } },
    });
    expect(run.failures).toEqual([]);
  },
);

it("waits 200 ms before announcing the observed no-tether assignment", () => {
  const run = runEncounter(registration.encounter, observations().slice(0, -7));
  for (const slot of slots) {
    if (slot.ability !== null) {
      run.log(
        3000,
        tether("0175", slot.ability === "0176" ? boss.id : slot.cloneId, slot.playerId),
      );
    }
  }
  expect(run.tick(3199).alerts).toEqual([]);
  expect(run.tick(3200).alerts).toMatchObject([
    { messageKey: "replicationAssignednone", dueMs: 3200, durationMs: 3000, severity: "info" },
  ]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["en", "B52E", "replicationReplayNear", "Near Baits"],
  ["en", "B52F", "replicationReplayFar", "Far Baits"],
  ["ko", "B52E", "replicationReplayNear", "가까운 유도"],
  ["ko", "B52F", "replicationReplayFar", "먼 유도"],
] as const)(
  "keeps observed %s %s bait guidance without clone assignments",
  async (language, ability, messageKey, text) => {
    const run = runEncounter(registration.encounter, [
      combatInput.zone(1, 0, "52F"),
      combatInput.log(2, 400, combatInput.cast(ability, boss)),
    ]);
    expect(run.session.alerts).toMatchObject([
      { messageKey, speechKey: messageKey, dueMs: 400, severity: "info", durationMs: 3000 },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, messageKey).text).toBe(text);
    expect(run.session.sharedState).toMatchObject({
      phase: "doorboss",
      replication2: { plan: null },
    });
    expect(run.failures).toEqual([]);
  },
);

function resolveLockedAssignments(run: Driver) {
  run.tick(10000);
  run.log(10100, combatInput.action("B4E7", boss));
  run.log(11000, combatInput.action("B4EC", boss));
  run.log(12000, combatInput.cast("B52E", boss));
  run.log(13000, combatInput.cast("B52F", boss));
  run.log(14000, combatInput.action("B922", boss));
  run.log(15000, combatInput.action("BE5D", boss));
  run.log(16000, combatInput.action("B8E1", boss));
  return run;
}

it("recovers the first reenactment from its action and ignores delayed duplicate casts", () => {
  const run = runEncounter(registration.encounter, observations());
  run.tick(10000);
  expect(run.log(11000, combatInput.action("B4EC", boss)).sharedState?.phase).toBe("reenactment1");
  expect(run.log(12300, combatInput.cast("B4EC", boss)).sharedState?.phase).toBe("reenactment1");
  expect(run.log(13600, combatInput.cast("B4EC", boss)).sharedState?.phase).toBe("reenactment1");
});

it.each([
  {
    boundary: "reenactment",
    signal: combatInput.action("B4EC", boss),
    expectedState: { phase: "reenactment1", replication2: { plan: { detectedStrategy: "dn" } } },
    expectedAlerts: [{ messageKey: "replicationReplayNearStacks" }],
  },
  {
    boundary: "wipe",
    signal: "Director 21:80000001:4000000F:52F:00:00:00",
    expectedState: { phase: "doorboss", replication2: { plan: null } },
    expectedAlerts: [{ messageKey: "replicationReplayNear" }],
  },
])(
  "resolves collected replication evidence across $boundary with its encounter lifetime",
  ({ signal, expectedState, expectedAlerts }) => {
    const run = runEncounter(registration.encounter, observations(), "r12s", {
      options: { "dt-raid-r12s.replication2Strategy": "dn" },
    });
    const end = run.session.elapsedMs;
    expect(run.session.logRuleTasks).toHaveLength(1);
    run.log(end + 50, signal);
    run.tick(end + 200);
    const replay = run.log(end + 300, combatInput.cast("B52E", boss));
    expect(replay.sharedState).toMatchObject(expectedState);
    expect(replay.alerts).toMatchObject(expectedAlerts);
    expect(run.session.logRuleTasks).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it("retains the second replication and collected assignments across late repeated signals", () => {
  const run = runEncounter(registration.encounter, observations());
  const collected = run.tick(10000).sharedState?.replication2;
  run.log(11000, combatInput.cast("B4D8", boss));
  run.log(12000, combatInput.action("B4D8", boss));
  const current = run.log(13000, combatInput.action("B4DC", boss));
  expect(current.sharedState).toMatchObject({ phase: "replication2", replicationCounter: 2 });
  expect(current.sharedState?.replication2).toEqual(collected);
});

it.each(["banana", "nukemaru"] as const)(
  "detects and replays every %s assignment from protocol evidence",
  async (strategy) => {
    const i18n = await content.createI18n("ko", registration.catalogs);
    for (let playerIndex = 0; playerIndex < 8; playerIndex += 1) {
      const run = runEncounter(
        registration.encounter,
        observations(undefined, strategy, playerIndex),
        "r12s",
        { logLanguage: "unknown", options: { "dt-raid-r12s.replication2Strategy": strategy } },
      );
      const { session: current, alerts } = resolveLockedAssignments(run);
      expect(current.contentFailures).toEqual([]);
      expect(current.sharedState).toMatchObject({
        replication2: { plan: { detectedStrategy: strategy } },
      });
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
    const run = runEncounter(registration.encounter, observations(omitted, "dn", 1));
    run.tick(10000);
    const current = run.log(10100, combatInput.action("B4E7", boss));
    expect(current.sharedState).toMatchObject({ replication2: { plan: null } });
    const key =
      omitted === "10000002" ? "replicationAssignedprojection" : "replicationPlacementDirection";
    expect(run.alerts.filter((alert) => alert.messageKey === key)).toHaveLength(1);
    expect(current.alerts).toMatchObject([{ messageKey: "replicationHeavySlamLookAway" }]);
    expect(current.contentFailures).toEqual([]);
  },
);

it("replays the stored assignment after clone positions have been removed", async () => {
  const run = runEncounter(registration.encounter, observations(), "r12s", {
    logLanguage: "unknown",
    options: { "dt-raid-r12s.replication2Strategy": "dn" },
  });
  run.tick(10000);
  for (const [index, slot] of slots.entries()) {
    run.log(10100 + index, `261 105:Remove:${slot.cloneId}`);
  }
  run.log(11000, combatInput.cast("B4EC", boss));
  const current = run.log(12000, combatInput.cast("B52E", boss));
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
  const run = runEncounter(registration.encounter, observations("10000005"));
  const current = run.tick(10000);
  expect(current.alerts).toEqual([]);
  expect(current.sharedState).toMatchObject({ replication2: { plan: null } });
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});
