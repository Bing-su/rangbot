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
const playerPosition = (sampledAtMs: number) => ({
  kind: "positions" as const,
  positions: [{ actorId: player.id, sampledAtMs, x: 110, y: 100 }],
});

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
    const early = run.session.alertChanges[0];
    expect(early).toMatchObject({
      kind: "upsert",
      alert: {
        messageKey: "meteorAvoidEarthPending",
        speechKey: "meteorAvoidEarthPending",
        dueMs: 100,
        durationMs: 1500,
      },
    });

    const firstResult =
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
    expect(firstResult.alerts).toMatchObject(
      kind === "positions"
        ? [
            {
              messageKey: "meteorDirection.southIn",
              speechKey: "meteorDirection.southIn",
              display: false,
              dueMs: 200,
              durationMs: 1400,
            },
          ]
        : [],
    );
    expect(firstResult.alertChanges).toMatchObject(
      kind === "positions"
        ? [
            {
              id: early?.id,
              kind: "upsert",
              alert: {
                messageKey: "meteorAvoidEarth",
                speechKey: undefined,
                dueMs: 200,
                durationMs: 1400,
                values: { direction: "southIn" },
              },
            },
          ]
        : [],
    );
    expect(run.failures).toEqual([]);
  },
);

it.each([
  { language: "en", early: "Avoid Earth Tower", refined: "South + In (Avoid Earth Tower)" },
  { language: "ko", early: "땅 탑 피하기", refined: "남쪽 + 안쪽 (땅 탑 피하기)" },
])(
  "refines Stone III and speaks only its new direction after a stale sample in $language",
  async ({ language, early, refined }) => {
    const run = runEncounter(registration.encounter, [
      ...prefix,
      combatInput.log(3, 0, pattern),
      combatInput.log(4, 100, combatInput.cast("B4F7", boss)),
    ]);
    const request = run.request();
    expect(run.reply(300, request, playerPosition(0)).alertChanges).toEqual([]);
    run.reply(500, request, playerPosition(500));
    const updates = run.changes.flatMap((change) => (change.kind === "upsert" ? [change] : []));
    expect(updates).toHaveLength(2);
    expect(updates[1]).toMatchObject({
      id: updates[0]?.id,
      alert: { dueMs: 500, durationMs: 1100, speechKey: undefined, sound: undefined },
    });
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(
      updates.map(({ alert }) =>
        content.translate(i18n, alert.messageKey, { values: alert.values }),
      ),
    ).toMatchObject([
      { kind: "translated", text: early },
      { kind: "translated", text: refined },
    ]);
    expect(run.reply(600, request, playerPosition(600)).alertChanges).toEqual([]);
    expect(run.alerts).toMatchObject([
      {
        messageKey: "meteorDirection.southIn",
        speechKey: "meteorDirection.southIn",
        display: false,
        dueMs: 500,
        durationMs: 1100,
      },
    ]);
    expect(content.translate(i18n, "meteorDirection.southIn")).toMatchObject({
      kind: "translated",
      text: language === "en" ? "South + In" : "남쪽 + 안쪽",
    });
    expect(run.failures).toEqual([]);
  },
);

it("does not extend a short Stone III cast when its position reply arrives late", () => {
  const run = runEncounter(registration.encounter, [
    ...prefix,
    combatInput.log(3, 0, pattern),
    combatInput.log(
      4,
      100,
      "StartsCasting 14:40000001:Lindwurm:B4F7:Action:E0000000::0.50:0:0:0:0",
    ),
  ]);
  const request = run.request();
  expect(request).toMatchObject({ expiresAtMs: 600, timeoutMs: 500 });
  const current = run.reply(700, request, {
    kind: "positions",
    positions: [{ actorId: player.id, sampledAtMs: 700, x: 110, y: 100 }],
  });
  expect(current.alertChanges).toEqual([]);
  expect(current.alerts).toEqual([]);
  expect(current.logRuleTasks).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("retracts Stone III and ignores its pending refinement after a wipe", () => {
  const run = runEncounter(registration.encounter, [
    ...prefix,
    combatInput.log(3, 0, pattern),
    combatInput.log(4, 100, combatInput.cast("B4F7", boss)),
  ]);
  const request = run.request();
  const id = run.session.alertChanges[0]?.id;
  expect(run.log(200, "Director 21:80034E6C:4000000F:52F:00:00:00").alertChanges).toEqual([
    { id, kind: "retract" },
  ]);
  expect(run.reply(300, request, playerPosition(300)).alertChanges).toEqual([]);
  expect(run.session.alerts).toEqual([]);
  expect(run.session.logRuleTasks).toEqual([]);
});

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

    const key = `meteorCleanse${["", "One", "Two", "Many"][count]}AvoidPending`;
    const early = run.session.alertChanges[0];
    expect(early).toMatchObject({
      kind: "upsert",
      alert: { messageKey: key, dueMs: 100, durationMs: 3000 },
    });
    const current = run.reply(110, request, { kind: "unavailable" });
    expect(current.alertChanges).toEqual([]);
    expect(current.alerts).toEqual([]);
    expect(current.contentFailures).toEqual([]);
    const i18n = await content.createI18n("ko", registration.catalogs);
    expect(
      content.translate(i18n, key, { values: { target1: "Target1", target2: "Target2" } }).kind,
    ).toBe("translated");
  },
);

it.each([
  { language: "en", count: "One", text: "Cleanse Target1 + Avoid Earth Tower" },
  { language: "en", count: "Two", text: "Cleanse Target1/Target2 + Avoid Earth Tower" },
  { language: "en", count: "Many", text: "Cleanse Doom(s) + Avoid Earth Tower" },
  { language: "ko", count: "One", text: "Target1 에스나 + 땅 탑 피하기" },
  { language: "ko", count: "Two", text: "Target1/Target2 에스나 + 땅 탑 피하기" },
  { language: "ko", count: "Many", text: "죽음의 선고 에스나 + 땅 탑 피하기" },
])("translates early Doom $count guidance in $language", async ({ language, count, text }) => {
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(
    content.translate(i18n, `meteorCleanse${count}AvoidPending`, {
      values: { target1: "Target1", target2: "Target2" },
    }),
  ).toMatchObject({ kind: "translated", text });
});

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
    const early = run.session.alertChanges[0];
    expect(early).toMatchObject({
      kind: "upsert",
      alert: {
        messageKey:
          mechanic === "doom" ? "meteorCleanseOneAvoidPending" : "meteorAvoidEarthPending",
        dueMs: due,
        durationMs: 3000,
      },
    });

    const firstResult =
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
    expect(firstResult.alerts).toMatchObject(
      kind === "positions"
        ? [
            {
              messageKey: "meteorDirection.southIn",
              display: false,
              speechKey: "meteorDirection.southIn",
              dueMs: due + 100,
              durationMs: 2900,
            },
          ]
        : [],
    );
    expect(firstResult.alertChanges).toMatchObject(
      kind === "positions"
        ? [
            {
              id: early?.id,
              kind: "upsert",
              alert: {
                messageKey: mechanic === "doom" ? "meteorCleanseOneAvoid" : "meteorAvoidEarth",
                values: { direction: "southIn" },
                speechKey: undefined,
                dueMs: due + 100,
                durationMs: 2900,
              },
            },
          ]
        : [],
    );
    const recovered =
      kind === "stale" ? run.reply(due + 200, request, playerPosition(due + 200)) : undefined;
    expect(recovered?.alertChanges ?? []).toMatchObject(
      kind === "stale"
        ? [
            {
              id: early?.id,
              kind: "upsert",
              alert: {
                messageKey: mechanic === "doom" ? "meteorCleanseOneAvoid" : "meteorAvoidEarth",
                dueMs: due + 200,
                durationMs: 2800,
                speechKey: undefined,
              },
            },
          ]
        : [],
    );
    expect(run.failures).toEqual([]);
  }
});

it("announces Doom cleansing without requesting movement evidence during Pyretic", () => {
  const run = runEncounter(registration.encounter, prefix);
  run.log(
    0,
    "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
  );
  run.log(0, combatInput.gain("12A0", boss, player));
  run.log(0, combatInput.gain("D24", boss, { id: "10000002", name: "Other" }));
  const current = run.tick(100);
  expect(current.positionRequests).toEqual([]);
  expect(current.alertChanges).toMatchObject([
    {
      kind: "upsert",
      alert: {
        messageKey: "meteorCleanseOne",
        speechKey: "meteorCleanseOne",
        values: { target1: "Other" },
        dueMs: 100,
        durationMs: 3000,
      },
    },
  ]);
  expect(run.failures).toEqual([]);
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
  run.log(0, combatInput.cast("B509", boss));
  run.log(2400, combatInput.action("BE95", boss));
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
  expect(run.alerts.filter((alert) => alert.messageKey.endsWith("TowerLater"))).toMatchObject(
    expected === undefined
      ? []
      : [{ messageKey: expected, dueMs: self ? 3000 : 3100, durationMs: 3000, severity: "info" }],
  );
  expect(current.contentFailures).toEqual([]);
});

it("announces a personal light hit immediately during another player's collection window", () => {
  const run = runEncounter(registration.encounter, prefix);
  run.log(0, combatInput.action("B4F2", boss));
  run.log(3000, combatInput.gain("1044", boss, { id: "10000002", name: "Other" }));
  expect(run.log(3050, combatInput.gain("1044", boss, player)).alerts).toMatchObject([
    { messageKey: "idyllicFireEarthTowerLater", dueMs: 3050, durationMs: 3000, severity: "info" },
  ]);
  expect(run.tick(3200).alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each(["none", "dn", "zenith", "nukemaru"])(
  "uses %s Portent guidance only at the configured deadline",
  async (strategy) => {
    const { frames, session: current } = runEncounter(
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
      const { session: current } = runEncounter(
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
