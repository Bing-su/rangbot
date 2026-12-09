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
    expect(run.session.alertChanges).toEqual([]);
    expect(run.session.alerts).toEqual([]);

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
    const messageKey = kind === "positions" ? "meteorAvoidEarth" : "meteorAvoidEarthPending";
    const dueMs = kind === "timeout" ? 1100 : 200;
    const expected =
      kind === "stale"
        ? []
        : [
            {
              messageKey,
              speechKey: messageKey,
              dueMs,
              durationMs: kind === "positions" ? 1500 : 1600 - dueMs,
              ...(kind === "positions" && { values: { direction: "southIn" } }),
            },
          ];
    expect(firstResult.alerts).toEqual([]);
    expect(firstResult.alertChanges).toMatchObject(
      expected.map((alert) => ({ kind: "upsert", operation: "emitted", alert })),
    );
    expect(run.failures).toEqual([]);
  },
);

it.each([
  { language: "en", text: "South + In (Avoid Earth Tower)" },
  { language: "ko", text: "남쪽 + 안쪽 (땅 탑 피하기)" },
])(
  "displays and speaks one localized Stone III call after a fresh sample in $language",
  async ({ language, text }) => {
    const run = runEncounter(registration.encounter, [
      ...prefix,
      combatInput.log(3, 0, pattern),
      combatInput.log(4, 100, combatInput.cast("B4F7", boss)),
    ]);
    const request = run.request();
    expect(run.reply(300, request, playerPosition(0)).alertChanges).toEqual([]);
    run.reply(500, request, playerPosition(500));
    const expected = {
      messageKey: "meteorAvoidEarth",
      speechKey: "meteorAvoidEarth",
      dueMs: 500,
      durationMs: 1500,
      values: { direction: "southIn" },
    };
    expect(run.changes).toMatchObject([{ kind: "upsert", operation: "emitted", alert: expected }]);
    expect(run.alerts).toEqual([]);
    const change = run.changes[0];
    expect(change?.kind).toBe("upsert");
    const alert = change?.kind === "upsert" ? change.alert : undefined;
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(
      content.translate(i18n, alert?.messageKey ?? "", {
        values: alert?.values,
      }),
    ).toMatchObject({ kind: "translated", text });
    expect(run.reply(600, request, playerPosition(600)).alertChanges).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it("ignores a Stone III position reply received after the cast expires", () => {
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

it("cancels pending Stone III guidance on wipe", () => {
  const run = runEncounter(registration.encounter, [
    ...prefix,
    combatInput.log(3, 0, pattern),
    combatInput.log(4, 100, combatInput.cast("B4F7", boss)),
  ]);
  const request = run.request();
  expect(run.session.alertChanges).toEqual([]);
  expect(run.log(200, "Director 21:80034E6C:4000000F:52F:00:00:00").alertChanges).toEqual([]);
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
    expect(run.session.alertChanges).toEqual([]);
    const current = run.reply(110, request, { kind: "unavailable" });
    const speechKey = count === 2 ? "meteorCleanseTwoAvoidPendingSpeech" : key;
    const alert = { messageKey: key, speechKey, dueMs: 110, durationMs: 2990 };
    expect(current.alertChanges).toMatchObject([{ kind: "upsert", alert }]);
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
])("translates fallback Doom $count guidance in $language", async ({ language, count, text }) => {
  const i18n = await content.createI18n(language, registration.catalogs);
  expect(
    content.translate(i18n, `meteorCleanse${count}AvoidPending`, {
      values: { target1: "Target1", target2: "Target2" },
    }),
  ).toMatchObject({ kind: "translated", text });
});

it.each([
  { language: "en", count: "One", text: "Cleanse Target1 + South + In" },
  { language: "en", count: "Two", text: "Cleanse Target1/Target2 + South + In" },
  { language: "en", count: "Many", text: "Cleanse Doom(s) + South + In" },
  { language: "ko", count: "One", text: "Target1 에스나 + 남쪽 + 안쪽" },
  { language: "ko", count: "Two", text: "Target1/Target2 에스나 + 남쪽 + 안쪽" },
  { language: "ko", count: "Many", text: "죽음의 선고 에스나 + 남쪽 + 안쪽" },
])(
  "translates directional Doom $count guidance in $language",
  async ({ language, count, text }) => {
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(
      content.translate(i18n, `meteorCleanse${count}Avoid`, {
        values: { target1: "Target1", target2: "Target2", direction: "southIn" },
      }),
    ).toMatchObject({ kind: "translated", text });
  },
);

function recordTwoDoomTargets(run: ReturnType<typeof runEncounter>, pyretic: boolean) {
  run.log(
    0,
    "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
  );
  run.log(0, pattern);
  if (pyretic) {
    run.log(0, combatInput.gain("12A0", boss, player));
  }
  run.log(0, combatInput.gain("D24", boss, { id: "10000002", name: "Alpha" }));
  run.log(0, combatInput.gain("D24", boss, { id: "10000003", name: "Beta" }));
}

it.each([
  [
    "en",
    "positions",
    "Cleanse Alpha/Beta + South + In",
    "Cleanse Alpha Beta + South + In",
    500,
    3000,
  ],
  [
    "en",
    "unavailable",
    "Cleanse Alpha/Beta + Avoid Earth Tower",
    "Cleanse Alpha Beta + Avoid Earth Tower",
    500,
    2600,
  ],
  ["en", "pyretic", "Cleanse Alpha/Beta", "Cleanse Alpha Beta", 100, 3000],
  [
    "ko",
    "positions",
    "Alpha/Beta 에스나 + 남쪽 + 안쪽",
    "Alpha Beta 에스나 + 남쪽 + 안쪽",
    500,
    3000,
  ],
  [
    "ko",
    "unavailable",
    "Alpha/Beta 에스나 + 땅 탑 피하기",
    "Alpha Beta 에스나 + 땅 탑 피하기",
    500,
    2600,
  ],
  ["ko", "pyretic", "Alpha/Beta 에스나", "Alpha Beta 에스나", 100, 3000],
] as const)(
  "renders two Doom targets separately for display and speech in %s with %s",
  async (language, branch, display, speech, dueMs, durationMs) => {
    const run = runEncounter(registration.encounter, prefix);
    recordTwoDoomTargets(run, branch === "pyretic");
    const pending = run.tick(100);
    if (branch !== "pyretic") {
      const outcome =
        branch === "positions" ? playerPosition(500) : { kind: "unavailable" as const };
      run.reply(500, run.request(pending), outcome);
    }
    const change = run.changes[0];
    if (change?.kind !== "upsert" || change.alert.speechKey === undefined) {
      throw new Error("Expected a display and speech callout for the two Doom targets");
    }
    const { messageKey: displayKey, speechKey, values } = change.alert;
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(pending.positionRequests).toHaveLength(branch === "pyretic" ? 0 : 1);
    expect(run.changes).toHaveLength(1);
    expect(change.alert).toMatchObject({ dueMs, durationMs });
    expect(content.translate(i18n, displayKey, { values })).toMatchObject({
      kind: "translated",
      text: display,
    });
    expect(content.translate(i18n, speechKey, { values })).toMatchObject({
      kind: "translated",
      text: speech,
    });
    expect(run.alerts.map(({ messageKey }) => messageKey)).toEqual(
      branch === "pyretic" ? ["global.stopMoving"] : [],
    );
    expect(run.failures).toEqual([]);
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
    expect(run.session.alertChanges).toEqual([]);
    expect(run.session.alerts).toEqual([]);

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
    const result =
      kind === "stale" ? run.reply(due + 200, request, playerPosition(due + 200)) : firstResult;
    const directional = kind === "positions" || kind === "stale";
    const guidance = mechanic === "doom" ? "meteorCleanseOneAvoid" : "meteorAvoidEarth";
    const messageKey = directional ? guidance : `${guidance}Pending`;
    const wait = { timeout: 1000, stale: 200, positions: 100, unavailable: 100 }[kind];
    const alert = {
      messageKey,
      speechKey: messageKey,
      dueMs: due + wait,
      durationMs: directional ? 3000 : 3000 - wait,
      ...(directional && { values: { direction: "southIn" } }),
    };
    const expectedChange = { kind: "upsert", operation: "emitted", alert };
    expect(firstResult.alerts).toEqual([]);
    expect(firstResult.alertChanges).toMatchObject(kind === "stale" ? [] : [expectedChange]);
    expect(result.alertChanges).toMatchObject([{ kind: "upsert", operation: "emitted", alert }]);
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
