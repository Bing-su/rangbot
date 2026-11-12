import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

import { avoidEarthDirection, initialMeteor, observeMeteor } from "./meteor-model";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const player = { id: "10000001", name: "Player" };
const prefix = [
  combatInput.zone(1, 0, "52F"),
  combatInput.log(2, 0, `ChangePrimaryPlayer 02:${player.id}:${player.name}`),
];
const pattern = "261 105:Add:40000010:BNpcID:1EBF27:PosX:82";

it.each(["earth", "wind", "dark", "fire"] as const)(
  "derives %s tower columns and rejects conflicting evidence",
  (element) => {
    const first = observeMeteor(initialMeteor(), element, 82);
    expect(first.pattern).not.toBeNull();
    expect(observeMeteor(first, element, 82)).toEqual(first);
    expect(observeMeteor(first, element, 90)).toMatchObject({
      pattern: null,
      conflictingPattern: true,
    });
    for (const x of [81, 83, 89, 91, 100, 109, 111, 117, 119]) {
      expect(observeMeteor(initialMeteor(), element, x).pattern).toBeNull();
    }
  },
);

it.each([
  ["earth", 90, "in"],
  ["earth", 110, "southIn"],
  ["wind", 90, "southIn"],
  ["wind", 110, "in"],
] as const)(
  "uses pattern %s and platform x=%s or a general south reminder",
  (element, x, expected) => {
    const state = observeMeteor(initialMeteor(), element, 82);
    expect(avoidEarthDirection(state.pattern, x)).toBe(expected);
    expect(avoidEarthDirection(state.pattern, undefined)).toBe("south");
    expect(avoidEarthDirection(null, 90)).toBe("south");
  },
);

it.each(["positions", "unavailable", "timeout", "stale"] as const)(
  "resumes Stone III with %s position evidence",
  (kind) => {
    const run = runEncounter(registration.encounter, [
      ...prefix,
      combatInput.log(3, 0, pattern),
      combatInput.log(4, 100, combatInput.cast("B4F7", boss)),
    ]);
    const request = run.request();

    const current =
      kind === "timeout"
        ? run.tick(1100)
        : run.reply(
            200,
            request,
            kind === "unavailable"
              ? { kind }
              : {
                  kind: "positions",
                  positions: [
                    {
                      actorId: player.id,
                      sampledAtMs: kind === "stale" ? 0 : 200,
                      x: 110,
                      y: 100,
                    },
                  ],
                },
          );
    expect(current.alerts).toMatchObject([
      {
        messageKey: "meteorAvoidEarth",
        durationMs: 1500,
        values: { direction: kind === "positions" ? "southIn" : "south" },
      },
    ]);
    expect(current.contentFailures).toEqual([]);
  },
);

it.each([1, 2, 3])(
  "collects %i distinct Doom targets without counting duplicates",
  async (count) => {
    const targets = Array.from({ length: count }, (_, index) => ({
      id: `1000000${index + 2}`,
      name: `Target${index + 1}`,
    }));
    const run = runEncounter(registration.encounter, [
      ...prefix,
      combatInput.log(
        3,
        0,
        `PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6`,
      ),
      combatInput.log(4, 0, pattern),
      ...[...targets, targets[0]].flatMap((target, index) =>
        target === undefined
          ? []
          : [combatInput.log(index + 5, index, combatInput.gain("D24", boss, target))],
      ),
      combatInput.tick(count + 6, 100),
    ]);
    const request = run.request();

    const current = run.reply(110, request, { kind: "unavailable" });
    const key = `meteorCleanse${["", "One", "Two", "Many"][count]}Avoid`;
    expect(current.alerts).toMatchObject([{ messageKey: key, values: { direction: "south" } }]);
    expect(current.contentFailures).toEqual([]);
    const i18n = await content.createI18n("ko", registration.catalogs);
    expect(content.translate(i18n, key, { values: current.alerts[0]?.values }).kind).toBe(
      "translated",
    );
  },
);

it.each(["doom", "missing"])("uses the shared query contract for %s Doom handling", (mechanic) => {
  for (const kind of ["positions", "unavailable", "timeout", "stale"] as const) {
    const due = mechanic === "doom" ? 100 : 500;
    const trigger =
      mechanic === "doom"
        ? combatInput.gain("D24", boss, { id: "10000002", name: "Other" })
        : combatInput.action("B4F6", boss);
    const run = runEncounter(registration.encounter, [
      ...prefix,
      combatInput.log(
        3,
        0,
        "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
      ),
      combatInput.log(4, 0, pattern),
      combatInput.log(5, 0, trigger),
      combatInput.tick(6, due),
    ]);
    const request = run.request();

    const current =
      kind === "timeout"
        ? run.tick(due + 1000)
        : run.reply(
            due + 100,
            request,
            kind === "unavailable"
              ? { kind }
              : {
                  kind: "positions",
                  positions: [
                    {
                      actorId: player.id,
                      sampledAtMs: kind === "stale" ? 0 : due + 100,
                      x: 110,
                      y: 100,
                    },
                  ],
                },
          );
    expect(current.alerts).toMatchObject([
      {
        messageKey: mechanic === "doom" ? "meteorCleanseOneAvoid" : "meteorAvoidEarth",
        values: { direction: kind === "positions" ? "southIn" : "south" },
      },
    ]);
    expect(current.contentFailures).toEqual([]);
  }
});

it.each([
  { self: true, roster: false, distinct: true, expected: "idyllicFireEarthTowerLater" },
  { self: false, roster: true, distinct: true, expected: "idyllicHolyTowerLater" },
  { self: false, roster: false, distinct: true, expected: undefined },
  { self: false, roster: true, distinct: false, expected: undefined },
])("derives tower eligibility from closed evidence %j", ({ self, roster, distinct, expected }) => {
  const party = Array.from({ length: 8 }, (_, index) =>
    (0x10000001 + index).toString(16).toUpperCase(),
  );
  const hits = self ? [player.id] : party.slice(1, 5);
  const run = runEncounter(registration.encounter, prefix);
  if (roster) {
    run.log(0, `PartyList 0B:8:${party.join(":")}`);
  }
  for (const atMs of [0, 1200, 2400]) {
    run.log(atMs, combatInput.cast("BBE2", boss));
  }
  for (const [index, id] of hits.entries()) {
    run.log(
      3000 + index,
      combatInput.gain("1044", boss, {
        id: distinct ? id : "10000002",
        name: "Other",
      }),
    );
  }
  const current = run.tick(3100);
  expect(current.alerts.map((alert) => alert.messageKey)).toEqual(
    expected === undefined ? [] : [expected],
  );
  expect(current.contentFailures).toEqual([]);
});

it.each(["none", "dn", "zenith", "nukemaru"])(
  "uses %s Portent guidance only at the configured deadline",
  async (strategy) => {
    const { frames, current } = runEncounter(
      registration.encounter,
      [
        ...prefix,
        combatInput.log(3, 0, combatInput.gain("129E", boss, player, "00", 10)),
        combatInput.tick(4, 4699),
        combatInput.tick(5, 4700),
      ],
      "r12s",
      { logLanguage: "unknown", options: { "dt-raid-r12s.portentStrategy": strategy } },
    );
    expect(frames.slice(0, -1).flatMap((frame) => frame.alerts)).toEqual([]);
    expect(current.alerts).toMatchObject([{ messageKey: `portentWind${strategy}`, dueMs: 4700 }]);
    const i18n = await content.createI18n("ko", registration.catalogs);
    expect(content.translate(i18n, `portentWind${strategy}`).kind).toBe("translated");
    expect(current.contentFailures).toEqual([]);
  },
);

it.each(["none", "dn", "zenith", "nukemaru"])(
  "localizes every %s Portent assignment without mixing self and bait instructions",
  async (strategy) => {
    const i18n = await content.createI18n("ko", registration.catalogs);
    for (const element of ["Dark", "Fire", "Earth"]) {
      const self = element === "Dark";
      const inputs = [...prefix];
      if (!self) {
        inputs.push(combatInput.log(3, 0, combatInput.gain("1044", boss, player)));
      }
      if (element === "Fire") {
        inputs.push(combatInput.log(4, 1, combatInput.gain("12A0", boss, player)));
      }
      const { current } = runEncounter(
        registration.encounter,
        [
          ...inputs,
          combatInput.log(
            inputs.length + 1,
            2,
            combatInput.gain(
              "129F",
              boss,
              self ? player : { id: "10000002", name: "Other" },
              "00",
              10,
            ),
          ),
          combatInput.tick(inputs.length + 2, 4702),
        ],
        "r12s",
        { logLanguage: "unknown", options: { "dt-raid-r12s.portentStrategy": strategy } },
      );
      expect(current.alerts).toMatchObject([{ messageKey: `portent${element}${strategy}` }]);
      expect(content.translate(i18n, `portent${element}${strategy}`).kind).toBe("translated");
      expect(current.contentFailures).toEqual([]);
    }
  },
);
