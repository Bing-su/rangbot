import { overlayInput } from "$src/engine/overlay/overlay-input";
import { assert, integer, option, property } from "fast-check";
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
  it("uses receipt age and the same inclusive freshness boundary for combat, job and capabilities", () => {
    assert(
      property(
        integer({ min: 0, max: 1_000_000 }),
        option(integer({ min: 0, max: 1_000_000 }), { nil: undefined }),
        (ageMs, maxAgeMs) => {
          const view = world.queries(observed, receipt.elapsedMs + ageMs),
            expected = maxAgeMs === undefined || ageMs <= maxAgeMs ? "available" : "stale";
          expect(view.combatState(maxAgeMs)).toMatchObject({ kind: expected, ageMs });
          expect(view.player.job(maxAgeMs)).toMatchObject({ kind: expected, ageMs });
          expect(view.player.hasCapability("cleanse", maxAgeMs)).toBe(expected === "available");
        },
      ),
      {
        numRuns: 100,
        examples: [
          [0, 0],
          [10, 10],
          [11, 10],
          [990, undefined],
        ],
      },
    );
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
