import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

import english from "./en.toml?raw";
import { encounter } from "./encounter";
import korean from "./ko.toml?raw";
import timeline from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });
const entry = encounter(timeline, { en: english, ko: korean });
const player = { id: "10FF0001", name: "Player" };
function driver(job = 24, language = "en") {
  const run = encounterDriver(entry, "r8n", language);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4EE" });
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  return run;
}

const boss = { id: "40000001", name: "Howling Blade" };

it.each([
  ["en", "Howling Blade", "Spread"],
  ["ko", "하울링 블레이드", "산개"],
])(
  "retains personal Gust guidance after Tactical Pack recovery in %s",
  async (language, name, text) => {
    const run = driver(24, language);
    run.log(1000, combatInput.action("A37C", { ...boss, name }));
    expect(run.upcoming().find((row) => row.id.endsWith("/untargetable-1601"))?.remainingMs).toBe(
      4100,
    );
    expect(
      run.log(2000, `TargetIcon 1B:${player.id}:Player:0000:0000:0178:0000:0000:0000`).alerts,
    ).toMatchObject([
      {
        messageKey: "global.spread",
        speechKey: "global.spread",
        dueMs: 2000,
        severity: "info",
        durationMs: 3000,
      },
    ]);
    const locale = await content.createI18n(language, entry.catalogs);
    expect(content.translate(locale, "global.spread").text).toBe(text);
    run.log(2100, "Director 21:80000000:4000000F:00:00:00:00");
    expect(run.upcoming()).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it.each([
  ["en", "Howling Blade", "In N"],
  ["ko", "하울링 블레이드", "북 안"],
])("retains landing guidance after Ravenous Saber recovery in %s", async (language, name, text) => {
  const run = driver(24, language);
  const source = { ...boss, name };
  run.log(1000, combatInput.cast("A743", source));
  expect(run.upcoming().find((row) => row.id.endsWith("/ravenous-saber-1-2568"))?.remainingMs).toBe(
    3400,
  );
  expect(run.log(2000, combatInput.cast("A910", source)).alerts).toMatchObject([
    { messageKey: "inLater", dueMs: 2000, severity: "info" },
  ]);
  run.log(4000, "271 10F:40000001:0:00:00:100:85:0");
  expect(run.tick(4699).alerts).toEqual([]);
  const frame = run.tick(4700);
  expect(frame.alerts).toMatchObject([
    {
      messageKey: "inDirection",
      speechKey: "inDirection",
      dueMs: 4700,
      durationMs: 3000,
      severity: "info",
      values: { dir: "N" },
    },
  ]);
  expect(frame.positionRequests).toEqual([]);
  const locale = await content.createI18n(language, entry.catalogs);
  expect(content.translate(locale, "inDirection", { values: frame.alerts[0]?.values }).text).toBe(
    text,
  );
  run.log(4800, "Director 21:80000000:4000000F:00:00:00:00");
  expect(run.upcoming()).toEqual([]);
  expect(run.failures).toEqual([]);
});

it.each(["Howling Blade", "하울링 블레이드"])(
  "cancels Moonlight acquisition immediately on the next start from %s",
  (name) => {
    const run = driver();
    run.log(100, combatInput.cast("A97B", { ...boss, name }));
    run.log(200, combatInput.action("A97E", { id: "40000010", name: "Moonlit Shadow" }));
    const request = run.request(run.tick(300));
    run.log(350, combatInput.cast("A375", { id: "40000002", name: "Other" }));
    expect(run.session.logRuleTasks).toHaveLength(1);
    run.log(400, combatInput.cast("A375", { ...boss, name }));
    expect(run.session.logRuleTasks).toEqual([]);
    expect(run.session.ruleTrace).toMatchObject([
      { ruleId: "moonlight-reset", stage: "resolve", reason: "committed" },
      { stage: "cancel", reason: "trigger" },
    ]);
    run.reply(450, request, {
      kind: "positions",
      positions: [{ actorId: "40000010", sampledAtMs: 440, x: 100, y: 85 }],
    });
    expect(run.session.sharedState).toEqual({
      moonlightOrderKnown: true,
      received: 0,
      cleaves: {},
      dash: 0,
    });
    run.log(500, "271 10F:40000011:0:00:00:100:85:0");
    run.log(510, combatInput.action("A97E", { id: "40000011", name: "Moonlit Shadow" }));
    run.tick(610);
    expect(run.session.sharedState).toEqual({
      moonlightOrderKnown: true,
      received: 1,
      cleaves: { "1": "W" },
      dash: 0,
    });
    expect(run.alerts).toEqual([]);
    expect(run.failures).toEqual([]);
  },
);

it("cancels a Moonlight move at its deadline without resolving against the new mechanic", () => {
  const run = driver();
  const shadow = { id: "40000010", name: "Moonlit Shadow" };
  run.log(100, combatInput.cast("A97B", boss));
  run.log(200, combatInput.cast("A97C", shadow));
  run.log(210, combatInput.cast("A97D", shadow));
  expect(run.session.logRuleTasks).toHaveLength(1);
  run.log(1710, combatInput.cast("A375", boss));
  expect(run.session.logRuleTasks).toEqual([]);
  expect(run.session.ruleTrace).toMatchObject([
    { ruleId: "moonlight-reset", stage: "resolve", reason: "committed" },
    { ruleId: "moonlight-move", stage: "cancel", reason: "trigger" },
  ]);
  run.tick(1800);
  expect(run.alerts).toEqual([]);
  expect(run.failures).toEqual([]);
});

it("rejects a landing reply that violates its required heading contract", () => {
  const run = driver();
  run.log(100, combatInput.cast("A96D", boss));
  const request = run.request(run.tick(2800));
  run.reply(2850, request, {
    kind: "positions",
    positions: [{ actorId: boss.id, sampledAtMs: 2840, x: 100, y: 85 }],
  });
  expect(run.session.alerts).toEqual([]);
  expect(run.session.ruleTrace).toMatchObject([
    { stage: "query", reason: "unavailable" },
    { stage: "resolve", reason: "position.unobserved" },
  ]);
  expect(run.session.logRuleTasks).toEqual([]);
});

it("requests landing heading at cast end plus 1.2 seconds and uses the reply", () => {
  const run = driver();
  run.log(50, "271 10F:40000001:0:00:00:100:100:0");
  expect(run.log(100, combatInput.cast("A96D", boss)).alerts).toMatchObject([
    { messageKey: "inLater", dueMs: 100 },
  ]);
  expect(run.tick(2799).positionRequests).toEqual([]);
  const [request] = run.tick(2800).positionRequests;
  if (request === undefined) {
    throw new Error("Missing landing query");
  }
  expect(request).toMatchObject({ actorIds: [boss.id], required: ["heading"], notBeforeMs: 1600 });
  const resolved = run.next({
    kind: "positionQueryResult",
    elapsedMs: 2850,
    requestId: request.requestId,
    result: {
      kind: "positions",
      positions: [{ actorId: boss.id, sampledAtMs: 2840, x: 100, y: 85, heading: 0 }],
    },
  });
  expect(resolved.alerts).toMatchObject([{ messageKey: "inDirection", values: { dir: "N" } }]);
});

it("combines four clone positions in receipt order and resets the next Moonlight", () => {
  const run = driver();
  run.log(100, combatInput.cast("A97B", boss));
  const setup = [
    ["40000010", "A97E", 100, 85],
    ["40000011", "A97F", 115, 100],
    ["40000012", "A97E", 115, 100],
    ["40000013", "A97F", 100, 115],
  ] as const;
  for (const [index, [id, , x, y]] of setup.entries()) {
    run.log(200 + index, `271 10F:${id}:0:00:00:${x}:${y}:0`);
  }
  for (const [index, [id, ability]] of setup.entries()) {
    run.log(300 + index, combatInput.action(ability, { id, name: "Moonlit Shadow" }));
  }
  expect(run.tick(401).alerts).toMatchObject([{ messageKey: "quadrant", values: { dir: "NE" } }]);
  expect(run.tick(403).alerts).toMatchObject([
    { messageKey: "quadrants", values: { first: "NE", second: "SE" } },
  ]);
  const shadow = { id: "40000010", name: "Moonlit Shadow" };
  run.log(500, combatInput.cast("A97C", shadow));
  run.log(510, combatInput.cast("A97D", shadow));
  expect(run.tick(2009).alerts).toEqual([]);
  expect(run.tick(2010).alerts).toMatchObject([
    { messageKey: "quadrant", dueMs: 2010, values: { dir: "SE" } },
  ]);
  run.log(2100, combatInput.cast("A375", boss));
  expect(run.session.sharedState).toMatchObject({ received: 0, cleaves: {}, dash: 0 });
});

it("does not mistake a cut-start clone pair for the opening pair", () => {
  const run = driver();
  run.log(100, "271 10F:40000010:0:00:00:100:85:0");
  run.log(110, "271 10F:40000011:0:00:00:115:100:0");
  run.log(200, combatInput.action("A97E", { id: "40000010", name: "Moonlit Shadow" }));
  run.log(210, combatInput.action("A97F", { id: "40000011", name: "Moonlit Shadow" }));
  expect(run.tick(310).alerts).toEqual([]);
  expect(run.session.positionRequests).toEqual([]);
  run.log(400, combatInput.cast("A375", boss));
  run.log(500, combatInput.action("A97E", { id: "40000010", name: "Moonlit Shadow" }));
  run.log(510, combatInput.action("A97F", { id: "40000011", name: "Moonlit Shadow" }));
  expect(run.tick(610).alerts).toMatchObject([
    { messageKey: "quadrant", values: { dir: "NE" }, dueMs: 610 },
  ]);
});

it.each([true, false])(
  "distinguishes an observed pull from an initial combat snapshot: %s",
  (observedPull) => {
    const run = driver();
    if (observedPull) {
      run.log(0, "260 104:1:0:1:1");
    }
    run.log(10, "260 104:1:1:1:1");
    run.log(100, "271 10F:40000010:0:00:00:100:85:0");
    run.log(110, "271 10F:40000011:0:00:00:115:100:0");
    run.log(200, combatInput.action("A97E", { id: "40000010", name: "Moonlit Shadow" }));
    run.log(210, combatInput.action("A97F", { id: "40000011", name: "Moonlit Shadow" }));
    const alerts = run.tick(310).alerts;
    expect(alerts.map(({ messageKey, dueMs, values }) => ({ messageKey, dueMs, values }))).toEqual(
      observedPull ? [{ messageKey: "quadrant", dueMs: 310, values: { dir: "NE" } }] : [],
    );
  },
);

it("forgets Moonlight progress on wipe without querying an unknown round", () => {
  const run = driver();
  run.log(0, "260 104:1:0:1:1");
  run.log(10, "260 104:1:1:1:1");
  run.log(100, combatInput.cast("A97B", boss));
  run.log(200, "Director 21:80000000:4000000F:00:00:00:00");
  run.log(300, combatInput.action("A97E", { id: "40000010", name: "Moonlit Shadow" }));
  const frame = run.tick(400);
  expect(frame.alerts).toEqual([]);
  expect(frame.positionRequests).toEqual([]);
  expect(run.session.sharedState).toEqual({
    moonlightOrderKnown: false,
    received: 0,
    cleaves: {},
    dash: 0,
  });
  expect(run.failures).toEqual([]);
});

it("keeps Moonlight receipt order when position replies arrive in reverse order", () => {
  const run = driver();
  run.log(100, combatInput.cast("A97B", boss));
  run.log(200, combatInput.action("A97E", { id: "40000010", name: "Moonlit Shadow" }));
  run.log(210, combatInput.action("A97F", { id: "40000011", name: "Moonlit Shadow" }));
  const first = run.request(run.tick(300));
  const second = run.request(run.tick(310));
  expect(
    run.reply(320, second, {
      kind: "positions",
      positions: [{ actorId: "40000011", sampledAtMs: 315, x: 115, y: 100 }],
    }).alerts,
  ).toEqual([]);
  expect(
    run.reply(330, first, {
      kind: "positions",
      positions: [{ actorId: "40000010", sampledAtMs: 325, x: 100, y: 85 }],
    }).alerts,
  ).toMatchObject([
    { messageKey: "quadrant", dueMs: 330, durationMs: 10000, values: { dir: "NE" } },
  ]);
  expect(run.session.sharedState).toMatchObject({ cleaves: { "1": "W", "2": "S" } });
  expect(run.failures).toEqual([]);
});
