import { overlayInput } from "$src/engine/overlay/overlay-input";
import { describe, expect, it, vi } from "vite-plus/test";

import { world } from "./world";

vi.setConfig({ testTimeout: 5000 });

const receipt = { kind: "overlayEvent", elapsedMs: 10, sequence: 1 } as const,
  observed = world.observeLocalJob(
    world.observe(
      world.empty,
      receipt,
      overlayInput.read('{"type":"InCombat","inACTCombat":false,"inGameCombat":true}'),
    ),
    23,
    receipt,
    "playerStats",
  );

describe("shared observation freshness", () => {
  it.each([
    { atMs: 10, maxAgeMs: 0, expected: "available" },
    { atMs: 20, maxAgeMs: 10, expected: "available" },
    { atMs: 21, maxAgeMs: 10, expected: "stale" },
    { atMs: 1000, maxAgeMs: undefined, expected: "available" },
  ])("uses the same combat and job age boundary %#", ({ atMs, maxAgeMs, expected }) => {
    const view = world.queries(observed, atMs);
    expect(view.combatState(maxAgeMs).kind).toBe(expected);
    expect(view.player.job(maxAgeMs).kind).toBe(expected);
    expect(view.player.hasCapability("cleanse", maxAgeMs)).toBe(expected === "available");
  });

  it("keeps missing evidence unobserved", () => {
    const view = world.queries(world.empty, 0);
    expect(view.combatState(0)).toEqual({ kind: "unobserved" });
    expect(view.player.job(0)).toEqual({ kind: "unobserved" });
  });

  it.each([-1, 0.5, Number.NaN, Infinity])(
    "rejects invalid age %s even without evidence",
    (maxAgeMs) => {
      const view = world.queries(world.empty, 0);
      expect(() => view.combatState(maxAgeMs)).toThrow(RangeError);
      expect(() => view.player.job(maxAgeMs)).toThrow(RangeError);
    },
  );
});
