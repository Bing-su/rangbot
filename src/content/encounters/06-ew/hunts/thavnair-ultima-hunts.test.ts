import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const player = { id: "10000001", name: "Player" };
const mate = { id: "10000002", name: "Party Member" };
const outsider = { id: "10000003", name: "Other Player" };
const yilan = { id: "40000001", name: "윌란" };
const daivadipa = { id: "40000002", name: "다이바디파" };
const sphatika = { id: "40000003", name: "스파티카" };
const narrowRift = { id: "40000004", name: "내로 리프트" };
const chi = { id: "40000005", name: "키" };
const ker = { id: "40000006", name: "케르" };

function findRegistration(id: string) {
  const registration = registry.find((entry) => entry.id === `ew-hunt-${id}`);
  if (registration === undefined) {
    throw new Error(`Missing Endwalker hunt ${id}`);
  }
  return registration;
}

function start(id: string) {
  const registration = findRegistration(id);
  const driver = encounterDriver(registration, "endwalker-hunt", "ko");
  driver.next(combatInput.zone(1, 0, registration.zoneIds[0] ?? ""));
  return { driver, registration };
}

it.each([
  ["sugriva", "수그리바", "6A55", "global.getIn", "alert", "In", "안으로"],
  ["sugriva", "수그리바", "6A53", "knockbackStack", "info", "Knockback Stack", "넉백 + 쉐어"],
  ["arch-eta", "아치 에타", "6A86", "getFront", "alert", "Get Front", "앞으로"],
  [
    "fan-ail",
    "판 아일",
    "6AED",
    "global.awayFromFront",
    "alert",
    "Away From Front",
    "대상 전방 피하기",
  ],
  [
    "chi",
    "키",
    "6565",
    "sidesBack",
    "info",
    "Sides => Back",
    "옆으로 => 뒤로",
    { en: "Sides then Back", ko: "옆으로 그리고 뒤로" },
  ],
  [
    "narrow-rift",
    "내로 리프트",
    "6AC3",
    "outThenIn",
    "info",
    "Out => In",
    "밖으로 => 안으로",
    { en: "Out then In", ko: "밖으로 그리고 안으로" },
  ],
  [
    "daivadipa",
    "다이바디파",
    "6782",
    "blueThenRed",
    "alert",
    "Blue => Red",
    "파랑 => 빨강",
    { en: "Blue then Red", ko: "파랑 그리고 빨강" },
  ],
  [
    "ophioneus",
    "오피오네우스",
    "6ACD",
    "followJump",
    "alert",
    "Follow Jump => Under",
    "점프 따라가기 => 보스 아래로",
    { en: "Follow Jump then Under", ko: "점프 따라가기 그리고 보스 아래로" },
  ],
  [
    "gurangatch",
    "구랑가치",
    "6B65",
    "global.rightThenLeft",
    "alarm",
    "Right => Left",
    "오른쪽 => 왼쪽",
    { en: "Right then Left", ko: "오른쪽 그리고 왼쪽" },
  ],
] as const)(
  "warns for %s after observing in-game combat and renders both languages",
  async (id, source, ability, key, severity, en, ko, speech?: { en: string; ko: string }) => {
    const { driver, registration } = start(id);
    const cast = combatInput.cast(ability, { id: "40000001", name: source });
    expect(driver.log(100, cast).alerts).toEqual([]);
    driver.log(200, "260 104:1:0:1:0");
    expect(driver.log(300, cast).alerts).toEqual([]);
    driver.log(400, "260 104:1:1:0:1");
    const frame = driver.log(500, cast);
    expect(frame.alerts).toMatchObject([{ messageKey: key, severity, dueMs: 500 }]);
    const speechKey = frame.alerts[0]?.speechKey;
    if (speechKey === undefined) {
      throw new Error("Expected audible hunt guidance");
    }
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" }).text).toBe(en);
    expect(content.translate(i18n, key, { language: "ko" }).text).toBe(ko);
    expect(content.translate(i18n, speechKey, { language: "en" }).text).toBe(speech?.en ?? en);
    expect(content.translate(i18n, speechKey, { language: "ko" }).text).toBe(speech?.ko ?? ko);
  },
);

it.each(["3BC", "3BD", "3BE", "3BF", "3C0", "3C1"])(
  "routes Ker's shared SS rules in %s and requires the source actor",
  (zone) => {
    const { id, encounter, zoneIds } = findRegistration("ker");
    const sourceId = "endwalker-hunt";
    const log = (sequence: number, atMs: number, line: string) => ({
      ...combatInput.log(sequence, atMs, line),
      sourceId,
      imported: false,
    });
    const { current, frames } = replay.runRouted(
      [{ id, encounter, zoneIds }],
      sourceId,
      [
        { ...combatInput.zone(1, 0, zone), sourceId },
        log(2, 100, "260 104:0:1:0:1"),
        log(3, 200, combatInput.cast("6BFB", { ...ker, name: "키" })),
        log(4, 300, combatInput.cast("6BFB", ker)),
      ],
      { logLanguage: "ko" },
    );
    expect(zoneIds).toContain(zone);
    expect(frames[2]?.state.session.alerts).toEqual([]);
    expect(current.session.alerts).toMatchObject([
      { messageKey: "global.goLeft", severity: "alert" },
    ]);
  },
);

it("keeps Yilan's personal delayed march at four seconds before expiry across combat exit", () => {
  const { driver } = start("yilan");
  driver.next({ kind: "playerSnapshot", elapsedMs: 0, playerId: player.id, job: jobIds.DRG });
  driver.log(50, "260 104:0:1:0:1");
  driver.log(100, combatInput.gain("7A6", yilan, mate, "00", 7));
  driver.log(200, combatInput.gain("7A7", yilan, player, "00", 7.25));
  driver.log(300, "260 104:0:0:0:1");
  expect(driver.tick(3449).alerts).toEqual([]);
  expect(driver.tick(3450).alerts).toMatchObject([
    { messageKey: "backwardMarch", severity: "alert", dueMs: 3450 },
  ]);
  expect(driver.log(3500, combatInput.gain("7A8", yilan, player)).alerts).toMatchObject([
    { messageKey: "leftMarch", severity: "alert", dueMs: 3500 },
  ]);
  expect(driver.alerts).toHaveLength(2);
});

it("routes Divine Call by the applying actor and keeps the observed duration", () => {
  const { driver } = start("daivadipa");
  driver.next({ kind: "playerSnapshot", elapsedMs: 0, playerId: player.id, job: jobIds.DRG });
  expect(driver.log(100, combatInput.gain("7A6", yilan, player, "00", 7)).alerts).toEqual([]);
  expect(driver.log(200, combatInput.gain("7A6", daivadipa, mate, "00", 7)).alerts).toEqual([]);
  expect(
    driver.log(300, combatInput.gain("7A6", daivadipa, player, "00", 7.25)).alerts,
  ).toMatchObject([{ messageKey: "forwardMarch", severity: "info", durationMs: 7250, dueMs: 300 }]);
});

it.each([
  [jobIds.WHM, mate, "global.tankBusterOnPlayer"],
  [jobIds.WHM, outsider, undefined],
  [jobIds.DRG, mate, undefined],
  [jobIds.DRG, player, "global.tankBusterOnYou"],
] as const)("restricts Drumbeat by party membership and job %s", (job, target, key) => {
  const { driver } = start("daivadipa");
  driver.next({ kind: "playerSnapshot", elapsedMs: 0, playerId: player.id, job });
  driver.log(100, "PartyList 0B:2:10000001:10000002");
  const { alerts } = driver.log(200, combatInput.cast("678E", daivadipa, target));
  expect(alerts.map(({ messageKey }) => messageKey)).toEqual(key === undefined ? [] : [key]);
});

it("does not count a larger alliance list as local party evidence for Drumbeat", () => {
  const { driver } = start("daivadipa");
  driver.next({ kind: "playerSnapshot", elapsedMs: 0, playerId: player.id, job: jobIds.WHM });
  driver.log(100, "PartyList 0B:2:10000001:10000002:10000003");
  expect(driver.log(200, combatInput.cast("678E", daivadipa, outsider)).alerts).toEqual([]);
});

it("uses Sphatika's fresh bearing for Whiplick, steps, and the next use", () => {
  const { driver } = start("sphatika");
  driver.log(100, "260 104:0:1:0:1");
  driver.log(1000, combatInput.cast("6BE5", sphatika));
  const opening = driver.log(5000, combatInput.cast("6BE9", sphatika));
  expect(opening.alerts).toMatchObject([
    {
      messageKey: "stanceSequence",
      durationMs: 10000,
      severity: "info",
      values: { first: "front", second: "back", third: "left", fourth: "right" },
    },
    { messageKey: "direction.front", severity: "alert" },
  ]);
  expect(opening.alerts[0]?.speechKey).toBeUndefined();
  const step = (atMs: number, id: string) => {
    const { alerts } = driver.log(atMs, combatInput.cast(id, sphatika));
    expect(driver.log(atMs + 1500, combatInput.action(id, sphatika)).alerts).toEqual([]);
    return alerts.map(({ messageKey }) => messageKey);
  };
  expect(step(9000, "6BEA")).toEqual(["direction.back"]);
  expect(step(12000, "6BEE")).toEqual(["direction.left"]);
  expect(step(15000, "6BEA")).toEqual(["direction.right"]);
  expect(step(18000, "6BEA")).toEqual([]);
  expect(step(25000, "6BE8")).toEqual([]);
  driver.log(27000, combatInput.cast("6BE4", sphatika));
  expect(step(30000, "6BE8")).toEqual(["stanceSequence", "direction.back"]);
});

it("does not advance a Sphatika script when the stance is missing or evidence came from a different actor", () => {
  const { driver } = start("sphatika");
  const otherSpawn = { ...sphatika, id: "40000007" };
  driver.log(100, "260 104:0:1:0:1");
  driver.log(1000, combatInput.cast("6BE5", sphatika));
  expect(driver.log(5000, combatInput.cast("6BEA", sphatika)).alerts).toEqual([]);
  expect(driver.log(9000, combatInput.cast("6BE8", otherSpawn)).alerts).toEqual([]);
  driver.log(11000, combatInput.cast("6BE5", sphatika));
  expect(driver.log(15000, combatInput.cast("6BE8", sphatika)).alerts).toHaveLength(2);
  // Missing the next Brace cannot reuse the remaining steps from the previous stance.
  expect(driver.log(30000, combatInput.cast("6BE8", sphatika)).alerts).toEqual([]);
  expect(driver.log(35000, combatInput.cast("6BEA", sphatika)).alerts).toEqual([]);
});

it("discards Sphatika's old Brace after a follow-up if the first Stance and the next Brace are missing", () => {
  const { driver } = start("sphatika");
  driver.log(100, "260 104:0:1:0:1");
  driver.log(1000, combatInput.cast("6BE4", sphatika));
  expect(driver.log(9000, combatInput.cast("6BEA", sphatika)).alerts).toEqual([]);
  expect(driver.log(35500, combatInput.cast("6BE8", sphatika)).alerts).toEqual([]);

  driver.log(40000, combatInput.cast("6BE6", sphatika));
  expect(driver.log(45000, combatInput.cast("6BE8", sphatika)).alerts).toMatchObject([
    { messageKey: "stanceSequence" },
    { messageKey: "direction.front" },
  ]);
});

it.each([
  ["6BE8", undefined],
  ["6BEA", { targetIndex: 1, targetCount: 3 }],
] as const)("discards Sphatika's unused Brace after a surviving %s effect", (ability, options) => {
  const { driver } = start("sphatika");
  driver.log(100, "260 104:0:1:0:1");
  driver.log(1000, combatInput.cast("6BE4", sphatika));
  expect(driver.log(10500, combatInput.action(ability, sphatika, options)).alerts).toEqual([]);
  expect(driver.log(35500, combatInput.cast("6BE8", sphatika)).alerts).toEqual([]);

  driver.log(40000, combatInput.cast("6BE6", sphatika));
  expect(driver.log(45000, combatInput.cast("6BE8", sphatika)).alerts).toMatchObject([
    { messageKey: "stanceSequence" },
    { messageKey: "direction.front" },
  ]);
});

it("preserves Sphatika's pending Brace when only another actor executes a Stance", () => {
  const { driver } = start("sphatika");
  driver.log(100, "260 104:0:1:0:1");
  driver.log(1000, combatInput.cast("6BE4", sphatika));
  const otherSpawn = { ...sphatika, id: "40000007" };
  driver.log(2500, combatInput.action("6BE8", otherSpawn));
  expect(driver.log(5000, combatInput.cast("6BE8", sphatika)).alerts).toMatchObject([
    { messageKey: "stanceSequence" },
    { messageKey: "direction.back" },
  ]);
});

it.each([9000, 12000])(
  "keeps Sphatika's observed order without evidence that a cast at %s ms was missed",
  (omit) => {
    const { driver } = start("sphatika");
    driver.log(100, "260 104:0:1:0:1");
    driver.log(1000, combatInput.cast("6BE5", sphatika));
    expect(driver.log(5000, combatInput.cast("6BE9", sphatika)).alerts).toMatchObject([
      { messageKey: "stanceSequence" },
      { messageKey: "direction.front" },
    ]);

    const followUps = [
      [9000, "6BEA"],
      [12000, "6BEE"],
      [15000, "6BEA"],
    ] as const;
    const observed = followUps.filter(([time]) => time !== omit);
    for (const [index, [at, id]] of observed.entries()) {
      const messageKey = ["direction.back", "direction.left"][index];
      expect(driver.log(at, combatInput.cast(id, sphatika)).alerts).toMatchObject([{ messageKey }]);
    }
  },
);

it("renders Sphatika's visual sequence and initial voice independently", async () => {
  const { driver, registration } = start("sphatika");
  driver.log(100, "260 104:0:1:0:1");
  driver.log(1000, combatInput.cast("6BE6", sphatika));
  const [sequence, first] = driver.log(5000, combatInput.cast("6BE8", sphatika)).alerts;
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(sequence?.speechKey).toBeUndefined();
  expect(first?.speechKey).toBe("direction.front");
  expect(
    content.translate(i18n, "stanceSequence", { language: "en", values: sequence?.values }).text,
  ).toBe("Front => Back => Left => Right");
  expect(
    content.translate(i18n, "stanceSequence", { language: "ko", values: sequence?.values }).text,
  ).toBe("앞 => 뒤 => 왼쪽 => 오른쪽");
});

it.each([false, true])(
  "announces an observed Fanged Lunge effect with extra target rows %s",
  (aoe) => {
    const { driver } = start("arch-eta");
    const archEta = { id: "40000008", name: "아치 에타" };
    driver.log(100, "260 104:0:1:0:1");
    expect(driver.log(200, combatInput.cast("6A8A", archEta)).alerts).toEqual([]);
    const effect = combatInput.action(
      "6A8A",
      archEta,
      aoe ? { targetIndex: 1, targetCount: 2 } : {},
    );
    expect(driver.log(300, effect).alerts).toMatchObject([
      { messageKey: "awayFromJump", severity: "alarm" },
    ]);
  },
);

it.each([
  ["6AC3", "outThenIn", "global.getIn"],
  ["6AC4", "inThenOut", "global.getOut"],
] as const)(
  "delivers Narrow-rift's follow-up for %s once across 21 and 22",
  (id, castKey, effectKey) => {
    const { driver } = start("narrow-rift");
    driver.log(100, "260 104:0:1:0:1");
    expect(driver.log(1000, combatInput.cast(id, narrowRift)).alerts).toMatchObject([
      { messageKey: castKey, severity: "info" },
    ]);
    const firstReceived = combatInput.action(id, narrowRift, {
      actionSequence: "1",
      targetIndex: 1,
      targetCount: 2,
    });
    expect(driver.log(2000, firstReceived).alerts).toMatchObject([
      { messageKey: effectKey, severity: "info" },
    ]);
    expect(
      driver.log(2001, combatInput.action(id, narrowRift, { actionSequence: "1" })).alerts,
    ).toEqual([]);
    expect(
      driver.log(3000, combatInput.action(id, narrowRift, { actionSequence: "2" })).alerts,
    ).toMatchObject([{ messageKey: effectKey, severity: "info" }]);
  },
);

const explosive = (x: string, y: string) =>
  `StartsCasting 14:${chi.id}:${chi.name}:656E:Thermobaric Explosive:E0000000::4.7:${x}:${y}:0:0`;

it("waits for a known Chi explosive axis even if the first cast lacks coordinates", () => {
  const { driver } = start("chi");
  driver.log(100, "260 104:0:1:0:1");
  expect(driver.log(200, explosive("", "")).alerts).toEqual([]);
  expect(driver.log(300, explosive("650.00", "15")).alerts).toMatchObject([
    { messageKey: "eastWestEdge", severity: "info" },
  ]);
  expect(driver.log(301, explosive("650.00", "-15")).alerts).toEqual([]);
  expect(driver.log(1300, explosive("665.00", "0")).alerts).toMatchObject([
    { messageKey: "northSouthEdge", severity: "info" },
  ]);
  expect(driver.log(2300, explosive("0", "0")).alerts).toEqual([]);
  expect(driver.failures).toEqual([]);
});

it("clears Ultima Thule's burst suppression on a new observed combat", () => {
  const { driver } = start("chi");
  driver.log(100, "260 104:0:1:0:1");
  expect(driver.log(200, explosive("650.00", "15")).alerts).toMatchObject([
    { messageKey: "eastWestEdge" },
  ]);
  expect(driver.log(300, explosive("650.00", "-15")).alerts).toEqual([]);
  driver.log(400, "260 104:0:0:0:1");
  expect(driver.log(450, explosive("665.00", "0")).alerts).toEqual([]);
  driver.log(500, "260 104:0:1:0:1");
  expect(driver.log(600, explosive("665.00", "0")).alerts).toMatchObject([
    { messageKey: "northSouthEdge" },
  ]);
});
