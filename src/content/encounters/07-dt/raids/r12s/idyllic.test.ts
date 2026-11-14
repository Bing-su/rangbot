import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { idyllicInputs as inputs, slot } from "$project/tests/helpers/r12s-idyllic";
import { directions8 } from "$src/content/geometry";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

import {
  type IdyllicState,
  initialIdyllic,
  solveIdyllic,
  visionFour,
  visionStacks,
} from "./idyllic-model";
import { collectAbility, collectClone, collectLock } from "./replication-two";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };

it("does not count unanchored Twisted Vision starts as the beginning of the mechanic", () => {
  const run = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, combatInput.cast("B509", boss)),
  ]);
  for (let index = 0; index < 8; index += 1) {
    const current = run.log(11000 + index * 1200, combatInput.cast("BBE2", boss));
    expect(current.alerts).toEqual([]);
    expect(current.sharedState?.idyllic).toMatchObject({ vision: null });
    expect(current.ruleTrace).toContainEqual(
      expect.objectContaining({ reason: "insufficientEvidence" }),
    );
  }
});

it("counts normal visions after observed staging and does not reset on a repeated clone tether", () => {
  const run = runEncounter(registration.encounter, inputs());
  run.tick(10000);
  for (const atMs of [11000, 12200, 13400]) {
    run.log(atMs, combatInput.cast("BBE2", boss));
  }
  const current = run.log(
    14000,
    "Tether 23:40000010:Understudy:10000001:Player:0000:0000:0175:0000:0000:0000",
  );
  expect(current.sharedState?.idyllic).toMatchObject({ vision: 3 });
});

it("recovers the sixth vision from Temporal Curtain without replaying earlier warnings", () => {
  const run = runEncounter(registration.encounter, inputs());
  run.tick(10000);
  expect(run.log(11000, combatInput.action("B51C", boss)).alerts).toEqual([]);
  run.log(11100, combatInput.action("B4F2", boss));
  expect(run.log(12000, combatInput.cast("BBE2", boss)).sharedState?.idyllic).toMatchObject({
    vision: 6,
  });
  run.log(12100, combatInput.action("B51C", boss));
  expect(run.log(13000, combatInput.action("BBE2", boss)).alerts).toMatchObject([
    { messageKey: "idyllicStackCardinals", dueMs: 13000 },
  ]);
});

it("does not use earlier-phase reenactment as Idyllic progress", () => {
  const run = runEncounter(registration.encounter, [combatInput.zone(1, 0, "52F")]);
  run.log(100, combatInput.action("B4EC", boss));
  expect(run.log(1200, combatInput.cast("BBE2", boss)).sharedState?.idyllic).toMatchObject({
    vision: null,
  });
});

it("recovers the final dodge after missing the eighth vision", () => {
  const clone = { id: "40000011", name: "Lindschrat" };
  const run = runEncounter(registration.encounter, inputs());
  run.tick(10000);
  run.log(11000, combatInput.cast("B50F", clone));
  run.log(12000, combatInput.action("B51D", clone));
  expect(run.log(13000, combatInput.action("B51E", clone)).alerts).toEqual([]);
  expect(run.log(14000, combatInput.action("BE5D", boss)).alerts).toMatchObject([
    { messageKey: "idyllicDodgefrontBack", dueMs: 14000 },
  ]);
  expect(run.log(15000, combatInput.action("BE5D", boss)).alerts).toEqual([]);
});

it.each([
  ["Understudy", "Lindschrat"],
  ["모방세포", "인간형 분열체"],
])(
  "distinguishes clone and locked tethers from %s and %s without Replication casts",
  (cloneName, lockName) => {
    const run = runEncounter(registration.encounter, inputs(cloneName, lockName));
    const state = run.tick(10000).sharedState;
    expect(state?.idyllic).toMatchObject({
      collection: { conflicting: false },
    });
    expect(state?.idyllic).toHaveProperty("plan.length", 8);
    expect(run.alerts).toContainEqual(
      expect.objectContaining({
        messageKey: "idyllicCloneTetherDirection",
        dueMs: 3300,
        severity: "info",
        values: { direction: "N" },
      }),
    );
    expect(run.alerts).toContainEqual(
      expect.objectContaining({
        messageKey: "idyllicLockedstack",
        dueMs: 7900,
        durationMs: 8000,
        severity: "alert",
      }),
    );
    expect(run.session.contentFailures).toEqual([]);
  },
);

it("does not classify an unknown tether source as a clone or a locked assignment", () => {
  const run = runEncounter(registration.encounter, inputs("Other", "Other"));
  run.tick(10000);
  expect(run.alerts.some((alert) => alert.messageKey.startsWith("idyllicCloneTether"))).toBe(false);
  expect(run.alerts.some((alert) => alert.messageKey.startsWith("idyllicLocked"))).toBe(false);
  expect(run.session.sharedState?.idyllic).toMatchObject({ plan: null });
});

it("keeps immediate clone and delayed locked-tether advice tied to their own observed roles", () => {
  const lines = [
    "ChangePrimaryPlayer 02:10000001:Player",
    combatInput.cast("B509", boss),
    "271 10F:40000010:0:00:00:100:80:0",
    "271 10F:40000011:0:00:00:100:80:0",
    "Tether 23:40000010:Understudy:10000001:Player:0000:0000:0175:0000:0000:0000",
    "Tether 23:40000011:Lindschrat:10000001:Player:0000:0000:0171:0000:0000:0000",
    "Tether 23:40000011:Lindschrat:10000001:Player:0000:0000:0175:0000:0000:0000",
  ];
  const run = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    ...lines.map((line, index) => combatInput.log(index + 2, index * 10, line)),
  ]);
  run.tick(200);
  expect(run.alerts.filter((alert) => alert.messageKey.startsWith("idyllic"))).toMatchObject([
    { messageKey: "idyllicCloneTetherDirection", dueMs: 40 },
    { messageKey: "idyllicGetLaterClone", dueMs: 150 },
    { messageKey: "idyllicLockedstack", dueMs: 160 },
  ]);
});

it.each([
  ["moves", "271 10F:40000011:0:00:00:120:80:0"],
  ["disappears", "261 105:Remove:40000011"],
])("remembers the locked ability when its actor %s before the warning", (_label, change) => {
  const lines = [
    "ChangePrimaryPlayer 02:10000001:Player",
    combatInput.cast("B509", boss),
    "271 10F:40000011:0:00:00:100:80:0",
    "271 10F:40000012:0:00:00:120:80:0",
    "Tether 23:40000011:Lindschrat:40000001:Lindwurm:0000:0000:0171:0000:0000:0000",
    "Tether 23:40000012:Lindschrat:40000001:Lindwurm:0000:0000:0170:0000:0000:0000",
  ];
  const run = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    ...lines.map((line, index) => combatInput.log(index + 2, index * 10, line)),
  ]);
  run.log(200, "Tether 23:40000011:Lindschrat:10000001:Player:0000:0000:0175:0000:0000:0000");
  run.log(250, change);
  expect(run.tick(299).alerts).toEqual([]);
  expect(run.tick(300).alerts).toMatchObject([
    { messageKey: "idyllicLockedstack", dueMs: 300, durationMs: 8000, severity: "alert" },
  ]);
  expect(run.failures).toEqual([]);
});

it.each([
  ["en", "Tower Positions"],
  ["ko", "탑 자리잡기"],
] as const)(
  "keeps the %s tower reminder after conflicting clone assignments",
  async (language, text) => {
    const run = runEncounter(registration.encounter, inputs());
    run.tick(10000);
    run.log(10100, "Tether 23:40000010:Lindschrat:10000002:Other:0000:0000:0175:0000:0000:0000");
    run.log(11000, combatInput.action("B4F2", boss));
    run.log(12200, combatInput.cast("BBE2", boss));
    for (const atMs of [13400, 14600, 15800, 17000]) {
      run.log(atMs, combatInput.action("B519", { id: "40000010", name: "Lindschrat" }));
    }
    expect(run.session.sharedState).toMatchObject({
      idyllic: { pair: 4, collection: { conflicting: true } },
    });
    expect(run.alerts.filter((alert) => alert.messageKey === "idyllicPair")).toEqual([]);
    expect(run.session.alerts).toMatchObject([
      { messageKey: "idyllicTowers", dueMs: 17000, durationMs: 5000, severity: "info" },
    ]);
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "idyllicTowers").text).toBe(text);
    expect(run.failures).toEqual([]);
  },
);

function completeModel(first = 0): IdyllicState {
  let collection = initialIdyllic().collection;
  for (let index = 0; index < 8; index += 1) {
    const actor = slot(index);
    collection = collectClone(collection, actor);
    collection = collectAbility(collection, {
      sourceId: actor.cloneId,
      direction: actor.direction,
      ability: index % 2 === 0 ? "stack" : "defamation",
    });
    collection = collectLock(collection, {
      sourceId: actor.cloneId,
      direction: actor.direction,
      playerId: actor.playerId,
    });
  }
  return {
    ...initialIdyllic(),
    collection,
    spawned: [{ id: slot(first).cloneId, direction: slot(first).direction }],
  };
}

it.each([0, 1])("keeps a complete immutable clockwise plan for first-spawn parity %i", (first) => {
  const state = completeModel(first);
  const plan = solveIdyllic(state);
  const directions =
    first === 0
      ? ["N", "E", "S", "W", "NE", "SE", "SW", "NW"]
      : ["NE", "SE", "SW", "NW", "N", "E", "S", "W"];
  expect(plan?.map((clone) => clone.direction)).toEqual(directions);
  expect(
    solveIdyllic({
      ...state,
      collection: { ...state.collection, locks: state.collection.locks.slice(0, 7) },
    }),
  ).toBeUndefined();
  expect(
    solveIdyllic({ ...state, collection: { ...state.collection, conflicting: true } }),
  ).toBeUndefined();
  expect(visionStacks({ ...state, plan: plan ?? null }, first === 1)).toEqual(["N", "E", "S", "W"]);
});

it("announces current and next personal assignments for all eight players and four pairs", () => {
  const state = completeModel();
  for (let pair = 0; pair < 4; pair += 1) {
    for (let player = 0; player < 8; player += 1) {
      const current = visionFour({ ...state, pair }, slot(player).playerId);
      const personal = player % 4 === pair;
      expect(current?.personal).toBe(personal);
      expect(current?.first).toBe(
        `${pair % 2 === 0 ? "stack" : "defamation"}${personal ? "Self" : ""}`,
      );
      const expectedNext = `${pair % 2 === 0 ? "defamation" : "stack"}${player % 4 === pair + 1 ? "Self" : ""}`;
      expect(current?.second).toBe(pair === 3 ? "towers" : expectedNext);
    }
  }
  expect(visionFour({ ...state, pair: 4 }, slot(0).playerId)?.first).toBe("towers");
});

it("replays stored staging and locked assignments through all four pairs and clone removal", async () => {
  const scripted = [
    combatInput.action("B4F2", boss),
    combatInput.cast("BBE2", boss),
    combatInput.action("B519", { id: "40000010", name: "Lindschrat" }),
    combatInput.action("B517", { id: "40000011", name: "Lindschrat" }),
    combatInput.action("B519", { id: "40000012", name: "Lindschrat" }),
    combatInput.action("B517", { id: "40000013", name: "Lindschrat" }),
  ];
  const run = runEncounter(registration.encounter, inputs());
  run.tick(10000);
  for (const [index] of directions8.entries()) {
    run.log(10100 + index, `261 105:Remove:${slot(index).cloneId}`);
  }
  for (const [index, line] of scripted.entries()) {
    run.log(11000 + index * 1200, line);
    if (index === 2) {
      run.log(
        11001 + index * 1200,
        combatInput.action("B519", { id: "40000014", name: "Lindschrat" }),
      );
    }
  }
  const { session: current, alerts } = run;
  expect(current.sharedState).toMatchObject({ idyllic: { vision: 4, pair: 4 } });
  expect(current.contentFailures).toEqual([]);
  const pairs = alerts.filter((alert) => alert.messageKey === "idyllicPair");
  expect(pairs.map((alert) => alert.values?.first)).toEqual([
    "stackSelf",
    "defamation",
    "stack",
    "defamation",
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "idyllicTowers" }]);
  const i18n = await content.createI18n("ko", registration.catalogs);
  for (const alert of pairs) {
    expect(content.translate(i18n, alert.messageKey, { values: alert.values }).kind).toBe(
      "translated",
    );
  }
});

it.each(["none", "dn", "em", "caro", "nukemaru"])(
  "renders the selected %s Replication 4 tether plan from protocol observations",
  async (strategy) => {
    const run = runEncounter(registration.encounter, inputs(), "r12s", {
      logLanguage: "unknown",
      options: { "dt-raid-r12s.replication4Strategy": strategy },
    });
    const current = run.tick(10000);
    let messageKey = "idyllicGetQuadrant";
    if (strategy === "none") {
      messageKey = "idyllicGetLaterClone";
    }
    if (strategy === "em") {
      messageKey = "idyllicGetOrder";
    }
    const alert = run.alerts.find((value) => value.messageKey === messageKey);
    expect(alert).toMatchObject({ values: { clone: "N", later: "stack" } });
    expect(alert?.speechKey).toBe(strategy === "none" ? messageKey : "idyllicGetTetherSpeech");
    const i18n = await content.createI18n("ko", registration.catalogs);
    expect(content.translate(i18n, messageKey, { values: alert?.values }).kind).toBe("translated");
    for (const language of ["en", "ko"]) {
      const speech = content.translate(i18n, alert?.speechKey ?? "", {
        language,
        values: alert?.values,
      });
      expect(speech.kind).toBe("translated");
      const display = content.translate(i18n, messageKey, { language, values: alert?.values });
      expect(speech.text === display.text).toBe(strategy === "none");
      expect(speech.text?.length).toBeLessThanOrEqual(display.text?.length ?? 0);
    }
    expect(current.contentFailures).toEqual([]);
  },
);

it.each(["frontBack", "sides"])(
  "remembers %s Temporal Curtain across independent observations",
  async (sides) => {
    const ew = { id: "40000100", name: "Lindschrat" };
    const ns = { id: "40000101", name: "Lindschrat" };
    const snake = { id: "40000102", name: "Lindschrat" };
    const actor = sides === "frontBack" ? ew : ns;
    const lines = [
      combatInput.cast("B50F", ew),
      combatInput.cast("B510", ns),
      combatInput.cast("B511", snake),
      `264 108:${actor.id}:B4D9:00000001:1:90:100:0:0:E0000000`,
      `264 108:${snake.id}:B4D9:00000002:1:90:100:0:0:E0000000`,
      combatInput.action("B51D", actor),
      combatInput.action("B4EC", boss),
      combatInput.cast("BBE2", boss),
    ];
    const run = runEncounter(registration.encounter, inputs());
    run.tick(10000);
    for (const [index, line] of lines.entries()) {
      run.log(11000 + index * 1200, line);
    }
    const { session: current } = run;
    expect(current.alerts).toMatchObject([
      { messageKey: `idyllicPlatform${sides}E`, durationMs: 6000 },
    ]);
    expect(run.alerts.some((alert) => alert.messageKey === `idyllicLater${sides}E`)).toBe(true);
    expect(current.sharedState).toMatchObject({ idyllic: { visionEight: sides } });
    expect(current.contentFailures).toEqual([]);
    const i18n = await content.createI18n("ko", registration.catalogs);
    expect(content.translate(i18n, `idyllicPlatform${sides}E`).kind).toBe("translated");
  },
);
