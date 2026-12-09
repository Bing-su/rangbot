import { execFileSync } from "node:child_process";

import { cactbotRuntime } from "$project/tests/helpers/cactbot-runtime";
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { afterEach, beforeAll, expect, it, vi } from "vite-plus/test";

const source = process.env["CACTBOT_SOURCE"];
vi.setConfig({ testTimeout: 10000 });
beforeAll(() => {
  if (source === undefined) {
    return;
  }
  const revision = execFileSync("git", ["-C", source, "rev-parse", "HEAD"], {
    encoding: "utf8",
  }).trim();
  if (revision !== "e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b") {
    throw new Error(`Unattributed cactbot revision: ${revision}`);
  }
  execFileSync("git", ["-C", source, "diff", "--quiet", "HEAD", "--", "resources", "types", "ui"]);
});

async function prepareEncounter(
  language: "en" | "ko",
  combatants: unknown[],
  encounter: { id: string; file: string; zoneId: number; job: string; combatantDelayMs?: number },
) {
  if (source === undefined) {
    throw new Error("Set CACTBOT_SOURCE to the attributed upstream checkout");
  }
  vi.useFakeTimers();
  vi.setSystemTime(0);
  const upstream = await cactbotRuntime(source, language, combatants, encounter);
  const entry = registry.find(({ id }) => id === encounter.id);
  if (entry === undefined) {
    throw new Error(`Missing registration: ${encounter.id}`);
  }
  const run = encounterDriver(entry, "source-parity");
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: encounter.zoneId.toString(16) });
  const i18n = await content.createI18n(language, entry.catalogs);
  const observe = (line: string) => {
    upstream.log(line);
    return run.log(Date.now(), line);
  };
  return { upstream, run, i18n, observe };
}

async function prepare(language: "en" | "ko", combatants: unknown[]) {
  const prepared = await prepareEncounter(language, combatants, {
    id: "dt-raid-r8n",
    file: "ui/raidboss/data/07-dt/raid/r8n.ts",
    zoneId: 1262,
    job: "WHM",
  });
  const rawLine =
    "20|2026-11-13T00:00:00.0000000+00:00|40000001|Howling Blade|A96D|Wolves' Reign|10000001|Player|1.500|100|100|0|0|0123456789abcdef";
  prepared.observe(rawLine);
  return prepared;
}
afterEach(() => {
  vi.restoreAllMocks();
  vi.clearAllTimers();
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

it.skipIf(source === undefined).each(["en", "ko"] as const)(
  "compares P1N's personal and untargeted status callouts with the source in %s",
  async (language) => {
    const { upstream, run, i18n, observe } = await prepareEncounter(language, [], {
      id: "ew-raid-p1n",
      file: "ui/raidboss/data/06-ew/raid/p1n.ts",
      zoneId: 1002,
      job: "WHM",
    });
    run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
    for (const [effect, count, id, name] of [
      ["AB3", "00", "10000002", "Other Player"],
      ["AB3", "00", "10000001", "Player"],
      ["AB4", "00", "10000001", "Player"],
      ["893", "14C", "10000002", "Other Player"],
      ["893", "14B", "10000002", "Other Player"],
    ] as const) {
      // oxlint-disable-next-line eslint/no-await-in-loop -- The two runtimes must settle each log at its own time.
      await vi.advanceTimersByTimeAsync(1000);
      observe(
        `26|2026-11-27T00:00:00.0000000+00:00|${effect}|Effect|10.00|40000001|Erichthonios|${id}|${name}|${count}|50000|50000|0123456789abcdef`,
      );
    }
    const expected =
      language === "en"
        ? ["Get hit by red", "Get hit by blue", "Stand on light", "Stand on fire"]
        : ["빨간색 맞기", "파란색 맞기", "흰색 바닥 위에 서기", "빨간색 바닥 위에 서기"];
    const alerts = run.alerts.map(({ dueMs, messageKey, severity, durationMs }) => ({
      atMs: dueMs,
      text: content.translate(i18n, messageKey).text,
      severity,
      durationMs,
    }));
    expect(upstream.display.map(({ text }) => text)).toEqual(expected);
    expect(alerts).toEqual(upstream.display);
    expect(
      run.alerts.map(({ dueMs, speechKey }) => ({
        atMs: dueMs,
        text: content.translate(i18n, speechKey ?? "").text,
      })),
    ).toEqual(upstream.speech);
    upstream.reset();
  },
);

it.skipIf(source === undefined).each(["en", "ko"] as const)(
  "compares Babil's delayed polarity calls with the source in %s",
  async (language) => {
    const { upstream, run, i18n, observe } = await prepareEncounter(language, [], {
      id: "ew-dungeon-the-tower-of-babil",
      file: "ui/raidboss/data/06-ew/dungeon/the_tower_of_babil.ts",
      zoneId: 969,
      job: "WHM",
    });
    const time = "2026-11-27T00:00:00.0000000+00:00";
    const playerMark = `27|${time}|10000001|Player|0000|0000|00A2|0000|0000|0000|0123456789abcdef`;
    const bossMark = `27|${time}|40000001|Barnabas|0000|0000|0123|0000|0000|0000|0123456789abcdef`;
    const cast = (id: string) =>
      `20|${time}|40000001|Barnabas|${id}|Dynamic|E0000000||6.700|100|100|0|0|0123456789abcdef`;
    run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
    for (const [atMs, line] of [
      [33500, playerMark],
      [33800, cast("6246")],
      [34000, bossMark],
      [34300, null],
      [65300, playerMark],
      [65500, cast("6245")],
      [66000, null],
    ] as const) {
      // oxlint-disable-next-line eslint/no-await-in-loop -- Both clocks must process each mark before advancing.
      await vi.advanceTimersByTimeAsync(atMs - Date.now());
      run.tick(atMs);
      if (line !== null) {
        observe(line);
      }
    }
    expect(upstream.display.map(({ text }) => text)).toEqual(
      language === "en"
        ? ["Close to boss", "Go sides away from Scrapline"]
        : ["보스 가까이 붙기", "장판과 멀리 떨어지기"],
    );
    expect(
      run.alerts.map(({ dueMs, messageKey, severity, durationMs }) => ({
        atMs: dueMs,
        text: content.translate(i18n, messageKey).text,
        severity,
        durationMs,
      })),
    ).toEqual(upstream.display);
    expect(
      run.alerts.map(({ dueMs, speechKey }) => ({
        atMs: dueMs,
        text: content.translate(i18n, speechKey ?? "").text,
      })),
    ).toEqual(upstream.speech);
    upstream.reset();
  },
);

const platformChange =
  "26|2026-11-13T00:00:00.1000000+00:00|A12|Transfiguration|10.00|40000001|Promathia|10000001|Player|00|50000|50000|0123456789abcdef";

it.skipIf(source === undefined).each(["en", "ko"] as const)(
  "matches Hydaelyn's marked Mantle and stays neutral without a marker in %s",
  async (language) => {
    const { upstream, run, i18n, observe } = await prepareEncounter(language, [], {
      id: "ew-trial-hydaelyn",
      file: "ui/raidboss/data/06-ew/trial/hydaelyn.ts",
      zoneId: 995,
      job: "WHM",
    });
    const hydaelyn = { id: "40000001", name: "Hydaelyn" };
    const mantle =
      "20|2026-11-27T00:00:00.0000000+00:00|40000001|Hydaelyn|6C0C|Dawn Mantle|40000001|Hydaelyn|4.900|100|100|0|0|0123456789abcdef";
    const mark =
      "26|2026-11-27T00:00:00.0000000+00:00|8E1|Marker|10.00|40000001|Hydaelyn|10000001|Player|1B5|50000|50000|0123456789abcdef";
    for (const [atMs, line] of [
      [0, combatInput.action("659C", hydaelyn)],
      [1000, mantle],
      [4200, mark],
      [6700, null],
      [8400, null],
      [10000, combatInput.action("659E", hydaelyn)],
      [11000, mantle],
      [18400, null],
    ] as const) {
      // oxlint-disable-next-line eslint/no-await-in-loop -- Each observation runs on both clocks before advancing.
      await vi.advanceTimersByTimeAsync(atMs - Date.now());
      run.tick(atMs);
      if (line !== null) {
        observe(line);
      }
    }

    const expected =
      language === "en"
        ? [
            "Crystallize: Spread",
            "In => Spread",
            "Crystallize: Party Stack",
            "Intercards => Party Stack",
          ]
        : [
            "크리스탈화: 산개",
            "안으로 => 산개",
            "크리스탈화: 파티 전체 쉐어",
            "대각선 쪽으로 => 파티 전체 쉐어",
          ];
    expect(upstream.display.map(({ text }) => text)).toEqual(expected);
    const display = run.alerts.map(({ dueMs, durationMs, messageKey, severity, values }) => ({
      atMs: dueMs,
      durationMs,
      severity,
      text: content.translate(i18n, messageKey, { values }).text,
    }));
    const speech = run.alerts.map(({ dueMs, speechKey, values }) => ({
      atMs: dueMs,
      text: content.translate(i18n, speechKey ?? "", { values }).text,
    }));
    expect(display.slice(0, 3)).toEqual(upstream.display.slice(0, 3));
    expect(speech.slice(0, 3)).toEqual(upstream.speech.slice(0, 3));
    const neutral =
      language === "en"
        ? {
            display: "Check the mantle marker => Party Stack",
            speech: "Check the mantle marker then Party Stack",
          }
        : {
            display: "망토 표식 확인 => 파티 전체 쉐어",
            speech: "망토 표식 확인 그리고 파티 전체 쉐어",
          };
    expect(display.slice(3)).toEqual([
      { atMs: 18400, durationMs: 6500, severity: "alert", text: neutral.display },
    ]);
    expect(speech.slice(3)).toEqual([{ atMs: 18400, text: neutral.speech }]);
    upstream.reset();
  },
);

function ssEffect(effect: string, duration: number) {
  return `26|2026-11-13T00:00:00.1000000+00:00|${effect}|Effect|${duration.toFixed(2)}|40000001|Arch Aethereater|10000001|Player|00|50000|50000|0123456789abcdef`;
}

async function ssScenario(language: "en" | "ko") {
  const prepared = await prepareEncounter(language, [], {
    id: "dt-hunt-arch-aethereater",
    file: "ui/raidboss/data/07-dt/hunts/ss_rank.ts",
    zoneId: 1187,
    job: "WHM",
  });
  const { observe, run } = prepared;
  const observeAt = async (atMs: number, line: string) => {
    await vi.advanceTimersByTimeAsync(atMs - Date.now());
    observe(line);
  };
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  const aoe =
    "20|2026-11-13T00:00:00.0000000+00:00|40000001|Arch Aethereater|9A57|Aetherodynamics|E0000000||5.000|0|0|0|0|0123456789abcdef";
  await observeAt(0, aoe);
  await observeAt(100, ssEffect("102D", 5));
  await observeAt(200, ssEffect("102E", 6));
  await observeAt(1000, ssEffect("102D", 1));
  await vi.advanceTimersByTimeAsync(1100);
  run.tick(2100);
  await vi.advanceTimersByTimeAsync(1100);
  run.tick(3200);
  return prepared;
}

it.skipIf(source === undefined).each(["en", "ko"] as const)(
  "compares SS AoE and personal debuff timing, suppression and speech with the source in %s",
  async (language) => {
    const { upstream, run, i18n } = await ssScenario(language);
    const rendered = run.alerts.map((alert) => {
      const result = content.translate(i18n, alert.messageKey, { values: alert.values });
      if (result.kind !== "translated") {
        throw new Error("Missing SS callout translation");
      }
      return {
        atMs: alert.dueMs,
        text: result.text,
        severity: alert.severity,
        durationMs: alert.durationMs,
      };
    });
    expect(upstream.display.map(({ atMs }) => atMs)).toEqual([0, 2100, 3200]);
    expect(upstream.display.map(({ severity }) => severity)).toEqual(["info", "alarm", "info"]);
    expect(rendered).toEqual(upstream.display);
    expect(run.alerts.map(({ speechKey }) => speechKey)).toEqual([
      "global.aoe",
      "global.stopMoving",
      "frozen",
    ]);
    // Source strips exclamation marks from TTS; Rangbot retains catalog punctuation.
    const spoken =
      language === "en"
        ? ["AoE", "Stop Moving", "Frozen soon"]
        : ["전체 공격", "이동 멈추기", "곧 동결"];
    expect(upstream.speech).toEqual(
      spoken.map((text, index) => ({ atMs: [0, 2100, 3200][index], text })),
    );
    upstream.reset();
  },
);

function platformCast(abilityId: string, name: string, x: number) {
  return `20|2026-11-13T00:00:00.7000000+00:00|40000002|${name}|${abilityId}|Action|E0000000||5.000|${x}|-826|0|0|0123456789abcdef`;
}

async function windurstScenario(language: "en" | "ko") {
  const combatants = [{ ID: 0x10000001, Name: "Player", PosX: -831, PosY: -826 }];
  const prepared = await prepareEncounter(language, combatants, {
    id: "dt-alliance-windurst-third-walk",
    file: "ui/raidboss/data/07-dt/alliance/windurst-third-walk.ts",
    zoneId: 1368,
    job: "WHM",
  });
  const { observe, run } = prepared;
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  const first = combatInput.action("C4A7", { id: "40000001", name: "Promathia" });
  const request = run.request(observe(first));
  run.reply(0, request, {
    kind: "positions",
    positions: [{ actorId: "10000001", sampledAtMs: 0, x: -831, y: -826 }],
  });
  await vi.advanceTimersByTimeAsync(100);
  observe(platformChange);
  const cast = (abilityId: string, name: string, x: number) => {
    return observe(platformCast(abilityId, name, x));
  };
  return { ...prepared, combatants, cast };
}

it.skipIf(source === undefined).each(["en", "ko"] as const)(
  "compares Windurst platform movement and all three callouts with the source in %s",
  async (language) => {
    const { upstream, run, i18n, combatants, cast } = await windurstScenario(language);
    combatants.splice(0, 1, { ID: 0x10000001, Name: "Player", PosX: -808, PosY: -826 });
    await vi.advanceTimersByTimeAsync(499);
    expect(run.tick(599).positionRequests).toEqual([]);
    await vi.advanceTimersByTimeAsync(1);
    const request = run.request(run.tick(600));
    expect(request).toMatchObject({ notBeforeMs: 100, expiresAtMs: 1600 });
    run.reply(600, request, {
      kind: "positions",
      positions: [{ actorId: "10000001", sampledAtMs: 600, x: -808, y: -826 }],
    });
    await vi.advanceTimersByTimeAsync(100);
    for (const [abilityId, name] of [
      ["C4B1", "Empty Thinker"],
      ["C4B3", "Empty Weeper"],
      ["C4AF", "Empty Wanderer"],
    ] as const) {
      for (const x of [-831, -808]) {
        cast(abilityId, name, x);
      }
    }
    await vi.advanceTimersByTimeAsync(0);
    const texts =
      language === "en"
        ? ["Counter-Clockwise", "Go To Safe Corner", "Dodge 2-1"]
        : ["반시계방향", "안전한 구석으로 이동", "2-1 피하기"];
    expect(upstream.display).toEqual(
      texts.map((text) => ({ atMs: 700, text, severity: "info", durationMs: 3000 })),
    );
    expect(upstream.speech).toEqual(texts.map((text) => ({ atMs: 700, text })));
    expect(run.alerts).toMatchObject([
      {
        messageKey: "global.counterclockwise",
        speechKey: "global.counterclockwise",
        dueMs: 700,
        durationMs: 3000,
      },
      { messageKey: "safeCorner", speechKey: "safeCorner", dueMs: 700, durationMs: 3000 },
      { messageKey: "dodgeTwoOne", speechKey: "dodgeTwoOne", dueMs: 700, durationMs: 3000 },
    ]);
    expect(run.alerts.map((alert) => content.translate(i18n, alert.messageKey).text)).toEqual(
      texts,
    );
    expect(run.failures).toEqual([]);
    upstream.reset();
  },
);

it.skipIf(source === undefined).each(["en", "ko"] as const)(
  "avoids the source's stale Windurst platform advice during a failed refresh in %s",
  async (language) => {
    const errors = vi.spyOn(console, "error").mockImplementation(vi.fn());
    const { upstream, run, combatants, cast } = await windurstScenario(language);
    combatants.length = 0;
    await vi.advanceTimersByTimeAsync(100);
    cast("C4B0", "Empty Thinker", -831);
    await vi.advanceTimersByTimeAsync(400);
    run.request(run.tick(600));
    await vi.advanceTimersByTimeAsync(1100);
    run.tick(1700);
    cast("C4B3", "Empty Weeper", -831);
    await vi.advanceTimersByTimeAsync(0);
    expect(upstream.display).toEqual([
      {
        atMs: 200,
        text: language === "en" ? "Clockwise" : "시계방향",
        severity: "info",
        durationMs: 3000,
      },
      {
        atMs: 1700,
        text: language === "en" ? "Go To Safe Corner" : "안전한 구석으로 이동",
        severity: "info",
        durationMs: 3000,
      },
    ]);
    expect(errors).toHaveBeenCalledExactlyOnceWith(
      "Windurst Later Platforms Data Error: Wrong combatants count 0",
    );
    expect(run.alerts).toEqual([]);
    expect(run.session.sharedState).toMatchObject({ platform: null });
    expect(run.session.logRuleTasks).toEqual([]);
    upstream.reset();
  },
);

async function replayDarkTwo(doomTargets: readonly string[], delayMs: number) {
  const prepared = await prepareEncounter(
    "en",
    [{ ID: 0x10000001, Name: "Player", PosX: 110, PosY: 100 }],
    {
      id: "dt-raid-r12s",
      file: "ui/raidboss/data/07-dt/raid/r12s.ts",
      zoneId: 1327,
      job: "WHM",
      combatantDelayMs: 400,
    },
  );
  const { observe, run } = prepared;
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  run.log(
    0,
    "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
  );
  observe(
    "261|2026-11-13T00:00:00.0000000+00:00|Add|40000010|BNpcID|1EBF27|PosX|82|0123456789abcdef",
  );
  await vi.advanceTimersByTimeAsync(100);
  observe(combatInput.action("B4F6", { id: "40000001", name: "Lindwurm" }));
  for (const [index, target] of doomTargets.entries()) {
    observe(
      `26|2026-11-13T00:00:00.1000000+00:00|D24|Doom|10.00|40000001|Lindwurm|1000000${index + 2}|${target}|00|50000|50000|0123456789abcdef`,
    );
  }
  await vi.advanceTimersByTimeAsync(delayMs);
  const pending = run.tick(Date.now());
  await vi.advanceTimersByTimeAsync(400);
  run.reply(Date.now(), run.request(pending), {
    kind: "positions",
    positions: [{ actorId: "10000001", sampledAtMs: Date.now(), x: 110, y: 100 }],
  });
  await vi.advanceTimersByTimeAsync(3000);
  run.tick(Date.now());
  return prepared;
}

it.skipIf(source === undefined).each([
  {
    doomTargets: [],
    delayMs: 500,
    atMs: 1000,
    display: "South + In (Avoid Earth Tower)",
    speech: "South + In (Avoid Earth Tower)",
  },
  {
    doomTargets: ["Alpha", "Beta"],
    delayMs: 100,
    atMs: 600,
    display: "Cleanse Alpha/Beta + South + In",
    speech: "Cleanse Alpha Beta + South + In",
  },
])(
  "matches R12S Dark II with Doom targets $doomTargets after a delayed position reply",
  async ({ doomTargets, delayMs, atMs, display, speech }) => {
    const { upstream, run, i18n } = await replayDarkTwo(doomTargets, delayMs);
    expect(upstream.display).toEqual([{ atMs, text: display, severity: "info", durationMs: 3000 }]);
    expect(upstream.speech).toEqual([{ atMs, text: speech }]);
    const change = run.changes[0];
    if (change?.kind !== "upsert" || change.alert.speechKey === undefined) {
      throw new Error("Expected Dark II display and speech after position reply");
    }
    const alert = change.alert;
    expect(run.changes).toHaveLength(1);
    expect(run.alerts).toEqual([]);
    expect(alert).toMatchObject({ dueMs: atMs, severity: "info", durationMs: 3000 });
    expect(content.translate(i18n, alert.messageKey, { values: alert.values })).toMatchObject({
      kind: "translated",
      text: display,
    });
    expect(content.translate(i18n, change.alert.speechKey, { values: alert.values })).toMatchObject(
      {
        kind: "translated",
        text: speech,
      },
    );
    expect(run.failures).toEqual([]);
    upstream.reset();
  },
);

async function stoneScenario(language: "en" | "ko", available: boolean) {
  const errors = vi.spyOn(console, "error").mockImplementation(vi.fn());
  const prepared = await prepareEncounter(
    language,
    available ? [{ ID: 0x10000001, Name: "Player", PosX: 110, PosY: 100 }] : [],
    {
      id: "dt-raid-r12s",
      file: "ui/raidboss/data/07-dt/raid/r12s.ts",
      zoneId: 1327,
      job: "MNK",
      combatantDelayMs: available ? 400 : 0,
    },
  );
  const { observe, run } = prepared;
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  run.log(
    0,
    "PlayerStats 0C:20:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
  );
  const pattern =
    "261|2026-11-13T00:00:00.0000000+00:00|Add|40000010|BNpcID|1EBF27|PosX|82|0123456789abcdef";
  observe(pattern);
  await vi.advanceTimersByTimeAsync(100);
  const cast =
    "20|2026-11-13T00:00:00.1000000+00:00|40000001|Lindwurm|B4F7|Lindwurm's Stone III|E0000000||5.000|100|100|0|0|0123456789abcdef";
  observe(cast);
  const request = run.request();
  await vi.advanceTimersByTimeAsync(available ? 400 : 0);
  if (available) {
    run.reply(500, request, {
      kind: "positions",
      positions: [{ actorId: "10000001", sampledAtMs: 500, x: 110, y: 100 }],
    });
  } else {
    run.tick(1100);
  }
  return { ...prepared, errors };
}

it.skipIf(source === undefined).each([
  { language: "en" as const, available: true },
  { language: "ko" as const, available: true },
  { language: "en" as const, available: false },
  { language: "ko" as const, available: false },
])(
  "compares R12S Stone III in $language with positions=$available",
  async ({ language, available }) => {
    const { upstream, run, i18n, errors } = await stoneScenario(language, available);
    const sourceDirection = available ? "South + In" : "South";
    const sourceKorean = available ? "남쪽 + 안으로" : "남쪽";
    const sourceText =
      language === "en"
        ? `${sourceDirection} (Avoid Earth Tower)`
        : `${sourceKorean} (땅 탑 피하기)`;
    expect(upstream.display).toEqual([
      { atMs: available ? 500 : 100, text: sourceText, severity: "info", durationMs: 5000 },
    ]);
    expect(upstream.speech).toEqual([{ atMs: available ? 500 : 100, text: sourceText }]);
    expect(errors).toHaveBeenCalledTimes(available ? 0 : 1);
    const render = (key: string, values?: Record<string, string | number>) => {
      const translated = content.translate(i18n, key, { values });
      if (translated.kind !== "translated") {
        throw new Error(`Missing translation: ${key}`);
      }
      return translated.text;
    };
    const updates = run.changes.flatMap((change) =>
      change.kind === "upsert" ? [change.alert] : [],
    );
    const fallbackText = language === "en" ? "Avoid Earth Tower" : "땅 탑 피하기";
    const directionalText =
      language === "en" ? "South + In (Avoid Earth Tower)" : "남쪽 + 안쪽 (땅 탑 피하기)";
    const text = available ? directionalText : fallbackText;
    const atMs = available ? 500 : 1100;
    const durationMs = available ? 5000 : 4000;
    expect(
      updates.map((alert) => ({
        atMs: alert.dueMs,
        text: render(alert.messageKey, alert.values),
        durationMs: alert.durationMs,
        severity: alert.severity,
      })),
    ).toEqual([{ atMs, text, durationMs, severity: "info" }]);
    const spoken = [...updates, ...run.alerts].flatMap((alert) =>
      alert.speechKey === undefined
        ? []
        : [{ atMs: alert.dueMs, text: render(alert.speechKey, alert.values) }],
    );
    expect(spoken).toEqual([{ atMs, text }]);
    expect(run.failures).toEqual([]);
    upstream.reset();
  },
);

async function curtainScenario(language: "en" | "ko", effect: string | undefined) {
  const prepared = await prepareEncounter(language, [], {
    id: "dt-raid-r12s",
    file: "ui/raidboss/data/07-dt/raid/r12s.ts",
    zoneId: 1327,
    job: "MNK",
  });
  const { observe, run } = prepared;
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  const cast =
    "20|2026-11-13T00:00:00.0000000+00:00|40000001|Lindwurm|BEC0|Grotesquerie: Curtain Call|E0000000||1.500|100|100|0|0|0123456789abcdef";
  observe(cast);
  await vi.advanceTimersByTimeAsync(100);
  if (effect !== undefined) {
    const gain = `26|2026-11-13T00:00:00.1000000+00:00|${effect}|Effect|10.00|40000001|Lindwurm|10000001|Player|00|50000|50000|0123456789abcdef`;
    observe(gain);
  }
  await vi.advanceTimersByTimeAsync(300);
  run.tick(400);
  const action = combatInput.action("B49A", { id: "40000001", name: "Lindwurm" });
  observe(action);
  await vi.advanceTimersByTimeAsync(0);
  return prepared;
}

it.skipIf(source === undefined).each([
  { language: "en" as const, effect: "129B", messageKey: "getHitEast" },
  { language: "ko" as const, effect: "129B", messageKey: "getHitEast" },
  { language: "en" as const, effect: "1299", messageKey: "safeWest" },
  { language: "ko" as const, effect: "1299", messageKey: "safeWest" },
  { language: "en" as const, effect: undefined, messageKey: "rotUnknownEast" },
  { language: "ko" as const, effect: undefined, messageKey: "rotUnknownEast" },
])(
  "compares Curtain Call evidence $effect in $language",
  async ({ language, effect, messageKey }) => {
    const { upstream, run, i18n } = await curtainScenario(language, effect);
    const expected = {
      en: {
        rot: "Spread in East Cleave",
        safe: "Spread West + Avoid Cleave",
        unknown: "Spread — East Cleave: Rot In, Others Out",
      },
      ko: {
        rot: "동쪽 부채꼴에서 산개",
        safe: "서쪽에서 산개 + 부채꼴 피하기",
        unknown: "산개 — 동쪽 부채꼴: 치사세포는 맞기, 나머지는 피하기",
      },
    }[language];
    const sourceText = effect === "129B" ? expected.rot : expected.safe;
    const rangbotText = effect === undefined ? expected.unknown : sourceText;
    expect(upstream.display.filter(({ atMs }) => atMs === 400)).toEqual([
      { atMs: 400, text: sourceText, severity: "alert", durationMs: 3000 },
    ]);
    expect(upstream.speech.filter(({ atMs }) => atMs === 400)).toEqual([
      { atMs: 400, text: sourceText },
    ]);
    expect(run.session.alerts).toMatchObject([
      { messageKey, speechKey: messageKey, dueMs: 400, durationMs: 3000, severity: "alert" },
    ]);
    expect(content.translate(i18n, messageKey)).toMatchObject({ text: rangbotText });
    expect(run.failures).toEqual([]);
    upstream.reset();
  },
);

it.skipIf(source === undefined).each(["en", "ko"] as const)(
  "compares Meteor cut-start recovery with the upstream runtime in %s",
  async (language) => {
    const { upstream, run, i18n, observe } = await prepareEncounter(language, [], {
      id: "dt-raid-r12s",
      file: "ui/raidboss/data/07-dt/raid/r12s.ts",
      zoneId: 1327,
      job: "MNK",
    });
    run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
    const action = combatInput.action("B4F2", { id: "40000001", name: "Lindwurm" });
    observe(action);
    await vi.advanceTimersByTimeAsync(100);
    const gain =
      "26|2026-11-13T00:00:00.1000000+00:00|1044|Light Resistance Down II|10.00|40000001|Lindwurm|10000001|Player|00|50000|50000|0123456789abcdef";
    expect(observe(gain).alerts).toMatchObject([
      { messageKey: "idyllicFireEarthTowerLater", dueMs: 100, severity: "info", durationMs: 3000 },
    ]);
    await vi.advanceTimersByTimeAsync(100);
    expect(run.tick(200).alerts).toEqual([]);
    expect(content.translate(i18n, "idyllicFireEarthTowerLater")).toMatchObject({
      text: language === "en" ? "Soak Fire/Earth Meteor (later)" : "불/땅 메테오 밟기 (나중에)",
    });
    expect(upstream.display).toEqual([]);
    expect(upstream.speech).toEqual([]);
    expect(run.failures).toEqual([]);
    upstream.reset();
  },
);

async function fireBreathScenario(language: "en" | "ko", playerX: number) {
  const prepared = await prepareEncounter(
    language,
    [{ ID: 0x10000001, Name: "Player", PosX: playerX }],
    {
      id: "dt-raid-r11s",
      file: "ui/raidboss/data/07-dt/raid/r11s.ts",
      zoneId: 1325,
      job: "WHM",
      combatantDelayMs: 800,
    },
  );
  const { run, observe } = prepared;
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  const observations = [
    "20|2026-11-13T00:00:00.0000000+00:00|40000001|The Tyrant|B43F|Flatliner|E0000000||1.500|100|100|0|0|0123456789abcdef",
    "257|2026-11-13T00:00:00.0000000+00:00|80000000|00200010|16|00|0000|0123456789abcdef",
  ];
  for (const line of observations) {
    observe(line);
  }
  await vi.advanceTimersByTimeAsync(1000);
  const marker =
    "27|2026-11-13T00:00:01.0000000+00:00|10000001|Player|0000|0000|00F4|0000|0000|0000|0123456789abcdef";
  const early = observe(marker);
  return { ...prepared, early };
}

it.skipIf(source === undefined).each([
  { language: "en" as const, x: 70, destination: "Inner Front" },
  { language: "en" as const, x: 130, destination: "Inner Back" },
  { language: "ko" as const, x: 70, destination: "안쪽 앞" },
  { language: "ko" as const, x: 130, destination: "안쪽 뒤" },
])(
  "compares delayed R11S Fire Breath guidance in $language at x=$x",
  async ({ language, x, destination }) => {
    const { upstream, run, i18n, early } = await fireBreathScenario(language, x);
    const prefix =
      language === "en"
        ? "Fire Breath on YOU + Bait Puddles x3 => "
        : "화염 숨결 대상자 + 장판 유도 x3 => ";
    const earlyText = prefix + (language === "en" ? "Avoid Lines" : "직선장판 피하기");
    const detailedText = prefix + destination;
    expect(upstream.display.filter(({ atMs }) => atMs >= 1000)).toEqual([]);
    await vi.advanceTimersByTimeAsync(800);
    run.reply(1800, run.request(early), {
      kind: "positions",
      positions: [{ actorId: "10000001", sampledAtMs: 1800, x, y: 100 }],
    });
    const updates = run.changes.flatMap((change) =>
      change.kind === "upsert" ? [change.alert] : [],
    );
    const render = (key: string) => {
      const translated = content.translate(i18n, key);
      if (translated.kind !== "translated") {
        throw new Error(`Missing translated callout: ${key}`);
      }
      return translated.text;
    };
    expect(upstream.display.filter(({ atMs }) => atMs >= 1000)).toEqual([
      { atMs: 1800, text: detailedText, severity: "alert", durationMs: 6000 },
    ]);
    expect(
      updates.map((alert) => ({
        text: render(alert.messageKey),
        dueMs: alert.dueMs,
        durationMs: alert.durationMs,
        severity: alert.severity,
      })),
    ).toEqual([
      {
        text: earlyText,
        dueMs: 1000,
        durationMs: 6000,
        severity: "alert",
      },
      {
        text: detailedText,
        dueMs: 1800,
        durationMs: 5200,
        severity: "alert",
      },
    ]);
    expect(upstream.speech.filter(({ atMs }) => atMs >= 1000)).toEqual([
      {
        atMs: 1800,
        text:
          language === "en"
            ? `Fire Breath on YOU + Bait Puddles x3 then ${destination}`
            : `화염 숨결 대상자 + 장판 유도 x3 그리고 ${destination}`,
      },
    ]);
    expect(
      updates.flatMap((alert) =>
        alert.speechKey === undefined ? [] : [{ atMs: alert.dueMs, text: render(alert.speechKey) }],
      ),
    ).toEqual([{ atMs: 1000, text: earlyText }]);
    expect(run.failures).toEqual([]);
    upstream.reset();
  },
);

async function eclipticScenario(language: "en" | "ko", castSeen: boolean) {
  const prepared = await prepareEncounter(language, [], {
    id: "dt-raid-r11s",
    file: "ui/raidboss/data/07-dt/raid/r11s.ts",
    zoneId: 1325,
    job: "WHM",
  });
  const { run, observe } = prepared;
  run.log(0, "ChangePrimaryPlayer 02:10000001:Player");
  if (castSeen) {
    const cast =
      "20|2026-11-13T00:00:00.0000000+00:00|40000001|The Tyrant|B452|Ecliptic Stampede|E0000000||0.100|100|100|0|0|0123456789abcdef";
    observe(cast);
  }
  const events: readonly [number, string][] = [
    [100, combatInput.action("B452", { id: "40000001", name: "The Tyrant" })],
    [
      200,
      "35|2026-11-13T00:00:00.2000000+00:00|40000010|Portal|10000001|Player|0000|0000|0039|00000000|0000|0000|0123456789abcdef",
    ],
    [
      300,
      "20|2026-11-13T00:00:00.3000000+00:00|40000001|The Tyrant|B45A|Four-way Fireball|E0000000||1.500|100|100|0|0|0123456789abcdef",
    ],
  ];
  for (const [atMs, line] of events) {
    // eslint-disable-next-line no-await-in-loop -- Each observation must see the preceding timers and state.
    await vi.advanceTimersByTimeAsync(atMs - Date.now());
    observe(line);
  }
  await vi.advanceTimersByTimeAsync(0);
  return prepared;
}

it.skipIf(source === undefined).each([
  { language: "en" as const, castSeen: true },
  { language: "ko" as const, castSeen: true },
  { language: "en" as const, castSeen: false },
  { language: "ko" as const, castSeen: false },
])(
  "compares R11S follow-up guidance in $language with transition cast=$castSeen",
  async ({ language, castSeen }) => {
    const { upstream, run, i18n } = await eclipticScenario(language, castSeen);
    const sourceText =
      language === "en"
        ? `Intercardinal Line Stack, ${castSeen ? "Get behind" : "Be in Front"}`
        : `대각선 쉐어, ${castSeen ? "뒤로 가기" : "앞에 있기"}`;
    expect(upstream.display).toEqual([
      { atMs: 300, text: sourceText, severity: "alert", durationMs: 3000 },
    ]);
    expect(upstream.speech).toEqual([{ atMs: 300, text: sourceText }]);
    expect(run.session.structured?.frame.phaseId).toBe("fight/charybdistopia-onward");
    expect(run.session.sharedState).toMatchObject({ phase: "ecliptic", tethers: ["10000001"] });
    expect(run.alerts).toMatchObject([
      { messageKey: "fourWayBehind", speechKey: "fourWayBehind", dueMs: 300, durationMs: 3000 },
    ]);
    expect(content.translate(i18n, "fourWayBehind")).toMatchObject({
      kind: "translated",
      text: language === "en" ? "Intercardinal Line Stack, Get behind" : "대각선 쉐어, 뒤로 가기",
    });
    expect(run.failures).toEqual([]);
    upstream.reset();
  },
);

it.skipIf(source === undefined).each(["en", "ko"] as const)(
  "compares R8N onset and direction with the unmodified source runtime in %s",
  async (language) => {
    const { upstream, run, i18n } = await prepare(language, [{ ID: 0x40000001, Heading: 0 }]);
    await vi.advanceTimersByTimeAsync(2699);
    expect(upstream.display).toHaveLength(1);
    expect(run.tick(2699).positionRequests).toEqual([]);
    await vi.advanceTimersByTimeAsync(1);
    const request = run.request(run.tick(2700));
    run.reply(2700, request, {
      kind: "positions",
      positions: [{ actorId: "40000001", sampledAtMs: 2700, x: 100, y: 85, heading: 0 }],
    });
    const rendered = run.alerts.map((alert) => {
      const result = content.translate(i18n, alert.messageKey, { language, values: alert.values });
      if (result.kind !== "translated") {
        throw new Error("Missing translated callout");
      }
      return {
        atMs: alert.dueMs,
        text: result.text,
        severity: alert.severity,
        durationMs: alert.durationMs,
      };
    });
    expect(upstream.display.map(({ atMs }) => atMs)).toEqual([0, 2700]);
    expect(rendered).toEqual(upstream.display);
    expect(upstream.display.map(({ durationMs }) => durationMs)).toEqual([3000, 3000]);
    const expectedSpeech = language === "en" ? ["(In Later)", "In N"] : ["(나중에 안)", "북 안"];
    expect(upstream.speech).toEqual(
      expectedSpeech.map((text, index) => ({ text, atMs: index === 0 ? 0 : 2700 })),
    );
    expect(run.alerts.map(({ speechKey }) => speechKey)).toEqual(["inLater", "inDirection"]);
    expect(upstream.speech).toEqual(rendered.map(({ atMs, text }) => ({ atMs, text })));
    upstream.reset();
  },
);

it.skipIf(source === undefined).each([
  { label: "heading", combatants: [{ ID: 0x40000001 }], sourceTexts: ["(In Later)", "In ???"] },
  { label: "actor", combatants: [], sourceTexts: ["(In Later)", "In ???"] },
])(
  "keeps justified advice when $label evidence is missing",
  async ({ label, combatants, sourceTexts }) => {
    const errors = vi.spyOn(console, "error").mockImplementation(vi.fn());
    const { upstream, run } = await prepare("en", combatants);
    await vi.advanceTimersByTimeAsync(2700);
    expect(run.request(run.tick(2700))).toMatchObject({ required: ["heading"], expiresAtMs: 3700 });
    run.tick(3700);
    expect(upstream.display.map(({ text }) => text)).toEqual(sourceTexts);
    expect(errors).toHaveBeenCalledTimes(label === "actor" ? 1 : 0);
    // Accepted difference: no unknown-direction callout, but the early independent advice remains.
    expect(run.alerts).toMatchObject([{ messageKey: "inLater", dueMs: 0 }]);
    expect(run.alerts).toHaveLength(1);
    expect(run.session.logRuleTasks).toEqual([]);
    upstream.reset();
  },
);
