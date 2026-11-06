import { cast, gain, log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it.each(["9A57", "9A58", "9B9F", "9BA0"])(
  "preserves the silent SS AoE presentation for %s",
  async (ability) => {
    const { current, registration } = run("dt-hunt-arch-aethereater", [cast(2, 100, ability)]),
      instance = await content.createI18n("en", registration.catalogs);
    expect(current.alerts).toMatchObject([{ messageKey: "global.aoe", dueMs: 100 }]);
    expect(current.alerts[0]).not.toHaveProperty("severity");
    expect(current.alerts[0]).not.toHaveProperty("durationMs");
    expect(current.alerts[0]).not.toHaveProperty("speechKey");
    expect(current.contentFailures).toEqual([]);
    expect(content.translate(instance, "global.aoe", { language: "en" })).toMatchObject({
      text: "AoE",
    });
    expect(content.translate(instance, "global.aoe", { language: "ko" })).toMatchObject({
      text: "전체 공격",
    });
  },
);

it("uses SS personal-effect delays and original suppression without requiring player combat", () => {
  const { frames, current, registration } = run("dt-hunt-arch-aethereater", [
    log(2, 1, "ChangePrimaryPlayer 02:10FF0001:Player"),
    gain(3, 100, "102D", "10FF0001", 5),
    gain(4, 1500, "102D", "10FF0001", 1),
    { kind: "tick", sequence: 5, elapsedMs: 2100 },
  ]);
  expect(registration.zoneIds).toHaveLength(6);
  expect(frames.flatMap((frame) => frame.alerts)).toMatchObject([
    { dueMs: 2100, messageKey: "stop" },
  ]);
  expect(current.world.combat).toBeUndefined();
});
