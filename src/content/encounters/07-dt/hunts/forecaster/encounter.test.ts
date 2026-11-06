import { cast, log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it("combines Forecaster yells, repeated climate revisions and casts from the same actor", async () => {
  const { current, registration } = run("dt-hunt-forecaster", [
      log(2, 100, "266 10A:4000a001:347d:425e"),
      log(3, 200, "266 10A:4000a001:347d:428a"),
      log(4, 300, "266 10A:4000a001:347d:428c"),
      cast(5, 400, "967C", "4000a001"),
    ]),
    i18n = await content.createI18n("en", registration.catalogs);
  expect(current.alerts).toMatchObject([
    { messageKey: "sequence_out_out_out", durationMs: 11_000 },
  ]);
  expect(current.contentFailures).toEqual([]);
  expect(content.translate(i18n, "sequence_out_out_out", { language: "ko" })).toMatchObject({
    text: "밖으로 → 밖으로 → 밖으로",
  });
});

it("does not announce a Forecaster sequence when its earlier yell was not observed", () => {
  const { current } = run("dt-hunt-forecaster", [cast(2, 100, "967C")]);
  expect(current.alerts).toEqual([]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});
