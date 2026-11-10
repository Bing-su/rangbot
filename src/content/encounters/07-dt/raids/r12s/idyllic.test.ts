import { combatInput } from "$project/tests/helpers/combat-input";
import { idyllicInputs as inputs, slot } from "$project/tests/helpers/r12s-idyllic";
import { directions8 } from "$src/content/geometry";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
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
    ...Array.from({ length: 4 }, () => combatInput.cast("BBE2", boss)),
    combatInput.action("B519", { id: "40000010", name: "Lindschrat" }),
    combatInput.action("B517", { id: "40000011", name: "Lindschrat" }),
    combatInput.action("B519", { id: "40000012", name: "Lindschrat" }),
    combatInput.action("B517", { id: "40000013", name: "Lindschrat" }),
  ];
  const { current, frames } = replay.run(registration.encounter, [
    ...inputs(),
    combatInput.tick(99, 10000),
    ...directions8.map((_, index) =>
      combatInput.log(100 + index, 10100 + index, `261 105:Remove:${slot(index).cloneId}`),
    ),
    ...scripted.flatMap((line, index) => {
      const input = combatInput.log(index * 2 + 110, 11000 + index * 1200, line);
      return index === 4
        ? [
            input,
            combatInput.log(
              index * 2 + 111,
              11001 + index * 1200,
              combatInput.action("B519", { id: "40000014", name: "Lindschrat" }),
            ),
          ]
        : [input];
    }),
  ]);
  expect(current.sharedState).toMatchObject({ idyllic: { vision: 4, pair: 4 } });
  expect(current.contentFailures).toEqual([]);
  const pairs = frames
    .flatMap((frame) => frame.alerts)
    .filter((alert) => alert.messageKey === "idyllicPair");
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
    const { frames, current } = replay.run(
      registration.encounter,
      [...inputs(), combatInput.tick(99, 10000)],
      { logLanguage: "unknown", options: { "dt-raid-r12s.replication4Strategy": strategy } },
    );
    let messageKey = "idyllicGetQuadrant";
    if (strategy === "none") {
      messageKey = "idyllicGetLaterClone";
    }
    if (strategy === "em") {
      messageKey = "idyllicGetOrder";
    }
    const alert = frames
      .flatMap((frame) => frame.alerts)
      .find((value) => value.messageKey === messageKey);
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
      ...Array.from({ length: 7 }, () => combatInput.cast("BBE2", boss)),
    ];
    const { current, frames } = replay.run(registration.encounter, [
      ...inputs(),
      combatInput.tick(99, 10000),
      ...lines.map((line, index) => combatInput.log(index + 100, 11000 + index * 1200, line)),
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: `idyllicPlatform${sides}E`, durationMs: 6000 },
    ]);
    expect(
      frames
        .flatMap((frame) => frame.alerts)
        .some((alert) => alert.messageKey === `idyllicLater${sides}E`),
    ).toBe(true);
    expect(current.sharedState).toMatchObject({ idyllic: { visionEight: sides } });
    expect(current.contentFailures).toEqual([]);
    const i18n = await content.createI18n("ko", registration.catalogs);
    expect(content.translate(i18n, `idyllicPlatform${sides}E`).kind).toBe("translated");
  },
);
