import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-dungeon-meso-terminal");
if (entry === undefined) {
  throw new Error("Missing Meso Terminal registration");
}
const registration = entry;
const player = { id: "10000001", name: "Player" };
const ally = { id: "10000002", name: "Ally" };
const surgeon = { id: "40000001", name: "Chirurgeon General" };
const remains = { id: "40000001", name: "Immortal Remains" };
const extra = (id: string, x: number, y: number, heading = 0) =>
  `263 107:40000001:${id}:${x}:${y}:0:${heading}`;

it.each([
  ["1496", "chirurgeon", "no-man-s-land-10165", 1500],
  ["1497", "executioners", "shackles-of-fate-20225", 7500],
  ["1498", "remains", "memento-30199", 4900],
])("recovers arena %s on the seal and stops on unseal", (seal, arena, row, remainingMs) => {
  const run = encounterDriver(registration, "meso-terminal");
  run.next(combatInput.zone(1, 0, "50C"));
  const recovered = run.log(16000, `SystemLogMessage 29:80000001:7DD:0:${seal}:0`);
  expect(recovered.structured?.frame.phaseId).toBe(arena + "/arena");
  expect(run.upcoming().find(({ id }) => id.endsWith("/" + row))?.remainingMs).toBe(remainingMs);
  run.log(17000, "SystemLogMessage 29:80000001:7DE:0:0:0");
  expect(run.upcoming()).toEqual([]);
});

it("uses two unique sphere positions at the original one-second deadline", () => {
  const run = encounterDriver(registration, "meso-terminal");
  run.next(combatInput.zone(1, 0, "50C"));
  const cast = combatInput.cast("AB1D", surgeon);
  run.log(1000, extra("AB1D", 260, 2));
  run.log(1100, cast);
  run.log(1200, extra("AB1D", 260, 2));
  run.log(1300, extra("AB1D", 260, 22));
  expect(run.tick(2099).alerts).toEqual([]);
  expect(run.tick(2100).alerts).toMatchObject([{ messageKey: "direction.E", dueMs: 2100 }]);
  run.log(3000, cast);
  expect(run.tick(4000).alerts).toEqual([]);
});

it("tracks only a personal Executioner and retains the delayed flail warning", () => {
  const run = encounterDriver(registration, "meso-terminal");
  run.next(combatInput.zone(1, 0, "50C"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 19,
  });
  const assigned = { id: "400000AB", name: "Pale Headsman" };
  const other = { id: "40000002", name: "Bloody Headsman" };
  run.log(1000, combatInput.cast("AA3D", { ...assigned, id: "400000aB" }, player));
  run.log(1100, combatInput.cast("AA3D", other, ally));
  expect(run.log(1200, combatInput.cast("AA4B", other)).alerts).toEqual([]);
  expect(run.log(1300, combatInput.cast("AA4C", assigned)).alerts).toMatchObject([
    { messageKey: "global.getIn" },
  ]);
  run.log(1400, combatInput.action("AA47", assigned).replace(/^21\|/, "22|"));
  expect(run.tick(2399).alerts).toEqual([]);
  expect(run.tick(2400).alerts).toMatchObject([{ messageKey: "avoidFlails", dueMs: 2400 }]);
  expect(run.log(2500, combatInput.cast("AF38", assigned)).alerts).toMatchObject([
    { messageKey: "interruptTarget", values: { name: "Pale Headsman" } },
  ]);
});

it.each([
  [24, "11F2", true],
  [23, "1441", true],
  [19, "1441", false],
])("checks cleansing capability for job %s and Doom %s", (job, effectId, warns) => {
  const run = encounterDriver(registration, "meso-terminal");
  run.next(combatInput.zone(1, 0, "50C"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job,
  });
  const hit = run.log(1000, combatInput.gain(effectId, surgeon, ally));
  expect(hit.alerts).toMatchObject(
    warns ? [{ messageKey: "cleanseTarget", severity: "alarm", values: { target: "Ally" } }] : [],
  );
});

it.each([
  ["en", "Immortal Remains", "Go West; Avoid small AoE"],
  ["ko", "어느 사람들의 기억", "서쪽으로 이동; 작은 장판 피하기"],
])(
  "queries only Preserved Terrors before the first Bombardment deadline in %s",
  async (language, name, expected) => {
    const run = encounterDriver(registration, "meso-terminal", language);
    run.next(combatInput.zone(1, 0, "50C"));
    const boss = { id: "40000001", name };
    const effect = combatInput.gain("9F8", boss, player);
    expect(run.log(900, effect).positionRequests).toEqual([]);
    run.log(1000, combatInput.cast("AB2D", boss));
    const request = run.request(run.log(1100, effect));
    expect(request).toMatchObject({ bnpcId: 18624 });
    run.reply(1190, request, {
      kind: "positions",
      positions: [
        { actorId: "40000002", bnpcId: 18624, sampledAtMs: 1170, x: -10, y: -13 },
        { actorId: "40000003", bnpcId: 18624, sampledAtMs: 1170, x: 7, y: -10 },
      ],
    });
    expect(run.tick(2099).alerts).toEqual([]);
    const warning = run.tick(2100).alerts[0];
    expect(warning).toMatchObject({
      messageKey: "bombardmentSide",
      dueMs: 2100,
      values: { direction: "W" },
    });
    const i18n = await content.createI18n(language, registration.catalogs);
    expect(content.translate(i18n, "bombardmentSide", { values: warning?.values })).toMatchObject({
      text: expected,
    });
    expect(run.log(2200, effect).positionRequests).toEqual([]);
  },
);

it.each([
  [false, "bombardmentKnockback"],
  [true, "global.dirUnknown"],
])(
  "queries Impression from a cut start and handles conflicting north positions %s",
  (conflicting, messageKey) => {
    const run = encounterDriver(registration, "meso-terminal");
    run.next(combatInput.zone(1, 0, "50C"));
    run.log(1000, combatInput.action("AB29", remains));
    expect(run.tick(1999).positionRequests).toEqual([]);
    const request = run.request(run.tick(2000));
    const positions = [{ actorId: "40000002", bnpcId: 18624, sampledAtMs: 2050, x: 17, y: -12 }];
    if (conflicting) {
      positions.push({ actorId: "40000003", bnpcId: 18624, sampledAtMs: 2050, x: -17, y: -12 });
    }
    const warning = run.reply(2100, request, { kind: "positions", positions });
    expect(warning.alerts).toMatchObject([{ messageKey }]);
  },
);

it("waits 100 ms for both Keraunography headings and clears them after the call", () => {
  const run = encounterDriver(registration, "meso-terminal");
  run.next(combatInput.zone(1, 0, "50C"));
  const laser = combatInput.cast("AB25", remains);
  run.log(1000, laser);
  run.log(1020, extra("AB25", 10, -12, (Math.PI * 3) / 4));
  run.log(1030, extra("AB25", 0, -14, Math.PI / 2));
  expect(run.tick(1099).alerts).toEqual([]);
  expect(run.tick(1100).alerts).toMatchObject([{ messageKey: "direction.SE", dueMs: 1100 }]);
  run.log(1150, extra("AB25", 0, -14, Math.PI / 2));
  run.log(2100, combatInput.action("B078", remains));
  run.log(2200, laser);
  run.log(2220, extra("AB25", 10, -12, (Math.PI * 3) / 4));
  expect(run.tick(2300).alerts).toEqual([]);
});

it("recognizes a Hellmaker by its NPC base ID for DPS", () => {
  const run = encounterDriver(registration, "meso-terminal");
  run.next(combatInput.zone(1, 0, "50C"));
  run.next({
    kind: "playerSnapshot",
    elapsedMs: 0,
    playerId: player.id,
    playerName: player.name,
    job: 20,
  });
  expect(
    run.log(1000, "AddCombatant 03:40000001:Add:00:64:0000:00::48D2:1:100:100:0:0:0:0:0:0:0:0")
      .alerts,
  ).toEqual([]);
  expect(
    run.log(1100, "AddCombatant 03:40000002:Add:00:64:0000:00::1:48D2:100:100:0:0:0:0:0:0:0:0")
      .alerts,
  ).toMatchObject([{ messageKey: "killAdds" }]);
});
