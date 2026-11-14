import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

import { addChainLink, blobTowerPattern, coilExit, inLineOrder, initialFlesh } from "./flesh-model";

vi.setConfig({ testTimeout: 5000 });

it("classifies order effects without exposing dictionary membership rules", () => {
  expect(["BBC", "BBD", "BBE", "D7B"].map(inLineOrder)).toEqual([1, 2, 3, 4]);
  for (const effect of ["1290", "1292", "unknown", "constructor", "__proto__"]) {
    expect(inLineOrder(effect)).toBeUndefined();
  }
});
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const player = { id: "10000001", name: "Player" };
const beginning = [
  combatInput.zone(1, 0, "52F"),
  combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
];
const effects = ["BBC", "BBD", "BBE", "D7B"];
const gain = (effectId: string, seconds = 10) =>
  combatInput.gain(effectId, boss, player, "00", seconds);
const action = (abilityId: string) => combatInput.action(abilityId, boss);
const soak = (abilityId: string, targetId = player.id) => {
  const fields = action(abilityId).split("|");
  fields[6] = targetId;
  fields[7] = "Player";
  return fields.join("|");
};

it.each([
  [120, 120, ["SE", "NW", "SW", "NE"]],
  [120, 80, ["NE", "SW", "NW", "SE"]],
  [80, 80, ["NW", "SE", "NE", "SW"]],
  [80, 120, ["SW", "NE", "SE", "NW"]],
] as const)("uses the entire observed quadrant plan for (%s, %s)", (x, y, expected) => {
  expect(blobTowerPattern({ x, y })).toEqual(expected);
  expect(blobTowerPattern({ x: 100, y: 100 })).toBeUndefined();
});

it("rotates coil exits in reverse and does not count a duplicate chain as another round", () => {
  expect(coilExit(initialFlesh())).toBeUndefined();
  expect(coilExit({ ...initialFlesh(), coilStart: "E", splits: 1 })).toBe("N");
  expect(coilExit({ ...initialFlesh(), coilStart: "E", splits: 1 }, true)).toBe("S");
  const state = addChainLink(initialFlesh(), "10000001", "10000002");
  expect(addChainLink(state, "10000002", "10000001")).toBe(state);
});

it.each(["alpha", "beta"] as const)(
  "combines the late %s bond with each personal order and localized speech",
  async (bond) => {
    const i18n = await content.createI18n("ko", registration.catalogs);
    for (const [index, effect] of effects.entries()) {
      const { session: current } = runEncounter(registration.encounter, [
        ...beginning,
        combatInput.log(3, 1, gain(effect)),
        combatInput.log(4, 200, gain(bond === "alpha" ? "1290" : "1292")),
        combatInput.tick(5, 501),
      ]);
      const messageKey = `fleshOrder${bond}${index + 1}`;
      expect(current.alerts).toMatchObject([
        { messageKey, speechKey: `${messageKey}Speech`, severity: "info", durationMs: 10000 },
      ]);
      expect(content.translate(i18n, `${messageKey}Speech`)).toMatchObject({ kind: "translated" });
      expect(current.contentFailures).toEqual([]);
    }
  },
);

it("keeps the first alpha receipt scheduled while later receipts update the bond", () => {
  const { frames, session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 1, gain("1290", 35)),
    combatInput.log(4, 200, gain("1290", 40.01)),
    combatInput.log(5, 300, gain("1292")),
    combatInput.tick(6, 26001),
    combatInput.tick(7, 40000),
  ]);
  expect(frames[4]?.sharedState).toMatchObject({ flesh: { bond: "beta" } });
  expect(frames[5]?.alerts).toMatchObject([{ messageKey: "fleshAlphaInitial3", dueMs: 26001 }]);
  expect(current.alerts).toEqual([]);
  expect(current.contentFailures).toEqual([]);
});

it("keeps the earlier alpha receipt ahead of an order reminder with the same deadline", () => {
  const { session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 1, gain("1290", 35)),
    combatInput.log(4, 25501, gain("BBC")),
    combatInput.tick(5, 26001),
  ]);
  expect(current.alerts.map((alert) => [alert.messageKey, alert.dueMs])).toEqual([
    ["fleshAlphaInitial3", 26001],
    ["fleshOrderalpha1", 26001],
  ]);
  expect(current.contentFailures).toEqual([]);
});

it.each([
  [35, 26001, 3],
  [37, 26001, 3],
  [37.01, 31001, 3],
  [40, 31001, 3],
  [40.01, 31001, 4],
] as const)(
  "preserves independent duration thresholds for %s-second alpha",
  (duration, dueMs, order) => {
    const { frames, session: current } = runEncounter(registration.encounter, [
      ...beginning,
      combatInput.log(3, 1, gain("1290", duration)),
      combatInput.tick(4, dueMs - 1),
      combatInput.tick(5, dueMs),
    ]);
    expect(frames[3]?.alerts).toEqual([]);
    expect(current.alerts).toMatchObject([{ messageKey: `fleshAlphaInitial${order}`, dueMs }]);
  },
);

it.each([
  ["en", "alpha", "N"],
  ["en", "beta", "S"],
  ["ko", "alpha", "북"],
  ["ko", "beta", "남"],
] as const)(
  "renders %s %s chain orders with the observed %s coil exit",
  async (language, bond, exit) => {
    const i18n = await content.createI18n(language, registration.catalogs);
    for (const [index, effect] of effects.entries()) {
      const { session: current } = runEncounter(registration.encounter, [
        ...beginning,
        combatInput.log(3, 1, gain(effect)),
        combatInput.log(4, 2, gain(bond === "alpha" ? "1290" : "1292")),
        combatInput.log(5, 100, "263 107:40000001:B4B6:120:120:0:0"),
        combatInput.log(6, 200, combatInput.cast("B4B8", boss)),
        combatInput.log(7, 300, action("B4BC")),
        combatInput.log(8, 400, gain(bond === "alpha" ? "1291" : "1293")),
      ]);
      const alert = current.alerts[0];
      expect(alert?.messageKey).toBe(
        `fleshChains${bond}${index + 1}${bond === "alpha" && index < 2 ? "Direction" : ""}`,
      );
      expect(alert?.values?.exit).toBe(bond === "alpha" ? "N" : "S");
      const translated = content.translate(i18n, alert?.messageKey ?? "missing", {
        values: alert?.values,
      });
      if (translated.kind !== "translated") {
        throw new Error("Expected a translated chain reminder");
      }
      expect(translated.text).toContain(`(${exit})`);
      expect(current.contentFailures).toEqual([]);
    }
  },
);

it("collects all order packets before the shared delayed task resolves", () => {
  const { session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 1, combatInput.gain("BBC", boss, { id: "10000002", name: "Other" })),
    combatInput.log(4, 200, gain("D7B")),
    combatInput.tick(5, 501),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "fleshOrder", values: { num: 4 } }]);
});

it.each([
  ["BBC", 3],
  ["BBD", 4],
  ["BBE", 1],
  ["D7B", 2],
] as const)("follows beta %s with observed chain tower %i", (effect, count) => {
  const links = Array.from({ length: count }, (_, index) =>
    combatInput.log(
      index + 5,
      1000 + index * 1000,
      `Tether 23:1000001${index}:One:1000002${index}:Two:0000:0000:016E:0000:0000:0000`,
    ),
  );
  const { session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 0, gain(effect)),
    combatInput.log(4, 1, gain("1292")),
    ...links,
    combatInput.log(count + 5, 5000, action("B4B4")),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "fleshChainTower", values: { num: count } }]);
  expect(current.contentFailures).toEqual([]);
});

it.each([
  [4, "fleshMiddle"],
  [5, "fleshOut"],
] as const)("updates a beta tower exit after %i Skinsplitters", (splits, key) => {
  const { session: current } = runEncounter(registration.encounter, [
    ...beginning,
    combatInput.log(3, 0, gain("1292")),
    ...Array.from({ length: splits }, (_, index) =>
      combatInput.log(index + 4, 100 + index * 1200, action("B4BC")),
    ),
    combatInput.log(splits + 4, 7000, soak("B4B3")),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: key, severity: "info" }]);
  expect(current.contentFailures).toEqual([]);
});

it.each(effects)(
  "sends alpha %s back to the middle only after its own matching tower",
  (effect) => {
    const order = effects.indexOf(effect) + 1;
    const inputs = [
      ...beginning,
      combatInput.log(3, 0, gain(effect)),
      combatInput.log(4, 1, gain("1290")),
      ...Array.from({ length: order }, (_, index) =>
        combatInput.log(index + 5, 100 + index * 1200, action("B4BC")),
      ),
    ];
    const other = runEncounter(registration.encounter, [
      ...inputs,
      combatInput.tick(order + 5, 5500),
      combatInput.log(order + 6, 6000, soak("B4B7", "10000002")),
    ]).session;
    const self = runEncounter(registration.encounter, [
      ...inputs,
      combatInput.tick(order + 5, 5500),
      combatInput.log(order + 6, 6000, soak("B4B7")),
    ]).session;
    expect(other.alerts).toEqual([]);
    expect(self.alerts).toMatchObject([{ messageKey: "fleshMiddle", severity: "info" }]);
    expect(self.contentFailures).toEqual([]);
  },
);
