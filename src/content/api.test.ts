import { combatInput } from "$project/tests/helpers/combat-input";
import { replay } from "$src/engine/replay";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import { type EncounterTriggers, type RuleContext, callout, produce } from "./api";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

type State = { count: number; nested: { history: number[] } };

it("preserves readonly snapshots and event narrowing through the public authoring types", () => {
  expectTypeOf<RuleContext<"ActionEffect", State>["state"]>().toEqualTypeOf<{
    readonly count: number;
    readonly nested: { readonly history: readonly number[] };
  }>();
  expectTypeOf<RuleContext<"Tether", State>["event"]["id"]>().toEqualTypeOf<string>();
});

// Exercise the public imports through the same compiler and engine used by live content.
it("runs grouped callbacks with inferred state, actor methods and returned decisions", () => {
  const initial: State = { count: 0, nested: { history: [] } };
  const triggers = [
    {
      id: "counter",
      eventGroup: "casts",
      events: {
        StartsUsing: {
          match: { abilityId: "ABCD" },
          condition: ({ event, world }) => world.actor(event.sourceId).matches("40000001"),
          updateState: ({ state }) =>
            produce(state, (draft) => {
              draft.count += 1;
              draft.nested.history.push(draft.count);
            }),
          postRun: ({ state }) => ({
            alerts: [callout("count", { values: { count: state.count } })],
          }),
        },
      },
    },
  ] satisfies EncounterTriggers<State, { casts: "StartsUsing" }>;
  const { encounter } = compileEncounter(
    { id: "api-example", zoneId: "123", initialState: () => initial, triggers },
    undefined,
    {
      en: '[messages]\ncount="Count {{count}}"',
      ko: '[messages]\ncount="Count {{count}}"',
    },
  );
  const result = replay.run(encounter, [
    combatInput.zone(1, 0, "123"),
    combatInput.log(2, 1, combatInput.cast("ABCD", { id: "40000001", name: "Boss" })),
  ]);
  expect(result.current.sharedState).toEqual({ count: 1, nested: { history: [1] } });
  expect(result.current.alerts).toMatchObject([{ messageKey: "count", values: { count: 1 } }]);
  expect(initial).toEqual({ count: 0, nested: { history: [] } });
  expect(result.current.contentFailures).toEqual([]);
});
