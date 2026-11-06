import { cast, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it("retains Rrax's observed directions and translates its sequence in either content language", async () => {
  const { current, registration } = run("dt-hunt-rrax", [
      cast(2, 100, "912C"),
      cast(3, 200, "912D"),
      cast(4, 300, "912E"),
      cast(5, 400, "9132"),
    ]),
    i18n = await content.createI18n("en", registration.catalogs);
  expect(current.alerts).toMatchObject([{ messageKey: "sequenceLRL", durationMs: 11_500 }]);
  expect(current.sharedState).toEqual({ safe: [] });
  expect(content.translate(i18n, "sequenceLRL", { language: "en" })).toMatchObject({
    text: "Left → Right → Left",
  });
  expect(content.translate(i18n, "sequenceLRL", { language: "ko" })).toMatchObject({
    text: "왼쪽 → 오른쪽 → 왼쪽",
  });
  expect(current.world.combat).toBeUndefined();
});

it("reports an incomplete Rrax sequence without making up the missing attacks", () => {
  const { current } = run("dt-hunt-rrax", [cast(2, 100, "912C"), cast(3, 200, "9132")]);
  expect(current.alerts).toMatchObject([{ messageKey: "unknown" }]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});
