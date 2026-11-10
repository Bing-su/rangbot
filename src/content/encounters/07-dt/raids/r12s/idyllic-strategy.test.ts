import { directions8 } from "$src/content/geometry";
import { expect, it, vi } from "vite-plus/test";

import { idyllicTetherPlan } from "./idyllic-strategy";

vi.setConfig({ testTimeout: 5000 });

it.each(["dn", "em", "caro", "nukemaru"])(
  "gives all eight %s owners an explicit group, tether and destination for either first mechanic",
  (strategy) => {
    for (const first of ["stack", "defamation"] as const) {
      const plans = directions8.map((clone) => idyllicTetherPlan(strategy, clone, first));
      expect(
        plans.every((plan) => plan !== undefined && directions8.includes(plan.values.direction)),
      ).toBe(true);
      expect(plans.filter((plan) => plan?.values.desired === "stack")).toHaveLength(4);
      expect(plans.filter((plan) => plan?.values.group === "E")).toHaveLength(4);
      expect(
        plans.every(
          (plan) => plan !== undefined && plan.values.order >= 1 && plan.values.order <= 4,
        ),
      ).toBe(true);
    }
  },
);

it.each([
  ["dn", "N", "stack", "stack", "E", 1, "N"],
  ["dn", "E", "defamation", "stack", "W", 3, "SW"],
  ["caro", "N", "stack", "defamation", "E", 1, "NE"],
  ["caro", "E", "stack", "stack", "E", 3, "S"],
  ["nukemaru", "NE", "defamation", "defamation", "E", 1, "N"],
  ["nukemaru", "E", "stack", "defamation", "W", 4, "NW"],
  ["em", "N", "defamation", "stack", "W", 2, "SW"],
  ["em", "SW", "stack", "defamation", "W", 2, "SE"],
] as const)(
  "preserves the pinned %s/%s/%s assignment",
  (strategy, clone, first, desired, group, order, direction) => {
    expect(idyllicTetherPlan(strategy, clone, first)?.values).toMatchObject({
      desired,
      group,
      order,
      direction,
    });
  },
);

it("keeps the basic option free of prescribed tether assignments", () => {
  expect(idyllicTetherPlan("none", "N", "stack")).toBeUndefined();
});
