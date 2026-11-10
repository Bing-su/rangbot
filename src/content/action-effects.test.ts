import { combatInput } from "$project/tests/helpers/combat-input";
import { replay } from "$src/engine/replay";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import type { EncounterDefinition } from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

it("matches both action-effect families with shared suppression and keeps the original observations", () => {
  const definition = {
    id: "actions",
    zoneId: "123",
    triggers: [
      {
        id: "combined",
        eventKind: "ActionEffect",
        match: { abilityId: "ABCD" },
        suppressMs: 500,
        postRun: ({ event }) => {
          expectTypeOf(event.kind).toEqualTypeOf<"Ability" | "NetworkAOEAbility">();
          return {
            alerts: [
              { messageKey: "combined", values: { family: event.kind, lineType: event.lineType } },
            ],
          };
        },
      },
      {
        id: "single",
        eventKind: "Ability",
        match: { abilityId: "ABCD" },
        alert: { messageKey: "single" },
      },
      {
        id: "multiple",
        eventKind: "NetworkAOEAbility",
        match: { abilityId: "ABCD" },
        alert: { messageKey: "multiple" },
      },
    ],
  } satisfies EncounterDefinition;
  const catalog =
    '[messages]\ncombined="{{family}} {{lineType}}"\nsingle="Single"\nmultiple="Multiple"';
  const encounter = compileEncounter(definition, undefined, { en: catalog, ko: catalog }).encounter;
  const single = combatInput.action("ABCD", { id: "40000001", name: "Boss" });
  const multiple = single.replace("21|", "22|");
  const { frames } = replay.run(encounter, [
    combatInput.zone(1, 0, "123"),
    combatInput.log(2, 0, single),
    combatInput.log(3, 1, multiple),
    combatInput.log(4, 500, multiple),
  ]);
  expect(frames[1]?.alerts.map((alert) => alert.messageKey)).toEqual(["combined", "single"]);
  expect(frames[2]?.alerts.map((alert) => alert.messageKey)).toEqual(["multiple"]);
  expect(frames[3]?.alerts).toMatchObject([
    { messageKey: "combined", values: { family: "NetworkAOEAbility", lineType: "22" } },
    { messageKey: "multiple" },
  ]);
});

it("allows physical and combined action handlers with distinct filters in the same mechanic", () => {
  const definition = {
    id: "mixed-actions",
    zoneId: "123",
    initialState: () => ({ count: 0 }),
    triggers: [
      {
        id: "actions",
        eventGroup: "actions",
        events: {
          Ability: {
            match: { abilityId: "AAAA" },
            updateState: ({ state }) => ({ count: state.count + 1 }),
          },
          ActionEffect: {
            match: { abilityId: "BBBB" },
            updateState: ({ state }) => ({ count: state.count + 1 }),
          },
        },
      },
    ],
  } satisfies EncounterDefinition<{ count: number }, { actions: "Ability" | "ActionEffect" }>;
  const encounter = compileEncounter(definition, undefined, { en: "", ko: "" }).encounter;
  const { current } = replay.run(encounter, [
    combatInput.zone(1, 0, "123"),
    combatInput.log(2, 1, combatInput.action("AAAA", { id: "40000001", name: "Boss" })),
    combatInput.log(
      3,
      2,
      combatInput.action("BBBB", { id: "40000001", name: "Boss" }).replace("21|", "22|"),
    ),
  ]);
  expect(current.sharedState).toEqual({ count: 2 });
});
