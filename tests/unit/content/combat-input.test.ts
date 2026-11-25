import { combatInput } from "$project/tests/helpers/combat-input";
import { parseLine } from "$project/tests/helpers/parsed-log";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it("preserves explicit actor identity, effect count and fractional duration through the parser", () => {
  const source = { id: "40000007", name: "Boss" },
    target = { id: "10FF0001", name: "Player" },
    cast = parseLine(combatInput.log(1, 50, combatInput.cast("A001", source, target)).line),
    effect = parseLine(
      combatInput.log(2, 60, combatInput.gain("DE6", source, target, "436", 1.25)).line,
    ),
    action = parseLine(combatInput.log(3, 70, combatInput.action("A002", source)).line);
  expect(cast).toMatchObject({
    kind: "event",
    event: { kind: "StartsUsing", abilityId: "A001", sourceId: source.id, targetId: target.id },
  });
  expect(effect).toMatchObject({
    kind: "event",
    event: { kind: "GainsEffect", count: "436", durationMs: 1250, targetId: target.id },
  });
  expect(action).toMatchObject({
    kind: "event",
    event: { kind: "Ability", abilityId: "A002", sourceId: source.id, source: source.name },
  });
});
