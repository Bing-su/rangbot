import { combatInput } from "$project/tests/helpers/combat-input";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

import { log, run } from "./test-support";

vi.setConfig({ testTimeout: 5000 });

const actor = (name: string, id = "40000001") => ({ id, name });
const cast = (sequence: number, time: number, ability: string, name: string, id?: string) =>
  log(sequence, time, combatInput.cast(ability, actor(name, id)));

it.each([
  [
    "starcrier",
    "환황조",
    "90AE",
    "global.outOfMelee",
    "alert",
    3000,
    "Out of Melee",
    "근접범위 밖으로",
  ],
  ["starcrier", "환황조", "90AF", "global.getIn", "alert", 3000, "In", "안으로"],
  ["starcrier", "환황조", "912B", "global.aoe", "info", 3000, "AoE", "전체 공격"],
  [
    "starcrier",
    "환황조",
    "91B9",
    "global.awayFromFront",
    "alert",
    3000,
    "Away From Front",
    "대상 전방 피하기",
  ],
  [
    "neyoozoteel",
    "네요조텔",
    "91BC",
    "global.awayFromFront",
    "alert",
    3000,
    "Away From Front",
    "대상 전방 피하기",
  ],
  [
    "neyoozoteel",
    "네요조텔",
    "91BB",
    "stackThenAway",
    "info",
    3000,
    "Stack => Away From Front",
    "쉐어 => 보스 전방 피하기",
  ],
  ["cats-eye", "캣츠아이", "9BCF", "global.aoe", "info", 3000, "AoE", "전체 공격"],
  [
    "cats-eye",
    "캣츠아이",
    "966E",
    "faceAwayLanding",
    "alert",
    7500,
    "Face away from landing marker",
    "바닥징 뒤돌기",
  ],
  [
    "cats-eye",
    "캣츠아이",
    "966F",
    "faceTowardLanding",
    "alert",
    7500,
    "Face toward landing marker",
    "바닥징 쳐다보기",
  ],
  [
    "cats-eye",
    "캣츠아이",
    "9673",
    "stackAway",
    "alert",
    3000,
    "Stack (face away from target)",
    "쉐어 (대상에게서 뒤돌기)",
  ],
  [
    "cats-eye",
    "캣츠아이",
    "9AF4",
    "stackToward",
    "alert",
    3000,
    "Stack (face toward target)",
    "쉐어 (대상 바라보기)",
  ],
] as const)(
  "preserves %s cast %s %s with bilingual display and speech",
  async (id, name, ability, key, severity, durationMs, en, ko) => {
    const { current, registration } = run(`dt-hunt-${id}`, [cast(2, 100, ability, name)]);
    expect(current.alerts).toMatchObject([
      { messageKey: key, speechKey: key, severity, durationMs, dueMs: 100 },
    ]);
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(content.translate(i18n, key, { language: "en" })).toMatchObject({ text: en });
    expect(content.translate(i18n, key, { language: "ko" })).toMatchObject({ text: ko });
  },
);

it.each([
  ["9200", "global.goFront", "21"],
  ["9201", "global.goRight", "22"],
  ["9202", "global.goLeft", "21"],
  ["9203", "global.getBehind", "22"],
] as const)("keeps the %s Omen warning on impact", (ability, key, wire) => {
  const outcome = combatInput.action(ability, actor("Neyoozoteel")).replace(/^21\|/, `${wire}|`);
  const { frames, current } = run("dt-hunt-neyoozoteel", [
    cast(2, 100, ability, "Neyoozoteel"),
    log(3, 250, outcome),
  ]);
  expect(frames[1]?.alerts).toEqual([]);
  expect(current.alerts).toMatchObject([{ messageKey: key, durationMs: 19000, dueMs: 250 }]);
});

it.each([
  ["9639", ["out", "in", "cardinals"], "Out => In => Cardinals"],
  ["963A", ["out", "in", "cardinals"], "Out => In => Cardinals"],
  ["963B", ["cardinals", "in", "out"], "Cardinals => In => Out"],
  ["963C", ["cardinals", "in", "out"], "Cardinals => In => Out"],
] as const)(
  "uses the observed model sequence for Sally's %s",
  async (ability, [first, second, third], en) => {
    const boss = "청소부 샐리";
    const { frames, registration } = run("dt-hunt-sally", [
      cast(2, 100, "9636", boss),
      cast(3, 200, "9637", boss),
      cast(4, 300, "9638", boss),
      cast(5, 400, ability, boss),
      cast(6, 500, ability, boss),
    ]);
    const [alert] = frames[4]?.alerts ?? [];
    expect(alert).toMatchObject({
      messageKey: "modelSequence",
      speechKey: "modelSequence",
      severity: "info",
      durationMs: 12000,
      values: { first, second, third },
    });
    const i18n = await content.createI18n("en", registration.catalogs);
    expect(
      content.translate(i18n, "modelSequence", { language: "en", values: alert?.values ?? {} }),
    ).toMatchObject({ text: en });
    const parts = { out: "밖으로", in: "안으로", cardinals: "십자방향" };
    expect(
      content.translate(i18n, "modelSequence", { language: "ko", values: alert?.values ?? {} }),
    ).toMatchObject({
      text: [parts[first], parts[second], parts[third]].join(" => "),
    });
    expect(frames[5]?.alerts).toEqual([]);
  },
);

const rainYell = (sequence: number, time: number, yell: string, id = "40000001") =>
  log(sequence, time, `266 10A:${id}:3482:${yell}`);

it.each([
  ["4538", "in", "out", "behind"],
  ["4539", "out", "in", "behind"],
  ["453A", "behind", "in", "out"],
  ["453B", "in", "behind", "out"],
  ["453C", "behind", "out", "in"],
  ["453D", "out", "behind", "in"],
  ["4546", "out", "behind", "out"],
  ["4581", "in", "in", "out"],
] as const)("uses Raintriller yell %s arriving after cast start", (yell, first, second, third) => {
  const { frames, current } = run("dt-hunt-raintriller", [
    cast(2, 100, "9B45", "빗물흥얼이"),
    rainYell(3, 140, yell),
    combatInput.tick(4, 599),
    combatInput.tick(5, 600),
  ]);
  expect(frames[3]?.alerts).toEqual([]);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "songSequence",
      speechKey: "songSequence",
      dueMs: 600,
      durationMs: 14500,
      values: { first, second, third },
    },
  ]);
});

it("uses only song evidence from the current Raintriller", () => {
  const { current } = run("dt-hunt-raintriller", [
    rainYell(2, 100, "4538"),
    cast(3, 200, "9B45", "The Raintriller", "40000002"),
    combatInput.tick(4, 700),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "songUnknown", dueMs: 700 }]);
});

it("retains Ihnuxokiy's two movement deadlines and consumes the stored attack", () => {
  const boss = actor("이누쇼키");
  const player = actor("Player", "10000001");
  const { frames, current } = run("dt-hunt-ihnuxokiy", [
    {
      kind: "playerSnapshot",
      sequence: 2,
      elapsedMs: 20,
      playerId: player.id,
      playerName: player.name,
      job: 19,
    },
    log(3, 100, combatInput.action("9B63", boss)),
    log(4, 200, combatInput.gain("871", boss, player, "00", 8)),
    log(5, 240, combatInput.gain("874", boss, player, "00", 12)),
    cast(6, 300, "9B94", boss.name),
    combatInput.tick(7, 400),
    combatInput.tick(8, 2300),
    combatInput.tick(9, 8240),
  ]);
  expect(frames[6]?.alerts).toMatchObject([
    {
      messageKey: "marchSequence",
      durationMs: 7800,
      dueMs: 400,
      values: { first: "forward", second: "right" },
    },
  ]);
  expect(frames[7]?.alerts).toMatchObject([
    {
      messageKey: "smogSequence",
      durationMs: 10500,
      dueMs: 2300,
      values: { stock: "in" },
    },
  ]);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "marchSide",
      durationMs: 4000,
      dueMs: 8240,
      values: { side: "right" },
    },
  ]);
  expect(current.sharedState).toEqual({ stock: null, side: null });
});
