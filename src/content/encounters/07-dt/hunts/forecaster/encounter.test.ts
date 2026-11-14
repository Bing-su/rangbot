import { combatInput } from "$project/tests/helpers/combat-input";
import { log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const cast = (
  sequence: number,
  time: number,
  ability: string,
  id = "4000A001",
  name = "The Forecaster",
) => log(sequence, time, combatInput.cast(ability, { id, name }));
const yell = (sequence: number, time: number, yellId: string, id = "4000A001") =>
  log(sequence, time, `266 10A:${id}:347D:${yellId}`);

it("combines Forecaster yells, repeated climate revisions and casts from the same actor", async () => {
  const { current, registration } = run("dt-hunt-forecaster", [
      log(2, 100, "266 10A:4000a001:347d:425e"),
      log(3, 200, "266 10A:4000a001:347d:428a"),
      log(4, 300, "266 10A:4000a001:347d:428c"),
      cast(5, 400, "967C", "4000a001"),
    ]),
    i18n = await content.createI18n("en", registration.catalogs);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "sequence",
      speechKey: "sequence",
      severity: "alert",
      dueMs: 400,
      durationMs: 11_000,
      values: { first: "out", second: "out", third: "out" },
    },
  ]);
  expect(current.contentFailures).toEqual([]);
  expect(
    content.translate(i18n, "sequence", { language: "ko", values: current.alerts[0]?.values }),
  ).toMatchObject({
    text: "밖으로 → 밖으로 → 밖으로",
  });
});

it.each([
  ["9684", "global.getUnder", "Get Under", "대상 아래로"],
  ["9685", "outOfMelee", "Out of Melee", "근접범위 밖으로"],
  ["9686", "global.getBehind", "Get Behind", "뒤로 이동"],
  ["9687", "global.intercards", "Intercards", "대각선"],
] as const)("preserves %s immediate bilingual display and speech", async (ability, key, en, ko) => {
  const { registration } = run("dt-hunt-forecaster", []);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, key, { language: "en" })).toMatchObject({ text: en });
  expect(content.translate(i18n, key, { language: "ko" })).toMatchObject({ text: ko });
  for (const name of ["The Forecaster", "기상예보기"]) {
    expect(
      run("dt-hunt-forecaster", [cast(2, 100, ability, "4000A001", name)]).current.alerts,
    ).toMatchObject([
      { messageKey: key, speechKey: key, severity: "alert", dueMs: 100, durationMs: 3000 },
    ]);
  }
  expect(
    run("dt-hunt-forecaster", [cast(2, 100, ability, "4000A001", "Other")]).current.alerts,
  ).toEqual([]);
});

it.each([
  ["425E", "967C", "Get Under → Out → Intercards", "대상 아래로 → 밖으로 → 대각선"],
  ["425F", "967E", "Out → Get Behind → Get Under", "밖으로 → 뒤로 이동 → 대상 아래로"],
  ["4260", "9680", "Intercards → Out → Get Behind", "대각선 → 밖으로 → 뒤로 이동"],
  ["4261", "9682", "Get Behind → Get Under → Out", "뒤로 이동 → 대상 아래로 → 밖으로"],
] as const)("renders and consumes forecast %s", async (forecast, ability, en, ko) => {
  const { frames, current, registration } = run("dt-hunt-forecaster", [
    yell(2, 100, forecast),
    cast(3, 200, ability),
    cast(4, 300, ability),
  ]);
  const alert = frames[2]?.alerts[0];
  expect(alert).toMatchObject({
    messageKey: "sequence",
    speechKey: "sequence",
    dueMs: 200,
    durationMs: 11000,
  });
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(
    content.translate(i18n, "sequence", { language: "en", values: alert?.values }),
  ).toMatchObject({ text: en });
  expect(
    content.translate(i18n, "sequence", { language: "ko", values: alert?.values }),
  ).toMatchObject({ text: ko });
  expect(current.alerts).toEqual([]);
  expect(current.sharedState).toEqual({ safe: [] });
});

it.each([
  ["425E", "428A", "under", "out", "under"],
  ["425F", "428B", "out", "intercards", "under"],
  ["4261", "428C", "behind", "out", "out"],
  ["4260", "428D", "intercards", "behind", "behind"],
] as const)(
  "applies climate revision %s/%s before the cast",
  (forecast, change, first, second, third) => {
    const { current } = run("dt-hunt-forecaster", [
      yell(2, 100, forecast),
      yell(3, 200, change),
      cast(4, 300, "967C"),
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: "sequence", values: { first, second, third }, dueMs: 300 },
    ]);
  },
);

it("does not infer the forecast from a revision or a replacement actor", () => {
  const { frames, current } = run("dt-hunt-forecaster", [
    yell(2, 100, "428A"),
    cast(3, 200, "967C"),
    yell(4, 300, "425E"),
    cast(5, 400, "967C", "4000A002"),
  ]);
  expect(frames[2]?.alerts).toEqual([]);
  expect(current.alerts).toEqual([]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});

it("replaces an older forecast and starts fresh after a completed channel", () => {
  const { frames, current } = run("dt-hunt-forecaster", [
    yell(2, 100, "425E"),
    yell(3, 200, "428A"),
    yell(4, 300, "425F"),
    cast(5, 400, "967C"),
    yell(6, 500, "4260"),
    cast(7, 600, "9682"),
  ]);
  expect(frames[4]?.alerts).toMatchObject([
    { values: { first: "out", second: "behind", third: "under" } },
  ]);
  expect(current.alerts).toMatchObject([
    { values: { first: "intercards", second: "out", third: "behind" } },
  ]);
  expect(current.sharedState).toEqual({ safe: [] });
});

it("does not announce a Forecaster sequence when its earlier yell was not observed", () => {
  const { current } = run("dt-hunt-forecaster", [cast(2, 100, "967C")]);
  expect(current.alerts).toEqual([]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});
