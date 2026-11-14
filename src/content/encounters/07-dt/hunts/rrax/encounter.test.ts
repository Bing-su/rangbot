import { combatInput } from "$project/tests/helpers/combat-input";
import { log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const cast = (
  sequence: number,
  elapsedMs: number,
  ability: string,
  id = "40000001",
  name = "Rrax Yity'a",
) => log(sequence, elapsedMs, combatInput.cast(ability, { id, name }));

it("retains Rrax's observed directions and translates its sequence in either content language", async () => {
  const { current, registration } = run("dt-hunt-rrax", [
      cast(2, 100, "912C"),
      cast(3, 200, "912D"),
      cast(4, 300, "912E"),
      cast(5, 400, "9132"),
    ]),
    i18n = await content.createI18n("en", registration.catalogs);
  expect(current.alerts).toMatchObject([
    {
      dueMs: 400,
      messageKey: "sequenceLRL",
      speechKey: "sequenceLRL",
      severity: "alert",
      durationMs: 11_500,
    },
  ]);
  expect(current.sharedState).toEqual({ safe: [] });
  expect(content.translate(i18n, "sequenceLRL", { language: "en" })).toMatchObject({
    text: "Left → Right → Left",
  });
  expect(content.translate(i18n, "sequenceLRL", { language: "ko" })).toMatchObject({
    text: "왼쪽 → 오른쪽 → 왼쪽",
  });
  expect(current.world.combat).toBeUndefined();
});

it.each([
  ["91FC", "awayFromFront", "Away From Front", "대상 전방 피하기"],
  ["912C", "left", "Left", "왼쪽"],
  ["912E", "left", "Left", "왼쪽"],
  ["912D", "right", "Right", "오른쪽"],
  ["912F", "right", "Right", "오른쪽"],
] as const)("preserves %s immediate display and speech", async (ability, key, en, ko) => {
  const { registration } = run("dt-hunt-rrax", []);
  const i18n = await content.createI18n("en", registration.catalogs);
  expect(content.translate(i18n, key, { language: "en" })).toMatchObject({ text: en });
  expect(content.translate(i18n, key, { language: "ko" })).toMatchObject({ text: ko });
  for (const name of ["Rrax Yity'a", "라슈이챠"]) {
    const { current } = run("dt-hunt-rrax", [cast(2, 100, ability, "40000001", name)]);
    expect(current.alerts).toMatchObject([
      { dueMs: 100, messageKey: key, speechKey: key, durationMs: 3000, severity: "alert" },
    ]);
  }
  expect(run("dt-hunt-rrax", [cast(2, 100, ability, "40000001", "Other")]).current.alerts).toEqual(
    [],
  );
});

it("consumes the sequence and collects the next one independently", () => {
  const { frames, current } = run("dt-hunt-rrax", [
    cast(2, 100, "912C"),
    cast(3, 200, "912D"),
    cast(4, 300, "912E"),
    cast(5, 400, "9132"),
    cast(6, 500, "9132"),
    cast(7, 600, "912F"),
    cast(8, 700, "912E"),
    cast(9, 800, "912D"),
    cast(10, 900, "9132"),
  ]);
  expect(frames[5]?.alerts).toMatchObject([{ messageKey: "unknown" }]);
  expect(current.alerts).toMatchObject([
    { messageKey: "sequenceRLR", speechKey: "sequenceRLR", dueMs: 900 },
  ]);
  expect(current.sharedState).toEqual({ safe: [] });
});

it("does not combine observations from different bosses", () => {
  const { current } = run("dt-hunt-rrax", [
    cast(2, 100, "912C"),
    cast(3, 200, "912D"),
    cast(4, 300, "912E", "40000002"),
    cast(5, 400, "9132", "40000002"),
  ]);
  expect(current.alerts).toMatchObject([{ messageKey: "unknown", speechKey: "unknown" }]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});

it.each([
  { abilities: [] },
  { abilities: ["912C"] },
  { abilities: ["912C", "912D"] },
  { abilities: ["912C", "912D", "912E", "912F"] },
])("rejects incomplete or excessive observations ($abilities)", ({ abilities }) => {
  const inputs = abilities.map((ability, index) => cast(index + 2, index * 100, ability));
  const { current } = run("dt-hunt-rrax", [...inputs, cast(abilities.length + 2, 500, "9132")]);
  expect(current.alerts).toMatchObject([
    { messageKey: "unknown", speechKey: "unknown", durationMs: 11500 },
  ]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
  expect(current.sharedState).toEqual({ safe: [] });
});
