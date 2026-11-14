import { overlayInput } from "$src/engine/overlay/overlay-input";
import { expect, it, vi } from "vite-plus/test";

import { world } from "./world";

vi.setConfig({ testTimeout: 5000 });

function observe(previous: typeof world.empty, sequence: number, active: boolean) {
  return world.observe(
    previous,
    { kind: "overlayEvent", elapsedMs: sequence * 100, sequence },
    overlayInput.read(
      JSON.stringify({ type: "InCombat", inACTCombat: true, inGameCombat: active }),
    ),
  );
}

it("retains the observed entry across refreshes without inventing one from an initial snapshot", () => {
  expect(world.queries(observe(world.empty, 1, true), 100).combatStart()).toBeUndefined();
  const idle = observe(world.empty, 1, false);
  const entered = observe(idle, 2, true);
  const refreshed = observe(entered, 3, true);
  expect(world.queries(refreshed, 300).combatStart()).toEqual({ elapsedMs: 200, sequence: 2 });
  expect(world.queries(refreshed, 300, 3).combatStart()).toBeUndefined();
  expect(world.queries(refreshed, 300, 2).combatStart()).toEqual({ elapsedMs: 200, sequence: 2 });
  expect(world.queries(observe(refreshed, 4, false), 400).combatStart()).toBeUndefined();
  expect(world.queries(entered, 400).combatStart()).toEqual({ elapsedMs: 200, sequence: 2 });
});
